import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lines import POOLS
from asr import m, load, wer
bad = []
for pool, lines in POOLS.items():
    for i, text in enumerate(lines):
        f = f"../project/voice/{pool}_{i:03d}.ogg"
        segs, _ = m.transcribe(load(f), beam_size=1); t = " ".join(s.text for s in segs).strip()
        w = wer(text, t)
        if w > 0.25: bad.append((w, pool, i, text, t))
for b in sorted(bad, reverse=True): print("%.2f %s_%03d | %s | %s" % b)
print("checked", sum(len(v) for v in POOLS.values()), "flagged", len(bad))
