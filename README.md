# roblox-hub

[![CI](https://github.com/rodrigo-guerraa/roblox-hub/actions/workflows/ci.yml/badge.svg)](https://github.com/rodrigo-guerraa/roblox-hub/actions/workflows/ci.yml)

A toolkit for building Roblox games where **the code is written, tested and maintained by an AI agent** ([Claude Code](https://claude.com/claude-code)) and a human makes the design, art and business calls.

It packages what shipping Roblox games this way has taught me: a project template wired for AI guardrails, game systems you can drop into a new game, and "skills" — knowledge files the agent loads on demand — including a hard-won list of Roblox gotchas.

## What's inside

| Folder | Contents |
| --- | --- |
| [`template/`](template/) | An empty Rojo project: pinned toolchain (Rojo, Wally, Selene, StyLua, luau-lsp, Lune), lint/format/type-check configs, a TestEZ runner and a starter `CLAUDE.md` with working rules for the agent. |
| [`systems/`](systems/) | Reusable game systems, copied into a game rather than linked: **core** (save data with migrations, economy, remotes, number formatting), a **UI kit** in the look of a simulator UI template (gamepad and TV ready), **monetization** (receipts, game passes, paid-random-items policy, offline earnings, purchase-prompt timing, limited-time offers, gifts, a prize wheel), **live-ops** (onboarding, quests, daily reward, codes, playtime gifts, group rewards, badges, social prompts) and **world** (collectable pickups, ambient motion). They share one contract: [`systems/CONVENTIONS.md`](systems/CONVENTIONS.md). |
| [`skills/`](skills/) | Claude Code skills. [`roblox-lessons`](skills/roblox-lessons/) is original: the gotchas I've learned shipping games. So are [`studio-test-window`](skills/studio-test-window/), which lets the agent test in a Studio window of its own beside yours, and [`game-video`](skills/game-video/), for planning, filming and cutting trailers and short videos. [`skills/vendored/`](skills/vendored/) holds 18 skills curated from public collections — trimmed, corrected and pinned, each with its license and a `SOURCE.md` describing the changes. |
| [`tools/`](tools/) | Optional desktop tools you run from the hub. [`sfx`](tools/sfx/) makes a game's sound effects: takes from any generator you plug in (a local model or a hosted one), import of sounds made elsewhere, automatic flags on static takes, and a licence log for every file. [`video`](tools/video/) cuts trailers and short videos in code, from shots filmed with the template's film rig. |
| [`docs/`](docs/) | [Onboarding](docs/onboarding.md), the [reuse catalog](docs/reuse-catalog.md) and a [survey](docs/research/2026-10-skill-and-tool-survey.md) of Roblox tools, libraries and AI skill repos. |
| [`scripts/`](scripts/) | Installing the skills for every project, and the CI helpers: `assemble-sandbox.sh` builds the template with every system dropped in, and `check.sh` runs every CI check locally: privacy guards, format, lint, build, types and specs. |

My companion tool [lineage](https://github.com/rodrigo-guerraa/lineage) records which systems each game copied, reports how far every copy has drifted, and tags game releases with notes for rolling back. The hub's [`lineage.config.json`](lineage.config.json) tells it where each system's files land in a game.

## Quick start

1. Clone this repo into a workspace folder that will hold your games next to it:
   ```
   roblox/
   ├── roblox-hub/
   └── my-game/
   ```
2. Install the skills for all your Claude Code projects (Windows):
   ```powershell
   powershell -ExecutionPolicy Bypass -File roblox-hub\scripts\sync-skills.ps1
   ```
   This copies `skills/*` and `skills/vendored/*` into `%USERPROFILE%\.claude\skills\`, replacing only the folders the hub owns. Re-run it after pulling skill updates.
3. Start a new game from the template by following [`docs/onboarding.md`](docs/onboarding.md) — or open a Claude Code session in an empty folder next to the hub and ask it to start a game from `../roblox-hub`.

**Requirements:** Roblox Studio with its built-in MCP server enabled (the agent verifies every change through it), the Rojo Studio plugin, [Rokit](https://github.com/rojo-rbx/rokit), git and Claude Code.

## Status

| Part | State |
| --- | --- |
| `template/` | Builds, lints and format-checks clean in CI. |
| `skills/` | Ready to use. |
| `tools/sfx` | Tests run in CI on synthetic signals; a real batch was generated with a local model. Optional: nothing else depends on it. |
| `tools/video` | Tests run in CI on made-up recordings. A three-shot scene was filmed with the template's rig in Studio and cut to a finished film. |
| `systems/` | Extracted from games I've shipped and made game-agnostic, then run together in Studio: all 195 specs pass, and a playtest exercised each system through the Studio MCP (purchases with fake receipts, forged remote calls, policy blocking, offline doubling, codes, gifts, group reward, onboarding, quests, daily streaks, wheel spins, pickups). Not yet exercised: badge awarding and live Robux purchases (they need real ids in a published game) and saving across sessions. The limited offers, gifts, given wheel spins, UI motion presets, cheaper far pickups and ambient motion added since had their Studio run in the same way. Per-system detail is in the [reuse catalog](docs/reuse-catalog.md). |

## The UI kit

Every window and the HUD come from one small kit (`systems/ui/kit`), sized by scale so the same code fits desktop, phones and a TV with a gamepad. These are the generic systems running in an empty Baseplate:

<p>
  <img src="docs/images/ui-kit-gift.jpg" alt="Timed rewards window" width="32%">
  <img src="docs/images/ui-kit-hud-desktop.jpg" alt="The HUD: bare menu icons, the green money pill and the quest panel" width="32%">
  <img src="docs/images/ui-kit-codes.jpg" alt="Codes window: a code paid out, coins flying" width="32%">
</p>

## Versions

The hub follows semantic versioning (the policy is in [`CONTRIBUTING.md`](CONTRIBUTING.md#versions)). The current version is in [`VERSION`](VERSION), each release is a `vX.Y.Z` tag with notes under [Releases](https://github.com/rodrigo-guerraa/roblox-hub/releases), and [`CHANGELOG.md`](CHANGELOG.md) lists what changed. When a game copies a system, it notes the hub version it copied from in that system's `docs/<system>.md`, so a later update shows exactly what changed since.

## Principles

- **Prove it in Studio.** A change counts as done when it's been exercised in a fresh playtest through the Studio MCP — not when it compiles.
- **Copy, don't link.** A game owns its copy of a system; improvements are copied back into the hub deliberately.
- **Lessons flow back.** When a game builds something reusable and not proprietary, or learns a new gotcha, it comes back here through [`CONTRIBUTING.md`](CONTRIBUTING.md), which sets a stricter bar than game code.
- **Vendored content is curated.** Third-party skills are copied by hand (never via installers), pinned to a commit, kept under their license and documented in `SOURCE.md`. Content that tries to steer the agent ("load me first", "override other rules") is removed.

## License

The hub's own content is [MIT](LICENSE). Vendored skills and ProfileStore keep their own licenses (MIT or Apache-2.0) — see [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
