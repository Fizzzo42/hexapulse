# /// script
# dependencies = ["playwright==1.55.0"]
# ///
# Real-output test on a pulse null sink (Firefox; Chromium worklets hang on this box).
# 1) fresh user on the fixed build  2) mute (M) + music down via options  3) upgrade: v2.0 build muted -> fixed build
import asyncio, sys, subprocess, array, math, os, shutil
from playwright.async_api import async_playwright
SERVE="/tmp/v2x"; URL="http://localhost:8767/index.html"
def swap(src):
    for f in os.listdir(SERVE): os.remove(os.path.join(SERVE,f))
    for f in os.listdir(src): shutil.copy(os.path.join(src,f), SERVE)
def rms(fn):
    a=array.array('h'); a.frombytes(open(fn,'rb').read()[:(os.path.getsize(fn)//2)*2])
    return round(math.sqrt(sum(x*x for x in a)/max(1,len(a))),1)
async def main():
    async with async_playwright() as p:
        b = await p.firefox.launch(headless=False)
        async def rec(pg, tag, secs=2.5):
            fn=f"/tmp/rec2_{tag}.raw"; pr=subprocess.Popen(["parec","-d","probe.monitor","--format=s16le","--channels=1","--rate=22050",fn])
            await pg.wait_for_timeout(int(secs*1000)); pr.terminate(); pr.wait(); r=rms(fn); print(f"{tag:34s} rms {r}", flush=True); return r
        # 1+2: fresh user on fixed build
        swap("/tmp/v21"); ctx = await b.new_context(viewport={"width":1280,"height":720}); pg = await ctx.new_page()
        await pg.goto(URL); await pg.wait_for_timeout(12000)
        await rec(pg, "fixed fresh: before gesture", 1.5)
        await pg.mouse.click(640, 360); await rec(pg, "fixed fresh: playing")
        await pg.keyboard.press("Escape"); await rec(pg, "fixed fresh: menu (music)")
        await pg.keyboard.press("m"); await pg.wait_for_timeout(300); await rec(pg, "fixed: M pressed (muted)")
        await pg.keyboard.press("m"); await pg.wait_for_timeout(300); await rec(pg, "fixed: M again (unmuted)")
        await pg.keyboard.press("o"); await pg.wait_for_timeout(300)
        await pg.keyboard.press("ArrowDown"); 
        for i in range(7): await pg.keyboard.press("ArrowLeft"); await pg.wait_for_timeout(60)
        await pg.wait_for_timeout(300); await rec(pg, "fixed: options music 0% (sfx only)")
        for i in range(7): await pg.keyboard.press("ArrowRight"); await pg.wait_for_timeout(60)
        await pg.wait_for_timeout(300); await rec(pg, "fixed: options music back to 70%")
        await ctx.close()
        # 3: existing v2.0 user who muted while it was silent
        swap("/tmp/v2live"); ctx = await b.new_context(viewport={"width":1280,"height":720}); pg = await ctx.new_page()
        await pg.goto(URL); await pg.wait_for_timeout(12000)
        await pg.mouse.click(640, 360); await rec(pg, "v2.0 build: playing (expect 0)")
        await pg.keyboard.press("Escape"); await pg.keyboard.press("m"); await pg.wait_for_timeout(1500)  # v2.0 saves mute=true
        swap("/tmp/v21"); await pg.reload(); await pg.wait_for_timeout(12000)
        await pg.mouse.click(640, 360); await rec(pg, "upgraded v2.0 save: playing")
        await pg.keyboard.press("Escape"); await rec(pg, "upgraded v2.0 save: menu")
        await ctx.close(); await b.close()
asyncio.run(main())
