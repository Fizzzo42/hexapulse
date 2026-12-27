# /// script
# dependencies = ["playwright==1.55.0"]
# ///
# usage: ffrec.py URL [storage_state.json] ; records the pulse null sink while clicking through the game, prints RMS per phase
import asyncio, sys, json, subprocess, array, math, time, os
from playwright.async_api import async_playwright
URL=sys.argv[1]; PRE=sys.argv[2] if len(sys.argv)>2 else ""
def rms(fn):
    a=array.array('h'); a.frombytes(open(fn,'rb').read()[: (os.path.getsize(fn)//2)*2])
    if not a: return 0, 0
    return round(math.sqrt(sum(x*x for x in a)/len(a)),1), max(abs(x) for x in a)
async def main():
    async with async_playwright() as p:
        b = await p.firefox.launch(headless=False, firefox_user_prefs={"media.autoplay.default":0,"media.autoplay.block-webaudio":False})
        ctx = await b.new_context(viewport={"width":1280,"height":720})
        pg = await ctx.new_page()
        logs=[]; pg.on("console", lambda m: logs.append(f"{m.type}: {m.text}"))
        await pg.goto(URL)
        if PRE:
            await pg.wait_for_timeout(12000)
            await pg.evaluate(PRE)   # JS that writes a save, then reload
            await pg.reload()
        await pg.wait_for_timeout(12000)
        async def phase(tag, secs):
            fn=f"/tmp/rec_{tag}.raw"
            pr=subprocess.Popen(["parec","-d","probe.monitor","--format=s16le","--channels=1","--rate=22050",fn])
            await pg.wait_for_timeout(int(secs*1000)); pr.terminate(); pr.wait()
            print(tag, "rms/peak", rms(fn), flush=True)
        await phase("idle-before-gesture", 2)
        await pg.mouse.click(640, 360)
        await phase("after-click(play)", 2.5)
        await pg.keyboard.press("Escape")
        await phase("menu", 3)
        print("\n".join(l for l in logs if any(k in l.lower() for k in ("error","audio","hexapulse")))[:2000])
        await b.close()
asyncio.run(main())
