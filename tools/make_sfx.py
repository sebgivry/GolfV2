"""Génère les bruitages du jeu (audio/sfx/*.ogg et audio/ambiance_*.ogg).

Deux ingrédients :
  - de vrais enregistrements du domaine public (CC0) : gazon, bois, métal, neige tassée, pierres qui
    tombent dans l'eau, feuilles, oiseaux, vent (liste et auteurs dans CREDITS.md) ;
  - une synthèse par modes de vibration pour ce qu'aucun enregistrement libre ne donnait : la face du
    bâton contre la balle, la coupe en plastique, le sifflement de l'élan.

Préparer les sources (hors du dépôt), puis lancer :
  git clone --depth 1 https://github.com/karolpiczak/esc-50 ESC
  git clone --depth 1 https://github.com/Boyquotes/kenney-impact-sounds-for-godot KENNEY
  python3 tools/make_sfx.py ESC KENNEY
Il faut numpy, scipy et ffmpeg (avec libvorbis)."""
import glob, os, subprocess, sys
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt

SR = 44100
ESC, KENNEY = sys.argv[1], sys.argv[2]
AUDIO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
OUT = os.path.join(AUDIO, "sfx")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(2026)


# ------------------------------------------------------------------ outils
def read(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(float)


def esc(clip, a=0.0, b=5.0):
    return read(os.path.join(ESC, "audio", clip + ".wav"))[int(a * SR):int(b * SR)]


def kenney(name, i):
    hits = sorted(glob.glob(os.path.join(KENNEY, "**", "*%s_%03d.ogg" % (name, i)), recursive=True))
    return norm(fades(read(hits[0]), 0, 0.04))


def norm(x, peak=1.0):
    return x * peak / max(1e-9, np.abs(x).max())


def band(x, lo=None, hi=None, order=2):
    if lo:
        x = sosfilt(butter(order, lo, "high", fs=SR, output="sos"), x)
    if hi:
        x = sosfilt(butter(order, hi, "low", fs=SR, output="sos"), x)
    return x


def noise(dur):
    return rng.standard_normal(int(dur * SR))


def decay(n, tau, attack=0.0003):
    t = np.arange(n) / SR
    return np.minimum(1.0, t / attack) * np.exp(-t / tau)


def fades(x, a=0.0, b=0.02):
    x = x.copy()
    na, nb = int(a * SR), int(b * SR)
    if na:
        x[:na] *= np.linspace(0, 1, na)
    if nb:
        x[-nb:] *= np.linspace(1, 0, nb) ** 2
    return x


def mix(dur, *layers):
    """layers : (son, gain, départ en s)."""
    out = np.zeros(int(dur * SR))
    for x, gain, at in layers:
        s = int(at * SR)
        m = min(len(x), len(out) - s)
        out[s:s + m] += gain * x[:m]
    return out


def dense_mix(dur, *layers):
    return dense(mix(dur, *layers))


def modes(dur, bank, contact, jitter=0.0):
    """Corps qui vibre, frappé par un choc en demi-sinus de durée `contact` (s).
    bank : (fréquence Hz, niveau, amortissement tau en s). Un choc plus long excite moins l'aigu."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for f, g, tau in bank:
        f *= 1.0 + jitter * rng.uniform(-1, 1)
        y += g * rng.uniform(0.85, 1.15) * np.exp(-t / tau) * np.sin(2 * np.pi * f * t)
    m = max(2, int(contact * SR))
    pulse = np.sin(np.pi * np.arange(m) / m)
    return norm(np.convolve(y, pulse / pulse.sum())[:n])


def outdoors(x, level=0.012, tau=0.075, length=0.5):
    """Plein air : pas de réverbération de salle, juste une traîne diffuse et sourde renvoyée par les arbres."""
    ir = fades(band(noise(length), 250, 2600) * decay(int(length * SR), tau, 0.03), 0, 0.2)
    ir /= np.sqrt((ir ** 2).sum())
    wet = np.convolve(x, ir)[:int(length * SR) + len(x)]
    dry = np.concatenate([x, np.zeros(len(wet) - len(x))])
    return dry + norm(wet, level * 6 * np.abs(x).max())


def dense(x, drive=2.2):
    """Écrase un peu la pointe du choc pour que le corps du son s'entende sur un haut-parleur de téléphone."""
    return np.tanh(norm(x, drive))


def onset(x, k, lead=0.004):
    """Coupe le silence avant l'attaque (premier instant au-dessus de k fois la crête)."""
    s = max(0, int(np.argmax(np.abs(x) > k * np.abs(x).max())) - int(lead * SR))
    return x[s:]


def save(name, x, peak=0.8, q=5, folder=OUT):
    x = norm(x - x.mean(), peak)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(q), os.path.join(folder, name + ".ogg")],
                   input=x.astype(np.float32).tobytes(), check=True)


# ------------------------------------------------------------------ frappe
def crack(tau, lo, hi):
    """Le claquement sec de la balle qui s'écrase sur la face (0,45 ms de contact)."""
    return norm(band(noise(0.06), lo, hi) * decay(int(0.06 * SR), tau, 0.0001))


BALL = [(980, 0.8, 0.006), (1650, 0.7, 0.005), (2350, 0.45, 0.004)]  # la balle elle-même : le « toc » plein
# Tête creuse en titane : énergie centrée vers 4,5 kHz, environ 0,2 s en tout
DRIVER = [(2650, 0.35, 0.016), (3420, 0.7, 0.024), (4480, 1.0, 0.030), (5230, 0.55, 0.020), (6350, 0.4, 0.013), (7900, 0.2, 0.008)]
WOOD = [(2150, 0.5, 0.012), (3050, 0.9, 0.018), (3980, 0.8, 0.018), (5150, 0.4, 0.012), (6700, 0.2, 0.007)]
# Fer forgé, plein : presque pas de résonance, un clic compact
IRON = [(1850, 0.7, 0.006), (2780, 1.0, 0.008), (3900, 0.5, 0.007), (5600, 0.3, 0.005)]
WEDGE = [(1500, 0.8, 0.006), (2300, 0.9, 0.006), (3300, 0.4, 0.005)]

for i in range(3):
    turf = band(kenney("footstep_grass", i), 300, 9000)
    divot = band(kenney("impact_soft_medium", i), 130)
    save("frappe_bois1_%d" % i, outdoors(dense_mix(0.32,
        (modes(0.3, DRIVER, 0.00022, 0.015), 0.8, 0), (modes(0.1, BALL, 0.0004, 0.03), 0.75, 0),
        (crack(0.0035, 900, 9500), 0.6, 0), (kenney("impact_wood_light", i), 0.22, 0))))
    save("frappe_bois_%d" % i, outdoors(dense_mix(0.32,
        (modes(0.3, WOOD, 0.00025, 0.015), 0.5, 0), (modes(0.1, BALL, 0.0004, 0.03), 0.8, 0),
        (crack(0.003, 800, 8000), 0.55, 0), (turf, 0.18, 0.004), (kenney("impact_wood_light", i), 0.22, 0))))
    save("frappe_fer_%d" % i, outdoors(dense_mix(0.34,
        (modes(0.2, IRON, 0.0003, 0.02), 0.6, 0), (modes(0.1, BALL, 0.00045, 0.03), 0.75, 0),
        (crack(0.0025, 700, 8000), 0.6, 0), (turf, 0.34, 0.004), (divot, 0.32, 0.003))))
    save("frappe_cocheur_%d" % i, outdoors(dense_mix(0.36,
        (modes(0.2, WEDGE, 0.0004, 0.02), 0.5, 0), (modes(0.1, BALL, 0.0005, 0.03), 0.7, 0),
        (crack(0.002, 600, 6500), 0.45, 0), (turf, 0.5, 0.003), (divot, 0.3, 0.003))))
    # Contact raté : talon, pointe ou haut de face. Sourd, sans éclat, avec un petit bruit de ferraille
    save("frappe_ratee_%d" % i, outdoors(dense_mix(0.34,
        (modes(0.2, [(760, 1, 0.012), (1280, 0.8, 0.012), (2050, 0.5, 0.010), (3150, 0.25, 0.012)], 0.0006, 0.04), 0.7, 0),
        (crack(0.003, 400, 3500), 0.4, 0), (band(kenney("impact_tin_medium", i), 700, 5000), 0.18, 0), (turf, 0.3, 0.004)), 0.012))
    # Explosion de sable : la tête passe sous la balle, un « pouf » granuleux, puis le sable qui retombe
    grains = band(noise(0.55), 1800, 9000) * (rng.random(int(0.55 * SR)) < 0.06) * decay(int(0.55 * SR), 0.13, 0.05)
    sand = kenney("footstep_snow", i)
    save("frappe_sable_%d" % i, outdoors(dense_mix(0.65,
        (band(sand, 250, 7000), 0.8, 0), (norm(band(noise(0.25), 200, 3000) * decay(int(0.25 * SR), 0.045, 0.004)), 0.6, 0),
        (divot, 0.45, 0), (norm(grains), 0.22, 0.05)), 0.01))
    # Fer droit : un « tac » court et doux, entre 1 et 4 kHz
    save("frappe_putt_%d" % i, mix(0.14,
        (modes(0.12, [(1120, 0.9, 0.009), (1900, 0.7, 0.008), (2950, 0.55, 0.006), (4100, 0.25, 0.004)], 0.0006, 0.02), 0.85, 0),
        (crack(0.0015, 700, 5000), 0.25, 0), (band(kenney("impact_generic_light", i), 200, 4000), 0.2, 0)))

# Sifflement de l'élan : le bâton accélère jusqu'à l'impact (à 0,30 s dans le son)
for i in range(2):
    n = int(0.42 * SR)
    t = np.arange(n) / SR
    speed = np.exp(-((t - 0.30) / 0.085) ** 2 / 2)
    speed[t > 0.30] = np.exp(-((t[t > 0.30] - 0.30) / 0.035) ** 2 / 2)
    x, y = rng.standard_normal(n), np.zeros(n)
    for lo, hi, a, b in ((220, 600, 0.0, 0.55), (500, 1300, 0.3, 0.85), (1100, 2800, 0.6, 1.0)):
        y += band(x, lo, hi) * speed ** (1 + 3 * a) * b
    save("elan_%d" % i, fades(y, 0.03, 0.04), 0.6)


# ------------------------------------------------------------------ atterrissages
for i in range(3):
    grass = kenney("footstep_grass", (i + 1) % 5)
    thump = band(kenney("impact_soft_medium", (i + 1) % 5), 150)
    knock = norm(band(kenney("impact_wood_medium", i), 380, 1800))  # corps médium : audible sur un petit haut-parleur
    save("sol_green_%d" % i, mix(0.24, (thump, 0.55, 0), (knock, 0.75, 0), (norm(band(grass, 400, 3500)), 0.3, 0.001)))
    save("sol_allee_%d" % i, mix(0.24, (thump, 0.45, 0), (knock, 0.7, 0), (norm(band(grass, 500, 6000)), 0.5, 0.001)))
    save("sol_rough_%d" % i, mix(0.26, (thump, 0.2, 0), (norm(band(grass, 600, 9000)), 0.9, 0)))
    save("sol_sable_%d" % i, mix(0.3, (thump, 0.25, 0), (norm(band(kenney("footstep_snow", (i + 2) % 5), 450, 6000)), 0.85, 0)))

# ------------------------------------------------------------------ coupe et poteau
# Coupe : gobelet de plastique enterré. Paroi = tintement mat et bref ; fond = « clonc » creux, avec
# l'air du gobelet (tube fermé de 10 cm : environ 640 Hz)
for i in range(3):
    save("coupe_paroi_%d" % i, mix(0.16,
        (modes(0.15, [(1380, 0.7, 0.009), (2240, 1.0, 0.010), (3350, 0.6, 0.007), (4700, 0.3, 0.004)], 0.0004, 0.05), 0.8, 0),
        (crack(0.0015, 900, 7000), 0.25, 0), (band(kenney("impact_plank_medium", i), 500, 6000), 0.2, 0)))
    save("coupe_fond_%d" % i, mix(0.3,
        (modes(0.28, [(645, 1.0, 0.030), (1180, 0.75, 0.016), (1830, 0.6, 0.012), (2720, 0.4, 0.008), (4100, 0.2, 0.004)], 0.0005, 0.03), 0.85, 0),
        (crack(0.002, 700, 6000), 0.25, 0), (band(kenney("impact_wood_medium", i), 150, 3000), 0.35, 0)))
# Poteau : tube mince, un « ting » mat qui vibre un peu
for i in range(2):
    save("poteau_%d" % i, outdoors(dense_mix(0.5,
        (modes(0.48, [(890, 0.6, 0.05), (1740, 0.9, 0.06), (2880, 0.8, 0.045), (4300, 0.45, 0.03), (6050, 0.2, 0.015)], 0.0004, 0.02), 0.6, 0),
        (crack(0.002, 800, 8000), 0.4, 0), (kenney("impact_metal_light", i), 0.25, 0)), 0.01))

# ------------------------------------------------------------------ arbres
for i in range(2):
    save("tronc_%d" % i, outdoors(dense_mix(0.4, (norm(band(kenney("impact_plank_medium", i), 350)), 0.7, 0), (norm(band(kenney("impact_wood_heavy", i), 300)), 0.6, 0))))
for i, (a, b) in enumerate(((0.50, 1.10), (1.20, 1.75), (2.55, 3.15))):  # pas dans les feuilles mortes
    save("feuilles_%d" % i, fades(onset(band(esc("4-218304-A-25", a, b), 700, 12000), 0.3, 0.02), 0.01, 0.2), 0.7)

# ------------------------------------------------------------------ eau : pierres qui tombent dans un bain
for i, (a, b) in enumerate(((0.80, 2.60), (3.42, 5.0))):
    x = band(esc("4-174797-A-15", a, b), 120)
    save("plouf_%d" % i, fades(onset(x, 0.35, 0.025), 0.02, 0.35))

# ------------------------------------------------------------------ menu : un petit clic mat, sans note
save("clic", mix(0.06, (band(kenney("impact_generic_light", 1), 500, 5000), 0.7, 0), (crack(0.0012, 1500, 7000), 0.4, 0)), 0.45)


# ------------------------------------------------------------------ ambiance (boucles)
def bed(sources, dur, seed, cross=1.2):
    """Fond continu : longs extraits pris au hasard et fondus à puissance constante, bouclé sans couture."""
    r = np.random.default_rng(seed)
    n, c = int(dur * SR), int(cross * SR)
    out = np.zeros(n)
    seg = int(3.6 * SR)
    step = n // round(n / (seg - c))
    w = np.ones(step + c)
    w[:c] = np.sin(np.linspace(0, np.pi / 2, c))
    w[-c:] = np.cos(np.linspace(0, np.pi / 2, c))
    for k in range(round(n / step)):
        x = sources[k % len(sources)]
        a = r.integers(0, len(x) - len(w))
        np.add.at(out, (k * step + np.arange(len(w))) % n, x[a:a + len(w)] * w)
    return out


def rms(x, level):
    return x * level / np.sqrt((x ** 2).mean())


def zero_phase(x, lo, hi=None):
    x = sosfiltfilt(butter(3, lo, "high", fs=SR, output="sos"), x)
    return sosfiltfilt(butter(2, hi, "low", fs=SR, output="sos"), x) if hi else x


wind = zero_phase(esc("3-117504-B-16"), 90, 6000)
# Le vent enregistré chante un peu vers 490 Hz : on creuse cette bande de moitié pour un souffle neutre
wind = [wind - 0.55 * sosfiltfilt(butter(1, [420, 570], "band", fs=SR, output="sos"), wind)]
save("ambiance_vent", bed(wind, 24, 1), 0.6, 2, AUDIO)

DUR = 44
birds = rms(bed([zero_phase(esc("4-187769-A-14"), 250, 9000)], DUR, 2), 0.02)
# Chants isolés (extrait, début, fin) posés à des moments irréguliers, à des distances différentes
calls = [("4-187769-B-14", 0.75, 2.5), ("4-187769-B-14", 3.05, 4.95), ("3-181132-A-14", 0.35, 1.4), ("3-181132-A-14", 3.0, 4.4),
         ("4-223127-A-14", 1.5, 2.9), ("2-122616-A-14", 2.4, 4.4)]
at = 1.0
last = -1
while at < DUR - 1.0:
    k = int(rng.choice([j for j in range(len(calls)) if j != last]))
    last = k
    clip, a, b = calls[k]
    x = fades(norm(zero_phase(esc(clip, a, b), 1600, 9500)), 0.12, 0.25)
    far = rng.uniform(0, 1)
    x = outdoors(band(x, None, 9000 - 4500 * far), 0.02 + 0.03 * far, 0.18, 0.6) * (0.32 - 0.22 * far)
    np.add.at(birds, (int(at * SR) + np.arange(len(x))) % len(birds), x)
    at += b - a + rng.uniform(0.8, 4.0)
save("ambiance_oiseaux", birds, 0.6, 2, AUDIO)
print("ok")
