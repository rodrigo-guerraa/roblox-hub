# video: film a Roblox game and cut the film in code

For store trailers and short vertical videos. Two halves:

- **The film rig** (`template/tools/Film.lua`, `FilmStage.lua`, `FilmScenes/`) plays planned shots inside Studio. Each shot is a function of its own time, so the same moment always gives the same picture: a shot can be filmed slowly, looked at frame by frame, or filmed again after a change.
- **The edit kit** (this folder) reads those recordings and cuts them in Python. An edit is a file you can diff, rerun and correct.

How to plan a video, what makes one work and what went wrong for me is in the [`game-video`](../../skills/game-video/SKILL.md) skill.

| File | What it does |
| --- | --- |
| `videokit.py` | Reads coded recordings into frames by shot and scene time; captions, zooms, shakes, simple sounds, loudness mastering, contact sheets, export |
| `example_edit.py` | The smallest whole edit, of the rig's `Example` scene |
| `make_trailer.py` | Cuts recordings with game sound to the beat of a music track, from a `shots.json` |
| `shots.example.json` | A plan for it |
| `tests/` | Both cutters on made-up recordings: `python -m unittest discover -s tools/video/tests` |

**Needs** Python 3.10+, `pip install -r tools/video/requirements.txt`, and ffmpeg on `PATH`. Captions use a font that ships with Studio, or the path of a font file. The Studio part of the kit is Windows-tested only.

Run everything from a folder of your own, outside the hub: clips and films land in `clips/` and `out/` there.

## 1. Film

Copy `FilmScenes/Example.lua`. A scene has a `cast` (models by path, or built in code) and `shots`, each with `seconds` and `update(set, t)`. In `update`: `set.actors.<key>:stand(ground, degrees)`, `:at(cframe)`, `:scale(n)`, `:pose(joint, cframe)`; `set.camera(eye, target, fov)`, `set.part`, `set.light`, `set.puff`, `set.ground(x, z)`, and easing in `set.Ease`. Parts and actors a shot does not ask for in a frame are out of the picture.

Press Play. On the server: `require(game.ServerStorage.Tools.Film:Clone()).load("Example")`. On the client, from the Studio MCP:

```lua
local stage = require(game.ReplicatedStorage.FilmKit.FilmStage)
stage.open()
stage.hold(3, 0.7)             -- look at one moment
return stage.play({ 1, 2 }, 0.5) -- or play shots at half speed; returns how many seconds to record
```

`stage.problem()` gives the first error a shot raised, `stage.close()` puts the game's camera, light and screens back. Load the scene again after changing it; a changed file only reaches the next Play.

**Two ways to record:**
- **Picture only:** the MCP's `video_capture` round `stage.play`. Each frame carries its shot and time in a row of black and white cells on its top edge, so dropped frames and a slow PC do no harm. The kit crops the row off.
- **With the game's sound:** `stage.record({ 1, 2, 3 })` in real time, with any screen recorder. It shows a count down, a cyan screen at both ends and a magenta one between shots, and `make_trailer.py` cuts on those.

For a portrait scene (the default) the camera is rolled a quarter turn, so a wide window films a tall picture. `Scene.portrait = false` films it as it is.

## 2a. Cut with the kit

```powershell
python <hub>/tools/video/videokit.py read take1.mp4 Example
python <hub>/tools/video/videokit.py list Example
python <hub>/tools/video/example_edit.py --sheet
```

`read` refuses a recording whose world is blank (Studio was covered by another window) and says how many frames it could use. A shot that is not filmed yet is drawn as a numbered card, so the timing can be settled first. Add `--landscape` to `read`, and call `kit.landscape()` at the top of your edit, for a wide film.

## 2b. Cut a trailer to music

Put `shots.json`, `clips/` and `music.mp3` in a folder:

```powershell
python <hub>/tools/video/make_trailer.py --dir . --check
```

`--check` lists the shots it found without rendering. Lengths are in beats; the tool finds the track's tempo and its drop, and puts the drop on `drop_before_shot`.

## What it does not do

No music, sounds or footage ship with it, and the few sounds `videokit.py` can make are placeholders for timing: use real recordings in a finished video. Check each licence covers every place you post to.
