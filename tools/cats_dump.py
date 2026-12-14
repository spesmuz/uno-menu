"""Read-only: the menu categories (with sub-sections and the Alco/Ichimliklar ticks) and the dishes in each."""
import json, urllib.request, collections
U="https://eaxavnixuqgwashplnhz.supabase.co"; K="sb_publishable_gILXDU_L8vepyEbsF87Tcg_hYyMpril"
H={"apikey":K,"Authorization":"Bearer "+K}
g=lambda q: json.load(urllib.request.urlopen(urllib.request.Request(U+"/rest/v1/uno_docs?"+q,headers=H),timeout=60))
st=g("select=data&path=eq.settings/main"); cats=(st[0]["data"] if st else {}).get("cats") or []
rows=g("select=path,data&path=like.dishes/*")
by=collections.defaultdict(list)
for r in rows:
    d=r.get("data") or {}; by[d.get("cat")].append((d.get("sub") or "", d.get("name") or "", d.get("price"), r["path"].split("/",1)[1]))
for c in cats:
    print("CAT", json.dumps({k:c.get(k) for k in ("id","label","label_ru","label_en","alco","drink")}, ensure_ascii=False), "| subs:", [(s.get("id"),s.get("label")) for s in (c.get("subs") or [])], "| dishes:", len(by.get(c.get("id"),[])))
for c in cats:
    t=(" ".join(str(c.get(k) or "") for k in ("id","label","label_ru","label_en"))).lower()
    if any(w in t for w in ("ichim","napit","drink","sok","sharbat","suv","choy","kofe","energ","kokt","limon")):
        print("\n==", c.get("label"))
        for x in sorted(by.get(c.get("id"),[])): print("   ", x)
