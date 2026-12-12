# Game template

An empty Roblox game wired for AI-driven development: Rojo, Wally, Selene, StyLua, luau-lsp, Lune and TestEZ, plus a starter `CLAUDE.md`.

## Start a new game

1. Copy this folder next to the hub (e.g. `<workspace>/my-new-game`, with the hub at `<workspace>/roblox-hub`) and `git init` it.
2. `rokit install` (first time on a machine: install Rokit itself from https://github.com/rojo-rbx/rokit).
3. `wally install`.
4. Fill in the top of `CLAUDE.md` (name, audience, core loop, monetization) and change `name` in `default.project.json` and `wally.toml`.
5. Open a new place in Roblox Studio, enable the Studio MCP (Assistant settings) and "Enable Studio Access to API Services", connect the Rojo plugin, then run `rojo serve`.
6. Ask Claude to set the place up: it checks the console, runs the sample spec, and confirms the pipeline works.
7. Copy in the hub systems the game needs (see `../roblox-hub/docs/reuse-catalog.md`), noting the hub version (`../roblox-hub/VERSION`) in each system's `docs/<system>.md`.
8. Use the dev tools from the Studio MCP during Play: `game.ServerStorage.DevCommand:Invoke("RunSpecs")`, `TestBegin` / `TestEnd` around any test that changes the save (list the fields in `DevTools.TEST_FIELDS`), and `tools/WalkTest.lua` to walk the character without key presses. Add the game's own commands to `tools/DevTools.lua`.
9. Check every screen at the current size with `tools/LayoutCheck.lua` (how to call it from the Studio MCP is at the top of the file); switch the device emulator and sweep again before each publish.
10. After each publish, record it with `lineage release` ([lineage](https://github.com/rodrigo-guerraa/lineage)): it tags the published commit with the next version and drafts notes on what a rollback needs to know. `lineage.config.json` says what it watches: the save version and the Roblox ids.
