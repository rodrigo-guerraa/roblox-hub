# docs/

The details `CLAUDE.md` points to. `CLAUDE.md` stays short (rules, contracts, where things are); everything a session only needs for one area lives here, one file per system, and is read when that area is worked on.

| File | What it holds |
| --- | --- |
| `look.md` | The agreed look and feel: references, palette, fonts, mood, the approved vertical-slice screenshots. Written and approved **before** any area is built at scale. |
| `decisions.md` | Every decision the maintainer made (or an unattended session made on its own), dated, with how to undo it. |
| `<system>.md` | One per system as it lands: for a system copied from the hub, the hub version it came from (first line); what it does, its remotes, saved fields, config, contracts other code relies on. Ends with **Verified** (what, how, numbers) and **Not verified** (and why) lists. |
| `testing.md` | How to test in Studio: starting a test, the dev commands, camera and input tricks, and every testing gotcha found. A new session reads it before its first Play. |
| `release.md` | The release checklist, the publish log (date, commit hash, what changed) and the rollback notes. |

Rules:
- When a fact changes (an id, a price, a rule, a layout), update the doc that states it in the same commit. A stale doc is a bug.
- Before each release, read `CLAUDE.md` and these files for anything out of date and fix it.
