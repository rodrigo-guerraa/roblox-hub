"""Audio helpers for sfx.py: reading and writing through ffmpeg, cutting one hit, and measuring a take.

Needs numpy and ffmpeg (with ffprobe) on PATH. Nothing here knows which generator made the sound.

The measures were calibrated on generated game sound effects judged by ear (12 static takes, 60 clean):
  flat     loudest 10 ms window over the median one: steady hiss or hum 4-8 dB, real hits and scrapes 18-48 dB
  sustain  share of 10 ms windows within 10 dB of the loudest: steady 0.87-0.98, real sounds 0.02-0.47
  tail     the last tenth against the loudest window: a sound that never ends -3 to -11 dB, one that dies away -20 to -40 dB
  hf       share of the energy between 3 and 16 kHz, and how even that band is (flatness: 1 = hiss, near 0 = a few
           narrow peaks). Static that passes the steady test is nearly all high band in narrow peaks (a whine).
"""

import json
import shutil
import subprocess

import numpy as np

RATE = 44100  # the high band needs the full rate
WINDOW = 0.01  # seconds per envelope window


def require_ffmpeg():
    missing = [tool for tool in ("ffmpeg", "ffprobe") if shutil.which(tool) is None]
    if missing:
        raise SystemExit(f"{' and '.join(missing)} not found on PATH: install ffmpeg (https://ffmpeg.org/download.html)")


def read(path, rate=RATE):
    """(samples, rate) of an audio file: float32, shape (channels, n), at most two channels."""
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=channels", "-of", "json", path],
        capture_output=True,
        text=True,
        check=True,
    )
    streams = json.loads(probe.stdout).get("streams") or []
    if not streams:
        raise ValueError(f"{path} has no audio stream")
    channels = min(2, int(streams[0].get("channels") or 1))
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", path, "-ac", str(channels), "-ar", str(rate), "-f", "f32le", "-"],
        capture_output=True,
        check=True,
    ).stdout
    x = np.frombuffer(raw, np.float32)
    return x[: len(x) // channels * channels].reshape(-1, channels).T.copy(), rate


def write_take(x, rate, path):
    """Write a take as Ogg Vorbis: peak at -1 dB, silence under -50 dB trimmed at both ends, 30 ms fade-out.
    Never overwrites. Returns the written file's length in seconds (0 if nothing was left)."""
    x = np.asarray(x, np.float32)
    if x.ndim == 1:
        x = x[None, :]
    peak = float(np.abs(x).max()) if x.size else 0.0
    if not np.isfinite(peak):
        raise ValueError("the take holds NaN or infinite samples")
    if peak > 1e-6:
        x = x / peak * 0.89
    pcm = (np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes()
    trim = "silenceremove=start_periods=1:start_threshold=-50dB"
    subprocess.run(
        ["ffmpeg", "-v", "error", "-n", "-f", "s16le", "-ar", str(rate), "-ac", str(x.shape[0]), "-i", "-",
         "-af", f"{trim},areverse,{trim},afade=t=in:d=0.03,areverse", "-c:a", "libvorbis", "-q:a", "6", path],
        input=pcm,
        check=True,
    )
    return duration(path)


def duration(path):
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
        capture_output=True,
        text=True,
    ).stdout.strip()
    try:
        return float(out)
    except ValueError:  # a take trimmed to nothing prints "N/A"
        return 0.0


def mono(x):
    x = np.asarray(x, np.float32)
    return x.mean(0) if x.ndim == 2 else x


def envelope(x, rate):
    """Level of each 10 ms window in dB, and the window length in samples."""
    w = int(WINDOW * rate)
    n = max(1, len(x) // w)
    frames = np.pad(x, (0, max(0, n * w - len(x))))[: n * w].reshape(n, w)
    return 10 * np.log10((frames**2).mean(1) + 1e-12), w


def onsets(e):
    """Windows where a new hit starts: a rise of 12 dB or more over the last 80 ms, at most 20 dB under the loudest,
    after the sound fell 15 dB or more under the hit before it, and 100 ms or more after it."""
    loudest = e.max()
    found = []
    ref = low = 0.0
    padded = np.concatenate([np.full(8, -120.0), e])  # a file starts after silence: a loud first window is an onset
    for i in range(len(e)):
        if found and i - found[-1] < 30 and e[i] > ref:
            ref = low = e[i]  # still climbing to this hit's peak
            continue
        low = min(low, e[i])
        rises = e[i] - padded[i : i + 9].min() >= 12
        apart = not found or (ref - low >= 15 and i - found[-1] >= 10)
        if e[i] >= loudest - 20 and rises and apart:
            found.append(i)
            ref = low = e[i]
    return found


def one_hit_span(x, rate):
    """(start, end, over_bed): the samples of the loudest hit in a take, and how far (dB) it stands over the take's bed.

    Generators asked for a single click or drip often pad the window with more of them, or lay the hit over a low hiss.
    The span runs from where the hit rises out of the bed to where it falls 35 dB under its peak, falls back to the bed,
    or the next hit starts. A hit under 20 dB over the bed is a hiss with a hit in it."""
    e, w = envelope(x, rate)
    starts = onsets(e)
    p = int(np.argmax(e))
    peak = e[p]
    bed = float(np.percentile(e, 10))  # the floor, not the body
    floor_in, floor_out = max(peak - 30, bed + 6), max(peak - 35, bed + 6)
    a = p
    while a > 0 and e[a - 1] >= floor_in and not (a in starts and a < p):
        a -= 1
    nxt = next((o for o in starts if o > p + 10), len(e))
    b = next((i for i in range(p, nxt) if e[i] < floor_out), nxt)
    return max(0, (a - 1) * w), min(len(x), b * w), float(peak - bed)


def cut_one_hit(x, rate):
    """The take cut to its loudest hit with a 5 ms fade-in, and how far the hit stands over the bed (dB)."""
    x = np.asarray(x, np.float32)
    if x.ndim == 1:
        x = x[None, :]
    start, end, over_bed = one_hit_span(mono(x), rate)
    x = x[:, start:end].copy()
    ramp = min(x.shape[1], int(0.005 * rate))
    x[:, :ramp] *= np.linspace(0, 1, ramp, dtype=np.float32)
    return x, over_bed


def high_band(x, rate):
    """(share of the 20 Hz-16 kHz energy that lies in 3-16 kHz, flatness of that band), from 46 ms frames averaged."""
    size = 2048
    if len(x) >= size:
        frames = [x[i : i + size] for i in range(0, len(x) - size + 1, size // 2)]
    else:
        frames = [np.pad(x, (0, size - len(x)))]
    power = (np.abs(np.fft.rfft(np.array(frames) * np.hanning(size), axis=1)) ** 2).mean(0)
    freq = np.fft.rfftfreq(size, 1 / rate)
    band = power[(freq >= 3000) & (freq < 16000)]
    share = band.sum() / (power[(freq > 20) & (freq < 16000)].sum() + 1e-20)
    flatness = np.exp(np.log(band + 1e-20).mean()) / (band.mean() + 1e-20)
    return float(share), float(flatness)


def measure(x, rate):
    """The numbers verdict() judges, for a mono signal."""
    length = len(x) / rate
    if length < 0.05:
        return {"seconds": length, "silent": True}
    e, _ = envelope(x, rate)
    loudest = e.max()
    share, flatness = high_band(x, rate)
    return {
        "seconds": length,
        "silent": False,
        "flat": float(loudest - np.median(e)),
        "sustain": float((e > loudest - 10).mean()),
        "tail": float(e[-max(3, len(e) // 10) :].mean() - loudest),
        "hf": share,
        "hf_flatness": flatness,
        "hits": len(onsets(e)),
    }


def measure_file(path):
    x, rate = read(path)
    return measure(mono(x), rate)


def verdict(m):
    """('SILENT' | 'STEADY' | 'WHINE?' | 'ROUND?' | 'OK', details).

    STEADY: an even sound that never ends. Static from a generator, or a hum or engine loop meant to be steady.
    WHINE?: nearly all energy above 3 kHz in narrow peaks. Static, unless it is a whistle, beep or bell.
    ROUND?: lasts a round half second, as a take that filled the whole window asked of the generator does."""
    if m["silent"]:
        return "SILENT", f"{m['seconds']:.2f} s"
    details = (
        f"{m['seconds']:.2f} s, peak {m['flat']:.0f} dB over median, "
        f"{m['sustain'] * 100:.0f}% near full level, ends {m['tail']:.0f} dB under the peak"
    )
    if m["flat"] < 10 and m["sustain"] > 0.7 and m["tail"] > -15:
        return "STEADY", details
    details += f", {m['hf'] * 100:.0f}% over 3 kHz (band flatness {m['hf_flatness']:.2f})"
    if m["hf"] >= 0.97 and m["hf_flatness"] < 0.10:
        return "WHINE?", details
    if abs(m["seconds"] * 2 - round(m["seconds"] * 2)) < 0.006:
        return "ROUND?", details
    return "OK", details
