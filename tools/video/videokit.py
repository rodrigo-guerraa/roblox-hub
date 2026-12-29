"""Edit kit for videos filmed with the template's film rig (tools/FilmStage.lua). See README.md.

It reads the rig's recordings, and holds the pieces an edit is made of: frames by scene time, text,
impacts, shakes, sound. Everything lands in the folder it is run from (or VIDEO_HOME): clips/ and out/.

python videokit.py read <recording.mp4>... <scene> [--landscape]   # adds recordings to clips/<scene>/
python videokit.py list <scene>                                    # what is filmed
"""
import json, os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np

HERE = Path(os.environ.get("VIDEO_HOME", ".")).resolve()
W, H, FPS = 1080, 1920, 60
# the same as in tools/FilmStage.lua
TICKS, CELLS, CELL, STRIP = 120, 20, 0.03, 0.014
RATE = 48000


def landscape():
    """1920 x 1080 instead of portrait. Call it at the top of the edit's own module, so workers get it too."""
    global W, H
    W, H = 1920, 1080


def run(cmd, **kw):
    p = subprocess.run([str(c) for c in cmd], stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kw)
    if p.returncode:
        sys.exit("failed: " + " ".join(map(str, cmd))[:300] + "\n" + p.stderr.decode(errors="replace")[-1500:])
    return p.stdout


# ---------------------------------------------------------------- reading a recording
def code(frame):
    """The shot and tick written in a frame's top edge, or None."""
    h, w = frame.shape[:2]
    rows = slice(max(1, int(h * STRIP * 0.25)), max(2, int(h * STRIP * 0.7)))
    values = []
    for n in range(1, CELLS + 1):
        x = (0.5 + (n - (CELLS + 1) / 2) * CELL) * w
        r = CELL * w * 0.25
        values.append(frame[rows, int(x - r):int(x + r)].mean())
    low, high = values[1], values[0]
    if high - low < 90:
        return None
    if any(abs(v - (low + high) / 2) < (high - low) * 0.12 for v in values):
        return None  # two frames blended
    bits = [v > (low + high) / 2 for v in values]
    if bits[19] != (sum(bits[2:19]) % 2 == 0):
        return None
    shot = sum(b << i for i, b in enumerate(bits[2:7]))
    return shot, sum(b << i for i, b in enumerate(bits[7:19]))


def upright(frame):
    """The finished picture in a recorded frame, without the code strip: a portrait one was filmed on its side."""
    h, w = frame.shape[:2]
    top = int(np.ceil(h * STRIP)) + 2
    high = h - 2 * top
    wide = min(w, int(round(high * 16 / 9)))
    left = (w - wide) // 2
    out = frame[top:top + high, left:left + wide]
    if H > W:
        out = cv2.rotate(out, cv2.ROTATE_90_COUNTERCLOCKWISE)
    return cv2.resize(out, (W, H), interpolation=cv2.INTER_LANCZOS4 if high < min(W, H) else cv2.INTER_AREA)


def _store(job):
    path, frame = job
    cv2.imwrite(str(path), upright(frame), [cv2.IMWRITE_JPEG_QUALITY, 95])


def read(recording, scene):
    from concurrent.futures import ThreadPoolExecutor
    home = HERE / "clips" / scene
    film, wrong, found, fresh = cv2.VideoCapture(str(recording)), 0, {}, set()
    with ThreadPoolExecutor(8) as pool:
        jobs = []
        while True:
            ok, frame = film.read()
            if not ok:
                break
            at = code(frame)
            if not at:
                wrong += 1
                continue
            shot, tick = at
            # Studio behind another window draws the code but not the world
            if shot not in fresh and frame[200:-200].std() < 6:
                sys.exit(f"shot {shot} is blank: bring Studio to the front and film again (its old take is kept)")
            folder = home / f"{shot:02}"
            if shot not in fresh:  # a shot filmed again replaces its old take
                fresh.add(shot)
                folder.mkdir(parents=True, exist_ok=True)
                for old in folder.glob("*.jpg"):
                    old.unlink()
            if tick in found.setdefault(shot, set()):
                continue
            found[shot].add(tick)
            jobs.append(pool.submit(_store, (folder / f"{tick:05}.jpg", frame)))
            if len(jobs) > 40:
                jobs.pop(0).result()
    for shot, ticks in sorted(found.items()):
        t = sorted(ticks)
        gap = max([b - a for a, b in zip(t, t[1:])] or [0])
        print(f"shot {shot}: {len(t)} frames, {t[0] / TICKS:.2f} to {t[-1] / TICKS:.2f} s, largest gap {gap / TICKS * 1000:.0f} ms")
    print(f"{wrong} frames without a code")


class Clips:
    def __init__(self, scene):
        self.ticks = {}
        for folder in sorted((HERE / "clips" / scene).glob("[0-9][0-9]")):
            files = sorted(folder.glob("*.jpg"))
            if files:
                self.ticks[int(folder.name)] = (np.array([int(f.stem) for f in files]), files)
        self.last = (None, None)

    def frame(self, shot, seconds):
        if shot not in self.ticks:  # not filmed yet: a card, so the timing can be cut first
            card = np.full((H, W, 3), (70 + shot * 23 % 90, 60 + shot * 41 % 90, 60 + shot * 67 % 90), np.uint8)
            cv2.putText(card, f"shot {shot}  {seconds:.2f}", (200, 1000), cv2.FONT_HERSHEY_SIMPLEX, 3, (255, 255, 255), 6)
            return card
        ticks, files = self.ticks[shot]
        file = files[int(np.abs(ticks - seconds * TICKS).argmin())]
        if self.last[0] != file:
            self.last = (file, cv2.imread(str(file)))
        return self.last[1].copy()


# ---------------------------------------------------------------- easing
def ramp(t, a, b):
    return float(np.clip((t - a) / (b - a), 0, 1))


def smooth(t, a, b):
    q = ramp(t, a, b)
    return q * q * (3 - 2 * q)


def pop(t, a, seconds=0.16):
    """0 to 1 with an overshoot: how a caption lands."""
    q = ramp(t, a, a + seconds) - 1
    return 1 + 2.7 * q ** 3 + 1.7 * q ** 2


# ---------------------------------------------------------------- pictures
def view(img, zoom=1.0, dx=0.0, dy=0.0, turn=0.0, at=(0.5, 0.5)):
    """Punch in on a point (shares of the picture), shift in pixels, turn in degrees. Never shows an edge."""
    need = 1 + 2.2 * max(abs(dx) / W, abs(dy) / H) + abs(np.sin(np.radians(turn))) * H / W
    zoom = max(zoom, need)
    m = cv2.getRotationMatrix2D((at[0] * W, at[1] * H), turn, zoom)
    m[0, 2] += dx
    m[1, 2] += dy
    return cv2.warpAffine(img, m, (W, H), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)


def shake(t, size, seed=0.0):
    return (size * (np.sin(t * 71 + seed) + 0.5 * np.sin(t * 113 + seed * 2)),
            size * (np.sin(t * 83 + seed * 3) + 0.5 * np.sin(t * 127 + seed)))


def mix(img, colour, amount):
    if amount <= 0:
        return img
    return cv2.addWeighted(img, 1 - amount, np.full_like(img, colour, np.uint8), amount, 0)


def grade(img, contrast=1.06, colourful=1.12, tint=(1, 1, 1)):
    f = img.astype(np.float32)
    grey = f @ np.array([0.114, 0.587, 0.299], np.float32)
    f = grey[..., None] + (f - grey[..., None]) * colourful
    f = ((f - 118) * contrast + 118) * np.array(tint, np.float32)
    return np.clip(f, 0, 255).astype(np.uint8)


def impact(img, dark=(0, 0, 0), bright=(255, 255, 255), level=None, flip=False):
    """A comic impact frame: two flat colours."""
    grey = cv2.GaussianBlur(cv2.cvtColor(img, cv2.COLOR_BGR2GRAY), (0, 0), 2.5)
    cut = np.median(grey) if level is None else level
    mask = np.clip((grey.astype(np.float32) - cut) / 14 + 0.5, 0, 1)[..., None]
    if flip:
        mask = 1 - mask
    return (np.array(dark, np.float32) * (1 - mask) + np.array(bright, np.float32) * mask).astype(np.uint8)


_grid = None


def grid():
    global _grid
    if _grid is None:
        _grid = np.mgrid[0:H, 0:W].astype(np.float32)
    return _grid


def lines(img, at=(0.5, 0.5), seed=0, amount=1.0, colour=(255, 255, 255), hole=0.42, count=70):
    """Speed lines pointing at a place."""
    random = np.random.default_rng(seed)
    layer = np.zeros((H, W), np.uint8)
    centre = np.array([at[0] * W, at[1] * H])
    for _ in range(count):
        way, wide = random.uniform(0, 2 * np.pi), random.uniform(0.004, 0.02)
        near = W * hole * random.uniform(0.9, 1.7)
        a = centre + near * np.array([np.cos(way), np.sin(way) * 1.45])
        b = [centre + 2600 * np.array([np.cos(way + s * wide), np.sin(way + s * wide)]) for s in (-1, 1)]
        cv2.fillConvexPoly(layer, np.array([a, *b]).astype(np.int32), 255, cv2.LINE_AA)
    k = (layer.astype(np.float32) / 255 * amount)[..., None]
    return (img * (1 - k) + np.array(colour, np.float32) * k).astype(np.uint8)


def vignette(img, amount, colour=(0, 0, 0), at=(0.5, 0.5), inner=0.35, outer=0.95):
    if amount <= 0:
        return img
    y, x = grid()
    r = np.hypot((x - at[0] * W) / W, (y - at[1] * H) / H)
    k = (np.clip((r - inner) / (outer - inner), 0, 1) ** 1.5 * amount)[..., None]
    return (img * (1 - k) + np.array(colour, np.float32) * k).astype(np.uint8)


def glow(img, x, y, size, colour, amount):
    """Light added round a point (pixels)."""
    r = int(size * 3)
    x0, x1, y0, y1 = max(int(x) - r, 0), min(int(x) + r, W), max(int(y) - r, 0), min(int(y) + r, H)
    if x1 <= x0 or y1 <= y0 or amount <= 0:
        return img
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    k = np.exp(-((xx - x) ** 2 + (yy - y) ** 2) / (2 * size * size)) * amount
    area = img[y0:y1, x0:x1].astype(np.float32) + k[..., None] * np.array(colour, np.float32)
    img[y0:y1, x0:x1] = np.clip(area, 0, 255).astype(np.uint8)
    return img


# ---------------------------------------------------------------- text
def font(name):
    """A font file, or the name of one that ships with Roblox Studio, so nothing is copied into a repo."""
    if Path(name).is_file():
        return Path(name)
    if "LOCALAPPDATA" not in os.environ:
        sys.exit(f"{name}: give the path of a font file")
    found = sorted(Path(os.environ["LOCALAPPDATA"]).glob(f"Roblox/Versions/version-*/content/fonts/{name}"),
                   key=lambda f: f.stat().st_mtime)
    if not found:
        sys.exit(f"{name} not found: is Roblox Studio installed?")
    return found[-1]


_texts = {}


def text(words, size, colour=(255, 255, 255), edge=(0, 0, 0), border=0.11, face="FredokaOne-Regular.ttf", line=False):
    """A caption as a picture with transparency (BGRA). `colour` is BGR; `line` keeps the line's full height, for `beside`."""
    key = (words, size, colour, edge, border, face, line)
    if key in _texts:
        return _texts[key]
    cache = HERE / "out" / "parts"
    cache.mkdir(parents=True, exist_ok=True)
    copy = cache / Path(face).name
    if not copy.exists():
        copy.write_bytes(font(face).read_bytes())
    face = copy.name
    name = f"t{os.getpid()}_{len(_texts)}.txt"
    (cache / name).write_text(words, encoding="utf-8", newline="")
    b = int(size * border)
    w, h = int(size * (len(words) * 0.8 + 1)) // 2 * 2, int(size * 1.7) // 2 * 2
    layers = []
    for edge_width in (0, b):
        raw = run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i", f"color=black:s={w}x{h},format=gray", "-frames:v", "1",
                   "-vf", f"drawtext=fontfile={face}:textfile={name}:fontsize={size}:fontcolor=white:borderw={edge_width}:"
                          f"bordercolor=white:x=(w-text_w)/2:y={int(size * 0.35)},format=gray", "-f", "rawvideo", "-"], cwd=cache)
        layers.append(np.frombuffer(raw, np.uint8).reshape(h, w).astype(np.float32) / 255)
    (cache / name).unlink()
    fill, whole = layers
    # a drop of the edge below the letters makes them thick
    deep = np.maximum(whole, np.roll(whole, int(size * 0.06), axis=0))
    out = np.zeros((h, w, 4), np.float32)
    out[..., :3] = np.array(edge) * (1 - fill[..., None]) + np.array(colour) * fill[..., None]
    out[..., 3] = deep * 255
    on = np.argwhere(deep > 0.02)
    (y0, x0), (y1, x1) = on.min(0), on.max(0) + 1
    if line:
        y0, y1 = 0, h
    _texts[key] = out[y0:y1, x0:x1].astype(np.uint8)
    return _texts[key]


def beside(*sprites, gap=22):
    """Words of different colours on one line (made with `line=True` and one size, so they stand level)."""
    h = max(s.shape[0] for s in sprites)
    row = []
    for n, s in enumerate(sprites):
        if n:
            row.append(np.zeros((h, gap, 4), np.uint8))
        row.append(np.vstack([np.zeros((h - s.shape[0], s.shape[1], 4), np.uint8), s]))
    return np.hstack(row)


def put(img, sprite, x, y, scale=1.0, turn=0.0, alpha=1.0):
    """Lays a sprite with its middle at x, y (shares of the picture)."""
    if scale <= 0.01 or alpha <= 0:
        return img
    h, w = sprite.shape[:2]
    c, s = abs(np.cos(np.radians(turn))), abs(np.sin(np.radians(turn)))
    bw, bh = int((w * c + h * s) * scale) + 4, int((w * s + h * c) * scale) + 4
    m = cv2.getRotationMatrix2D((w / 2, h / 2), turn, scale)
    m[0, 2] += bw / 2 - w / 2
    m[1, 2] += bh / 2 - h / 2
    source = sprite.astype(np.float32)
    source[..., :3] *= source[..., 3:] / 255
    big = cv2.warpAffine(source, m, (bw, bh), flags=cv2.INTER_AREA if scale < 0.7 else cv2.INTER_LINEAR)
    x0, y0 = int(x * W - bw / 2), int(y * H - bh / 2)
    a0, b0, a1, b1 = max(x0, 0), max(y0, 0), min(x0 + bw, W), min(y0 + bh, H)
    if a1 <= a0 or b1 <= b0:
        return img
    big = big[b0 - y0:b1 - y0, a0 - x0:a1 - x0]
    k = big[..., 3:] / 255 * alpha
    img[b0:b1, a0:a1] = np.clip(img[b0:b1, a0:a1] * (1 - k) + big[..., :3] * alpha, 0, 255).astype(np.uint8)
    return img


# ---------------------------------------------------------------- sound
def sound(path, gain=1.0, rate=1.0, start=0.0, length=None):
    """A sound file at 48 kHz, its peak at `gain`. `rate` under 1 is lower and slower."""
    raw = run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-af", f"asetrate=48000*{rate},aresample=48000"
               if _rate(path) == 48000 else f"aresample=48000,asetrate=48000*{rate},aresample=48000", "-f", "f32le", "-"])
    x = np.frombuffer(raw, np.float32)[int(start * RATE):]
    if length:
        x = x[:int(length * RATE)].copy()
        n = min(len(x), int(0.03 * RATE))
        x[-n:] *= np.linspace(1, 0, n)
    peak = np.abs(x).max() or 1
    return x / peak * gain


def _rate(path):
    return int(run(["ffprobe", "-v", "error", "-show_entries", "stream=sample_rate", "-of", "csv=p=0", path]).split()[0].strip(b","))


def times(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def boom(gain=1.0, seconds=1.4, top=130, low=38, dirt=2.5):
    """A deep comic hit: a falling tone with some grit."""
    t = times(seconds)
    phase = 2 * np.pi * np.cumsum(low + (top - low) * np.exp(-t * 16)) / RATE
    x = np.tanh(np.sin(phase) * dirt) * np.exp(-t * 3.4)
    click = np.random.default_rng(1).normal(size=len(t)) * np.exp(-t * 90) * 0.5
    x = (x + click) * np.minimum(t / 0.002, 1) * np.minimum((seconds - t) / 0.05, 1)
    return (x / np.abs(x).max() * gain).astype(np.float32)


def riser(seconds, gain=1.0, low=90, high=900):
    t = times(seconds)
    q = t / seconds
    noise = np.random.default_rng(2).normal(size=len(t))
    noise = np.convolve(noise, np.ones(24) / 24, "same")
    tone = np.sin(2 * np.pi * np.cumsum(low * (high / low) ** q) / RATE)
    x = (tone * 0.5 + noise * 2.2) * q ** 2.2
    return (x / np.abs(x).max() * gain).astype(np.float32)


def blip(freq, gain=1.0, seconds=0.12, slide=1.0, shape="sine"):
    t = times(seconds)
    phase = 2 * np.pi * np.cumsum(freq * slide ** (t / seconds)) / RATE
    x = np.sin(phase) if shape == "sine" else np.tanh(3 * np.sin(phase))
    return (x * np.exp(-t * 5 / seconds) * np.minimum(t / 0.003, 1) * gain).astype(np.float32)


def ting(gain=1.0):
    t = times(1.2)
    x = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, a, d in
            ((2637, 1, 4), (5274, 0.5, 6), (7911, 0.25, 9), (3951, 0.4, 5)))
    return (x / np.abs(x).max() * np.minimum(t / 0.002, 1) * gain).astype(np.float32)


def chime(note, gain=1.0, seconds=0.9):
    """A music-box note. `note` counts semitones from A4 (440 Hz)."""
    t = times(seconds)
    f = 440 * 2 ** (note / 12)
    x = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, a, d in ((1, 1, 5), (2, 0.35, 7), (4.02, 0.3, 13), (6.8, 0.12, 24)))
    return (x / 1.5 * np.minimum(t / 0.003, 1) * np.minimum((seconds - t) / 0.05, 1) * gain).astype(np.float32)


def bed(seconds, gain=1.0, freq=55):
    """A low hum for dread."""
    t = times(seconds)
    x = np.sin(2 * np.pi * freq * t) + 0.6 * np.sin(2 * np.pi * freq * 1.06 * t) + 0.3 * np.sin(2 * np.pi * freq * 2.01 * t)
    return (x / 1.9 * np.minimum(np.minimum(t / 0.4, (seconds - t) / 0.1), 1) * gain).astype(np.float32)


def lay(seconds, events, hush=()):
    """Mixes (time, samples) pairs; `hush` spans are cut to nothing (what was ringing too)."""
    out = np.zeros(int(seconds * RATE) + RATE * 4, np.float32)
    marks = sorted(hush)
    for at, x in events:
        i = int(at * RATE)
        for a, _ in marks:
            if at < a:
                x = x[:max(int((a - at) * RATE), 0)].copy()
                n = min(len(x), int(0.012 * RATE))
                if n:
                    x[-n:] *= np.linspace(1, 0, n)
                break
        out[i:i + len(x)] += x[:max(len(out) - i, 0)]
    out = out[:int(seconds * RATE)]
    return np.tanh(out * 1.1) * 0.89


def track(path, start, length, gain=1.0, fade_in=0.01, fade_out=0.03):
    """A piece of music in stereo, as loud as the file is, with short fades so a cut never clicks."""
    raw = run(["ffmpeg", "-v", "error", "-ss", start, "-t", length, "-i", path, "-ac", "2", "-ar", RATE, "-f", "f32le", "-"])
    x = np.frombuffer(raw, np.float32).reshape(-1, 2).copy() * gain
    t = np.arange(len(x)) / RATE
    end = len(x) / RATE
    return x * np.minimum(np.minimum(t / fade_in, 1), np.clip((end - t) / fade_out, 0, 1))[:, None].astype(np.float32)


def under(effects, music):
    """Lays (time, stereo) pieces of music under mono effects."""
    out = np.repeat(effects[:, None], 2, axis=1)
    for at, x in music:
        i = int(at * RATE)
        x = x[:max(len(out) - i, 0)]
        out[i:i + len(x)] += x
    return out


def loudness(x):
    """Integrated LUFS and true peak of a mix."""
    wav = HERE / "out" / "parts" / f"measure{os.getpid()}.wav"
    save_wav(wav, x)
    p = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(wav), "-af", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True)
    wav.unlink()
    end = p.stderr[p.stderr.rindex("Summary:"):]
    return tuple(float(end.split(key)[1].split()[0]) for key in ("I:", "Peak:"))


def master(x, lufs=-14.0, ceiling=-2.0):
    """Brings a mix to the apps' loudness: gain, then a soft ceiling for the few peaks above it."""
    top = 10 ** (ceiling / 20) * 0.94
    for _ in range(3):
        x = x * 10 ** ((lufs - loudness(x)[0]) / 20)
        size = np.abs(x)
        x = np.where(size > top * 0.7, np.sign(x) * top * (0.7 + 0.3 * np.tanh((size / top - 0.7) / 0.3)), x)
    print("loudness %.1f LUFS, true peak %.1f dB" % loudness(x))
    return x.astype(np.float32)


def save_wav(path, x):
    channels = 1 if x.ndim == 1 else x.shape[1]
    run_in = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", str(channels), "-i", "-",
                               "-ac", "2", "-c:a", "pcm_s16le", str(path)], stdin=subprocess.PIPE)
    run_in.communicate(x.astype(np.float32).tobytes())


# ---------------------------------------------------------------- making the film
def _part(job):
    draw, first, last, path = job
    cv2.setNumThreads(1)
    out = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{W}x{H}",
                            "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "veryfast", "-crf", "14",
                            "-pix_fmt", "yuv420p", "-threads", "2", str(path)], stdin=subprocess.PIPE)
    for n in range(first, last):
        out.stdin.write(draw(n / FPS).tobytes())
    out.stdin.close()
    out.wait()
    return path


def film(draw, seconds, audio, path, workers=5):
    """Draws every frame with `draw(seconds)` (a function of a module, so workers can load it) and adds the sound."""
    path = Path(path)
    parts = HERE / "out" / "parts"
    parts.mkdir(parents=True, exist_ok=True)
    total = round(seconds * FPS)
    marks = np.linspace(0, total, workers * 2 + 1).astype(int)
    jobs = [(draw, int(a), int(b), parts / f"{path.stem}_{n:02}.mp4") for n, (a, b) in enumerate(zip(marks, marks[1:]))]
    with ProcessPoolExecutor(workers) as pool:
        made = list(pool.map(_part, jobs))
    listing = parts / f"{path.stem}.txt"
    listing.write_text("".join(f"file '{p.name}'\n" for p in made))
    wav = parts / f"{path.stem}.wav"
    save_wav(wav, audio)
    run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-i", listing, "-i", wav, "-c:v", "libx264", "-preset", "medium",
         "-crf", "18", "-maxrate", "16M", "-bufsize", "24M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
         "-t", f"{total / FPS}", "-movflags", "+faststart", path])
    print(f"{path} ({total / FPS:.2f} s)")


def sheet(draw, seconds, path, columns=6, width=270):
    """Pictures of the edit at the given times, on one page."""
    tiles = []
    for t in seconds:
        tile = cv2.resize(draw(t), (width, width * H // W), interpolation=cv2.INTER_AREA)
        cv2.putText(tile, f"{t:.2f}", (6, width * H // W - 8), cv2.FONT_HERSHEY_SIMPLEX, 0.6, (0, 255, 255), 2)
        tiles.append(tile)
    tiles += [np.zeros_like(tiles[0])] * (-len(tiles) % columns)
    cv2.imwrite(str(path), np.vstack([np.hstack(tiles[n:n + columns]) for n in range(0, len(tiles), columns)]))
    print(path)


def main():
    if "--landscape" in sys.argv:
        sys.argv.remove("--landscape")
        landscape()
    if len(sys.argv) >= 4 and sys.argv[1] == "read":
        for recording in sys.argv[2:-1]:
            read(recording, sys.argv[-1])
    elif len(sys.argv) == 3 and sys.argv[1] == "list":
        for shot, (ticks, files) in Clips(sys.argv[2]).ticks.items():
            print(f"shot {shot}: {len(files)} frames, {ticks[0] / TICKS:.2f} to {ticks[-1] / TICKS:.2f} s")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
