#!/usr/bin/env python3
"""Makes DailyOS/Resources/Sounds/WaterDrops.wav: three drops of water. Needs numpy.

A drop sounds like a small bubble: a tone that rises as it reaches the surface, and dies away.
"""
import pathlib
import wave

import numpy as np

RATE = 44100
random = np.random.default_rng(7)


def band(x, low, high):
    parts, f = np.fft.rfft(x), np.fft.rfftfreq(len(x), 1 / RATE)
    return np.fft.irfft(parts * (1 / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4)), len(x))


def room(x, wet, length=0.45):
    n = int(RATE * length)
    echo = band(random.standard_normal(n), 250, 3800) * np.exp(-np.arange(n) / RATE * 11)
    echo /= np.sqrt((echo ** 2).sum())
    size = len(x) + n
    return x + wet * np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(echo, size), size)[:len(x)]


def loudness(x):
    n = int(RATE * 0.2)
    return np.sqrt(np.convolve(band(x, 350, 9000) ** 2, np.ones(n) / n, "same").max())


sound = np.zeros(int(RATE * 1.5))
for start, pitch, strength in ((0.02, 560, 1), (0.34, 760, 0.62), (0.60, 980, 0.34)):
    n, i = int(RATE * 0.012), int(start * RATE)
    sound[i:i + n] += 0.16 * strength * band(random.standard_normal(n), 900, 5000) * np.exp(-np.arange(n) / RATE * 420)
    t, i = np.arange(int(RATE * 6.5 / 21)) / RATE, int((start + 0.012) * RATE)
    phase = 2 * np.pi * np.cumsum(pitch * (1 + 8.5 * np.minimum(t, 0.16))) / RATE
    sound[i:i + len(t)] += strength * np.sin(phase) * np.exp(-21 * t) * (1 - np.exp(-t / 0.002))
sound = room(sound, 0.30)
sound -= sound.mean()
fade = int(RATE * 0.12)
sound[-fade:] *= np.linspace(1, 0, fade) ** 2
sound *= 0.16 / loudness(sound)

path = pathlib.Path(__file__).parent.parent / "DailyOS/Resources/Sounds/WaterDrops.wav"
with wave.open(str(path), "wb") as file:
    file.setnchannels(1)
    file.setsampwidth(2)
    file.setframerate(RATE)
    file.writeframes((sound * 32767).astype("<i2").tobytes())
