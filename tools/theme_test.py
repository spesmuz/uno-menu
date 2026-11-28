"""Switch the menu between themes many times and measure frame rate / long tasks; screenshots per theme -> out dir."""
import asyncio, sys, json, os
from playwright.async_api import async_playwright
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
SEQ = "liquid,classic,aurora,boarding,liquid,aurora,liquid,boarding,classic,liquid,liquid,aurora,boarding,classic".split(",")
async def run(p, name, vp, ua):
    b = await p.chromium.launch(args=["--use-gl=swiftshader", "--enable-webgl", "--ignore-gpu-blocklist"])
    ctx = await b.new_context(viewport=vp, device_scale_factor=2, user_agent=ua, is_mobile=True, has_touch=True)
    pg = await ctx.new_page(); errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    await pg.goto("http://localhost:8765/index.html?thtest=1#menyu", wait_until="load")
    await pg.wait_for_timeout(9000)
    await pg.evaluate("""()=>{ window.__fr=0; (function f(){ window.__fr++; requestAnimationFrame(f); })();
      window.__lt=0; try{ new PerformanceObserver(l=>{ for(const e of l.getEntries()) window.__lt+=e.duration; }).observe({entryTypes:['longtask']}); }catch(_){} }""")
    res = []
    for i, t in enumerate(SEQ):
        r = await pg.evaluate("""async (t)=>{ const a=performance.now(); window.__thSet(t); const sw=performance.now()-a;
            window.__fr=0; window.__lt=0; const s=performance.now(); await new Promise(r=>setTimeout(r,2000));
            return {t, switchMs:Math.round(sw), fps:Math.round(window.__fr*1000/(performance.now()-s)), longMs:Math.round(window.__lt), canvases:document.querySelectorAll('canvas').length,
              cls:document.documentElement.className.split(' ').filter(c=>c.startsWith('th-')||c.startsWith('lq')).join(' ')}; }""", t)
        res.append(r); print(name, r, flush=True)
        if i < 4: await pg.screenshot(path=f"{OUT}/{name}_{i}_{t}.png")
    # swipe the carousel under the last theme
    await pg.screenshot(path=f"{OUT}/{name}_end.png")
    json.dump({"res": res, "errors": errs[:20]}, open(f"{OUT}/{name}.json", "w"), indent=1)
    print(name, "errors:", errs[:5])
    await b.close()
async def main():
    async with async_playwright() as p:
        await run(p, "android", {"width": 412, "height": 915}, "Mozilla/5.0 (Linux; Android 13; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Mobile Safari/537.36")
        await run(p, "desktop", {"width": 1180, "height": 820}, "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/120 Safari/537.36")
asyncio.run(main())
