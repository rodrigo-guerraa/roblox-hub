"""Synthetic recordings through both cutters: no Studio, no footage. Needs ffmpeg, numpy and opencv."""
import json, os, re, subprocess, sys, tempfile, unittest
from pathlib import Path

import cv2
import numpy as np

TOOL = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOL))
import videokit as kit  # noqa: E402


def coded(shot, tick, valid=True, size=(1280, 720)):
    """A frame as FilmStage draws it: a picture and the row of cells on its top edge."""
    w, h = size
    frame = np.zeros((h, w, 3), np.uint8)
    frame[:, : w // 2] = (200, 40, 40)
    frame[:, w // 2:] = (40, 40, 200)
    bits = [valid, False] + [shot >> n & 1 for n in range(5)] + [tick >> n & 1 for n in range(12)]
    bits.append(sum(bits[2:]) % 2 == 0)
    for n, on in enumerate(bits, 1):
        x = (0.5 + (n - (kit.CELLS + 1) / 2) * kit.CELL) * w
        r = kit.CELL * w / 2
        frame[: int(h * kit.STRIP) + 1, int(x - r):int(x + r)] = 255 if on else 0
    return frame


class FrameCode(unittest.TestCase):
    def test_reads_back_shot_and_tick(self):
        for shot, tick in ((1, 0), (3, 77), (31, 4095), (14, 2048)):
            self.assertEqual(kit.code(coded(shot, tick)), (shot, tick))

    def test_ignores_a_settling_frame_and_a_plain_one(self):
        self.assertIsNone(kit.code(coded(3, 0, valid=False)))
        self.assertIsNone(kit.code(np.full((720, 1280, 3), 128, np.uint8)))

    def test_ignores_two_blended_frames(self):
        mixed = cv2.addWeighted(coded(3, 10), 0.5, coded(3, 5), 0.5, 0)
        self.assertIsNone(kit.code(mixed))

    def test_portrait_is_turned_upright(self):
        img = kit.upright(coded(1, 1))
        self.assertEqual(img.shape, (1920, 1080, 3))
        # the left of the recording is the bottom of the portrait picture
        self.assertGreater(int(img[1800, 540, 0]), 150)
        self.assertGreater(int(img[100, 540, 2]), 150)


def write(path, frames, fps=30, sound=None):
    h, w = frames[0].shape[:2]
    cmd = ["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{w}x{h}", "-r", str(fps), "-i", "-"]
    p = subprocess.Popen(cmd + ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "8", "-pix_fmt", "yuv420p", str(path)],
                         stdin=subprocess.PIPE)
    p.communicate(b"".join(f.tobytes() for f in frames))


class Films(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.home = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def test_read_sorts_a_recording(self):
        frames = [coded(2, 0, valid=False)] * 3 + [coded(2, n * 4) for n in range(10)] + [coded(5, n * 4) for n in range(6)]
        write(self.home / "take.mp4", frames)
        env = dict(os.environ, VIDEO_HOME=str(self.home))
        p = subprocess.run([sys.executable, str(TOOL / "videokit.py"), "read", str(self.home / "take.mp4"), "Demo"],
                           env=env, capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr + p.stdout)
        self.assertEqual(len(list((self.home / "clips/Demo/02").glob("*.jpg"))), 10)
        self.assertEqual(len(list((self.home / "clips/Demo/05").glob("*.jpg"))), 6)
        self.assertIn("3 frames without a code", p.stdout)

    def test_trailer_cuts_on_the_screens(self):
        def plain(colour, count):
            return [np.full((360, 640, 3), colour, np.uint8)] * count
        cyan, magenta = (255, 255, 0), (255, 0, 255)
        recording = (plain((30, 30, 30), 20) + plain(cyan, 30) + plain(magenta, 15) + plain((0, 0, 220), 60)
                     + plain(magenta, 15) + plain((0, 220, 0), 60) + plain(magenta, 15) + plain(cyan, 30))
        (self.home / "clips").mkdir()
        write(self.home / "clips/a.mp4", recording)
        # a quiet half and a loud half, clicking at 150 a minute: the drop is at 6 s
        t = np.arange(int(14 * 48000)) / 48000
        beat = np.exp(-(t % 0.4) * 30) * np.sin(2 * np.pi * 180 * t)
        kit.save_wav(self.home / "music.wav", (beat * np.where(t < 6, 0.12, 0.8)).astype(np.float32))
        (self.home / "shots.json").write_text(json.dumps({
            "bpm": 150, "drop_before_shot": 2, "hush": 0.2,
            "shots": [{"name": "red", "beats": 3}, {"name": "green", "beats": 3}]}))
        p = subprocess.run([sys.executable, str(TOOL / "make_trailer.py"), "--dir", str(self.home)], capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr + p.stdout)
        self.assertIn("2 shots found, 2 needed", p.stdout)
        self.assertAlmostEqual(float(re.search(r"its drop at ([\d.]+)", p.stdout)[1]), 6, delta=0.1)
        film = cv2.VideoCapture(str(self.home / "out/trailer.mp4"))
        self.assertEqual(int(film.get(cv2.CAP_PROP_FRAME_COUNT)), 144)
        seen = [film.read()[1][540, 960] for _ in range(144)]
        film.release()
        self.assertGreater(int(seen[70][2]), 150)
        self.assertGreater(int(seen[73][1]), 150)


class Sound(unittest.TestCase):
    def test_silence_before_a_hit(self):
        mix = kit.lay(2, [(0, kit.riser(1.5)), (1.5, kit.boom())], hush=[(1.2, 1.5)])
        self.assertLess(float(np.abs(mix[int(1.25 * kit.RATE):int(1.49 * kit.RATE)]).max()), 1e-6)
        self.assertGreater(float(np.abs(mix[int(1.5 * kit.RATE):]).max()), 0.5)


if __name__ == "__main__":
    unittest.main()
