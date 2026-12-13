"""Stands in for a real generator in the tests: writes a WAV for the command backend to read.
  python fake_generator.py <kind> <seconds> <seed> <out>      kind: hit, drips or hiss"""

import sys
import wave

import numpy as np

kind, seconds, seed, out = sys.argv[1], float(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
rate = 44100
t = np.arange(int(seconds * rate)) / rate
rng = np.random.default_rng(seed)
x = rng.normal(0, 1e-4, len(t))
if kind == "hiss":
    x += rng.normal(0, 0.3, len(t))
else:
    starts = [0.2] if kind == "hit" else [0.15, 0.55, 0.95]
    for k, s in enumerate(starts):
        tau = np.clip(t - s, 0, None)
        level = 1.0 if k == 1 or kind == "hit" else 0.4
        x += level * (t >= s) * np.sin(2 * np.pi * 660 * tau) * np.exp(-tau * 30)
pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
with wave.open(out, "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(rate)
    f.writeframes(pcm.tobytes())
