# <Game Name> — Claude Code Project Guide

## Project Summary

<One paragraph: what the game is, who it's for (audience/age), the core loop, and how it makes money. Fill this in on day one; update it when the design changes.>

---

## Team conventions (defaults — edit for your project)

- Claude Code writes, tests and commits the code.
- The maintainer makes the design, art, pricing and publishing decisions, tests feel on real devices, and does all git pushes.

---

## Day one (before the first feature)

1. **Backup and CI.** A private GitHub remote exists and is pushed; `.github/workflows/ci.yml` runs `scripts/check.sh` on every push. No remote = no backup: ask the maintainer for one before building anything.
2. **The look is locked.** `docs/look.md` is filled in with the maintainer (references, palette, fonts, mood, audio), then one polished vertical slice (one play area, a lobby corner, the HUD, one menu) is approved there before any area is built at scale.
3. **Money rules agreed.** Whether paid items may give gameplay advantages is written in `docs/decisions.md`. If a later request contradicts it (or any rule here), say so in the same reply, before building.
4. **Dev tools first.** `tools/` gets a Studio-only toolkit (start a match, grant items, fake a receipt, read a save, check the layout at several screen sizes) before the features that need it, so every test is one call, not a hand-written script. Start from `tools/DevTools.lua` (served as `ServerStorage.DevCommand`) and `tools/WalkTest.lua`.

---

## Shared Hub

This game was started from the `roblox-hub` folder that sits next to it (`../roblox-hub`). Before building a system, check the hub:

- `roblox-hub/skills/` — Roblox skills (installed user-wide). **`roblox-lessons` is required reading**: it holds the gotchas earlier games paid for.
- `roblox-hub/systems/` — proven game systems (saving, UI kit, monetization, live-ops) to copy in rather than rewrite.
- `roblox-hub/docs/` — onboarding and the reuse catalog.

When copying a system in, note the hub version it came from (`roblox-hub/VERSION`, e.g. `0.1.0`) at the top of its `docs/<system>.md`. To update it later, read the hub's `CHANGELOG.md` from that version on.

### Sharing back to the hub

The hub is public and every new game starts from it. When something built here is reusable and not proprietary, it goes back to the hub too:

- **Qualifies:** systems most games need (saving, economy hooks, monetization plumbing, live-ops, UI components, tooling), template improvements, and new Roblox gotchas (→ `roblox-lessons`).
- **Stays here:** the core loop, content, art, map, names and branding, economy numbers and prices, and anything carrying this game's ids.
- **When:** once a feature is finished and verified here, say in one line whether it qualifies. Port it after the maintainer agrees, as separate work.
- **How:** follow `../roblox-hub/CONTRIBUTING.md`. The hub's bar is stricter than this game's: generic config, specs, Studio verification in the hub's sandbox, docs, `scripts/check.sh` green and clean commits. Push to the hub only with the maintainer's go-ahead.

---

## Folder Structure & Rojo Mapping

```
game/
├── src/
│   ├── server/   → ServerScriptService   (Scripts, server only)
│   ├── client/   → StarterPlayerScripts  (LocalScripts)
│   └── shared/   → ReplicatedStorage     (ModuleScripts used by both)
├── tests/        → ReplicatedStorage.Tests (TestEZ specs)
├── tools/        → ServerStorage.Tools    (Studio-only tooling, e.g. a map builder)
├── DevPackages/  → ReplicatedStorage.DevPackages (`wally install`)
└── default.project.json
```

Art made in Studio (models, meshes, imported assets) lives in the place file, in folders Rojo declares with `$ignoreUnknownInstances` (e.g. `ReplicatedStorage.Models`). **Save the place after changing them.**

| Suffix | Roblox type | Where |
| --- | --- | --- |
| `.server.lua` | Script | `src/server/` |
| `.client.lua` | LocalScript | `src/client/` |
| `.lua` | ModuleScript | `src/shared/` or nested |
| `.spec.lua` | TestEZ spec | `tests/` |

---

## Toolchain

`rokit install` installs the pinned tools (`rokit.toml`): Rojo, Wally, Selene, StyLua, luau-lsp, Lune. Then `wally install`.

Checks to run after every change (the AI's guardrails):

- `selene src/ tests/ tools/` — must be 0 errors, 0 warnings
- `stylua --check src/ tests/ tools/` — formatting
- `bash scripts/typecheck.sh` — type errors in `src/` and `tools/`, checked against the Roblox API types (downloaded once into `.luau-lsp/`; `--refresh` fetches the latest). A plain `luau-lsp analyze` loads no Roblox types and reports every Roblox global as unknown.
- `lune run scripts/specs.luau` — the specs of the pure modules, without Studio, in about a second; add names to run a few (see Testing)
- `bash scripts/check.sh` runs all of these, as CI does

New modules should start with `--!strict` when practical; the project default is non-strict.

---

## Testing

Specs live in `tests/` as `<Module>.spec.lua`; only pure-Lua shared modules get specs. `TestRunner` (server, Studio-only) runs them when `ReplicatedStorage.Tests` has the attribute `RunTests = true`: set it in Edit, press Play, read the console, then set it back to `false`.

`scripts/specs.luau` runs the same files under Lune with a small stand-in for TestEZ and the engine: no signals, no frames, and a `Random` that is seeded but does not give Roblox's numbers. A spec that needs the engine goes in its `ENGINE_ONLY` list, and the last line names what was skipped. Studio (`game.ServerStorage.DevCommand:Invoke("RunSpecs")` in Play) is the full run.

TestEZ is archived upstream but works; jest-lua is Roblox's successor if the project migrates.

---

## Rules for Claude

1. **Shared data lives in `src/shared/` ModuleScripts.** Never duplicate a table or utility across files.
2. **No comments** unless the WHY is genuinely non-obvious (a Roblox quirk, a subtle invariant, a workaround). One short line max. No block comments or file headers.
3. **No external production dependencies** beyond the reviewed, vendored ones (e.g. ProfileStore). TestEZ is a dev dependency only.
4. **Validate every client → server request on the server.** Player exists and data is loaded; every argument has the right type and is a valid key; the player can afford and is eligible. Bad requests are silently rejected. ProximityPrompts, Touched and ClickDetectors are client input too.
5. **Server authority is strict.** Currency, inventory and progression change only on the server; clients display what the server sends.
6. **`shared.X = T` publishes before any yield and with all methods attached.** Server scripts run concurrently; consumers read `shared.X` the instant it lands.
7. **Verification trust order:** (a) the original error is gone after a fresh Play, (b) runtime state observed through the Studio MCP, (c) specs, (d) `selene`. Never treat `shared.*` read from MCP `execute_luau` as truth — that runs in a sandboxed plugin context.
8. **Verify in Studio through the Roblox Studio MCP, end to end.** Start/stop Play, read the console, inspect server and client state, fire remotes (including forged payloads, which must be rejected), trigger prompts, and screenshot anything visual. Prove every observable behaviour the change adds; if something can't be exercised in Studio, say so and why. Remove temporary instances afterwards. Never put diagnostic prints in production scripts or hand the maintainer Command Bar snippets.
9. **When a fix produces a new error of similar shape, re-derive — don't patch.** Re-read the affected file end to end and fix the ordering once.
10. **Imported assets never contain scripts** (third-party models with scripts can be malware). Any exception is approved by the maintainer and reviewed first.
11. **Real money and publishing are the maintainer's call.** Creating products, changing prices, publishing or changing visibility need an explicit go-ahead.

## How Claude Should Work

- State in one sentence what you're about to change and where, then do it.
- Read only the files the task needs; never re-read a file already in context.
- Implement the change, verify it, then stop. No unrequested refactors or features.
- If the task is ambiguous, ask one clarifying question.
- Commit when a change is verified; the maintainer pushes (push after every merge once a remote exists).
- **Load the skills for the area before working on it**, and name them in every brief to another session: `roblox-lessons` always; `game-ui-ux` for any GUI; `level-design` for the world, lobby or obby; `audio-design` for music and sound; `game-feel` for effects; `studio-test-window` to test in a Studio window of your own; `game-video` for trailers and short videos; `roblox-monetization` + `roblox-security-economy` for anything sold or granted; `roblox-data` / `save-systems` for saves; `roblox-studio-mcp` for Studio testing; `roblox-publish-checklist` + `roblox-release-operations` before any publish.
- **Test cadence:** after every merge, lint + specs + one full match in Studio; after any change to match code, a two-client Test session; before every publish, the screen-size check (phone, tablet, 1366x768, 1920x1080, wide) and the checklist skill.
- **Keep this file short:** rules, contracts and pointers only, ideally under 10 KB. Each system's details go in `docs/<system>.md` (see `docs/README.md`); update the doc that states a fact in the same commit that changes it.

---

## <Game-specific sections — keep them short; details go in docs/>

- Game loop
- Systems (one paragraph each)
- Saved data fields and `DATA_VERSION`
- RemoteEvents (name, direction, payload, validation)
- Gamepasses & developer products (ids, prices, effects)
- World (how it's built, named objects other code relies on)
- Rojo port (messages asking the maintainer to test start with it) and where the Studio test recipes are (`docs/testing.md`)
