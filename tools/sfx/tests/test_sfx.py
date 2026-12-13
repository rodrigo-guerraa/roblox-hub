"""Tests for the sfx tool. Synthetic signals only: no model and no download. Needs numpy and ffmpeg.
  python -m unittest discover -s tools/sfx/tests -v"""

import contextlib
import io
import json
import os
import shutil
import sys
import tempfile
import unittest
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import audio  # noqa: E402
import sfx  # noqa: E402

RATE = 44100
HAS_FFMPEG = shutil.which("ffmpeg") is not None and shutil.which("ffprobe") is not None


def tone_hit(seconds=1.5, start=0.2, freq=660.0, decay=30.0, level=1.0):
    t = np.arange(int(seconds * RATE)) / RATE
    tau = np.clip(t - start, 0, None)
    return (level * (t >= start) * np.sin(2 * np.pi * freq * tau) * np.exp(-tau * decay)).astype(np.float32)


def hiss(seconds=1.5, level=0.3, seed=1):
    return np.random.default_rng(seed).normal(0, level, int(seconds * RATE)).astype(np.float32)


def write_wav(path, x):
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())


def quiet(fn, *args):
    with contextlib.redirect_stdout(io.StringIO()) as out:
        code = fn(*args)
    return code, out.getvalue()


class Measures(unittest.TestCase):
    def test_a_decaying_hit_is_ok(self):
        x = tone_hit(seconds=1.37) + hiss(seconds=1.37, level=1e-4)
        kind, _ = audio.verdict(audio.measure(x, RATE))
        self.assertEqual(kind, "OK")

    def test_a_take_of_a_round_length_is_a_hint(self):
        x = tone_hit() + hiss(level=1e-4)
        kind, _ = audio.verdict(audio.measure(x, RATE))
        self.assertEqual(kind, "ROUND?")

    def test_an_even_hiss_is_steady(self):
        kind, _ = audio.verdict(audio.measure(hiss(), RATE))
        self.assertEqual(kind, "STEADY")

    def test_almost_nothing_is_silent(self):
        kind, _ = audio.verdict(audio.measure(np.zeros(RATE // 50, np.float32), RATE))
        self.assertEqual(kind, "SILENT")

    def test_a_high_ping_is_a_whine_hint(self):
        x = tone_hit(seconds=1.3, freq=9000.0, decay=3.0)
        kind, _ = audio.verdict(audio.measure(x, RATE))
        self.assertEqual(kind, "WHINE?")

    def test_one_hit_keeps_only_the_loudest(self):
        x = tone_hit(start=0.15, level=0.4) + tone_hit(start=0.55) + tone_hit(start=0.95, level=0.4)
        x += hiss(level=1e-4)
        e, _ = audio.envelope(x, RATE)
        self.assertEqual(len(audio.onsets(e)), 3)
        cut, over_bed = audio.cut_one_hit(x, RATE)
        self.assertGreater(over_bed, 20)
        self.assertEqual(audio.measure(cut[0], RATE)["hits"], 1)
        loudest = int(np.argmax(np.abs(x)))
        self.assertLess(cut.shape[1], int(0.4 * RATE))
        self.assertLess(abs(loudest - int(0.55 * RATE)), int(0.05 * RATE))


class Batch(unittest.TestCase):
    def test_reads_lines_and_skips_comments(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "sounds.txt")
            with open(path, "w", encoding="utf-8") as f:
                f.write("# comment\n\ncoin | soft chime | 1 | one\ndoor | door creaks open\n")
            self.assertEqual(
                sfx.read_batch(path), [("coin", "soft chime", 1.0, True), ("door", "door creaks open", None, False)]
            )

    def test_the_example_list_parses(self):
        jobs = sfx.read_batch(os.path.join(os.path.dirname(HERE), "examples", "sounds.txt"))
        self.assertTrue(jobs)
        sfx.check_names([name for name, *_ in jobs])


@unittest.skipUnless(HAS_FFMPEG, "needs ffmpeg and ffprobe on PATH")
class Pipeline(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.out = os.path.join(self.dir, "out")

    def tearDown(self):
        shutil.rmtree(self.dir)

    def config(self, kind):
        path = os.path.join(self.dir, f"{kind}.json")
        command = [sys.executable, os.path.join(HERE, "fake_generator.py"), kind, "{seconds}", "{seed}", "{out}"]
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"backend": "command", "command": command, "source": "test generator", "licence": "test"}, f)
        return path

    def rows(self):
        with open(os.path.join(self.out, "manifest.tsv"), encoding="utf-8") as f:
            return [line.rstrip("\n").split("\t") for line in f][1:]

    def test_generate_writes_takes_and_logs_them(self):
        code, printed = quiet(sfx.main, ["generate", "chime", "a chime", "--takes", "2", "--out", self.out,
                                         "--config", self.config("hit")])
        self.assertEqual(code, 0)
        self.assertEqual(sorted(f for f in os.listdir(self.out) if f.endswith(".ogg")), ["chime.ogg", "chime_2.ogg"])
        rows = self.rows()
        self.assertEqual([r[0] for r in rows], ["chime.ogg", "chime_2.ogg"])
        self.assertEqual([r[5] for r in rows], ["1", "2"])
        self.assertEqual([r[6] for r in rows], ["", ""], printed)
        with open(os.path.join(self.out, "LICENCES.md"), encoding="utf-8") as f:
            self.assertEqual(f.read().count("| `chime"), 2)
        length = audio.duration(os.path.join(self.out, "chime.ogg"))
        self.assertLess(length, 1.4)  # the trailing silence was trimmed

    def test_a_hiss_is_flagged(self):
        quiet(sfx.main, ["generate", "wind", "wind", "--takes", "1", "--out", self.out, "--config", self.config("hiss")])
        flags = self.rows()[0][6]
        self.assertIn("FILLS THE WINDOW", flags)
        self.assertIn("STEADY", flags)

    def test_one_hit_cuts_the_padding_drips(self):
        quiet(sfx.main, ["generate", "drip", "a drip", "--takes", "1", "--one-hit", "--out", self.out,
                         "--config", self.config("drips")])
        self.assertEqual(self.rows()[0][6], "")
        self.assertLess(audio.duration(os.path.join(self.out, "drip.ogg")), 0.4)

    def test_never_overwrites(self):
        args = ["generate", "chime", "a chime", "--takes", "1", "--out", self.out, "--config", self.config("hit")]
        quiet(sfx.main, args)
        with self.assertRaises(SystemExit) as stop:
            quiet(sfx.main, args)
        self.assertIn("already in", str(stop.exception))

    def test_import_and_check(self):
        good, bad = os.path.join(self.dir, "Door Slam.wav"), os.path.join(self.dir, "fan.wav")
        write_wav(good, tone_hit() + hiss(level=1e-4))
        write_wav(bad, hiss())
        code, _ = quiet(sfx.main, ["import", good, bad, "--source", "recorded myself", "--licence", "my own",
                                   "--out", self.out])
        self.assertEqual(code, 0)
        rows = self.rows()
        self.assertEqual([r[0] for r in rows], ["Door_Slam.ogg", "fan.ogg"])
        self.assertEqual(rows[0][6], "")
        self.assertIn("STEADY", rows[1][6])
        code, printed = quiet(sfx.main, ["check", self.out])
        self.assertEqual(code, 1)
        self.assertIn("STEADY", printed)
        code, _ = quiet(sfx.main, ["check", self.out, "--steady", "fan"])
        self.assertEqual(code, 0)

    def test_a_config_must_name_its_licence(self):
        path = os.path.join(self.dir, "bad.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"backend": "command", "command": ["x", "{out}"], "source": "x"}, f)
        with self.assertRaises(SystemExit) as stop:
            sfx.main(["generate", "a", "b", "--out", self.out, "--config", path])
        self.assertIn("licence", str(stop.exception))
        self.assertFalse(os.path.exists(self.out))


if __name__ == "__main__":
    unittest.main()
