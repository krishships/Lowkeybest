#!/usr/bin/env python3
"""Synthesise the soundtrack: an exploration loop, a combat loop and a shrine
theme. No samples, no downloads — everything is generated here.

    python3 tools/gen_music.py

Each track is written as a 22 kHz mono WAV that the game loops and crossfades.
"""
import math
import os
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "music")

NOTE = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def freq(name):
    """'A4' -> 440.0"""
    pitch = name[:-1]
    octave = int(name[-1])
    return 440.0 * 2 ** ((NOTE[pitch] + (octave + 1) * 12 - 69) / 12.0)


def osc(kind, f, dur, detune=0.0):
    n = max(1, int(RATE * dur))
    t = np.arange(n) / RATE
    phase = 2 * np.pi * (f * (1 + detune)) * t
    if kind == "sine":
        return np.sin(phase)
    if kind == "tri":
        return 2 * np.abs(2 * ((phase / (2 * np.pi)) % 1.0) - 1) - 1
    if kind == "saw":
        return 2 * ((phase / (2 * np.pi)) % 1.0) - 1
    if kind == "square":
        return np.sign(np.sin(phase))
    return np.sin(phase)


def adsr(n, a=0.01, d=0.1, s=0.7, r=0.2):
    total = n / RATE
    a_n = max(1, int(a * RATE))
    d_n = max(1, int(d * RATE))
    r_n = max(1, int(r * RATE))
    env = np.ones(n)
    env[:a_n] = np.linspace(0, 1, a_n)
    if a_n + d_n < n:
        env[a_n:a_n + d_n] = np.linspace(1, s, d_n)
        env[a_n + d_n:] = s
    env[-r_n:] *= np.linspace(1, 0, min(r_n, n))
    return env


class Track:
    def __init__(self, seconds):
        self.buf = np.zeros(int(RATE * seconds) + RATE)

    def add(self, sig, at, gain=1.0):
        i = int(at * RATE)
        j = min(len(self.buf), i + len(sig))
        if j > i:
            self.buf[i:j] += sig[: j - i] * gain

    def note(self, name, at, dur, kind="tri", gain=0.3, detune=0.0, a=0.01, d=0.1, s=0.7, r=0.2):
        sig = osc(kind, freq(name), dur + r, detune) * adsr(int(RATE * (dur + r)), a, d, s, r)
        self.add(sig, at, gain)

    def chord(self, names, at, dur, kind="saw", gain=0.08, detune=0.004):
        for i, nm in enumerate(names):
            self.note(nm, at, dur, kind, gain, detune * (1 if i % 2 == 0 else -1), 0.05, 0.2, 0.6, 0.35)

    def kick(self, at, gain=0.5):
        n = int(RATE * 0.22)
        t = np.arange(n) / RATE
        f = 150 * np.exp(-t * 26) + 45
        sig = np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.exp(-t * 12)
        self.add(sig, at, gain)

    def snare(self, at, gain=0.28, seed=3):
        n = int(RATE * 0.16)
        rng = np.random.default_rng(seed)
        sig = rng.normal(size=n) * np.exp(-np.arange(n) / RATE * 22)
        self.add(sig, at, gain)

    def hat(self, at, gain=0.08, seed=5):
        n = int(RATE * 0.05)
        rng = np.random.default_rng(seed)
        sig = rng.normal(size=n) * np.exp(-np.arange(n) / RATE * 60)
        self.add(sig, at, gain)

    def write(self, name):
        data = np.clip(self.buf, -1.0, 1.0)
        # short fade so the loop point does not click
        fade = int(RATE * 0.02)
        data[:fade] *= np.linspace(0, 1, fade)
        data[-fade:] *= np.linspace(1, 0, fade)
        pcm = (data * 32767).astype("<i2")
        os.makedirs(OUT, exist_ok=True)
        path = os.path.join(OUT, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm.tobytes())
        return path


def explore():
    """Calm, 72 BPM, D major. 8 bars, loops."""
    bpm = 72
    beat = 60.0 / bpm
    bar = beat * 4
    tr = Track(bar * 8 + 1)
    prog = [["D3", "F#3", "A3"], ["A2", "C#3", "E3"], ["B2", "D3", "F#3"], ["G2", "B2", "D3"]]
    melody = [
        ("A4", 0.0, 2.0), ("F#4", 2.0, 1.0), ("E4", 3.0, 1.0),
        ("D4", 4.0, 2.0), ("E4", 6.0, 1.0), ("F#4", 7.0, 1.0),
        ("A4", 8.0, 1.5), ("B4", 9.5, 1.5), ("A4", 11.0, 1.0),
        ("F#4", 12.0, 2.0), ("E4", 14.0, 2.0),
        ("D5", 16.0, 2.0), ("C#5", 18.0, 1.0), ("B4", 19.0, 1.0),
        ("A4", 20.0, 3.0), ("F#4", 23.0, 1.0),
        ("E4", 24.0, 2.0), ("D4", 26.0, 2.0),
        ("A4", 28.0, 4.0),
    ]
    for b in range(8):
        ch = prog[b % 4]
        tr.chord(ch, b * bar, bar * 0.95, "saw", 0.055)
        tr.note(ch[0].replace("2", "1").replace("3", "2"), b * bar, bar * 0.9, "tri", 0.16, 0, 0.02, 0.2, 0.7, 0.4)
        # gentle arpeggio
        for k in range(4):
            nm = ch[k % 3]
            tr.note(nm.replace("2", "3").replace("3", "4"), b * bar + k * beat, beat * 0.8, "sine", 0.10)
    for nm, at, dur in melody:
        tr.note(nm, at * beat, dur * beat * 0.92, "tri", 0.20, 0.002, 0.03, 0.15, 0.65, 0.5)
    for b in range(8):
        tr.kick(b * bar, 0.18)
        tr.snare(b * bar + 2 * beat, 0.10)
    return tr.write("explore")


def combat():
    """Driving, 132 BPM, D minor. 8 bars, loops."""
    bpm = 132
    beat = 60.0 / bpm
    bar = beat * 4
    tr = Track(bar * 8 + 1)
    prog = [["D3", "F3", "A3"], ["D3", "F3", "A3"], ["A#2", "D3", "F3"], ["C3", "E3", "G3"],
            ["D3", "F3", "A3"], ["D3", "F3", "A3"], ["G2", "A#2", "D3"], ["A2", "C#3", "E3"]]
    riff = [
        ("D4", 0.0, 0.5), ("D4", 0.5, 0.5), ("F4", 1.0, 0.5), ("A4", 1.5, 0.5),
        ("G4", 2.0, 1.0), ("F4", 3.0, 1.0),
        ("A4", 4.0, 0.5), ("A4", 4.5, 0.5), ("C5", 5.0, 0.5), ("A4", 5.5, 0.5),
        ("G4", 6.0, 1.0), ("F4", 7.0, 1.0),
        ("D5", 8.0, 1.0), ("C5", 9.0, 0.5), ("A#4", 9.5, 0.5),
        ("A4", 10.0, 1.0), ("F4", 11.0, 1.0),
        ("D4", 12.0, 0.5), ("E4", 12.5, 0.5), ("F4", 13.0, 0.5), ("G4", 13.5, 0.5),
        ("A4", 14.0, 2.0),
        ("F4", 16.0, 0.5), ("G4", 16.5, 0.5), ("A4", 17.0, 1.0),
        ("A#4", 18.0, 1.0), ("A4", 19.0, 1.0),
        ("G4", 20.0, 0.5), ("F4", 20.5, 0.5), ("E4", 21.0, 1.0),
        ("D4", 22.0, 2.0),
        ("A4", 24.0, 0.5), ("G4", 24.5, 0.5), ("F4", 25.0, 0.5), ("E4", 25.5, 0.5),
        ("D4", 26.0, 2.0),
    ]
    for b in range(8):
        ch = prog[b % 8]
        tr.chord(ch, b * bar, bar * 0.9, "saw", 0.05)
        # driving eighth-note bass
        for k in range(8):
            nm = ch[0]
            octave = 2
            tr.note(nm, b * bar + k * beat * 0.5, beat * 0.42, "square", 0.13, 0, 0.005, 0.05, 0.5, 0.05)
        for k in range(4):
            tr.kick(b * bar + k * beat, 0.42)
            if k % 2 == 1:
                tr.snare(b * bar + k * beat, 0.22, 3 + b)
        for k in range(8):
            tr.hat(b * bar + k * beat * 0.5, 0.06, 5 + k)
    for nm, at, dur in riff:
        tr.note(nm, at * beat, dur * beat * 0.9, "saw", 0.16, 0.003, 0.01, 0.08, 0.55, 0.15)
    return tr.write("combat")


def shrine():
    """Airy, 60 BPM, bells and a slow pad. 4 bars, loops."""
    bpm = 60
    beat = 60.0 / bpm
    bar = beat * 4
    tr = Track(bar * 4 + 1)
    prog = [["D3", "A3", "D4"], ["A#2", "F3", "A#3"], ["F2", "C3", "F3"], ["C3", "G3", "C4"]]
    for b in range(4):
        ch = prog[b]
        tr.chord(ch, b * bar, bar, "sine", 0.10, 0.002)
        for k in range(3):
            tr.note(ch[k % 3].replace("3", "5").replace("2", "4"),
                    b * bar + k * beat * 1.3, beat * 1.6, "sine", 0.09, 0, 0.01, 0.4, 0.5, 0.8)
    return tr.write("shrine")


if __name__ == "__main__":
    for f in (explore(), combat(), shrine()):
        print(os.path.relpath(f, os.getcwd()), os.path.getsize(f), "bytes")
