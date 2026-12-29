# Onboarding — starting a new Roblox game with AI

Default split of work: **the AI (Claude Code) writes, tests and commits all code.** You decide design, art, prices and publishing, make images and models, test on real devices, and push commits.

## 0. One-time machine setup
- Roblox Studio, VS Code with the Rojo extension, git.
- Rokit (https://github.com/rojo-rbx/rokit) — installs every other tool per project.
- In Studio: Assistant settings → enable the **Studio MCP server**; Rojo plugin installed.
- A workspace folder that holds the hub and every game side by side, e.g. `roblox/roblox-hub`, `roblox/my-game`.
- Hub skills installed for every project: `powershell -ExecutionPolicy Bypass -File roblox-hub\scripts\sync-skills.ps1` (re-run when the hub's skills change).

## 1. Create the project (you + AI)
1. Copy `roblox-hub/template/` to a new folder next to the hub (`<workspace>/<game-name>`); `git init`.
2. `rokit install`, then `wally install`.
3. Rename the game in `default.project.json` and `wally.toml`.
4. Fill in the top of `CLAUDE.md`: what the game is, the audience (age!), core loop, how it makes money.
5. New place in Studio → Game Settings → Security → **Enable Studio Access to API Services**; Rojo plugin → Connect; `rojo serve` in the project.
6. Ask Claude to verify the pipeline: fresh Play, clean console, sample spec passes.
7. **Back it up on day one:** create a private GitHub repo, add it as `origin` and push. The template's `.github/workflows/ci.yml` then runs `scripts/check.sh` on every push.
8. **Lock the look before building:** fill in `docs/look.md` together (reference images, palette, fonts, mood, music you've listened to), then approve one polished vertical slice before anything is built at scale.

## 2. Pull in hub systems (AI)
Start from `docs/reuse-catalog.md`. Typical simulator: core (remotes, format, data, economy) → UI kit → monetization (receipts, gamepasses, paid-random-items, offline earnings, offer prompts, prize wheel) → live-ops (onboarding first, then quests, daily reward, codes, playtime gifts, group rewards, badges, social prompts); `world/pickups` if the game has collectables. Each system's README has the exact files, saved fields and config. Document each one in the game's `CLAUDE.md` as it lands, and note the hub version it was copied from (the hub's `VERSION` file) at the top of its `docs/<system>.md`; the hub's `CHANGELOG.md` then shows what changed since.

## 3. Build the game (AI, you review in Studio)
- One vertical slice at a time, each verified in Studio through the MCP (skill: `roblox-to-issues`). Each system's doc ends with what was verified and what wasn't; the not-verified lists become your test list for real devices, alts and live servers.
- Studio test recipes and every testing gotcha go in `docs/testing.md`, so a new session doesn't rediscover them.
- Every session loads the skills for its area first (the template's CLAUDE.md lists which); briefs to other sessions name them.
- Parallel sessions: two or three at most, each in its own worktree and Rojo port, merged into the default branch after every finished step (in your one Studio window each test is a reconnect; with memory to spare, a session can open its own with the `studio-test-window` skill).
- Worlds come from a builder script in `tools/` that's re-run, not hand-placed objects.
- Art: you import models/meshes; anything with a script is rejected (skill: `roblox-creator-store-security-audit`). Studio-made art lives in the place file — **save the place**.
- Read `roblox-lessons` before UI, saving, monetization or publishing work.

## 4. Things only you can do
- Create the group / decide group-owned vs personal; make an **Open Cloud API key** scoped to this game (store it outside the repo, e.g. `%USERPROFILE%\.<game>_api_key.txt`). With it, Claude can create passes and products, set icons, server size, name, description and voice chat (see `roblox-lessons/references/open-cloud.md`).
- Prices and anything spending Robux; the Maturity & Compliance questionnaire (answer paid random items honestly); game icon, thumbnails, trailer; making the game public (dashboard).
- Generate images (icons for passes/products/badges, thumbnails) — Claude writes the prompts and uploads what the API allows.
- Test on a real phone; buy one cheap product live; test passes with an alt (the creator owns its own passes).

## 5. Release
Skills: `roblox-publish-checklist`, `roblox-release-operations`. Keep a `RELEASE_CHECKLIST.md` in the game. Publish from Studio with Rojo synced; then run the live test.

## 6. Sharing back, as you go
Don't wait for the game to ship. Whenever a finished, verified feature is reusable and not proprietary, port it to the hub following [`CONTRIBUTING.md`](../CONTRIBUTING.md):
- New gotcha learned → add it to `skills/roblox-lessons/references/` (+ re-run the sync script).
- New or improved shared system → port it into `systems/`, update its README and the reuse catalog.
- `bash scripts/check.sh` green and the Studio sandbox check done → commit to the hub; push with the maintainer's go-ahead.

## A new AI session on an existing game
Claude reads the game's `CLAUDE.md` (the project's memory) and the `roblox-lessons` skill. Keep `CLAUDE.md` current — it's how the next session knows what exists.
