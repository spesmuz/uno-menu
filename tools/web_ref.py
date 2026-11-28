#!/usr/bin/env python3
"""Reference screenshots of the web menu exactly as the old Android (WebView) app showed it, for rebuilding the native app 1:1.
Phone portrait + tablet landscape, every screen, scrolled pages in steps. Also saves the HTML of each page."""
import asyncio, os, sys
from playwright.async_api import async_playwright

SITE = os.environ.get("SITE", "https://spesmuz.github.io/uno-menu/")
OUT = sys.argv[1] if len(sys.argv) > 1 else "webref"
UA = "Mozilla/5.0 (Linux; Android 14; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36"
DEV = {"phone": dict(viewport={"width": 412, "height": 915}, device_scale_factor=2), "tablet": dict(viewport={"width": 1280, "height": 800}, device_scale_factor=1.5)}


async def run(p, dev, variant):
    out = os.path.join(OUT, f"{dev}-{variant}"); os.makedirs(out, exist_ok=True)
    b = await p.chromium.launch(args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist", "--autoplay-policy=no-user-gesture-required"])
    ctx = await b.new_context(**DEV[dev], is_mobile=True, has_touch=True, service_workers="block", user_agent=UA, timezone_id="Asia/Tashkent", locale="uz-UZ")
    init = "window.UnoKiosk={isApp:()=>true,kioskOn:()=>false,mode:()=>'off',appVersion:()=>'1.0',haptic:()=>{},remind:()=>'ok',cancelRemind:()=>{},share:()=>{},openUrl:()=>{}};" \
           "try{localStorage.setItem('uno_lang','uz');localStorage.setItem('uno_inst_later',String(Date.now()));"
    if variant == "filled":
        init += "localStorage.setItem('uno_profile',JSON.stringify({name:'Aziza Karimova',phone:'+998 90 123 45 67'}));"
    if variant == "table":
        init += "localStorage.setItem('uno_table','BUSINESS 5');localStorage.setItem('uno_table_src','admin');"
    init += "}catch(e){}"
    await ctx.add_init_script(init)
    pg = await ctx.new_page()
    await pg.goto(SITE + "#menyu", wait_until="networkidle")
    await pg.wait_for_timeout(8000)
    n = [0]

    async def shot(tag, full=False):
        n[0] += 1
        await pg.wait_for_timeout(600)
        await pg.screenshot(path=os.path.join(out, f"{n[0]:02d}-{tag}.png"), full_page=full); print("shot", dev, variant, tag, flush=True)

    async def html(tag, sel):
        try:
            h = await pg.evaluate(f"(document.querySelector({sel!r})||{{}}).outerHTML||''")
            open(os.path.join(out, f"{tag}.html"), "w").write(h)
        except Exception as e: print("html", tag, e)

    async def scroll_shots(tag, sel, steps=6):
        for i in range(steps):
            await shot(f"{tag}{i}")
            more = await pg.evaluate(f"(()=>{{const e=document.querySelector({sel!r}); if(!e) return false; const y=e.scrollTop; e.scrollTop=y+e.clientHeight*0.8; return e.scrollTop>y;}})()")
            if not more: break
            await pg.wait_for_timeout(500)

    async def click(sel, wait=1200):
        try:
            l = pg.locator(sel).first
            if await l.count(): await l.click(timeout=4000); await pg.wait_for_timeout(wait); return True
        except Exception as e: print("click", sel, e)
        return False

    await shot("menu"); await pg.wait_for_timeout(4000); await shot("menu-video")
    await html("menu", "#stage")
    if variant == "empty":
        await click("#nextBtn", 1500); await shot("next")
        # dish detail
        await click(".slide.center [data-more]", 2500); await shot("detail"); await html("detail", "#detailHost")
        await scroll_shots("detail-scroll", ".detail", 4)
        await pg.keyboard.press("Escape"); await click(".d-close", 800)
        # search
        if await click("#searchBtn", 800):
            await pg.keyboard.type("sal"); await pg.wait_for_timeout(1500); await shot("search"); await html("search", "#stage")
            await click("#searchClose", 800)
        # categories
        await click("#tabs .tab:nth-child(3)", 1800); await shot("category")
        await click("#tabs .tab:nth-child(1)", 1500)
    # cart
    await click(".slide.center .add-btn", 600); await shot("added")
    await click(".slide.center [data-act=inc]", 500)
    await click("#nextBtn", 1200); await click(".slide.center .add-btn", 600)
    await click("#cartBtn", 1500); await shot("cart"); await html("cart", "#cartHost")
    await scroll_shots("cart-scroll", "#cartHost .drawer, #cartHost .sheet, #cartHost > div", 3)
    if variant != "table" and await click("[data-c=dlv]", 1200):
        await shot("delivery"); await html("delivery", "#cartHost")
        await scroll_shots("delivery-scroll", "#cartHost .drawer, #cartHost .sheet, #cartHost > div", 4)
    await pg.keyboard.press("Escape"); await pg.wait_for_timeout(600)
    for sel in ("#cartClose", ".cart-close", "[data-c=close]", ".drawer .x"):
        if await pg.locator(sel).count():
            try: await pg.locator(sel).first.click(timeout=2000)
            except Exception: pass
    await pg.wait_for_timeout(800)
    if variant == "table":
        await click("#waiterBtn", 1500); await shot("waiter-called")
    # Bron / UNO / Profil
    for i, tag in ((1, "booking"), (2, "about"), (3, "profile")):
        if await click(f'#wtabs button[data-t="{i}"]', 2500):
            await html(tag, ".wpage.on")
            await scroll_shots(tag, ".wpage.on", 7)
    await click('#wtabs button[data-t="0"]', 1500)
    if variant == "empty":
        if await click("#gaiFab", 2500): await shot("ai"); await html("ai", "#gai")
    await b.close()


async def main():
    async with async_playwright() as p:
        for dev in ("phone", "tablet"):
            for v in ("empty", "filled", "table"):
                try: await run(p, dev, v)
                except Exception as e: print("RUN FAIL", dev, v, e)

asyncio.run(main())
