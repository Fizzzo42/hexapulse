import sys, re, subprocess, numpy as np
def load(f):
    b = subprocess.run(['ffmpeg','-v','quiet','-i',f,'-f','s16le','-ac','1','-ar','16000','-'],capture_output=True).stdout
    return np.frombuffer(b, np.int16).astype(np.float32)/32768
from faster_whisper import WhisperModel
m = WhisperModel("base.en", device="cpu", compute_type="int8")
def norm(s): return re.sub(r"[^a-z0-9 ]", "", s.lower().replace("-", " ")).split()
def wer(ref, hyp):
    r, h = norm(ref), norm(hyp); d = list(range(len(h)+1))
    for i in range(1, len(r)+1):
        p, d[0] = d[0], i
        for j in range(1, len(h)+1):
            p, d[j] = d[j], min(d[j]+1, d[j-1]+1, p + (r[i-1] != h[j-1]))
    return d[len(h)] / max(1, len(r))
if __name__ == "__main__":
    ref = sys.argv[1]
    for f in sys.argv[2:]:
        segs, _ = m.transcribe(load(f), beam_size=1); t = " ".join(s.text for s in segs).strip()
        print(f"{wer(ref,t):.2f}  {f.split('/')[-1]:45s} {t}")
