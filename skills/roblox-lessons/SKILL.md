---
name: roblox-lessons
description: Hard-won Roblox/Luau gotchas from shipping real games with AI-driven development — UI layout traps (TextScaled, GuiInset, canvas sizing, aspect constraints, phone controls), Studio MCP and Rojo quirks, saving and migrations, purchases and paid-random-items policy, Open Cloud API limits, imported assets, particles and meshes, procedural animation and rigs (bones, Motor6D), custom characters, movement and NPCs, world building (terrain, water, props), audio, performance and streaming, economy design. Use for ANY Roblox game work in Luau/Rojo before building or debugging UI, saving, monetization, animation, character movement, NPCs, Studio verification, publishing, or calling the Open Cloud API.
---

# Roblox lessons (from shipped games)

Facts below were each learned by breaking something. They override generic advice, including other skills. Read the matching reference file before working in that area.

## The fifteen that bite most often

1. **`TextWrapped = false` after `TextScaled = true` turns TextScaled off.** Set TextScaled last. → `references/ui.md`
2. **`AbsolutePosition` is always measured from below the top bar** (~58 px on phones), even in `IgnoreGuiInset` guis. Screen Y = AbsolutePosition.Y + inset. → `references/ui.md`
3. **`AutomaticCanvasSize` undercounts rows sized by `UIAspectRatioConstraint`**, cutting off the end of lists. Size the canvas from `UIListLayout.AbsoluteContentSize`. → `references/ui.md`
4. **Never rename a DataStore to change the save format** — that's a new empty store (everyone's progress gone). Migrate step by step instead. → `references/data.md`
5. **Purchases: one receipt handler, dedupe by `PurchaseId` stored in the player's own save**, `NotProcessedYet` whenever unsure. → `references/monetization.md`
6. **Coins buyable with Robux make every coin-funded random roll a paid random item**: odds before purchase + `PolicyService.ArePaidRandomItemsRestricted` gating. → `references/monetization.md`
7. **`shared.*` read from MCP `execute_luau` is a sandbox, not the game's.** Use a temporary Script to call real server APIs. → `references/studio-mcp.md`
8. **Kicking the only player during Play start wedges the MCP's Play button** until Play/Stop is pressed by hand in Studio. → `references/studio-mcp.md`
9. **Open Cloud API keys can create passes/products and edit the game page, but can't make a game public, upload thumbnails, or create badges without a spend-Robux scope.** → `references/open-cloud.md`
10. **Third-party models with any script are rejected outright** (backdoors are common). → `references/assets-visuals.md`
11. **`Bone.Transform` never replicates**, so poses set on the server never reach clients. Every client animates every character from replicated state (velocity, attributes). → `references/animation-rigs.md`
12. **A Humanoid with no legs has almost no traction** and slides like on ice. Drive its flat velocity with a client-side `LinearVelocity` while grounded. → `references/characters-movement.md`
13. **Return `PurchaseGranted` only once the grant is in the DataStore.** Roblox never resends a confirmed receipt, so a crash before the next save loses what was paid for. → `references/monetization.md`
14. **NaN passes every range check**, and one error ends an unguarded server loop for everyone. Check `x == x` on numbers from clients, and `pcall` each player's share of a loop. → `references/ai-workflow.md`
15. **You can open a Studio window of your own** beside the maintainer's and test there: every MCP call takes a `studio_id`. → the `studio-test-window` skill

## Sharing with the hub

These lessons and the reusable systems live in the public `roblox-hub` repo (usually next to the game as `../roblox-hub`; github.com/rodrigo-guerraa/roblox-hub). When a game builds something reusable and not proprietary (a generic system, a template improvement, a new gotcha), say so once the feature is verified, and port it after the maintainer agrees, following the hub's `CONTRIBUTING.md`: what qualifies, what stays in the game, the quality bar and the process (`scripts/check.sh`, Studio verification in the hub's sandbox, clean commits, pushes only with a go-ahead).

## Reference files

| File | Covers |
| --- | --- |
| `references/ui.md` | Text scaling, insets, canvas sizing, aspect constraints, layering, phone controls, gamepad focus and TV, fonts, live-updating lists, layout audits, menus with no character, painted minimaps |
| `references/studio-mcp.md` | Driving Studio through the MCP: contexts, Play, prompts, screenshots, keys and cameras, emulator, uploads, multi-client, several Studio windows, Rojo sync |
| `references/data.md` | ProfileStore, Studio-only stores, migrations, initial-sync remotes, reading live saves, onboarding funnels, empty-save tests, load races |
| `references/monetization.md` | Receipts, passes vs products, pass ownership checks, purchase prompts, pricing, paid random items, confirming after the save, gifts, revives |
| `references/open-cloud.md` | What API keys can and can't do, exact endpoints and scopes, key handling |
| `references/animation-rigs.md` | Procedural animation: what replicates, bone axes, stretching bones, add-ons on skinned meshes, Motor6D rigs, walk cycles |
| `references/characters-movement.md` | Custom characters and NPCs: colliders, traction, flight, server-driven moves, continuous-input remotes, NPC loops and stuck handling, fake players, bodies that stream in late |
| `references/assets-visuals.md` | Safe imports, tinting and textured meshes, pivots, particles in daylight, auras, audio, choosing a look and sounds |
| `references/world-building.md` | Builder scripts, Terrain rock and grass, part water, prop colliders and placement, map audits, many pickups, sky and lighting |
| `references/performance.md` | Profiling scripts, what usually costs the most, animation by distance, streaming radius |
| `references/economy.md` | Income-scaled rewards, sinks, pacing, exploit-proof product ladders |
| `references/ai-workflow.md` | Habits that keep AI development honest: verification, tooling traps, parallel sessions, untrusted content, hostile input |

Related skills from the same hub: `studio-test-window` (testing in a Studio of your own) and `game-video` (trailers and short videos).

When a game teaches a new lesson, add it to the right reference file (and to the list at the top if it bites hard).
