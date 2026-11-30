"""Light, colour-enhanced copies of dish media, served from this site (saves Supabase traffic).
Videos: square crop (what the menu card shows), no sound, up to 1080x1080 H.264, plus a light 540x540 copy for weak tablets/phones
(map key "<id>@s").  Photos: up to 1200 px WebP (about a third smaller than JPEG at the same look).
Exposure is checked per file: only too dark or too bright media are corrected; normal ones keep their colours. media/opt.json maps original id -> copy;
the same map is written into index.html (var VOPT) so the menu uses the copies at once."""
import json, os, re, subprocess, urllib.request
U="https://eaxavnixuqgwashplnhz.supabase.co"; K="sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril"
H={"apikey":K,"Authorization":"Bearer "+K}
TAG="-c6"   # photos: bump to rebuild every photo copy with new settings
VTAG="-v9"  # videos: 1440 HEVC (iPhone/iPad) / 1080 phones / 720 tablets / 540 light, 1-second keyframes, capped bitrate
VCOL="unsharp=5:5:0.35"
PCOL="unsharp=5:5:0.3"
rows=json.load(urllib.request.urlopen(urllib.request.Request(U+"/rest/v1/uno_docs?select=path,data",headers=H),timeout=60))
for d in ("media/v","media/p","/tmp/cmp"): os.makedirs(d,exist_ok=True)
opt=json.load(open("media/opt.json")) if os.path.exists("media/opt.json") else {}
def ff(*a): subprocess.run(["ffmpeg","-y","-loglevel","error",*a],check=True)
def expose(src, video):
    """Exposure check of the dish itself (pixels of the dark studio background are left out).
    Normal light -> untouched. Too dark -> brightened. Too bright / burnt-out -> calmed. Black stays black."""
    import math
    vf=("fps=1," if video else "")+"scale=240:-2,format=gray"
    raw=subprocess.run(["ffmpeg","-loglevel","error","-i",src,"-vf",vf,"-frames:v","8" if video else "1","-f","rawvideo","-"],capture_output=True,check=True).stdout
    fg=sorted(b for b in raw if b>40)
    if len(fg)<len(raw)*0.04: print("   light: too little dish found -> untouched"); return ""
    n=len(fg); med=fg[n//2]; p97=fg[min(n-1,int(n*0.97))]; clip=sum(1 for b in fg if b>=248)/n
    if med<88 or p97<198:          # dish too dark overall, or dull: even its lightest parts (white plate, sauce) look grey
        gain=max(1.0,min(1.35,max(112.0/med,218.0/max(1,p97)),245.0/max(1,p97))); w=1.0/gain
        print(f"   light: dish median {med}, top {p97}, burnt {clip:.1%} -> TOO DARK, brighten x{gain:.2f}")
        # the gain alone is held back by the brightest parts (steel plate, white sauce), so dark food stays dark:
        # a curve then lifts the shadows and mid-tones of the food while pure black stays black and highlights are kept
        lift="curves=all='0/0 0.12/0.12 0.35/0.47 0.7/0.8 1/1',eq=saturation=1.08,"
        return (f"colorlevels=rimax={w:.3f}:gimax={w:.3f}:bimax={w:.3f}," if gain>1.02 else "")+lift
    if med>172 or clip>0.06:
        g=max(0.72,min(0.95,math.log(150/255.0)/math.log(min(250,med)/255.0)))
        print(f"   light: dish median {med}, top {p97}, burnt {clip:.1%} -> TOO BRIGHT, gamma {g:.2f}")
        return f"eq=gamma={g:.3f},"
    print(f"   light: dish median {med}, top {p97}, burnt {clip:.1%} -> normal, untouched")
    return ""
for r in rows:
    if not r["path"].startswith("dishes/"): continue
    data=r.get("data") or {}
    for key in ("videoId","imgId"):
        mid=data.get(key)
        tg=VTAG if key=="videoId" else TAG
        if not mid or "/" in mid or tg in opt.get(mid,""): continue
        src="/tmp/"+mid; base=mid.rsplit(".",1)[0]
        urllib.request.urlretrieve(U+"/storage/v1/object/public/uno-media/"+urllib.request.quote(mid), src)
        if key=="videoId":
            out="media/v/"+base+VTAG+".mp4"
            ex=expose(src,True)
            crop="crop='min(iw,ih)':'min(iw,ih)',"
            # every copy: a keyframe each second (starts at once, seeks/loops cleanly), bitrate capped so it streams without stalls
            def venc(dst, size, fps, crf, cap, prof, lvl):
                ff("-i",src,"-vf",crop+f"scale='min({size},min(iw,ih))':'min({size},min(iw,ih))':flags=lanczos,fps={fps},"+ex+VCOL,
                   "-c:v","libx264","-preset","slow","-crf",str(crf),"-maxrate",cap,"-bufsize",str(int(cap[:-1])*2)+"k",
                   "-g",str(fps),"-keyint_min",str(fps),"-sc_threshold","0","-profile:v",prof,"-level",lvl,"-pix_fmt","yuv420p","-movflags","+faststart","-an",dst)
            venc(out, 1080, 30, 19, "7000k", "high", "4.1")                  # phones and detail view (crf 19, up to 7 Mbit/s)
            # "@l": 1440x1440 HEVC for iPhone / iPad (hardware decoding, about half the size of H.264 at the same look);
            # the 4K originals are 2160 tall, so this keeps far more detail than the 1080 copy
            dstl="media/v/"+base+VTAG+"l.mp4"
            ff("-i",src,"-vf",crop+"scale='min(1440,min(iw,ih))':'min(1440,min(iw,ih))':flags=lanczos,fps=30,"+ex+VCOL,
               "-c:v","libx265","-preset","medium","-crf","20","-maxrate","10000k","-bufsize","20000k",
               "-x265-params","keyint=30:min-keyint=30:scenecut=0:log-level=error","-tag:v","hvc1","-pix_fmt","yuv420p","-movflags","+faststart","-an",dstl)
            oldl=opt.get(mid+"@l")
            if oldl and oldl!=dstl and os.path.exists(oldl): os.remove(oldl)
            opt[mid+"@l"]=dstl
            print("   @l copy", round(os.path.getsize(dstl)/1e6,2),"MB")
            for suf, size, fps, crf, cap, lvl in (("@m", 720, 30, 24, "1800k", "3.1"), ("@s", 540, 25, 26, "900k", "3.0")):
                dst="media/v/"+base+VTAG+("m" if suf=="@m" else "s")+".mp4"
                venc(dst, size, fps, crf, cap, "main", lvl)                 # @m: menu card, @s: weak devices
                old2=opt.get(mid+suf)
                if old2 and old2!=dst and os.path.exists(old2): os.remove(old2)
                opt[mid+suf]=dst
                print("  ", suf, "copy", round(os.path.getsize(dst)/1e6,2),"MB")
            ff("-ss","1.5","-i",src,"-vf","crop='min(iw,ih)':'min(iw,ih)',scale=540:540","-frames:v","1","/tmp/a.png")
            ff("-ss","1.5","-i",out,"-vf","scale=540:540","-frames:v","1","/tmp/b.png")
        else:
            out="media/p/"+base+TAG+".webp"
            ff("-i",src,"-vf","scale='min(1200,iw)':-2:flags=lanczos,"+expose(src,False)+PCOL,"-c:v","libwebp","-quality","82","-compression_level","6","-preset","picture",out)
            ff("-i",src,"-vf","scale=540:-2","/tmp/a.png"); ff("-i",out,"-vf","scale=540:-2","/tmp/b.png")
        ff("-i","/tmp/a.png","-i","/tmp/b.png","-filter_complex","[0][1]scale2ref[a][b];[a][b]hstack","/tmp/cmp/"+base+".jpg")
        print(key, mid, round(os.path.getsize(src)/1e6,2),"MB ->", round(os.path.getsize(out)/1e6,2),"MB")
        old=opt.get(mid)
        if old and old!=out and os.path.exists(old): os.remove(old)
        opt[mid]=out
json.dump(opt,open("media/opt.json","w"),indent=1)
h=open("index.html").read()
h2=re.sub(r"var VOPT=\{.*?\};", "var VOPT="+json.dumps(opt,separators=(",",":"))+";", h, count=1)
if h2!=h: open("index.html","w").write(h2)
