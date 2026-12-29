# Gamepasses

## 1. What it does

**Player-facing:** permanent passes work the moment Roblox confirms the purchase (no rejoin), and are pitched in context ("step on this plate to collect everything: get the pass") with a cooldown. A pass that isn't on sale yet shows "<Title> isn't on sale yet!" instead of an error. A bundle pass (VIP) counts as every pass it includes.

**Technical:** `GamepassService` asks `UserOwnsGamePassAsync` for every pass in `GamepassConfig.Passes` on join and mirrors the answer to the client as **Player attributes `Pass_<KEY>`** plus a `GamepassOwnership` remote (full map). Ownership is never saved: Roblox is the source of truth.

- **Each pass is owned, not owned, or not known yet.** A failed lookup leaves it "not known yet". That counts as not owned, and it is asked again every `CHECK.retry` seconds (30) until Roblox answers. `Knows(player, key)` tells code that sells a pass whether to wait.
- **`PromptGamePassPurchaseFinished` grants nothing.** A client can raise it itself, so it only starts a fresh lookup. That lookup repeats every `confirmEvery` seconds (5) for up to `confirm` seconds (300), because Roblox's own answer can lag behind the prompt. The benefit follows from Roblox's answer alone.
- **Bundles:** a pass with `includes = { "A", "B" }` makes `HasPass(player, "A")` true too. `GamepassConfig.Effective` (spec'd) turns the passes a player owns into what they have, and a key is on or off: owning VIP and 2x Money never doubles twice.
- `IsLoaded` / `WaitForOwnership` become true after the first lookup of every pass, answered or not.
- `FORCE_OWNED_IN_STUDIO = true` makes every pass owned in Studio playtests only; `SetStudioOverride` pretends one pass is owned or not.

## 2. Depends on

- `systems/core`: `Remotes`.
- `systems/ui/kit`: `Notice` (client, for `PassPrompt`).
- Optional: `monetization/paid-random-items`: `PassPrompt` won't offer passes listed in `PaidRandomItemsConfig.BLOCKED_PASSES` to restricted players.

## 3. Install

| File | Destination |
| --- | --- |
| `server/GamepassService.server.lua` | `src/server/` |
| `shared/GamepassConfig.lua` | `src/shared/` |
| `client/PassPrompt.lua` | `src/client/` |
| `tests/GamepassConfig.spec.lua` | `tests/` |

- **DataTemplate fields:** `givenPasses = {}` if passes can be given in the game (`monetization/gifts`).
- **Config:** `GamepassConfig.Passes` = ordered `{ key, id, price, title, description, includes? }` (menu order). `id = 0` = not on sale (known: nobody owns it). `price` is display-only and must match the dashboard. Keys are what code checks (`HasPass(player, "DOUBLE_CURRENCY")`); the defaults are examples, rename freely (`OFFLINE_BOOSTER` is read by `offline-earnings`). `CHECK = { attempts, retry, confirm, confirmEvery }` tunes the lookups.
- **Ids:** create each pass (Creator Dashboard → Monetization → Passes, or Open Cloud) and paste its id.

> **The account that creates a pass owns it.** That includes passes created through an API key acting as you. The owner never sees the purchase prompt for their own passes, so **test buying with an alt account** (or `SetStudioOverride` / `FORCE_OWNED_IN_STUDIO` for effects). Developer products can still be test-bought by the owner.

### `shared.GamepassAPI` (server)

| Function | Purpose |
| --- | --- |
| `HasPass(player, key) -> boolean` | Owned, directly or through a bundle. Unknown = `false`. |
| `Knows(player, key) -> boolean` | Ownership of this key is settled (Roblox answered, not on sale, or a bundle that includes it is owned). |
| `GetOwnership(player) -> { [key] = boolean }` | A copy, bundles expanded. |
| `IsLoaded(player)` / `WaitForOwnership(player, timeout = 10) -> boolean` | Wait before applying pass effects on join (e.g. offline earnings). |
| `Changed` (signal) | `(player, key)` each time a key becomes owned; `(player, nil)` once the first lookups are done on join. |
| `Give(player, key) -> boolean` | Gives a pass inside the game, kept in the save (`givenPasses`) since it is not on the Roblox account. `false` if they have it already. Needs `core/data`. |
| `Refresh(player)` | Re-push the attributes and the map. |
| `SetStudioOverride(player, key, on)` | Studio only: `true`/`false` pretends; `nil` goes back to Roblox's answer. |

### `PassPrompt` (client ModuleScript)

| Function | Purpose |
| --- | --- |
| `Owns(key)` | Reads the `Pass_<KEY>` attribute (bundles included). |
| `OwnershipChanged(key)` | Attribute-changed signal for that pass. |
| `CanBuy(key)` | `false` for a policy-blocked pass (restricted player). |
| `Offer(key, cooldown?) -> boolean` | Prompts the purchase unless owned, blocked or within `cooldown` seconds of the last offer; id `0` shows the "isn't on sale yet" notice. |

A passes shop UI lists `GamepassConfig.Passes`, shows OWNED from `PassPrompt.Owns`, and buys through `PassPrompt.Offer(key)`.

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `GamepassOwnership` | Server → Client | `{ [key] = boolean }`, on join, after every change, and on request |
| `RequestGamepasses` | Client → Server | none; re-sends the map and looks up any pass not known yet on the next tick (2 s cooldown) |

## 5. Verify in Studio (MCP)

1. Give one pass a (test) id. `start_stop_play`; after a few seconds `Pass_<KEY>` is a boolean for every key and `Knows` is true for it (from a temporary Script: `shared.GamepassAPI.Knows(player, key)`).
2. **Forged purchase:** Server `MarketplaceService:SignalPromptGamePassPurchaseFinished(player, id, true)` for a pass Roblox says is not owned: after 2 s `HasPass` is still `false` and the attribute unchanged.
3. **Bundle:** `SetStudioOverride(player, "VIP", true)`: `Pass_VIP`, `Pass_DOUBLE_CURRENCY` and `Pass_OFFLINE_BOOSTER` all turn `true`; back to `nil`: all `false`.
4. Client: `require(LocalPlayer.PlayerScripts.PassPrompt).Offer("<KEY with id 0>")` → returns `true` and the "isn't on sale yet!" notice appears.
5. With an alt account in a published game: buy a pass. The attribute flips to `true` within seconds without rejoining.
6. Run the specs: `GamepassConfig.spec` (including `Effective`, `ById`) passes.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873, a stand-in id on `DOUBLE_CURRENCY`): steps 1 to 3 and 6. The lookup for the stand-in id answered "not owned" and `Knows` was true; the forged "bought" signal granted nothing; the VIP bundle turned on and off as listed. **Not exercised:** a lookup that fails and is retried (Studio's answer never failed), the confirm loop after a real purchase, a live purchase (needs a published game and an alt account).

## 6. Origin

Extracted from a shipped game's `src/server/GamepassService.server.lua`, `src/client/PassPrompt.lua`, `src/shared/GamepassData.lua`. Changed: the global `Config.GAMEPASS_IDS` + `GamepassData` merged into one `GamepassConfig` list; ownership is mirrored as `Pass_<KEY>` attributes; the game-specific `PlotService.RefreshHatchery` hook became the generic `Changed` signal; `RequestGamepasses` got a rate limit.

Upgraded 2026-12-01 from a game I shipped (`src/server/Purchases.server.lua`, `ProductConfig.boostsOwned` and `ProductConfig.PASS`, `docs/monetization.md` "Passes" and "VIP"). The three-state lookup with retry, the purchase signal that only starts a fresh lookup (it used to set the pass owned), bundles through `includes`, `Knows` and `SetStudioOverride` came from there. The join-token merge was dropped: per-player state is replaced on rejoin.
