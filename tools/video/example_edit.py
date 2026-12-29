"""The smallest whole edit: the film rig's Example scene, three shots, one caption, effects made in code.

python <hub>/tools/video/example_edit.py            # writes out/example.mp4 in the folder it is run from
python <hub>/tools/video/example_edit.py --sheet    # a contact sheet to look at instead

A shot that is not filmed yet is drawn as a card with its number, so the timing can be cut before filming.
"""
import sys

import numpy as np

import videokit as kit

SECONDS = 4.6
# (when it starts in the video, the shot, where in the shot it starts)
CUTS = [(0.0, 1, 0.0), (1.4, 2, 0.0), (2.6, 3, 0.0)]
HIT = 3.1  # the ball grows, half a second into shot 3
clips = None


def draw(t):
    global clips
    clips = clips or kit.Clips("Example")
    start, shot, inside = [c for c in CUTS if c[0] <= t][-1]
    img = clips.frame(shot, inside + t - start)
    if t >= HIT:
        fade = 1 - kit.ramp(t, HIT, HIT + 0.4)
        dx, dy = kit.shake(t, 14 * fade)
        img = kit.view(img, 1 + 0.06 * fade, dx, dy)
    words = "a very small wish" if t < 2.6 else "OH NO"
    begin = 0.0 if t < 2.6 else HIT
    if t >= begin:
        img = kit.put(img, kit.text(words, 104), 0.5, 0.2, scale=kit.pop(t, begin))
    return img


def audio():
    return kit.lay(SECONDS, [
        (0.0, kit.blip(520, 0.3)), (0.5, kit.blip(620, 0.3)), (1.0, kit.blip(720, 0.3)),
        (2.0, kit.riser(0.9, 0.35)), (HIT + 1 / kit.FPS, kit.boom(0.9)),
    ], hush=[(HIT - 0.2, HIT)])


if __name__ == "__main__":
    out = kit.HERE / "out"
    out.mkdir(parents=True, exist_ok=True)
    if "--sheet" in sys.argv:
        kit.sheet(draw, np.arange(0, SECONDS, 0.2), out / "example.jpg")
    else:
        (out / "parts").mkdir(exist_ok=True)
        kit.film(draw, SECONDS, kit.master(audio()), out / "example.mp4")
