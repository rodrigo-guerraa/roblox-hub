"""Cuts a trailer to music from screen recordings with coloured screens between the shots. See README.md.

python make_trailer.py [--dir folder] [--check] [--music file] [--out name] [--keep]

The folder holds shots.json, clips/ (the recordings) and, if there is any, music.mp3; the film goes to out/.
"""
import argparse, json, os, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

FPS = 60
W, H = 1920, 1080
# shots.json may set each of these
BPM, BEAT = 150, 60 / 150
FRAME = 1080  # the height of the picture: less leaves black bars
FONT = "Montserrat-Black.ttf"
GRADE = "null"  # an ffmpeg filter chain; keep it minor, Roblox wants the picture to be the game's own
VIDEO = {".mp4", ".mov", ".mkv", ".webm"}
SCAN_FPS, SW, SH = 30, 32, 18


def run(cmd, **kw):
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kw)
    if p.returncode:
        sys.exit("ffmpeg failed:\n" + p.stderr.decode(errors="replace")[-1500:])
    return p.stdout


def font():
    """A font file, or the name of one that ships with Roblox Studio, so nothing is copied into a repo."""
    if Path(FONT).is_file():
        return Path(FONT)
    if "LOCALAPPDATA" not in os.environ:
        sys.exit(f"{FONT}: set \"font\" in shots.json to the path of a font file")
    found = sorted(Path(os.environ["LOCALAPPDATA"]).glob(f"Roblox/Versions/version-*/content/fonts/{FONT}"),
                   key=lambda f: f.stat().st_mtime)
    if not found:
        sys.exit(f"{FONT} not found: is Roblox Studio installed?")
    return found[-1]


def caption(shot, seconds, out):
    """The words over a shot, in the lower third and clear of the bottom edge."""
    text = shot.get("text")
    if not text:
        return ""
    file = out.with_suffix(".txt")
    file.write_text(text, encoding="utf-8", newline="")
    logo = shot.get("logo")
    size, y = (150, "h*0.13") if logo else (84, "h*0.81")
    begin, rise = shot.get("text_at", 0.1), 0.5 if logo else 0.18
    leave = 9e3 if logo else seconds - 0.15
    alpha = f"clip((t-{begin})/{rise},0,1)*clip(({leave}-t)/0.15,0,1)"
    return (f",drawtext=fontfile=font.ttf:textfile={file.name}:fontsize={size}:fontcolor=white:"
            f"x=(w-text_w)/2:y={y}:shadowcolor=black@0.55:shadowx=0:shadowy=5:"
            f"borderw=3:bordercolor=black@0.35:alpha='{alpha}'")


def has_audio(path):
    return bool(run(["ffprobe", "-v", "error", "-select_streams", "a", "-show_entries",
                     "stream=index", "-of", "csv=p=0", str(path)]).strip())


def cyan(px):
    r, g, b = (px[..., i].astype(int) for i in range(3))
    return (r < 90) & (g > 170) & (b > 170)


def picture(path):
    """The game's part of a desktop recording, as an ffmpeg crop: the cyan screen shows where it is."""
    w, h = 192, 108
    raw = run(["ffmpeg", "-v", "error", "-t", "90", "-i", str(path), "-an", "-vf",
               f"fps=4,scale={w}:{h},format=rgb24", "-f", "rawvideo", "-"])
    share = cyan(np.frombuffer(raw, np.uint8).reshape(-1, h, w, 3)).mean(axis=(1, 2))
    if not len(share) or share.max() < 0.2:
        return ""
    # the second of two cyan samples in a row, so a blended edge frame is never the one measured
    at = int(np.argmax(np.minimum(share, np.roll(share, 1)))) / 4
    fw, fh = map(int, run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                           "stream=width,height", "-of", "csv=p=0:s=x", str(path)]).split()[0].split(b"x"))
    raw = run(["ffmpeg", "-v", "error", "-ss", f"{at:.2f}", "-i", str(path), "-frames:v", "1",
               "-vf", "format=rgb24", "-f", "rawvideo", "-"])
    on = cyan(np.frombuffer(raw, np.uint8).reshape(fh, fw, 3))
    rows = np.flatnonzero(on.mean(axis=1) > 0.2)
    cols = np.flatnonzero(on[rows].mean(axis=0) > 0.5)
    x, y, z, t = cols[0], rows[0], cols[-1] + 1, rows[-1] + 1
    if (z - x) * (t - y) > 0.98 * fw * fh:
        return ""
    return f"crop={(z - x) // 2 * 2}:{(t - y) // 2 * 2}:{x}:{y},"


def scan(path):
    """Splits a recording at its magenta slates; returns pieces with their brightness curve.

    A recording of the film rig has a cyan screen at both ends: only what is between counts."""
    crop = picture(path)
    raw = run(["ffmpeg", "-v", "error", "-i", str(path), "-an", "-vf",
               f"{crop}fps={SCAN_FPS},scale={SW}:{SH}:flags=area,format=rgb24", "-f", "rawvideo", "-"])
    px = np.frombuffer(raw, np.uint8).reshape(-1, SH, SW, 3).astype(float)
    r, g, b = (px[..., i] for i in range(3))
    slate = ((r > 170) & (b > 170) & (g < 90)).mean(axis=(1, 2)) > 0.6
    ends = cyan(px).mean(axis=(1, 2)) > 0.6
    slate |= ends
    if ends.any():
        first, last = np.flatnonzero(ends)[[0, -1]]
        slate[:first] = True
        if last - first > SCAN_FPS * 2:
            slate[last:] = True
    light = px.mean(axis=(1, 2, 3))
    pieces, start = [], None
    for i, s in enumerate(list(slate) + [True]):
        if not s and start is None:
            start = i
        elif s and start is not None:
            a, z = start, i
            # a slate's edge frames can be half blended with the shot
            if a > 0:
                a += 2
            if z < len(slate):
                z -= 2
            if z - a >= SCAN_FPS * 0.4:
                pieces.append({"file": path, "crop": crop, "start": a / SCAN_FPS, "end": z / SCAN_FPS,
                               "light": light[a:z]})
            start = None
    audio = has_audio(path)
    for p in pieces:
        p["audio"] = audio
    return pieces


def pick(piece, shot, seconds):
    """Where in the piece the cut starts, in seconds of the file."""
    room = piece["end"] - piece["start"] - seconds
    if "start" in shot:
        at = shot["start"]
    elif shot.get("find") == "flash":
        peak = int(np.argmax(np.diff(piece["light"], prepend=piece["light"][0]))) / SCAN_FPS
        at = peak - shot.get("lead", BEAT)
    else:
        at = room / 2
    return piece["start"] + min(max(at, 0), max(room, 0))


def render(job):
    shot, piece, frames, out = job
    seconds = frames / FPS
    vf = (f"{piece['crop']}scale={W}:{FRAME}:force_original_aspect_ratio=increase:flags=lanczos,crop={W}:{FRAME},"
          f"setsar=1,fps={FPS},tpad=stop_mode=clone:stop_duration={seconds},setpts=N/({FPS}*TB),{GRADE}")
    if shot.get("white"):
        vf += f",fade=t=in:st=0:d={shot['white']}:color=white"
    if shot.get("fadeout"):
        vf += f",fade=t=out:st={seconds - shot['fadeout']}:d={shot['fadeout']}:color=black"
    vf += caption(shot, seconds, out) + f",pad={W}:{H}:0:(oh-ih)/2:black"
    src = ["-ss", f"{pick(piece, shot, seconds):.3f}", "-i", str(piece["file"])]
    if not piece["audio"]:
        src += ["-f", "lavfi", "-i", "anullsrc=r=48000:cl=stereo"]
    run(["ffmpeg", "-v", "error", "-y", *src, "-filter_complex",
         f"[0:v]{vf},format=yuv420p[v];"
         f"[{0 if piece['audio'] else 1}:a]aresample=48000,aformat=channel_layouts=stereo,"
         f"volume={shot.get('volume', 1)},afade=t=in:d=0.02,apad[a]",
         "-map", "[v]", "-map", "[a]", "-frames:v", str(frames), "-t", f"{seconds}",
         "-c:v", "libx264", "-preset", "ultrafast", "-crf", "10", "-threads", "4", "-video_track_timescale", "60000",
         "-c:a", "pcm_s16le", str(out)], cwd=out.parent)


def read_music(path):
    sr, hop = 22050, 256
    pcm = np.frombuffer(run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(sr),
                             "-f", "f32le", "-"]), np.float32)
    n = len(pcm) // hop
    level = np.sqrt((pcm[: n * hop].reshape(n, hop) ** 2).mean(axis=1))
    onset = np.maximum(np.diff(np.log(level + 1e-4), prepend=np.log(level[0] + 1e-4)), 0)
    return level, onset, sr / hop


def find_beat(onset, rate):
    best = (-1, 0, 0)
    t = np.arange(len(onset)) / rate
    for bpm in np.arange(120, 187.5, 0.1):
        z = (onset * np.exp(-2j * np.pi * t * bpm / 60)).sum()
        if abs(z) > best[0]:
            best = (abs(z), bpm, (-np.angle(z) / (2 * np.pi)) % 1 * 60 / bpm)
    return best[1], best[2]


def find_drop(level, rate, bpm, phase, tempo, before, after):
    beats = np.arange(phase, len(level) / rate, 60 / bpm)
    span, best = int(4 * rate), (-1e9, None)
    for b in beats:
        i = int(b * rate)
        if b < before * tempo or b + after * tempo > len(level) / rate or i < span:
            continue
        gain = level[i:i + span].mean() - level[i - span:i].mean()
        if gain > best[0]:
            best = (gain, b)
    return best[1]


def main():
    global BPM, BEAT, FRAME, FONT, GRADE
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default=".")
    ap.add_argument("--check", action="store_true", help="only say what is recorded")
    ap.add_argument("--music", help="another track than music.*")
    ap.add_argument("--out", default="trailer", help="name of the finished file")
    ap.add_argument("--keep", action="store_true", help="only new music: use the pictures of the last run")
    args = ap.parse_args()
    root = Path(args.dir).resolve()
    plan = json.loads((root / "shots.json").read_text(encoding="utf-8"))
    BPM = plan.get("bpm", BPM)
    BEAT = 60 / BPM
    FRAME, FONT, GRADE = plan.get("picture_height", FRAME), plan.get("font", FONT), plan.get("grade", GRADE)
    shots = plan["shots"]

    files = sorted(f for f in (root / "clips").glob("*") if f.suffix.lower() in VIDEO)
    with ThreadPoolExecutor(3) as pool:
        pieces = [p for found in pool.map(scan, files) for p in found]
    print(f"{len(files)} recordings, {len(pieces)} shots found, {len(shots)} needed")
    for i, shot in enumerate(shots):
        seconds = shot["beats"] * BEAT
        if i >= len(pieces):
            print(f"  {i + 1:2} {shot['name']:<28} MISSING")
            continue
        p = pieces[i]
        length = p["end"] - p["start"]
        note = "" if length >= seconds else f"  TOO SHORT, needs {seconds:.1f} s"
        print(f"  {i + 1:2} {shot['name']:<28} {p['file'].name} at {p['start']:.1f} s, {length:.1f} s{note}")
    if len(pieces) > len(shots):
        print(f"{len(pieces) - len(shots)} shots too many: the last ones are ignored, check for retakes")
    if args.check:
        return
    if len(pieces) < len(shots):
        sys.exit("Not every shot is recorded yet.")

    out = root / "out"
    parts = out / "parts"
    parts.mkdir(parents=True, exist_ok=True)
    if any(s.get("text") for s in shots):
        shutil.copy(font(), parts / "font.ttf")
    jobs = [(s, pieces[i], round(s["beats"] * BEAT * FPS), parts / f"{i:02}.mov")
            for i, s in enumerate(shots)]
    if not args.keep:
        with ThreadPoolExecutor(3) as pool:
            list(pool.map(render, jobs))
    listing = parts / "list.txt"
    listing.write_text("".join(f"file '{j[3].name}'\n" for j in jobs))

    total = sum(j[2] for j in jobs) / FPS
    drop = sum(s["beats"] for s in shots[: plan.get("drop_before_shot", 1) - 1]) * BEAT
    quiet = plan.get("hush", 0)
    hush = f"volume=0:enable='between(t,{drop - quiet:.3f},{drop - 0.01:.3f})'" if quiet else "anull"
    music = Path(args.music) if args.music else next(iter(sorted(root.glob("music.*"))), None)
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "concat", "-i", str(listing)]
    if music:
        level, onset, rate = read_music(music)
        bpm, phase = find_beat(onset, rate)
        track = plan.get("tracks", {}).get(music.stem, {})
        bpm = track.get("bpm", bpm)
        tempo = BPM / bpm
        at = track.get("drop") or find_drop(level, rate, bpm, phase, tempo, drop, total - drop)
        if at is None:
            sys.exit(f"{music.name} is too short: it needs about {total * tempo:.0f} s with a build-up and a drop")
        begin = at - drop * tempo
        print(f"music: {bpm:.1f} BPM played at x{tempo:.3f}, its drop at {at:.2f} s lands on {drop:.1f} s")
        cmd += ["-i", str(music)]
        # whole bars taken out after the drop, so the track's own ending is the trailer's
        first = f"atrim={max(begin, 0):.3f}"
        if "cut" in track:
            a, b = track["cut"]
            join = (f"[1:a]asplit[x][y];[x]{first}:{a + 0.02:.3f},asetpts=PTS-STARTPTS[p];"
                    f"[y]atrim={b - 0.02:.3f},asetpts=PTS-STARTPTS[q];[p][q]acrossfade=d=0.04:c1=qsin:c2=qsin,")
        else:
            join = f"[1:a]{first},asetpts=PTS-STARTPTS,"
        mix = (f"{join}aresample=48000,aformat=channel_layouts=stereo,atempo={tempo:.5f},"
               f"volume={plan.get('music_volume', 0.7)}[m];[0:a][m]amix=inputs=2:duration=first:normalize=0,")
    else:
        print("no music.* file yet: cutting with the game's own sound only")
        mix = "[0:a]"
    cmd += ["-filter_complex", f"[0:v]setpts=N/({FPS}*TB)[v];{mix}{hush},loudnorm=I=-14:TP=-1.5,aresample=48000,"
            f"afade=t=out:st={total - 1}:d=1[a]", "-map", "[v]", "-map", "[a]", "-r", str(FPS),
            "-c:v", "libx264", "-preset", "fast", "-crf", "17", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-b:a", "256k", "-t", f"{total}", "-movflags", "+faststart",
            str(out / f"{args.out}.mp4")]
    run(cmd)
    print(f"done: {out / (args.out + '.mp4')} ({total:.1f} s)")


if __name__ == "__main__":
    main()
