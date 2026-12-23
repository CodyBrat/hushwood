"""Synthesizes placeholder sounds.  python tools/make_audio.py  (numpy, ffmpeg)"""
import os, subprocess, wave
import numpy as np
SR = 32000; OUT = os.path.join(os.path.dirname(__file__), "../audio"); r = np.random.default_rng(9)
T = lambda s: np.arange(int(SR * s)) / SR
def noise(n): return r.normal(0, 1, n)
def band(x, lo, hi):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(X / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4), len(x))
def slow(n, rate, lo=0.0, hi=1.0):                       # looping random swell
    k = max(3, int(n / SR * rate)); p = r.uniform(lo, hi, k); p = np.append(p, p[0])
    return np.interp(np.arange(n) / n * k, np.arange(k + 1), p)
def room(x, seconds=1.6, wet=0.35):
    n = int(SR * seconds); ir = band(noise(n) * np.exp(-np.arange(n) / SR * 6.9 / seconds), 150, 3200)
    m = len(x) + n; y = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir / np.sqrt((ir ** 2).sum()), m), m)
    return np.append(x, np.zeros(n)) * (1 - wet) + y * wet
def loop(x, seconds=1.0):                                # crossfade the tail into the head
    n = int(SR * seconds); w = np.sqrt(np.linspace(0, 1, n)); y = x[:-n].copy(); y[:n] = x[:n] * w + x[-n:] * w[::-1]; return y
REPLACED = {"Chase", "Spotted", "Lullaby", "Drone", "DoorCreak", "DoorSlam", "Glass", "Stinger"}    # recordings took over
def save(name, x, peak=0.8):
    if name in REPLACED: return
    x = np.tanh(x / (np.abs(x).max() + 1e-9) * 1.15); x = x / np.abs(x).max() * peak; f = 160; x[:f] *= np.linspace(0, 1, f); x[-f:] *= np.linspace(1, 0, f)
    raw = f"{OUT}/{name}.wav"
    with wave.open(raw, "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((x * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", raw, "-b:a", "128k", f"{OUT}/{name}.mp3"], check=True); os.remove(raw)
os.makedirs(OUT, exist_ok=True)

t = T(33); n = len(t)
wind = band(noise(n), 90, 520) * slow(n, .4, .3, 1) + .35 * band(noise(n), 900, 2600) * slow(n, .7, 0, 1) ** 2
for _ in range(7):                                       # wood creaking somewhere
    a = r.integers(SR, n - 3 * SR); k = T(1.4); wind[a:a + len(k)] += .5 * np.sin(2 * np.pi * np.cumsum(180 + 60 * np.sin(k * 5)) / SR) * np.exp(-k * 3) * (r.random(len(k)) < .5)
save("Forest", loop(wind, 2), .6)
drone = sum(np.sin(2 * np.pi * f * t + 3 * np.sin(t * m)) * slow(n, .25, .2, 1) for f, m in ((41, .11), (43.6, .07), (61.7, .13), (87.3, .05), (92.5, .09)))
save("Drone", loop(drone + .8 * band(noise(n), 30, 160) * slow(n, .5), 3), .6)
t = T(8.4); n = len(t); beat = np.zeros(n)
for i in range(28):
    a = int(i * .3 * SR); k = T(.28); hit = np.sin(2 * np.pi * (52 * k + 5 * (1 - np.exp(-k * 38)))) * np.exp(-k * 13) + .22 * band(noise(len(k)), 700, 4200) * np.exp(-k * 38)
    beat[a:a + len(k)] += hit[:max(0, n - a)] * (1.25 if i % 4 == 0 else .75)
screech = sum(np.sign(np.sin(2 * np.pi * f * t + 2 * np.sin(t * 31 + f))) for f in (233, 247, 311, 329.6)) * .05 * slow(n, 6, .1, 1)
save("Chase", loop(beat + band(screech, 200, 2400) * 2, .3))
k = T(.75); lub = lambda at, g: g * np.where(k > at, np.sin(2 * np.pi * 48 * (k - at)) * np.exp(-np.maximum(k - at, 0) * 21), 0)
save("Heartbeat", lub(.01, 1) + lub(.24, .7))
# An original lullaby, hummed through closed lips and slightly out of tune with itself.
notes = [(57, 2), (60, 1), (59, 2), (55, 1), (57, 2), (64, 1), (62, 3), (60, 2), (62, 1), (59, 2), (56, 1), (57, 4.5), (0, 1.5)]
hum = []
for m, beats in notes:
    k = T(beats * .62)
    if not m: hum.append(np.zeros(len(k))); continue
    f = 440 * 2 ** ((m - 69) / 12) * (1 + .012 * np.sin(2 * np.pi * 5.1 * k) * np.minimum(k / .5, 1) - .05 * np.exp(-k * 9) + r.normal(0, .004))
    p = 2 * np.pi * np.cumsum(f) / SR
    hum.append((np.sin(p) + .42 * np.sin(2 * p) + .12 * np.sin(3 * p) + .05 * band(noise(len(k)), 300, 1500)) * np.minimum(k / .16, 1) * np.minimum((k[-1] - k) / .2, 1))
h = np.concatenate(hum); save("Lullaby", room(h + .5 * np.interp(np.arange(len(h)) * 1.0065, np.arange(len(h)), h), 2.4, .45)[:len(h)])
k = T(2.4); st = sum(np.sin(2 * np.pi * np.cumsum(f * (1 + .10 * np.sin(2 * np.pi * (17 + i) * k) + .35 * np.exp(-k * 5))) / SR) for i, f in enumerate((523, 554, 740, 784, 1109, 1175))) + 2.6 * band(noise(len(k)), 700, 5200)
save("Stinger", st * np.exp(-k * 1.5) + 5 * np.sin(2 * np.pi * 38 * k) * np.exp(-k * 3), .97)
k = T(1.5); save("Spotted", room(sum(np.sin(2 * np.pi * f * k * (1 + .03 * k)) for f in (311, 329.6, 466)) * np.minimum(k / .02, 1) * np.exp(-k * 2.4), 1.5))
k = T(1.2); f = 210 + 130 * np.sin(k * 4) + 40 * np.sin(k * 23); grain = (np.sin(2 * np.pi * np.cumsum(28 + 26 * k) / SR) > .55)
save("DoorCreak", room(band(np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * grain, 250, 2600) * np.sin(np.pi * k / 1.2), 1.1, .3))
k = T(.9); save("DoorSlam", room(4 * np.sin(2 * np.pi * 46 * k) * np.exp(-k * 9) + 2 * band(noise(len(k)), 60, 1500) * np.exp(-k * 20), 2.8, .45), .97)
k = T(.4); gl = sum(np.sin(2 * np.pi * q * k) * np.where(k > a, np.exp(-np.maximum(k - a, 0) * 60), 0) for q, a in zip(r.uniform(2600, 7800, 16), r.uniform(0, .16, 16))); save("Glass", gl + .8 * band(noise(len(k)), 2500, 8000) * np.exp(-k * 26))
k = T(6); rev = np.clip(k / 3.2, .12, 1); eng = np.sign(np.sin(2 * np.pi * np.cumsum(34 * rev) / SR)) + .8 * np.sin(2 * np.pi * np.cumsum(68 * rev) / SR) + band(noise(len(k)), 80, 900) * .7
save("Generator", room(band(eng, 40, 1300) * np.minimum(k / .1, 1) * np.minimum((6 - k) / 2.4, 1), 1.4, .25))
k = T(4); save("Buzz", loop(band(np.sign(np.sin(2 * np.pi * 100 * k)), 180, 4000) + .1 * noise(len(k)), .5), .5)
k = T(.35); save("Pickup", (np.sin(2 * np.pi * 392 * k) + np.sin(2 * np.pi * 587 * k * (k > .08))) * np.exp(-k * 13), .6)
k = T(.5); save("Paper", band(noise(len(k)), 1600, 7000) * slow(len(k), 34, 0, 1) ** 2 * np.sin(np.pi * k / .5), .6)
k = T(.11); save("Beep", np.sin(2 * np.pi * 1046 * k) + .3 * np.sin(2 * np.pi * 2092 * k), .5)
k = T(1.3); save("Alarm", np.sign(np.sin(2 * np.pi * np.cumsum(760 + 240 * np.sign(np.sin(2 * np.pi * 6 * k))) / SR)) * np.minimum((1.3 - k) / .2, 1), .8)
k = T(.09); save("Click", band(noise(len(k)), 900, 6000) * np.exp(-k * 85), .7)
print(len(os.listdir(OUT)), "sounds")
