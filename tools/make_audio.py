"""Génère la musique d'ambiance et les bruitages du jeu (tout est synthétisé ici : aucun
échantillon extérieur, donc aucun droit d'auteur). Lancer : python3 tools/make_audio.py
Il faut numpy et ffmpeg (avec libvorbis). Écrit audio/*.ogg."""
import numpy as np, subprocess, wave, os

SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")
rng = np.random.default_rng(2026)


def note_hz(n):  # n = numéro MIDI
    return 440.0 * 2 ** ((n - 69) / 12)


def env(n, a, d):  # attaque linéaire puis décroissance exponentielle
    t = np.arange(n) / SR
    e = np.exp(-t / d)
    na = max(1, int(a * SR))
    e[:na] *= np.linspace(0, 1, na)
    return e


def lowpass(x, k):  # filtre simple à un pôle (k petit = plus sourd)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += k * (v - acc)
        y[i] = acc
    return y


def save(name, x, stereo=None):
    x = x / max(1e-9, np.max(np.abs(x))) * 0.89
    data = (x * 32767).astype(np.int16)
    wav = os.path.join(OUT, name + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(wav)


# ------------------------------------------------------------------ musique
BPM = 96
beat = 60 / BPM
bars = 16
total = int(bars * 4 * beat * SR)
mix = np.zeros(total)

# Accords (une mesure chacun) : progression douce et ensoleillée, en do majeur
chords = [[48, 52, 55, 59], [45, 52, 55, 60], [41, 48, 52, 57], [43, 50, 55, 59],
          [48, 52, 55, 62], [45, 52, 57, 60], [41, 45, 52, 57], [43, 47, 50, 55]] * 2


def pad(notes, dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for m in notes:
        f = note_hz(m + 12)
        for det in (-0.12, 0.0, 0.13):
            y += np.sin(2 * np.pi * f * (1 + det / 100) * t) * 0.5 + 0.12 * np.sin(4 * np.pi * f * t)
    a = np.minimum(1, t / 0.6) * np.minimum(1, (dur - t) / 0.5)
    return y * a * 0.05


def pluck(m, dur=0.9, bright=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = note_hz(m)
    y = np.sin(2 * np.pi * f * t) + 0.35 * bright * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t / 0.15) \
        + 0.15 * bright * np.sin(2 * np.pi * 3.98 * f * t) * np.exp(-t / 0.06)
    return y * env(n, 0.004, 0.35)


bar = 4 * beat
for b, ch in enumerate(chords):
    s = int(b * bar * SR)
    p = pad(ch, bar + 0.4)
    e = min(total, s + len(p))
    mix[s:e] += p[: e - s]
    # basse : fondamentale aux temps 1 et 3
    for k, off in enumerate((0, 2, 2.5)):
        bn = pluck(ch[0] - 12, 0.7, 0.2) * 0.35
        st = s + int(off * beat * SR)
        e = min(total, st + len(bn))
        mix[st:e] += bn[: e - st]

# Mélodie : marche au hasard sur la gamme pentatonique, notes des accords sur les temps forts
penta = [60, 62, 64, 67, 69, 72, 74, 76, 79]
idx = 4
for b, ch in enumerate(chords):
    for step in range(8):  # croches
        if rng.random() < (0.35 if step % 2 else 0.6):
            if step == 0:
                target = min(penta, key=lambda m: abs(m - (ch[-1] + 12)))
                idx = penta.index(target)
            else:
                idx = int(np.clip(idx + rng.choice([-2, -1, 1, 1, 2]), 0, len(penta) - 1))
            nt = pluck(penta[idx], 1.0) * 0.22
            st = int((b * bar + step * beat / 2) * SR)
            e = min(total, st + len(nt))
            mix[st:e] += nt[: e - st]
    # petit « shaker » doux
    for step in range(8):
        n = int(0.05 * SR)
        sh = rng.standard_normal(n) * env(n, 0.002, 0.012) * (0.025 if step % 2 else 0.015)
        sh = sh - lowpass(sh, 0.3)
        st = int((b * bar + step * beat / 2) * SR)
        mix[st:st + n] += sh[: total - st]

# Fondu en boucle : la fin se mélange au début
fade = int(0.4 * SR)
mix[:fade] += mix[-fade:] * np.linspace(1, 0, fade)
mix = mix[:-fade]
save("music_ambiance", mix)

# ------------------------------------------------------------------ bruitages
# Frappe : clic sec + petit « toc » grave
n = int(0.25 * SR)
t = np.arange(n) / SR
hit = rng.standard_normal(n) * env(n, 0.0005, 0.006) + np.sin(2 * np.pi * 180 * t) * env(n, 0.001, 0.05) * 0.8
save("sfx_hit", hit)

# Balle dans la coupe : chute, deux chocs sur le plastique, petit roulement au fond
n = int(0.7 * SR)
cup = np.zeros(n)
for when, amp in ((0.0, 1.0), (0.09, 0.6), (0.16, 0.35), (0.21, 0.2)):
    st = int(when * SR)
    m = n - st
    tt = np.arange(m) / SR
    k = (np.sin(2 * np.pi * 1450 * tt) + 0.6 * np.sin(2 * np.pi * 2380 * tt) + 0.4 * rng.standard_normal(m)) * env(m, 0.0005, 0.025)
    cup[st:] += k * amp
st = int(0.25 * SR)
roll = rng.standard_normal(n - st) * env(n - st, 0.02, 0.12) * 0.15
cup[st:] += lowpass(roll, 0.15)
save("sfx_cup", cup)

# Plouf : bruit qui s'assourdit, avec des bulles
n = int(1.1 * SR)
t = np.arange(n) / SR
noise = rng.standard_normal(n) * env(n, 0.003, 0.18)
spl = lowpass(noise, 0.25) * 1.2 + lowpass(rng.standard_normal(n) * env(n, 0.05, 0.35), 0.05) * 1.5
for i in range(10):
    st = int((0.08 + rng.random() * 0.6) * SR)
    m = int(0.05 * SR)
    tt = np.arange(m) / SR
    f = 500 + rng.random() * 700
    spl[st:st + m] += np.sin(2 * np.pi * f * tt * (1 + 3 * tt)) * env(m, 0.002, 0.015) * 0.3
save("sfx_splash", spl)

# Clic de bouton du menu
n = int(0.08 * SR)
t = np.arange(n) / SR
save("sfx_click", np.sin(2 * np.pi * 880 * t) * env(n, 0.001, 0.02))
print("ok")
