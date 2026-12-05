"""Generate original, stylized game audio. No external recordings or dependencies."""
from pathlib import Path
import math, random, struct, wave

ROOT = Path(__file__).resolve().parents[2] / "game/audio/gear"
RATE = 22050
ROOT.mkdir(parents=True, exist_ok=True)
def write(name, duration, fn):
    n = int(RATE * duration)
    rng = random.Random(name)
    slow = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        noise = rng.uniform(-1, 1)
        slow = .72 * slow + .28 * noise
        fade = min(1, t / .002, (duration - t) / .018)
        out.append(max(-.92, min(.92, fn(t, noise, slow) * max(0, fade))))
    with wave.open(str(ROOT / (name + ".wav")), "wb") as f:
        f.setparams((1, 2, RATE, n, "NONE", "not compressed"))
        f.writeframes(struct.pack("<" + "h" * n, *(int(s * 32767) for s in out)))

def env(t, decay):
    return math.exp(-max(0,t)*decay)
def osc(t, f, bend=0):
    return math.sin(2*math.pi*(f*t+bend*t*t))

# Fictional equipment identities: varied transient, body, texture and decay.
profiles = [(105, 19, .54, 870), (155, 27, .48, 1100), (90, 14, .58, 720),
            (125, 20, .50, 940), (68, 11, .65, 540), (72, 10, .7, 420),
            (98, 16, .62, 650), (83, 13, .70, 480), (57, 8, .75, 360),
            (118, 14, .60, 630), (200, 31, .42, 1350), (148, 22, .54, 1070),
            (240, 36, .36, 1700), (174, 27, .48, 1240), (108, 15, .63, 800)]
for idx,(freq,decay,body,metal) in enumerate(profiles):
    for v in range(2):
        f = freq * (1 + (v-.5)*.045)
        def shot(t,n,s):
            return .45*n*env(t, decay*5) + body*s*env(t,decay) + .27*osc(t,f,-f*.75)*env(t,decay*1.5) + .11*osc(t,metal,-metal)*env(t,decay*3)
        write("shot_%02d_%d"%(idx,v), .18 + 1.7/decay, shot)
    for phase in ("clip","action"):
        offset = .065 if phase=="clip" else .045
        def mech(t,n,s):
            q = t-offset
            a = .27*n*env(t,70) + .16*osc(t,metal)*env(t,65)
            if q >= 0:
                a += .35*s*env(q,45) + .20*osc(q,metal*.67)*env(q,50)
            return a
        write("%s_%02d"%(phase,idx), .19, mech)

write("frag", .72, lambda t,n,s: .56*s*env(t,9)+.24*n*env(t,65)+.30*osc(t,64,-35)*env(t,15))
write("smoke", 1.5, lambda t,n,s: (.22*n+.38*s)*env(t,2.7)*min(1,t/.10))
write("flash", .32, lambda t,n,s: .31*n*env(t,60)+.35*s*env(t,19)+.08*osc(t,920,-300)*env(t,30))
write("throw", .19, lambda t,n,s: .18*s*env(t,15)+.08*n*env(t,25))
