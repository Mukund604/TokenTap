import numpy as np
import wave

sr = 48000
bpm = 128.0
beat = 60.0 / bpm          # 0.46875s
beats = 36                 # 16.875s
total_sec = beats * beat + 0.4
L = int(sr * total_sec)
outL = np.zeros(L, dtype=np.float64)
outR = np.zeros(L, dtype=np.float64)

def note(m):
    return 440.0 * (2.0 ** ((m - 69) / 12.0))

def add_stereo(sigL, sigR, t, g=1.0):
    i = int(t * sr)
    if i >= L:
        return
    n = min(len(sigL), L - i)
    if n > 0:
        outL[i:i+n] += sigL[:n] * g
        outR[i:i+n] += sigR[:n] * g

def add_mono(sig, t, g=1.0):
    add_stereo(sig, sig, t, g)

def punch_kick(strength=1.0):
    n = int(0.24 * sr)
    x = np.arange(n) / sr
    f = 42.0 + 135.0 * np.exp(-x * 46.0)
    click = np.sin(2.0 * np.pi * 1600.0 * x) * np.exp(-x * 160.0) * 0.25
    body = np.sin(2.0 * np.pi * np.cumsum(f) / sr) * np.exp(-x * 13.0)
    return (body + click) * strength

def clap_snare(strength=0.7):
    n = int(0.16 * sr)
    x = np.arange(n) / sr
    rng = np.random.default_rng(42)
    noise = rng.standard_normal(n)
    hp = np.diff(noise, prepend=0)
    tone = np.sin(2.0 * np.pi * 190.0 * x) * np.exp(-x * 38.0) * 0.4
    L_sig = hp * np.exp(-x * 26.0) * 0.8 + tone
    R_sig = np.roll(hp, 14) * np.exp(-x * 26.0) * 0.8 + tone
    return L_sig * strength, R_sig * strength

def saw_bass(m, dur):
    n = int(dur * sr)
    x = np.arange(n) / sr
    f = note(m)
    # Warm saturated sub + 2nd/3rd harmonics
    s = (np.sin(2*np.pi*f*x)
         + 0.42 * np.sin(4*np.pi*f*x) * np.exp(-x*4.0)
         + 0.22 * np.sin(6*np.pi*f*x) * np.exp(-x*6.0))
    env = np.minimum(x / 0.008, 1.0) * np.minimum((dur - x) / 0.04, 1.0)
    return s * env

def stereo_stab(ms, dur=0.28):
    n = int(dur * sr)
    x = np.arange(n) / sr
    sL = np.zeros(n)
    sR = np.zeros(n)
    for m in ms:
        fL = note(m - 0.07)
        fR = note(m + 0.07)
        sL += np.sin(2*np.pi*fL*x) + 0.45*np.sin(4*np.pi*fL*x)*np.exp(-x*8.0)
        sR += np.sin(2*np.pi*fR*x) + 0.45*np.sin(4*np.pi*fR*x)*np.exp(-x*8.0)
    env = np.minimum(x / 0.004, 1.0) * np.exp(-x * 7.5)
    return (sL / len(ms)) * env, (sR / len(ms)) * env

def hat(g=0.06, open_hat=False):
    dur = 0.14 if open_hat else 0.04
    n = int(dur * sr)
    x = np.arange(n) / sr
    r = np.random.default_rng(int(g * 1e6) + n).standard_normal(n)
    r = np.diff(r, prepend=0)
    decay = 22.0 if open_hat else 95.0
    return r * np.exp(-x * decay) * g

def riser(dur):
    n = int(dur * sr)
    x = np.arange(n) / sr
    p = x / dur
    f = 180.0 + 1800.0 * (p ** 2.2)
    s = np.sin(2*np.pi*np.cumsum(f)/sr) * 0.25
    noise = np.diff(np.random.default_rng(99).standard_normal(n), prepend=0) * 0.35
    return (s + noise) * (p ** 2.4)

def impact_boom():
    n = int(0.85 * sr)
    x = np.arange(n) / sr
    f = 36.0 + 120.0 * np.exp(-x * 22.0)
    sub = np.sin(2*np.pi*np.cumsum(f)/sr) * np.exp(-x * 3.8)
    crash = np.diff(np.random.default_rng(7).standard_normal(n), prepend=0) * np.exp(-x * 6.5) * 0.25
    return sub * 0.9 + crash

roots = [33, 33, 29, 36] # A1, A1, F1, C2
chords = [[57, 60, 64, 67], [53, 57, 60, 64], [60, 64, 67, 71], [55, 59, 62, 67]]

for b in range(beats):
    t = b * beat
    # Driving 4-on-the-floor kick from beat 4 to 33
    if 4 <= b < 33:
        add_mono(punch_kick(0.95), t)
    # Clap on 2 & 4 (beats 5, 7, 9, ...)
    if 4 <= b < 33 and b % 2 == 1:
        cL, cR = clap_snare(0.55)
        add_stereo(cL, cR, t)
    # 16th-note driving hats
    if 8 <= b < 33:
        for k in range(4):
            add_mono(hat(0.055 if k % 2 == 0 else 0.03, open_hat=(k == 2 and b % 2 == 1)), t + k * beat / 4)
    # Driving 8th-note bassline
    if 4 <= b < 33:
        r = roots[(b // 4) % 4]
        for k in range(2):
            add_mono(saw_bass(r + (12 if k == 1 else 0), beat * 0.45), t + k * beat / 2, 0.26)
    # Syncopated synth stabs
    if b >= 4 and b < 32 and (b % 4 in (0, 2)):
        sL, sR = stereo_stab(chords[(b // 4) % 4], 0.34)
        add_stereo(sL, sR, t, 0.32)

# Kinetic typography slams on beats 0, 1, 2, 3
for b in range(4):
    add_mono(punch_kick(0.85), b * beat)
    sL, sR = stereo_stab([57 + b * 2, 64 + b * 2, 69 + b * 2], 0.22)
    add_stereo(sL, sR, b * beat, 0.28)

# Risers & big drops
add_mono(riser(beat * 2), 2 * beat, 0.55)
add_mono(impact_boom(), 4 * beat, 0.90)   # Beat 4 (1.875s): MacBook + Notch drop!

add_mono(riser(beat * 2), 14 * beat, 0.55)
add_mono(impact_boom(), 16 * beat, 0.95)  # Beat 16 (7.50s): Whip-open card drop!

add_mono(riser(beat * 2), 30 * beat, 0.60)
add_mono(impact_boom(), 32 * beat, 1.00)  # Beat 32 (15.00s): Closer slam!
sL, sR = stereo_stab([45, 57, 64, 69, 76], 1.8)
add_stereo(sL, sR, 32 * beat, 0.45)

outL = np.tanh(outL * 1.15) * 0.88
outR = np.tanh(outR * 1.15) * 0.88
stereo = np.stack([outL, outR], axis=1)
pcm = np.clip(stereo * 32767.0, -32768, 32767).astype(np.int16)

with wave.open("/Users/mukund604/boring.notch/brag-tokens/music.wav", "wb") as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(sr)
    wf.writeframes(pcm.tobytes())

print("Wrote 128 BPM stereo music.wav:", total_sec, "s")
