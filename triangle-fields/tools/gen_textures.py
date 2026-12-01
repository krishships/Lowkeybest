#!/usr/bin/env python3
"""Generate the game's textures as seamless tiling PNGs.

Frequency-domain noise (FFT-filtered white noise) tiles perfectly, so every
texture repeats without a seam. Deterministic: same seeds, same files.

    python3 tools/gen_textures.py
"""
import os

import numpy as np
from PIL import Image

SIZE = 256
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "textures")


def noise(size, scale, seed):
    """Tileable noise: white noise shaped in the frequency domain."""
    rng = np.random.default_rng(seed)
    white = rng.normal(size=(size, size))
    spec = np.fft.fft2(white)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.fftfreq(size)[None, :]
    filt = np.exp(-((fx ** 2 + fy ** 2) / (2.0 * scale ** 2)))
    out = np.real(np.fft.ifft2(spec * filt))
    lo, hi = out.min(), out.max()
    return (out - lo) / max(hi - lo, 1e-6)


def fbm(size, seed, scales=(0.006, 0.018, 0.05), weights=(0.6, 0.28, 0.12)):
    out = np.zeros((size, size))
    for i, (s, w) in enumerate(zip(scales, weights)):
        out += w * noise(size, s, seed + i * 101)
    lo, hi = out.min(), out.max()
    return (out - lo) / max(hi - lo, 1e-6)


def mix(a, b, t):
    t = t[..., None] if t.ndim == 2 else t
    return a * (1 - t) + b * t


def save(name, rgb):
    os.makedirs(OUT, exist_ok=True)
    img = Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8), "RGB")
    path = os.path.join(OUT, name + ".png")
    img.save(path, optimize=True)
    return path


def build():
    made = []

    # grass: green base, blade speckle, dry patches
    n = fbm(SIZE, 11)
    patch = fbm(SIZE, 21, (0.004, 0.012), (0.75, 0.25))
    base = mix(np.array([0.18, 0.34, 0.15]), np.array([0.30, 0.48, 0.22]), n)
    base = mix(base, np.array([0.42, 0.42, 0.22]), (patch > 0.72).astype(float) * 0.5)
    made.append(save("grass", base))

    # dirt: brown, grainy
    d = fbm(SIZE, 31, (0.01, 0.04, 0.12), (0.5, 0.3, 0.2))
    made.append(save("dirt", mix(np.array([0.28, 0.21, 0.15]), np.array([0.44, 0.34, 0.24]), d)))

    # rock: grey with ridged cracks
    r = fbm(SIZE, 41, (0.008, 0.03, 0.09), (0.55, 0.3, 0.15))
    crack = np.abs(fbm(SIZE, 51, (0.02, 0.06), (0.6, 0.4)) - 0.5) * 2.0
    rock = mix(np.array([0.34, 0.34, 0.36]), np.array([0.56, 0.56, 0.58]), r)
    rock = mix(rock, np.array([0.20, 0.20, 0.22]), np.clip((0.18 - crack) * 4.0, 0, 1))
    made.append(save("rock", rock))

    # cliff: darker, more contrast
    c = fbm(SIZE, 61, (0.005, 0.02, 0.07), (0.5, 0.32, 0.18))
    made.append(save("cliff", mix(np.array([0.24, 0.23, 0.25]), np.array([0.46, 0.44, 0.46]), c)))

    # snow
    s = fbm(SIZE, 71)
    made.append(save("snow", mix(np.array([0.80, 0.84, 0.90]), np.array([0.97, 0.98, 1.0]), s)))

    # bark: vertical streaks
    streak = noise(SIZE, 0.09, 81)
    grain = noise(SIZE, 0.30, 82)
    bark = mix(np.array([0.20, 0.14, 0.10]), np.array([0.36, 0.26, 0.18]), streak * 0.75 + grain * 0.25)
    made.append(save("bark", bark))

    # leaves: clumpy
    l = fbm(SIZE, 91, (0.012, 0.035), (0.65, 0.35))
    made.append(save("leaf", mix(np.array([0.14, 0.30, 0.14]), np.array([0.30, 0.50, 0.22]), l)))

    # cloth: woven
    yy, xx = np.mgrid[0:SIZE, 0:SIZE]
    weave = (0.5 + 0.5 * np.sin(xx * np.pi / 4.0)) * (0.5 + 0.5 * np.sin(yy * np.pi / 4.0))
    cloth = mix(np.array([0.30, 0.36, 0.52]), np.array([0.48, 0.54, 0.68]), weave)
    made.append(save("cloth", cloth))

    # metal: brushed
    brush = noise(SIZE, 0.02, 101)
    made.append(save("metal", mix(np.array([0.42, 0.42, 0.45]), np.array([0.70, 0.70, 0.74]), brush)))

    # water: ripple
    w = fbm(SIZE, 111, (0.01, 0.03), (0.7, 0.3))
    made.append(save("water", mix(np.array([0.10, 0.22, 0.34]), np.array([0.24, 0.42, 0.56]), w)))

    # neutral detail map: multiplies vertex colours without changing hue
    det = fbm(SIZE, 121, (0.01, 0.035, 0.1), (0.5, 0.32, 0.18))
    made.append(save("detail", mix(np.array([0.74, 0.74, 0.74]), np.array([1.0, 1.0, 1.0]), det)))

    return made


if __name__ == "__main__":
    for f in build():
        print(os.path.relpath(f, os.getcwd()), os.path.getsize(f), "bytes")
