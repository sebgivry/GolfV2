"""Génère les bruitages du jeu (audio/sfx/*.ogg et audio/ambiance_*.ogg).

Deux ingrédients :
  - de vrais enregistrements du domaine public (CC0), liste et auteurs dans CREDITS.md : de vraies
    frappes de golf, une vraie balle qui tombe dans une vraie coupe, des élans, du gazon, du bois, du
    métal, des pierres qui tombent dans l'eau, des feuilles, des oiseaux, du vent ;
  - un peu de synthèse par modes de vibration pour le reste (sortie de sable, poteau).

Préparer les sources (hors du dépôt), puis lancer :
  git clone --depth 1 https://github.com/karolpiczak/esc-50 ESC
  git clone --depth 1 https://github.com/Boyquotes/kenney-impact-sounds-for-godot KENNEY
  python3 tools/make_sfx.py ESC KENNEY GOLF
Les frappes (dossier GOLF) sont téléchargées de Freesound au premier lancement.
Il faut numpy, scipy et ffmpeg (avec libvorbis)."""
import glob, os, subprocess, sys, urllib.request
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt

SR = 44100
ESC, KENNEY, GOLF = sys.argv[1:4]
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


# Extraits Freesound, tous CC0 : numéro du son -> numéro de l'auteur (pour l'adresse du fichier)
FREESOUND = {75205: 482913, 75206: 482913, 75208: 482913, 75210: 482913, 75212: 482913, 75213: 482913, 75214: 482913,
             75215: 482913, 75217: 482913, 75218: 482913, 119451: 1990688, 402994: 5632532, 593482: 12595642,
             593483: 12595642, 595067: 12596087, 622414: 2911101, 622415: 2911101}


def golf(n):
    path = os.path.join(GOLF, "%d.mp3" % n)
    if not os.path.exists(path):
        os.makedirs(GOLF, exist_ok=True)
        urllib.request.urlretrieve("https://cdn.freesound.org/previews/%d/%d_%d-hq.mp3" % (n // 1000, n, FREESOUND[n]), path)
    return read(path)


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
    """Un claquement sec et très bref."""
    return norm(band(noise(0.06), lo, hi) * decay(int(0.06 * SR), tau, 0.0001))


def level(x, target, peak=0.85):
    """Même force à l'oreille pour toutes les prises : on écrase la pointe juste assez pour que les 100 ms les
    plus fortes (entre 300 Hz et 8 kHz, ce qu'un téléphone restitue) atteignent `target` dB."""
    def loud(y):
        z = band(y, 300, 8000) ** 2
        return 10 * np.log10(np.convolve(np.concatenate([z, np.zeros(SR // 10)]), np.ones(SR // 10) / (SR // 10)).max() + 1e-12)
    lo, hi = 0.3, 3.0  # au-delà, la frappe se met à grésiller
    for _ in range(14):
        mid = (lo + hi) / 2
        if loud(norm(np.tanh(norm(x, mid)), peak)) < target:
            lo = mid
        else:
            hi = mid
    y = norm(np.tanh(norm(x, lo)), peak)
    return y * min(1.0, 10 ** ((target - loud(y)) / 20))


def strike(n, near, dur, low=110, rate=1.0):
    """Une vraie frappe, coupée 2 ms avant le choc le plus fort autour de `near` (s), pour tomber pile à
    l'impact. Le fond de l'enregistrement est fondu dans la queue du son."""
    x = band(golf(n), low)
    a = max(0, int((near - 0.06) * SR))
    k = a + int(np.argmax(np.abs(x[a:a + int(0.14 * SR)])))
    # début du choc : dernier instant calme avant la crête
    e = np.abs(x[max(0, k - int(0.008 * SR)):k + 1])
    k = k - len(e) + 1 + int(np.argmax(e > 0.25 * e[-1]))
    x = x[max(0, k - int(0.002 * SR)):k + int(dur * SR)]
    if rate != 1.0:
        x = np.interp(np.arange(0, len(x) - 1, rate), np.arange(len(x)), x)
    t = np.arange(len(x)) / SR
    x = x * np.minimum(1, np.exp(-(t - 0.12) / (dur * 0.35)))
    return fades(x, 0.001, dur * 0.3)


def strike_cup(near, dur, search=0.06):
    x = band(golf(593482), 120)
    a = int((near - search) * SR)
    k = a + int(np.argmax(np.abs(x[a:a + int(2 * search * SR)]))) - int(0.003 * SR)
    return dense(fades(x[k:k + int(dur * SR)], 0.001, dur * 0.35), 1.6)


# Le bon extrait pour chaque famille : (numéro Freesound, instant du choc, durée)
STRIKES = {
    "bois1": [(593483, 0.70, 0.45), (75206, 0.13, 0.40), (75212, 0.11, 0.45), (75208, 0.08, 0.32)],  # driver : claque et tinte vers 6 kHz
    "bois": [(75213, 0.10, 0.42), (75215, 0.09, 0.36), (75217, 0.04, 0.25)],  # tête plus petite : tintement à 3,4 kHz
    "hybride": [(622415, 0.75, 0.30), (622415, 3.94, 0.30), (622414, 1.77, 0.30)],  # claque sec, tintement très court
    "fer": [(75205, 0.06, 0.20), (75210, 0.06, 0.19), (75214, 0.05, 0.13), (75218, 0.06, 0.28)],  # sec, sans résonance
    "cocheur": [(402994, 0.95, 0.24), (402994, 3.75, 0.24), (402994, 7.47, 0.22), (402994, 9.22, 0.30)],  # mat et plein
    "ratee": [(622415, 5.88, 0.25), (622415, 7.47, 0.25), (622415, 10.17, 0.25)],
}
LOUD = {"bois1": -16.5, "bois": -17, "hybride": -20, "fer": -18.5, "cocheur": -20, "ratee": -22.5}
for family, takes in STRIKES.items():
    for i, (n, near, dur) in enumerate(takes):
        x = level(strike(n, near, dur, 260 if family == "cocheur" else 110), LOUD[family])
        save("frappe_%s_%d" % (family, i), x, np.abs(x).max())
# Fer droit : une vraie petite tape de métal sur la balle, à trois hauteurs voisines
for i, rate in enumerate((1.0, 0.95, 1.05)):
    save("frappe_putt_%d" % i, level(strike(119451, 0.59, 0.034, 250, rate), -23))

for i in range(3):
    divot = band(kenney("impact_soft_medium", i), 130)
    # Explosion de sable : la tête passe sous la balle, un « pouf » granuleux, puis le sable qui retombe
    grains = band(noise(0.55), 1800, 9000) * (rng.random(int(0.55 * SR)) < 0.06) * decay(int(0.55 * SR), 0.13, 0.05)
    sand = kenney("footstep_snow", i)
    save("frappe_sable_%d" % i, outdoors(dense_mix(0.65,
        (band(sand, 250, 7000), 0.8, 0), (norm(band(noise(0.25), 200, 3000) * decay(int(0.25 * SR), 0.045, 0.004)), 0.6, 0),
        (divot, 0.45, 0), (norm(grains), 0.22, 0.05)), 0.01))

# Élan : de vrais swings à vide ; le passage le plus rapide est calé à 0,30 s, l'instant de l'impact
for i, near in enumerate((2.90, 4.35)):
    x = band(golf(595067), 250, 9000)
    e = np.convolve(np.abs(x), np.ones(int(0.03 * SR)) / int(0.03 * SR), "same")
    a = int((near - 0.15) * SR)
    k = a + int(np.argmax(e[a:a + int(0.25 * SR)]))
    save("elan_%d" % i, fades(x[k - int(0.30 * SR):k + int(0.10 * SR)], 0.12, 0.07), 0.6)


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
# Coupe : une vraie balle dans un vrai trou. « fond » garde toute la scène (choc, petits rebonds, la balle
# qui se pose) ; « paroi » est un seul de ces petits chocs.
for i, (near, dur) in enumerate(((1.04, 0.62), (4.34, 0.55), (9.86, 0.58))):
    save("coupe_fond_%d" % i, strike_cup(near, dur))
for i, (near, dur) in enumerate(((1.15, 0.045), (4.40, 0.045), (4.47, 0.045))):
    save("coupe_paroi_%d" % i, strike_cup(near, dur, 0.02))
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
