# Changelog

Every release of the hub, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [semantic versioning](https://semver.org/) as described in [`CONTRIBUTING.md`](CONTRIBUTING.md#versions). The current version is in [`VERSION`](VERSION).

## [Unreleased]

### Added

- **lineage** (`tools/lineage/`), the start of a command-line tool that will record which hub files each game copied and report how far each copy has drifted. This first piece signs in to GitHub the way the GitHub CLI does and has one command, `lineage whoami`. Its design is in [`docs/design/lineage.md`](docs/design/lineage.md).
- **`lineage.config.json`** at the hub's root: tells lineage that each `systems/<area>/<system>` folder is one unit, where its files land in a game (following `systems/CONVENTIONS.md`), and which files games are meant to edit. lineage can now record what a game copied (`lineage.json`) and sort every copied file into current, behind, edited, configured, diverged, removed, retired or added; reading real repositories comes next.
- **`lineage adopt` and `lineage status`**: `adopt` works out, from the hub's history, which version of each system a game copied, even when the game has edited it since, and writes the record. `status` then reports every copied file as current, behind, edited, configured, diverged, removed, retired or added. Both read repositories through the GitHub API or from a local clone.
- **`lineage release`**, and a `lineage.config.json` in `template/`: after a publish, `release` proposes the game's next version (major when the save version changed, minor when files were added, patch otherwise), writes notes that lead with what a rollback needs to know, and after asking creates the tag and a draft release.

## [0.1.0] - 2026-12-12

The first versioned release: the hub as it stands after the games I've shipped with it. Everything below is new in the sense that nothing before it had a version.

### Added

- **Game template** (`template/`): an empty Rojo project with the toolchain pinned in `rokit.toml` (Rojo, Wally, Selene, StyLua, luau-lsp, Lune), lint, format and type-check configs, a TestEZ runner, a CI workflow running `scripts/check.sh`, a starter `CLAUDE.md` with working rules for the agent, `docs/` stubs for the look, decisions and per-system notes, and Studio-only dev tools: `DevTools` (run the specs, snapshot and restore the save around a test, read the save, act as a gamepad), `WalkTest` (walk the character without key presses) and `LayoutCheck` (audit every screen for small or clipped text, small targets and overlap with phone controls, across emulator sizes and at TV text sizes).
- **Core systems** (`systems/core/`): `remotes` (systems create their own RemoteEvents), `format` (short money and rate numbers), `data` (ProfileStore session locking, step-by-step save migrations that never wipe a save, purchase-id dedupe, a `PlayerLoaded` signal) and `economy` (a default currency API, mirrored to Player attributes for the UI).
- **UI kit** (`systems/ui/kit/`): one scale-based look for windows, buttons, shop cards, rows, switches and a HUD dock that avoids phone controls; one window at a time, toasts, flying coins and confetti, licensed library sounds, music with a Settings window, a loading screen and full gamepad and TV support (focus, button glyphs, title-safe edges).
- **Monetization systems** (`systems/monetization/`): a single receipt handler with dedupe, game passes with safe ownership lookups and bundles, purchase-prompt timing with limits, a prize wheel whose shown odds come from the roll itself, paid-random-item policy checks and odds disclosure, and offline earnings with a doubling ladder.
- **Live-ops systems** (`systems/liveops/`): onboarding steps, quick and hourly quests, a daily streak reward, promo codes, playtime gifts, group rewards, a badge engine and social prompts.
- **World system** (`systems/world/pickups`): many collectable pickups on a spatial grid with compact replication, swept collection, a pooled renderer and fields that keep themselves stocked.
- **The systems' shared contract** (`systems/CONVENTIONS.md`): folder layout, settings files with ids at `0`, the core APIs, code rules and what each system's README covers.
- **Skills** (`skills/`): `roblox-lessons`, my own list of Roblox gotchas learned shipping games (UI, Studio MCP, saving, monetization, Open Cloud, animation and rigs, characters and movement, assets, world building, economy, AI workflow), and 18 vendored skills curated from public collections, each pinned to a commit with its license and a `SOURCE.md` of changes.
- **Tooling** (`scripts/`): `sync-skills.ps1` installs the skills for every Claude Code project, `assemble-sandbox.sh` builds the template with every system installed, and `check.sh` runs the privacy guards, format check, lint and build that CI runs.
- **Docs**: onboarding for a new game, a reuse catalog with an honest status per system, a survey of Roblox tools, libraries and skill repos, and contribution rules for bringing work back from games.

[Unreleased]: https://github.com/rodrigo-guerraa/roblox-hub/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/rodrigo-guerraa/roblox-hub/releases/tag/v0.1.0
