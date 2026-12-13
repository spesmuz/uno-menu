"""Read-only: dishes that look duplicated — same name, same photo file, or the same picture uploaded twice
(compared by a small 16x16 'average hash' of the photo, so a re-upload of the same shot is found too)."""
import json, re, subprocess, urllib.request, collections
U="https://eaxavnixuqgwashplnhz.supabase.co"; K="sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril"
H={"apikey":K,"Authorization":"Bearer "+K}
rows=json.load(urllib.request.urlopen(urllib.request.Request(U+"/rest/v1/uno_docs?select=path,data&path=like.dishes/*",headers=H),timeout=60))
st=json.load(urllib.request.urlopen(urllib.request.Request(U+"/rest/v1/uno_docs?select=data&path=eq.settings/main",headers=H),timeout=60))
cats={c.get("id"):c.get("label") for c in ((st[0]["data"] if st else {}).get("cats") or [])}
D=[]
for r in rows:
    d=r.get("data") or {}
    D.append({"id":r["path"].split("/",1)[1],"name":d.get("name") or "","cat":cats.get(d.get("cat"),d.get("cat")),"price":d.get("price"),"img":d.get("imgId") or "","stop":d.get("stop")})
print("TOTAL", len(D), "dishes")
def norm(s): return re.sub(r"[^a-z0-9]","",s.lower().replace("ʻ","").replace("'",""))
def show(t, g):
    print("\n"+t)
    for k,v in g.items():
        if len(v)>1:
            print(" *", k)
            for d in v: print("     -", d["name"], "|", d["cat"], "|", d["price"], "so'm", "| stop" if d["stop"] else "", "| id", d["id"])
byn=collections.defaultdict(list)
for d in D: byn[norm(d["name"])].append(d)
show("SAME NAME:", {k:v for k,v in byn.items() if len(v)>1})
byi=collections.defaultdict(list)
for d in D:
    if d["img"]: byi[d["img"]].append(d)
show("SAME PHOTO FILE:", {k:v for k,v in byi.items() if len(v)>1})
def ahash(mid):
    try:
        src="/tmp/h_"+re.sub(r"[^\w.]","_",mid)
        urllib.request.urlretrieve(U+"/storage/v1/object/public/uno-media/"+urllib.request.quote(mid), src)
        raw=subprocess.run(["ffmpeg","-loglevel","error","-i",src,"-vf","scale=16:16,format=gray","-frames:v","1","-f","rawvideo","-"],capture_output=True,check=True).stdout
        avg=sum(raw)/len(raw); return "".join("1" if b>avg else "0" for b in raw)
    except Exception as e: return None
hs={}
for d in D:
    if d["img"] and d["img"] not in hs: hs[d["img"]]=ahash(d["img"])
seen=set(); groups={}
for i,a in enumerate(D):
    for b in D[i+1:]:
        if not a["img"] or not b["img"] or a["img"]==b["img"]: continue
        ha,hb=hs.get(a["img"]),hs.get(b["img"])
        if not ha or not hb: continue
        diff=sum(x!=y for x,y in zip(ha,hb))
        if diff<=12:
            groups.setdefault(a["id"],[a]).append(b)
show("SAME-LOOKING PICTURE (uploaded twice):", {g[0]["name"]:g for g in groups.values()})
print("\nDONE")
