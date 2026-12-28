#!/usr/bin/env python3
"""Mix sounds/*.wav (44.1 kHz, 16-bit mono) from CC0 recordings: python3 tools/mix_sounds.py [name ...]
Needs numpy, scipy and soundfile. The source packs are downloaded once into tools/sound_src/ (not in git); see
docs/SOUND.md for their pages and licenses. Musical cues are synthesized here with a room baked in.

A recipe layers recorded transients, body and tail, then shapes, saturates and levels the mix. Files called
<name>-2.wav, <name>-3.wav ... are variations that audio/sfx.gd plays in turn. Every mix is deterministic.
"""
import os
import shutil
import subprocess
import sys
import urllib.request

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "sounds")
SRC = os.environ.get("SOUND_SRC", os.path.join(HERE, "sound_src"))
SITE = "https://opengameart.org/sites/default/files/"
PACKS = {"firearms": "Prepared%20SFX%20Library.7z", "sci-fi_sounds": "sci-fi_sounds.zip", "sci-fi-sfx": "sci-fi-sfx.zip",
         "100-CC0-SFX_0": "100-CC0-SFX_0.zip", "painsounds": "painsounds.zip", "fantozzi": "Fantozzi-footsteps.7z"}
# Packs made of single files: folder -> {file name here: file name on the site}.
LOOSE = {"loose": {"metal_steps.ogg": "metal_steps.ogg", "reload_ar.wav": "assaultriflereload1_0.wav",
                   "reload_gun.wav": "gunreload1.wav", "buzz.ogg": "buzz_0.ogg",
                   "equipment_clicks3.wav": "equipment_clicks3.wav"}}
GUNS = "firearms/Prepared SFX Library/"
KENNEY = "sci-fi_sounds/Audio/"
CC0 = "100-CC0-SFX_0/"
BOOT = "fantozzi/Fantozzi-footsteps/ogg/"


# ---------------------------------------------------------------- Sources

def fetch(pack):
    folder = os.path.join(SRC, pack)
    if os.path.isdir(folder):
        return
    os.makedirs(folder)
    open(os.path.join(SRC, ".gdignore"), "a").close()          # Keep Godot from importing the sources.
    if pack in LOOSE:
        for name, remote in LOOSE[pack].items():
            urllib.request.urlretrieve(SITE + remote, os.path.join(folder, name))
        return
    archive = os.path.join(SRC, os.path.basename(PACKS[pack]))
    print("Downloading", PACKS[pack])
    urllib.request.urlretrieve(SITE + PACKS[pack], archive)
    # bsdtar reads zip and 7z; it ships with Windows as tar.exe.
    tar = os.path.join(os.environ["SystemRoot"], "System32", "tar.exe") if os.name == "nt" else shutil.which("bsdtar")
    subprocess.run([tar, "-xf", archive, "-C", folder], check=True)
    os.remove(archive)


def load(path, speed=1.0):
    """Mono source at SR; speed below one lowers the pitch and stretches it."""
    fetch(path.split("/")[0])
    x, rate = sf.read(os.path.join(SRC, path), always_2d=True)
    x = x[:, 0]
    up, down = SR, int(round(rate * speed))
    g = np.gcd(up, down)
    if down // g > 4000:                       # Keep the polyphase filter small for odd ratios.
        down = int(round(down / 100.0)) * 100
        g = np.gcd(up, down)
    return resample_poly(x, up // g, down // g)


def clip(path, speed=1.0, level=0.2):
    """A normalized source that starts right at its first loud moment, so layers strike together."""
    x = load(path, speed)
    x = x / np.abs(x).max()
    return x[max(int(np.argmax(np.abs(x) > level)) - 40, 0):]


def shots(path, speed=1.0, count=4, length=1.2):
    """Individual gunshots from a recording, loudest-first order replaced by time order."""
    x = load(path, speed)
    a = np.abs(x)
    found = []
    order = np.argsort(a)[::-1][:200000]
    for i in order:
        if all(abs(i - j) > 0.3 * SR for j in found):
            found.append(int(i))
        if len(found) >= count:
            break
    out = []
    for i in sorted(found):
        j = i
        while j > 0 and i - j < 0.02 * SR and a[max(j - 40, 0):j].max(initial=0.0) > 0.06 * a[i]:
            j -= 40
        out.append(x[max(j - 30, 0):j + int(length * SR)] / a[i])
    return out


# ---------------------------------------------------------------- Processing

def t_axis(n):
    return np.arange(n) / SR


def band(x, lo=None, hi=None, order=2):
    if lo:
        x = sosfilt(butter(order, lo, "high", fs=SR, output="sos"), x)
    if hi:
        x = sosfilt(butter(order, hi, "low", fs=SR, output="sos"), x)
    return x


def decay(x, hold, fall):
    """Keep hold seconds, then fade exponentially with time constant fall."""
    t = t_axis(len(x))
    return x * np.where(t < hold, 1.0, np.exp(-(t - hold) / fall))


def rise(x, attack):
    return x * np.clip(t_axis(len(x)) / attack, 0.0, 1.0)


def norm(x):
    return x / (np.abs(x).max() + 1e-9)


def drive(x, amount):
    """Soft saturation: adds harmonics and density like an overloaded microphone."""
    return np.tanh(norm(x) * amount) / np.tanh(amount)


def squash(x, amount=0.6, window=0.012):
    """Even out the loudness over time. Close recordings of real guns die within 30 ms; lifting their natural tail
    is what makes them sound big."""
    n = int(window * SR)
    env = np.sqrt(np.convolve(x ** 2, np.ones(n) / n, "same")) + 0.004 * np.abs(x).max()
    return norm(x / env ** amount)


def sub(dur, f0, f1, fall, sweep=0.05):
    """Low thump whose pitch drops from f0 to f1 Hz."""
    t = t_axis(int(dur * SR))
    f = f1 + (f0 - f1) * np.exp(-t / sweep)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / fall) * np.clip(t / 0.002, 0, 1) * np.clip((dur - t) / (dur * 0.4), 0, 1)


def mix(length, *layers):
    """Sum of (signal, gain[, start seconds]) cut to length seconds."""
    out = np.zeros(int(length * SR))
    for layer in layers:
        x, gain = layer[0], layer[1]
        i = int((layer[2] if len(layer) > 2 else 0.0) * SR)
        n = min(len(x), len(out) - i)
        piece = x[:n] * gain
        fade = min(int(0.008 * SR), n // 3)       # Never cut a layer off abruptly.
        piece[n - fade:] *= np.linspace(1, 0, fade)
        out[i:i + n] += piece
    return out


def save(name, variant, x, level, peak=0.95):
    """Level to the given RMS of the loudest 50 ms (dBFS), keep the peak below full scale with a soft knee."""
    x = band(x, 28)
    win = int(0.05 * SR)
    rms = np.sqrt(np.convolve(x ** 2, np.ones(win) / win, "same").max())
    x = x * 10 ** (level / 20.0) / rms
    over = np.abs(x) > 0.6
    x[over] = np.sign(x[over]) * (0.6 + (peak - 0.6) * np.tanh((np.abs(x[over]) - 0.6) / (peak - 0.6)))
    x[:22] *= np.linspace(0, 1, 22)               # Half a millisecond: no click, still immediate.
    fade = min(int(0.03 * SR), len(x) // 4)
    x[-fade:] *= np.linspace(1, 0, fade)
    path = os.path.join(OUT, name + ("" if variant == 0 else f"-{variant + 1}") + ".wav")
    sf.write(path, x, SR, subtype="PCM_16")


# ---------------------------------------------------------------- Recipes

def fire_mg():
    """Rifle crack with a short tail, so ten shots a second stay distinct."""
    a = shots(GUNS + "AK-47/C_28P.wav") + shots(GUNS + "AK-47/C_31P.wav")
    b = shots(GUNS + "AR-15/D_32P.wav", 0.92, 2)
    for i in range(4):
        body = drive(squash(band(a[i * 2 % len(a)], 90)), 2.0)
        x = mix(0.42, (decay(body, 0.04, 0.06), 1.0), (decay(squash(band(b[i % 2], 1500)), 0.015, 0.045), 0.6),
                (sub(0.16, 165 - 6 * i, 65, 0.035), 0.4))
        save("fire_mg", i, x, -11.5)


def fire_rl():
    """Shotgun-sized launch thump, then the motor lighting up and leaving."""
    blast = shots(GUNS + "Mossberg/N_30P.wav", 0.55, 2, 1.0) + shots(GUNS + "Nova/O_21P.wav", 0.55, 1, 1.0)
    for i in range(3):
        motor = norm(band(load(KENNEY + f"thrusterFire_00{(0, 2, 3)[i]}.ogg", 1.35)[int(0.6 * SR):], 180, 6000))
        whoosh = norm(load("sci-fi-sfx/rocket_01.ogg", 1.3 + 0.06 * i))
        x = mix(1.05, (decay(drive(squash(band(blast[i], 45, 7500)), 2.2), 0.06, 0.13), 1.0),
                (decay(rise(motor, 0.05), 0.22, 0.2), 0.42, 0.015), (decay(rise(whoosh, 0.02), 0.3, 0.22), 0.5, 0.03),
                (sub(0.5, 130, 42, 0.12, 0.06), 0.6))
        save("fire_rl", i, x, -9.5)


def fire_rg():
    """Hard rifle crack, a falling electric discharge and a metallic ring."""
    crack = shots(GUNS + "Tikka/W_24P.wav", 0.7, 3, 1.0)
    n = int(1.3 * SR)
    t = t_axis(n)
    for i in range(3):
        rng = np.random.default_rng(40 + i)
        f = 190 + 2600 * np.exp(-t / 0.055)
        ph = 2 * np.pi * np.cumsum(f) / SR
        zap = np.sin(ph + 2.5 * np.sin(ph * 0.503)) * np.exp(-t / 0.12)
        hum = band(np.sign(np.sin(2 * np.pi * 96 * t)) * (0.4 + 0.6 * rng.random(n)), 300, 5000) * np.exp(-t / 0.28)
        ring = sum(np.sin(2 * np.pi * h * (1 + 0.004 * i) * t + k) * np.exp(-t / d) / (k + 1)
                   for k, (h, d) in enumerate(((742, 0.5), (1187, 0.38), (1933, 0.3), (2861, 0.2))))
        big = norm(load(KENNEY + f"laserLarge_00{i}.ogg", 0.8))
        x = mix(1.3, (decay(drive(squash(band(crack[i], 60)), 2.4), 0.05, 0.12), 1.0), (zap, 0.42), (norm(hum), 0.3, 0.01),
                (norm(ring), 0.1, 0.02), (decay(band(big, None, 3500), 0.2, 0.15), 0.6), (sub(0.4, 210, 48, 0.09), 0.55))
        save("fire_rg", i, x, -9.5)


def explode():
    """Sharp front, heavy low body and a crumbling tail."""
    front = shots(GUNS + "Model 12/K_22P.wav", 0.42, 2, 1.6) + shots(GUNS + "Mosin Nagant/M_26P.wav", 0.45, 1, 1.6)
    for i in range(3):
        low = norm(load(KENNEY + "lowFrequency_explosion_000.ogg", 1.0 - 0.07 * i))
        crunch = norm(load(KENNEY + f"explosionCrunch_00{(3, 1, 4)[i]}.ogg", 0.85))
        rumble = norm(load("sci-fi-sfx/explosion_01.ogg", 0.75 + 0.08 * i))
        x = mix(1.9, (decay(drive(squash(band(front[i], 35), 0.7), 2.4), 0.12, 0.28), 1.0), (decay(low, 0.3, 0.4), 0.6),
                (decay(band(crunch, 60, 7000), 0.2, 0.35), 0.5, 0.012), (decay(rumble, 0.5, 0.5), 0.6, 0.03),
                (sub(0.9, 105, 34, 0.2, 0.08), 0.55))
        save("explode", i, x, -8.0)


def fire_quad():
    """Deep metallic slam laid over the shot of a triple-damage carrier."""
    slam = norm(load(KENNEY + "impactMetal_001.ogg", 0.8))
    metal = norm(load(KENNEY + "impactMetal_003.ogg", 0.7))
    field = norm(load(KENNEY + "forceField_001.ogg", 0.6))
    x = mix(0.8, (slam, 0.9), (decay(metal, 0.15, 0.15), 0.6), (decay(rise(field, 0.01), 0.12, 0.14), 0.5),
            (decay(squash(shots(GUNS + "Model 12/K_22P.wav", 0.5, 1)[0]), 0.05, 0.1), 0.7), (sub(0.7, 160, 38, 0.14, 0.07), 0.7))
    save("fire_quad", 0, drive(x, 1.8), -9.5)


def fire_sg():
    """Two overlapping shotgun blasts with a long tail, then the pump."""
    blast = shots(GUNS + "Mossberg/N_30P.wav", 0.82, 2) + shots(GUNS + "Model 12/K_22P.wav", 0.8, 2)
    pump = norm(load("loose/reload_gun.wav")[int(1.27 * SR):])
    for i in range(3):
        x = mix(0.95, (decay(drive(squash(band(blast[i], 55)), 2.6), 0.06, 0.14), 1.0),
                (decay(squash(band(blast[i + 1], 900)), 0.03, 0.09), 0.5, 0.006), (sub(0.35, 140, 46, 0.09), 0.7),
                (decay(band(pump, 200, 9000), 0.12, 0.05), 0.16, 0.42))
        save("fire_sg", i, x, -8.0)


def fire_gl():
    """Hollow launcher thump with the breech closing."""
    blast = shots(GUNS + "Nova/O_21P.wav", 0.5, 1, 1.0)[0]
    for i in range(3):
        slam = clip(CC0 + "door_close_04.ogg", 1.0 + 0.07 * i)
        tube = clip(KENNEY + f"impactMetal_00{(0, 3, 4)[i]}.ogg", 0.75)
        x = mix(0.6, (decay(drive(squash(band(blast, 60, 2200)), 1.8), 0.03, 0.07), 0.8), (decay(slam, 0.06, 0.06), 0.6),
                (decay(tube, 0.05, 0.09), 0.5), (sub(0.35, 230, 72, 0.07, 0.04), 0.9))
        save("fire_gl", i, x, -8.5)


def fire_pg():
    """Short plasma spit: a falling synthetic tone with a recorded snap; ten a second must stay readable."""
    t = t_axis(int(0.26 * SR))
    for i in range(4):
        f = 230 + (1500 + 90 * i) * np.exp(-t / 0.03)
        ph = 2 * np.pi * np.cumsum(f) / SR
        spit = np.sin(ph + 1.8 * np.sin(ph * 1.5)) * np.exp(-t / 0.045)
        laser = norm(load(KENNEY + f"laserSmall_00{(0, 1, 3, 0)[i]}.ogg", 0.85 + 0.05 * i))
        snap = clip(CC0 + f"shot_0{1 + i % 2}.ogg")
        x = mix(0.26, (spit, 0.8), (decay(band(laser, 200, 9000), 0.03, 0.04), 0.5), (decay(snap, 0.006, 0.02), 0.35),
                (sub(0.16, 170, 75, 0.035), 0.55))
        save("fire_pg", i, x, -11.0)


def fire_lg():
    """One 100 ms slice of a steady arc. A new slice starts every 50 ms: windowed hum adds up in phase, noise in power."""
    n = int(0.1 * SR)
    t = t_axis(n)
    buzz = squash(band(load("loose/buzz.ogg"), 120, 9000), 0.5)
    crackle = squash(load("loose/buzz.ogg", 0.5), 0.3)
    for i in range(6):
        rng = np.random.default_rng(70 + i)
        a = int((0.08 + 0.13 * i) * SR)
        # 60 and 120 Hz complete whole cycles in 50 ms, so the hum continues from slice to slice.
        hum = 0.55 * np.sign(np.sin(2 * np.pi * 120 * t)) + 0.5 * np.sin(2 * np.pi * 60 * t)
        noise = norm(buzz[a:a + n]) + 0.5 * norm(crackle[a:a + n]) + 0.6 * band(rng.standard_normal(n), 300, 4000)
        window = np.sin(np.pi * t / t[-1])
        save("fire_lg", i, band(hum, None, 2600) * window ** 2 + 0.6 * noise * window, -15.5)


def fire_gauntlet():
    """Saw blade biting into armor."""
    n = int(0.4 * SR)
    t = t_axis(n)
    for i in range(3):
        rng = np.random.default_rng(90 + i)
        motor = np.sign(np.sin(2 * np.pi * np.cumsum(118 - 30 * np.exp(-t / 0.08)) / SR)) * (0.7 + 0.3 * rng.random(n))
        grind = band(rng.standard_normal(n), 900, 6500) * (0.4 + 0.6 * np.abs(np.sin(2 * np.pi * 59 * t)))
        metal = clip(CC0 + ("metal_05.ogg", "metal_07.ogg", "metal_10.ogg")[i])
        x = mix(0.4, (decay(band(motor, 80, 2400), 0.15, 0.08), 0.55), (decay(norm(grind), 0.12, 0.07), 0.45),
                (metal, 0.6), (clip(KENNEY + "impactMetal_002.ogg"), 0.6))
        save("fire_gauntlet", i, x, -9.5)


def plasma_hit():
    """Small wet sizzle and a dull pop."""
    for i in range(3):
        rng = np.random.default_rng(20 + i)
        n = int(0.3 * SR)
        fizz = band(rng.standard_normal(n), 1800, 9000) * np.exp(-t_axis(n) / 0.05)
        pop = clip(KENNEY + "explosionCrunch_000.ogg", 1.7 + 0.2 * i)
        x = mix(0.35, (decay(pop, 0.04, 0.05), 1.0), (norm(fizz), 0.35), (sub(0.2, 190, 70, 0.04), 0.5))
        save("plasma_hit", i, x, -12.5)


def noammo():
    clicks = load("loose/equipment_clicks3.wav")
    for i, at in enumerate((11.43, 13.27)):
        x = decay(norm(clicks[int(at * SR):int((at + 0.14) * SR)]), 0.05, 0.03)
        save("noammo", i, mix(0.14, (band(x, 300, 11000), 1.0), (sub(0.05, 420, 260, 0.012), 0.35)), -19.0)


def switch():
    """Weapon handling: grip and latch."""
    gun = norm(load("loose/reload_ar.wav"))
    for i, (at, length) in enumerate(((1.03, 0.11), (1.19, 0.17), (0.24, 0.09))):
        latch = band(gun[int(at * SR):int((at + length) * SR)], 250, 9000)
        body = clip(CC0 + f"slam_0{(4, 2, 3)[i]}.ogg", 1.5)
        save("switch", i, mix(0.24, (norm(latch), 0.8), (decay(band(body, 90, 1500), 0.03, 0.03), 0.4)), -20.5)


# ---------------------------------------------------------------- Bodies

def helmet(x):
    """Voice from inside a sealed helmet: no deep lows or air, slightly overdriven speaker."""
    return drive(band(x, 240, 4200), 2.0)


VOICE = "painsounds/Painsounds v2 - Track "


def pain():
    """A dull knock on the wearer's own armor. No voice: it plays all through a fight, and cries got tiresome."""
    for i in range(4):
        plate = clip(CC0 + ("hit_03.ogg", "hit_04.ogg", "metal_03.ogg", "metal_01.ogg")[i], 0.7)
        body = clip(CC0 + f"slam_0{(4, 2, 3, 4)[i]}.ogg", 0.8 + 0.04 * i)
        x = mix(0.3, (decay(band(body, 60, 1800), 0.03, 0.05), 1.0), (decay(band(plate, 150, 3500), 0.015, 0.05), 0.45),
                (sub(0.2, 135, 62, 0.045), 0.6))
        save("pain", i, x, -17.0)


def death():
    """Last cry cut off by the suit bursting; the pieces clatter away."""
    for i, take in enumerate(("3 - Huuurh", "6 - hyyrdhh", "1 - Arrrch")):
        voice = squash(clip(VOICE + take + ".ogg", 0.82), 0.3)
        burst = clip(KENNEY + "explosionCrunch_002.ogg", 0.9)
        clatter = clip(CC0 + ("metal_12.ogg", "metal_08.ogg", "metal_05.ogg")[i], 0.85)
        x = mix(1.25, (decay(helmet(voice), 0.45, 0.12), 1.0), (decay(burst, 0.12, 0.15), 0.7, 0.02),
                (clatter, 0.35, 0.3), (sub(0.4, 120, 45, 0.1), 0.6))
        save("death", i, x, -10.5)


def step():
    """Armored boots on steel plate: a recorded step, a sole on stone and a little plate resonance."""
    walk = load("loose/metal_steps.ogg")
    for i, at in enumerate((1.24, 2.57, 2.94, 3.28, 3.63, 5.53)):
        boot = norm(walk[int(at * SR):int((at + 0.16) * SR)])
        sole = clip(BOOT + f"Fantozzi-Stone{'LR'[i % 2]}{i // 2 + 1}.ogg")
        plate = clip(KENNEY + "impactMetal_000.ogg", 1.1 + 0.05 * i)
        x = mix(0.2, (band(boot, 60, 7000), 1.0), (decay(band(sole, 150, 6000), 0.04, 0.03), 0.3), (decay(plate, 0.01, 0.03), 0.3))
        save("step", i, x, -19.5)


def jump():
    for i in range(3):
        sole = clip(BOOT + f"Fantozzi-Stone{'LRL'[i]}{i + 1}.ogg", 1.15)
        servo = np.sin(2 * np.pi * np.cumsum(np.linspace(210, 430 + 30 * i, int(0.16 * SR))) / SR)
        x = mix(0.24, (decay(band(sole, 200, 6000), 0.05, 0.04), 1.0), (decay(rise(servo, 0.03), 0.05, 0.04), 0.14),
                (sub(0.12, 120, 80, 0.03), 0.4))
        save("jump", i, x, -21.0)


def land():
    for i in range(3):
        slam = clip(CC0 + f"slam_0{(2, 4, 3)[i]}.ogg", 0.9)
        plate = clip(KENNEY + f"impactMetal_00{(1, 2, 4)[i]}.ogg")
        x = mix(0.38, (decay(band(slam, 50, 5000), 0.05, 0.06), 1.0), (decay(plate, 0.05, 0.07), 0.5), (sub(0.25, 105, 48, 0.06), 0.6))
        save("land", i, x, -13.5)


# ---------------------------------------------------------------- Instruments for pickups and match cues

NOTE = {n: 261.626 * 2 ** (k / 12) for k, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def hz(name):
    """"A4" -> 440.0."""
    return NOTE[name[:-1]] * 2.0 ** (int(name[-1]) - 4)


def bell(f, dur=1.0, bright=1.0):
    """Struck glass-metal tone; high partials die first, as on a real bar."""
    t = t_axis(int(dur * SR))
    parts = ((1.0, 1.0, 0.45), (2.003, 0.45, 0.25), (2.76, 0.4 * bright, 0.16), (5.4, 0.25 * bright, 0.07), (8.93, 0.12 * bright, 0.03))
    x = sum(a * np.sin(2 * np.pi * f * r * t + k) * np.exp(-t / (d * dur)) for k, (r, a, d) in enumerate(parts) if f * r < 16000)
    return x * np.clip(t / 0.0015, 0, 1) * np.clip((dur - t) / (dur * 0.5), 0, 1)


def pad(names, dur, attack=0.03, fall=0.3, cut=2600.0):
    """Warm chord of slightly detuned saws."""
    t = t_axis(int(dur * SR))
    x = np.zeros(len(t))
    for k, name in enumerate(names):
        for cents in (-7, 0, 6):
            f = hz(name) * 2 ** (cents / 1200)
            x += 2 * ((f * t + 0.37 * k + cents * 0.05) % 1.0) - 1
    x = band(x, 60, cut)
    return norm(x) * np.clip(t / attack, 0, 1) * np.exp(-np.maximum(t - attack, 0) / fall)


def room(x, seconds=0.5, amount=0.25, seed=1):
    """Baked-in room for cues, which bypass the game's reverb."""
    n = int(seconds * SR)
    tail = band(np.random.default_rng(seed).standard_normal(n), 250, 6000) * np.exp(-t_axis(n) / (seconds / 4.5))
    wet = np.convolve(x, tail / np.sqrt((tail ** 2).sum()))
    return mix(len(wet) / SR, (x, 1.0), (wet, amount, 0.012))


def arp(names, gap, dur=0.6, bright=0.8):
    return mix(gap * (len(names) - 1) + dur, *((bell(hz(n), dur, bright), 1.0, gap * i) for i, n in enumerate(names)))


def hits():
    """Hit feedback, hit_1 (most damage, lowest) to hit_4: a tight bell over a small knock."""
    knock = clip(CC0 + "pot_01.ogg")
    for i, f in enumerate((520, 700, 900, 1150)):
        x = mix(0.24, (decay(bell(f, 0.45, 0.6), 0.02, 0.06), 1.0), (decay(knock, 0.004, 0.012), 0.35), (sub(0.08, f * 0.5, f * 0.35, 0.015), 0.4))
        save(f"hit_{i + 1}", 0, x, -11.0)


def frag():
    thump = clip(KENNEY + "impactMetal_002.ogg")
    x = mix(0.7, (arp(("E5", "B5"), 0.075, 0.55), 0.8), (decay(thump, 0.04, 0.05), 0.7), (sub(0.25, 130, 60, 0.06), 0.4))
    save("frag", 0, room(x, 0.5, 0.2), -13.0)


def pickups():
    gun, clip_out = norm(load("loose/reload_ar.wav")), norm(load("loose/reload_gun.wav"))
    clicks = load("loose/equipment_clicks3.wav")
    save("pickup_weapon", 0, room(mix(0.45, (band(gun[int(1.19 * SR):int(1.38 * SR)], 200, 9000), 1.0),
        (decay(clip(CC0 + "metal_09.ogg"), 0.04, 0.08), 0.5), (band(clip_out[int(1.29 * SR):int(1.42 * SR)], 200, 9000), 0.6, 0.13)), 0.35, 0.12), -14.0)
    for i, at in enumerate((16.25, 21.29)):
        rattle = norm(clicks[int(at * SR):int((at + 0.13) * SR)])
        save("pickup_ammo", i, mix(0.3, (band(rattle, 300, 9000), 1.0), (decay(clip(CC0 + "metal_03.ogg", 1.2), 0.02, 0.05), 0.6, 0.05)), -17.5)
    hiss = norm(load(KENNEY + "slime_000.ogg"))
    save("pickup_small", 0, room(mix(0.45, (arp(("G5", "C6"), 0.05, 0.35), 1.0), (decay(band(hiss, 2500, 9000), 0.03, 0.04), 0.12)), 0.35, 0.2), -15.0)
    save("pickup_health", 0, room(mix(0.7, (arp(("C5", "E5", "G5"), 0.055, 0.5), 1.0), (pad(("C4", "G4"), 0.6, 0.03, 0.14), 0.5),
        (decay(band(hiss, 2500, 9000), 0.05, 0.06), 0.12)), 0.45, 0.22), -13.0)
    save("pickup_mega", 0, room(mix(1.5, (arp(("G4", "C5", "E5", "G5", "C6"), 0.07, 0.9), 0.9), (pad(("C3", "G3", "C4", "E4"), 1.4, 0.12, 0.4, 3200), 1.0),
        (sub(0.6, 98, 65, 0.25), 0.7)), 0.9, 0.3), -11.0)
    plate, ring = clip(CC0 + "metal_08.ogg", 1.15), clip(CC0 + "metal_12.ogg", 1.1)
    save("pickup_armor", 0, room(mix(0.75, (decay(plate, 0.15, 0.12), 1.0), (decay(ring, 0.1, 0.15), 0.55, 0.09), (bell(hz("D5"), 0.6, 0.6), 0.2, 0.09)), 0.4, 0.15), -13.0)
    for i in range(3):
        shard = clip(CC0 + f"pot_0{1 + i % 2}.ogg", 1.5 + 0.12 * i)
        save("pickup_shard", i, mix(0.35, (decay(shard, 0.03, 0.05), 0.8), (bell(hz(("A6", "B6", "C#7")[i]), 0.35, 0.5), 0.35)), -16.0)
    save("item_respawn", 0, room(rise(mix(0.5, (norm(load("sci-fi-sfx/teleport_01.ogg", 0.8)), 0.6), (arp(("E5", "A5", "E6"), 0.045, 0.4), 0.6)), 0.05), 0.5, 0.3), -12.5)


def powerups():
    boom = norm(load(KENNEY + "lowFrequency_explosion_001.ogg"))
    metal = clip(KENNEY + "impactMetal_003.ogg", 0.7)
    save("pickup_powerup", 0, room(mix(1.7, (decay(boom, 0.15, 0.2), 0.8), (metal, 0.5), (pad(("A2", "E3", "A3"), 0.35, 0.01, 0.12, 2200), 0.9),
        (pad(("D3", "A3", "D4", "F4"), 1.4, 0.03, 0.45, 3000), 1.1, 0.17), (arp(("D5", "A5", "D6"), 0.06, 0.8), 0.35, 0.17)), 1.0, 0.28), -10.5)
    t = t_axis(int(0.6 * SR))
    riser = norm(band(np.random.default_rng(5).standard_normal(len(t)), 300, 5000)) * (t / t[-1]) ** 3
    swell = pad(("D3", "A3", "D4", "E4"), 0.6, 0.55, 0.1, 2400)
    save("powerup_respawn", 0, room(mix(1.6, (swell, 0.9), (riser, 0.4), (decay(boom, 0.2, 0.25), 1.0, 0.58), (pad(("D3", "A3", "D4", "F#4"), 0.9, 0.01, 0.35, 3000), 0.8, 0.58),
        (bell(hz("D6"), 0.9), 0.2, 0.58)), 1.2, 0.35), -10.0)
    save("powerup_wearoff", 0, room(mix(0.4, (bell(hz("E5"), 0.35, 0.3), 0.7), (bell(hz("A#4"), 0.35, 0.3), 0.7, 0.07), (pad(("E3", "A#3"), 0.3, 0.01, 0.08, 1500), 0.5)), 0.4, 0.2), -13.5)
    save("regen", 0, room(mix(0.55, (sub(0.2, 75, 48, 0.05), 0.8), (sub(0.2, 70, 45, 0.05), 0.6, 0.16), (bell(hz("G4"), 0.45, 0.2), 0.3, 0.05), (bell(hz("C5"), 0.45, 0.2), 0.3, 0.13)), 0.4, 0.2), -14.0)


def cues():
    tick = clip(CC0 + "switch_02.ogg")
    horn = lambda names, dur, fall: pad(names, dur, 0.008, fall, 2800)
    save("beep_count", 0, room(mix(0.3, (horn(("A4", "A3"), 0.28, 0.07), 0.8), (bell(880, 0.3, 0.3), 0.5), (decay(tick, 0.01, 0.02), 0.3)), 0.35, 0.15), -11.5)
    save("beep_go", 0, room(mix(0.9, (horn(("E5", "A4", "E4", "A3"), 0.85, 0.24), 1.0), (bell(1318.5, 0.8, 0.5), 0.4), (sub(0.4, 110, 55, 0.12), 0.6)), 0.8, 0.25), -10.0)
    save("beep_alert", 0, room(mix(0.6, (horn(("E4", "E5"), 0.2, 0.06), 0.8), (horn(("B4", "B5"), 0.4, 0.1), 0.8, 0.13), (arp(("E5", "B5"), 0.13, 0.4), 0.4)), 0.5, 0.2), -13.0)
    klaxon = [(horn(("A3", "D#4", "A2"), 0.24, 0.12), 1.5, 0.26 * i) for i in range(3)]
    save("overtime", 0, room(mix(1.5, *klaxon, (horn(("A2", "E3", "A3"), 0.7, 0.3), 1.1, 0.78), (sub(0.7, 90, 45, 0.25), 0.8, 0.78)), 0.8, 0.25), -10.5)
    win = [(horn(n, d, d * 0.5), 1.0, at) for n, at, d in ((("C4", "E4", "G4"), 0.0, 0.2), (("C4", "E4", "G4"), 0.17, 0.15), (("D4", "G4", "B4"), 0.32, 0.3), (("C3", "G3", "C4", "E4", "G4", "C5"), 0.6, 1.5))]
    save("win", 0, room(mix(2.3, *win, (arp(("G5", "C6", "E6", "G6"), 0.07, 1.0), 0.3, 0.6), (sub(0.8, 100, 65, 0.3), 0.7, 0.6)), 1.2, 0.3), -11.0)
    lose = [(pad(n, d, 0.02, d * 0.5, 1700), 1.0, at) for n, at, d in ((("A3", "C4", "E4"), 0.0, 0.45), (("G3", "A#3", "D4"), 0.33, 0.45), (("D3", "F3", "A3", "D2"), 0.68, 1.4))]
    save("lose", 0, room(mix(2.1, *lose, (sub(0.8, 80, 37, 0.3), 0.7, 0.68)), 1.2, 0.3), -12.5)


def teleport():
    """Air sucked in, a snap, and a shimmer left behind."""
    zap, field = norm(load("sci-fi-sfx/teleport_01.ogg", 0.7)), norm(load(KENNEY + "forceField_003.ogg", 1.3))
    n = int(0.16 * SR)
    suck = norm(band(np.random.default_rng(8).standard_normal(n), 400, 7000)) * np.linspace(0, 1, n) ** 2.5
    x = mix(0.95, (suck, 0.4), (zap, 0.9, 0.13), (decay(field, 0.12, 0.15), 0.6, 0.13), (arp(("A5", "E6", "B6"), 0.03, 0.5), 0.22, 0.15), (sub(0.35, 180, 50, 0.08), 0.7, 0.13))
    save("teleport", 0, x, -12.5)


RECIPES = {f.__name__: f for f in (fire_mg, fire_rl, fire_rg, explode, fire_quad, fire_sg, fire_gl, fire_pg, fire_lg, fire_gauntlet,
                                   plasma_hit, noammo, switch, pain, death, step, jump, land, hits, frag, pickups, powerups, cues, teleport)}

if __name__ == "__main__":
    for recipe in sys.argv[1:] or RECIPES:
        RECIPES[recipe]()
        print("Mixed", recipe)
