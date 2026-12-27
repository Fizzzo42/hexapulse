# /// script
# dependencies = ["playwright==1.55.0"]
# ///
# usage: web_voice_check.py URL
# Real-browser check of the death voice lines (Firefox + pulse null sink "probe", see web_audio_check.py).
# Sets music+SFX to 0 via the options menu so anything recorded after a death is the voice, then repeats
# with FLAMING off as a control. Prints RMS per phase and the console log lines from the flamer.
import asyncio, sys, subprocess, array, math, os
from playwright.async_api import async_playwright
URL=sys.argv[1]; PFX=sys.argv[2] if len(sys.argv)>2 else ""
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
        reqs=[]; pg.on("response", lambda r: reqs.append((r.status, r.url)) if "/voice/" in r.url else None)
        await pg.goto(URL); await pg.wait_for_timeout(12000)
        async def key(k, n=1, gap=90):
            for _ in range(n):
                await pg.keyboard.press(k); await pg.wait_for_timeout(gap)
        async def phase(tag, secs):
            fn=f"/tmp/rec_{tag}.raw"
            pr=subprocess.Popen(["parec","-d","probe.monitor","--format=s16le","--channels=1","--rate=22050",fn])
            await pg.wait_for_timeout(int(secs*1000)); pr.terminate(); pr.wait()
            print(tag, "rms/peak", rms(fn), flush=True)
        await key("o"); await pg.wait_for_timeout(400)
        await key("ArrowDown"); await key("ArrowLeft", 10)   # MUSIC 0
        await key("ArrowDown"); await key("ArrowLeft", 10)   # SFX 0
        await pg.screenshot(path=f"shots/{PFX}wv_options.png")
        await key("Escape"); await pg.wait_for_timeout(300)
        for run in ("flaming-on", "flaming-on-2"):
            await key("Space"); await pg.wait_for_timeout(300); await key("Space")
            await phase(f"{run}-alive", 1.2)          # music+sfx at 0 -> should be ~silent
            await pg.wait_for_timeout(1400)           # no input: dies at ~2 s
            await phase(f"{run}-after-death", 4.5)
            await pg.screenshot(path=f"shots/{PFX}wv_{run}.png")
            await key("Escape"); await pg.wait_for_timeout(500)
        # control: FLAMING off (row 4)
        await key("o"); await pg.wait_for_timeout(300); await key("ArrowDown", 4)
        await key("Space"); await pg.screenshot(path=f"shots/{PFX}wv_options_off.png")
        await key("Escape"); await pg.wait_for_timeout(300)
        await key("Space"); await pg.wait_for_timeout(300); await key("Space")
        await pg.wait_for_timeout(2600)
        await phase("flaming-off-after-death", 4.5)
        await pg.screenshot(path=f"shots/{PFX}wv_off.png")
        print("voice fetches:", len(reqs), sorted(set(s for s,_ in reqs)))
        print("\n".join(l for l in logs if any(k in l.lower() for k in ("error","flame","voice")))[:2000])
        await b.close()
asyncio.run(main())
