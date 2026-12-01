#!/usr/bin/env python3
"""Generate the game's sound effects as WAV files (no audio assets to download).

Writes 22 kHz 16-bit mono WAVs into assets/audio/. Deterministic: the same run
produces the same files, so the repo stays small and the tests can check them.

    python3 tools/gen_audio.py
"""
import math
import os
import struct
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")


def env(n, attack=0.005, decay=0.9, power=2.0):
    t = np.linspace(0, 1, n)
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    d = np.exp(-power * t / max(decay, 1e-4))
    return a * d


def tone(freq, dur, kind="sine", sweep=1.0):
    n = int(RATE * dur)
    t = np.arange(n) / RATE
    f = freq * (1 + (sweep - 1) * t / max(dur, 1e-4))
    phase = 2 * np.pi * np.cumsum(f) / RATE
    if kind == "square":
        w = np.sign(np.sin(phase))
    elif kind == "saw":
        w = 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    elif kind == "noise":
        rng = np.random.default_rng(int(freq))
        w = rng.uniform(-1, 1, n)
    else:
        w = np.sin(phase)
    return w


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def save(name, data):
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    return path


def build():
    made = []

    # sword swing: filtered noise sweeping up
    n = int(RATE * 0.22)
    noise = tone(1200, 0.22, "noise")
    sweep = np.linspace(0.3, 1.0, n)
    made.append(save("swing", noise * env(n, 0.004, 0.5) * sweep * 0.5))

    # hit: bright chime plus a click
    made.append(save("hit", mix(
        tone(1320, 0.3) * env(int(RATE * 0.3), 0.002, 0.35) * 0.5,
        tone(1980, 0.24) * env(int(RATE * 0.24), 0.002, 0.25) * 0.25,
    )))

    # enemy death: descending saw
    made.append(save("death", tone(220, 0.6, "saw", sweep=0.35) * env(int(RATE * 0.6), 0.01, 0.6) * 0.45))

    # player hurt: low thud
    made.append(save("hurt", mix(
        tone(150, 0.35, "square", sweep=0.4) * env(int(RATE * 0.35), 0.004, 0.4) * 0.4,
        tone(90, 0.35) * env(int(RATE * 0.35), 0.004, 0.5) * 0.4,
    )))

    # shrine chime: two bells
    made.append(save("shrine", mix(
        tone(880, 1.2) * env(int(RATE * 1.2), 0.01, 1.1) * 0.35,
        tone(1320, 1.2) * env(int(RATE * 1.2), 0.02, 1.0) * 0.22,
        tone(1760, 0.9) * env(int(RATE * 0.9), 0.03, 0.8) * 0.15,
    )))

    # quest accepted: rising blip
    made.append(save("quest", mix(
        tone(660, 0.16) * env(int(RATE * 0.16), 0.003, 0.3) * 0.35,
        tone(990, 0.2) * env(int(RATE * 0.2), 0.003, 0.35) * 0.25,
    )))

    # arrow / projectile launch
    made.append(save("arrow", mix(
        tone(2400, 0.14, "noise") * env(int(RATE * 0.14), 0.002, 0.25) * 0.35,
        tone(700, 0.12, "square", sweep=1.8) * env(int(RATE * 0.12), 0.002, 0.2) * 0.2,
    )))

    return made


if __name__ == "__main__":
    files = build()
    for f in files:
        print(os.path.relpath(f, os.getcwd()), os.path.getsize(f), "bytes")
