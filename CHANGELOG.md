# Changelog

Every release of the hub, newest first. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [semantic versioning](https://semver.org/) as described in [`CONTRIBUTING.md`](CONTRIBUTING.md#versions). The current version is in [`VERSION`](VERSION).

## [Unreleased]

### Changed

- **`studio-test-window`**: its script has now had full runs beside an open game, and the steps set a lighting technology so Studio's migration notice does not appear.
- READMEs record more Studio results: the wheel's quest and streak spins, `Motion`'s counts and reduced motion, and ambient life on Terrain (its leaves need Terrain below them).

## [0.3.0] - 2026-12-29

### Added

- **Specs run without Studio.** `template/scripts/specs.luau` runs the specs of the pure modules under Lune in about a second (`lune run scripts/specs.luau`, or with names for a few). `scripts/check.sh` and CI now run it, in games and in the hub, so both need `lune` on `PATH` (it was already pinned). A game made from an earlier template can copy `scripts/specs.luau`, `scripts/check.sh` and `scripts/install-tools.sh`.
- **`monetization/limited-offers`**, a new system: a starter pack in a new player's first hour and packs that open at a milestone, on sale for a window of time played that the server counts. New saved field: `limitedOffers`.
- **The prize wheel gives free spins**: for active play, a full set of hourly quests and the daily streak, within budgets you set (all off by default), and from your own server code with `PrizeWheelAPI.GiveSpins`. A game updating the wheel adds `wheelFree = {}` to its `DataTemplate`, copies `FreeSpins.lua` and takes the `FREE_SPINS`, `PLAY_*_ATTRIBUTE` and `REMOTE_NOTICE` settings into its `PrizeWheelConfig`.
- **Hooks for other systems:** `QuestAPI.OnHourlyDone`, `DailyRewardAPI.OnClaim`, and `OffersAPI.Claim`, which lets another sales card take a turn under the purchase prompts' limits.
- **`Motion` in the UI kit**: pulse, nudge, flash, count-up, deal-in and shine, all still when the player has reduced motion on.
- **`monetization/gifts`**, a new system: gifts bought with Robux for another player, delivered to their save even if they left. New saved fields: `giftPending`, `giftsOut`, `giftsIn`, and `givenPasses` for gifted passes (`GamepassAPI.Give`).
- **`world/ambient-life`**, a new system: wind, birds, leaves, blown sand and fireflies round each player's camera.
- **`tools/video`** and the template's film rig (`tools/Film.lua`, `FilmStage.lua`, `FilmScenes/`): film planned shots in Studio and cut trailers and short videos in Python. Its tests run in CI.
- **`studio-test-window`**, a new skill with a script: the agent opens, guards and closes a Studio window of its own on a local place, so tests no longer wait for yours.
- **`game-video`**, a new skill: how to plan, film, cut and check a trailer or a short video.
- **`DataServiceAPI`**: `ConfirmPurchase`, `SendMessage` and `OnMessage`, and a Studio-only `NewPlayer` attribute on Workspace for playing with an empty save that is not kept.
- **Lessons:** confirming receipts after the save, gifts, NaN and other hostile input, late-streaming characters. Also a new `performance.md` (profiling, what costs the most, streaming), and entries on testing without Studio, one damage path, limited-time offers and merging decision logs.

### Changed

- **`world/pickups`**: items at rest that are far away or behind the camera move every fourth frame. A game updating it adds `IDLE` to its `PickupConfig` (`every = 1` keeps the old behaviour).

### Fixed

- **A receipt is confirmed only once its grant is saved.** Roblox never resends a confirmed receipt, so a purchase could be lost if the server died before the next save. A game updating takes `PurchaseSave.lua`, `DataService.server.lua`, `DataConfig.LOAD_SECONDS` and `ReceiptService.server.lua` together.
- **`core/data`**: loading stops after 90 seconds instead of trying for ever, and a player who left while loading no longer starts their next visit marked as failed.
- **`monetization/gamepasses`**: a client raising the purchase-finished signal over and over no longer starts a lookup each time.
- **The template's type check now loads the Roblox API types.** The command in `template/CLAUDE.md` ran `luau-lsp analyze` without them, so it reported every Roblox global (`Instance`, `workspace`, `game`) as unknown and no real type error ever showed. The new `template/scripts/typecheck.sh` downloads the types once into `.luau-lsp/` (gitignored) and checks `src/` and `tools/`. `scripts/check.sh` and CI now run it, in games and in the hub. A game made from an earlier template can copy `scripts/typecheck.sh`, `scripts/check.sh`, `scripts/install-tools.sh` and the `.luau-lsp/` line of `.gitignore`.
- `tools/LayoutCheck.lua`: its window list is now typed as frames, which the strict type check had flagged.

## [0.2.0] - 2026-12-13

### Added

- **`tools/sfx`**, an optional tool for making a game's sound effects. `generate` asks any generator for several takes of each sound: the `command` backend runs any program you name (a hosted service's API script, another model), and the `stable-audio` backend runs a stable-audio-tools model such as Stable Audio 3 Small SFX on your own GPU. `import` brings in sounds made anywhere else. Both trim and level each sound to Ogg, can keep only the loudest hit of a click or chime, flag likely static (`FILLS THE WINDOW`, `STEADY`, `WHINE?`, `NOISE BED`, `SEVERAL HITS`, `SILENT`), and log every file with its source and licence in `manifest.tsv` and `LICENCES.md`. `check` measures any sound files. Nothing else in the hub depends on it, and no model is bundled or downloaded for you; its tests run in a separate CI job.
- **`lineage.config.json`**, at the hub's root and in `template/`: settings for [lineage](https://github.com/rodrigo-guerraa/lineage), a separate command-line tool I built that records which systems a game copied, reports how far each copy has drifted, and tags game releases. The root file says where each system's files land in a game and that new games start from `template/` (`lineage init`); the template's says what a game's release notes watch (the save version and Roblox ids).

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

[Unreleased]: https://github.com/rodrigo-guerraa/roblox-hub/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/rodrigo-guerraa/roblox-hub/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/rodrigo-guerraa/roblox-hub/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/rodrigo-guerraa/roblox-hub/releases/tag/v0.1.0
