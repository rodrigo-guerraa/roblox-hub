# sfx: sound effects for a game

A command-line tool for making a game's sound effects. It doesn't depend on any particular generator:

- **`generate`** asks a sound generator for several takes of each sound. The generator can be a model on your machine, a hosted service, or anything else you can call with a prompt.
- **`import`** brings in sounds made anywhere else: recorded, bought, from a free library or from a website's generator.
- **`check`** flags takes that are silent, static or whining, by measuring them, so you only listen to the ones worth hearing.

`generate` and `import` trim each sound, set its peak to -1 dB and save it as Ogg Vorbis, which Roblox accepts as an upload. Every file gets a row in a `manifest.tsv` and a `LICENCES.md` next to it, so you can always show where a sound came from and under which terms.

It is **optional**. Nothing in the template, the systems or `scripts/check.sh` needs it, and nothing is installed or downloaded until you set it up yourself.

## Setup

**The tool itself:** Python 3.10 or newer, `pip install -r requirements.txt` (numpy), and [ffmpeg](https://ffmpeg.org/download.html) on `PATH`. That is enough for `import`, `check`, and `generate` with the `command` backend.

**A generator**, only if you want `generate`: copy one of the [`examples/`](examples/) configs into your game's folder as `sfx.config.json` and fill it in. Every config names a `source` and a `licence`, which are written next to each take.

### Generators

| `backend` | What it runs | Config |
| --- | --- | --- |
| `command` | Any program, once per take: a script calling a hosted service's API, another local model, a synthesizer. It gets the prompt, length and seed and writes an audio file. | `command`: the program and its arguments as a list, with `{prompt}`, `{seconds}`, `{seed}` and `{out}` (the file to write, WAV unless `extension` says otherwise). Arguments are passed without a shell. |
| `stable-audio` | A model for Stability AI's [stable-audio-tools](https://github.com/Stability-AI/stable-audio-tools), on your own GPU. | `model`: the folder with `model_config.json` and the weights. Optional `steps`, `cfg_scale`, `sampler`, `device`, `half`. |

**Setting up `stable-audio`** with Stable Audio 3 Small SFX, the model I use (about 3.5 GB):

1. Make a Python 3.10 environment, install the CUDA builds of `torch` and `torchaudio`, then `pip install -r requirements-stable-audio.txt`.
2. Accept the licence on the [model's Hugging Face page](https://huggingface.co/stabilityai/stable-audio-3-small-sfx) while signed in, and run `hf auth login` once.
3. Download the model into a folder outside your repositories, for example `hf download stabilityai/stable-audio-3-small-sfx --local-dir ~/models/stable-audio-3-small-sfx`, and point `model` at it. All your games can share that one copy.
4. Run `sfx.py` with that environment's Python. Set `HF_HUB_OFFLINE=1` to make sure nothing is fetched at run time.

On a 6 GB NVIDIA GPU (a GTX 1660 Ti) the model takes a few minutes to load, then about 3 seconds a take, so put all of a session's sounds in one `--batch` run. It runs on a CPU too, slowly. Other stable-audio-tools models should load the same way, but need their own `steps`, `cfg_scale` and `sampler` from their model card. The defaults are Stable Audio 3 Small SFX's.

**Its licence**, the Stability AI Community License, lets you use the sounds commercially while your yearly revenue is under US$1M. Check the current terms on the model page; the tool only records what your config says.

## Use

Run it from your game's folder, so takes land in `assets/sfx/<today>/`:

```
python <hub>/tools/sfx/sfx.py generate coin_pickup "single soft bell chime, clean and warm, short decay" --seconds 1 --one-hit
python <hub>/tools/sfx/sfx.py generate --batch sounds.txt
python <hub>/tools/sfx/sfx.py import ~/Downloads/door.wav --source "recorded myself" --licence "my own"
python <hub>/tools/sfx/sfx.py check assets/sfx
```

- `generate` makes 4 takes per sound by default (`--takes`), named `coin_pickup.ogg`, `coin_pickup_2.ogg` and so on, each with the next seed. A batch file has one sound per line, `name | prompt | seconds | one`; [`examples/sounds.txt`](examples/sounds.txt) shows the format.
- `--one-hit` (or `one` in a batch line) keeps only the loudest hit, for a click, tick, plop, snap or chime. Leave it off for anything with several parts, such as a run, a rattle or a crowd.
- Nothing is ever overwritten. Name a sound again with another name, or pass another `--out`.

Then listen, pick, and upload your picks to Roblox (Creator Hub or Studio's Asset Manager). An upload belongs to the account or group that uploads it: upload to the group that owns the game, or grant the experience access to it, or it may play silent in a live server.

### Flags

Printed after each take and kept in `manifest.tsv`. A flagged take is usually bad; generate more seeds rather than fix it.

| Flag | Meaning |
| --- | --- |
| `FILLS THE WINDOW` | The take lasts the whole length asked for: it never ended. Almost always static, a hiss or a rumble, even with a clear hit in it. |
| `STEADY` | An even sound that never dies away. Static, unless it is meant to be steady (a hum, an engine, wind). |
| `WHINE?` | Nearly all energy above 3 kHz in a few narrow peaks: static, unless it is a whistle, beep or bell. |
| `NOISE BED` | One hit: the hit is under 20 dB over a hiss behind it. |
| `SEVERAL HITS` | One hit: still more than one hit after the cut. Drop `one` if the sound really has several. |
| `SILENT` | Nothing left after trimming. |

`check` reports the same measures for any files and exits with 1 on `SILENT` or `STEADY`, unless the name is listed in `--steady`. It also prints `ROUND?` for a sound lasting a round half second, as a take that filled its window often does.

### Prompts

What worked with Stable Audio 3 Small SFX, over a few hundred takes judged by ear:

- **Plain and physical:** one sound, its source and how it is heard. "single wooden click, close, dry", "old refrigerator door opening with a suction pop", "one footstep on dry grass, close".
- **Clean tones:** name one instrument and "short decay" ("single glockenspiel note, clean, short decay"). Words like "magical", "sparkle" and "whoosh" pull in hiss.
- **Ask for 1-2 seconds, four takes.** Longer windows give far more static: in one run every take at 2.5 s came out as static, and none at 1-2 s.
- **Drop flagged takes** instead of fixing them, and listen to the rest before picking.

## Tests

```
python -m unittest discover -s tools/sfx/tests -v
```

They run on synthetic signals and a stand-in generator, never a model, and CI runs them on every push.
