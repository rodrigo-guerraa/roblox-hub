# monetization/offer-prompts: Roblox's purchase prompt at the right moment

![An offer moment in the sandbox (a product with id 0 shows a notice instead of a prompt)](../../../docs/images/offer-prompts-desktop.jpg)

*This screenshot predates the kit's template look (2026-12-01): the HUD around the notice has changed since.*

## 1. What it does

**Player-facing:** now and then, at a moment the game chooses (the player pressed Buy without enough currency, progress came fast, a hard run just failed), Roblox's own purchase prompt opens for the thing that helps right then. No custom card. Players are never pestered: not in their first minutes, not often, not mid-fight, not over a window, never for something they own.

**Technical:**
- Your code reports moments where they really happen: `shared.OffersAPI.Moment(player, "short_of_currency")`. The server counts them, keeps every limit, picks the first candidate this player can buy and sends the client only what to prompt. The client can neither farm prompts nor grant itself anything.
- **Limits, all on the server** (`OfferRules`, pure and spec'd):
  - none in the first `firstAfter` seconds of a visit (180);
  - at most one every `gap` seconds (300) and `perVisit` a visit (4). A prompt that was sent counts, bought or closed;
  - never within `combatSeconds` (8) of a fight;
  - never while a `HOLD_ATTRIBUTES` attribute is set, or while the character is dead;
  - never before Roblox's policy lookup has answered (`PaidRandomRestricted` set);
  - never while onboarding runs (`OnboardingAPI.Active`).
- **Thinning:** `every` prompts only on every Nth happening; `burst` turns many quick happenings (5 level-ups in 90 s) into one moment. A moment that falls on a held-back turn is lost, not saved up.
- **Never for something owned:** a pass candidate is skipped while `GamepassAPI.Knows` is false (an unknown answer counts as owned here: no prompt is better than one for something they have) or `HasPass` is true. It is also skipped when the policy blocks it. A product candidate is skipped when `ReceiptAPI.IsBlocked` would refuse its receipt.
- **On the client only** (the server cannot see them): no prompt while a `UIManager` window is open, Roblox's menu is open, or this system's previous prompt is still up. A prompt dropped this way has still used its turn.

## 2. Depends on

- `systems/core`: remotes.
- `systems/ui/kit`: `UIManager`, `Notice`.
- `monetization/gamepasses` (`Knows`, `HasPass`) for pass candidates; `monetization/receipts` (`IsBlocked`) for product candidates; `monetization/paid-random-items` (the `PaidRandomRestricted` attribute and `IsPassBlocked`).
- Optional: `liveops/onboarding`.

## 3. Install

| File | Destination |
| --- | --- |
| `server/OfferPromptService.server.lua` | `src/server/` |
| `client/OfferPrompts.client.lua` | `src/client/` |
| `shared/OfferPromptsConfig.lua` | `src/shared/` |
| `shared/OfferRules.lua` | `src/shared/` |
| `tests/OfferRules.spec.lua` | `tests/` |

**DataTemplate:** nothing (the counters are per visit).

**Config (`OfferPromptsConfig.lua`):**

| Key | Default | Meaning |
| --- | --- | --- |
| `LIMITS` | 180 / 300 / 4 / 8 | `firstAfter`, `gap`, `perVisit`, `combatSeconds` |
| `MOMENTS` | three examples | `name = { every, burst?, offers }`; candidates are `{ pass = "<GamepassConfig key>" }` or `{ product = <id>, name = "..." }`, tried in order |
| `HOLD_ATTRIBUTES` | `{}` | Player attributes that hold every prompt (a menu, a cutscene) |
| `COMBAT_ATTRIBUTE` | `"LastCombat"` | A number on the Player or its character: `workspace:GetServerTimeNow()` of the last hit given or taken. `""` = no fights |
| `ALLOW_UNLISTED_IN_STUDIO` | `true` | In Studio, candidates with id 0 are "prompted" as a notice, so moments can be tested before products exist |

Ids live in `GamepassConfig` (passes) or in the candidate (products); all `0` until created.

### `shared.OffersAPI` (server)

| Function | Purpose |
| --- | --- |
| `Moment(player, moment, { amount?, offers? }?)` → `sent, what` | Report a moment. `amount` feeds a burst; `offers` replaces the moment's own candidates. Returns `true, "pass:2x Money"` or `false` and why (`unknown`, `onboarding`, `burst`, `count`, `nothing`, `dead`, `hold`, `policy`, `combat`, `early`, `visit`, `gap`) |
| `Claim(player)` → `ok, why` | Another system wants to open a sales card of its own (`limited-offers` does): `true` when the limits allow it now, and it then counts as a prompt sent |
| `State(player)` | JSON: visit seconds, since last prompt, prompts shown, counts |
| `DevShift(player, seconds)`, `DevReset(player)` | Studio only: move the visit's clock on; start the counters again |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `Offer` | server → client | `(kind "pass" \| "product", id, label)`. The client checks the types and raises `PromptGamePassPurchase` or `PromptProductPurchase`. The server has no handler, so firing it from a client reaches nothing. |

## 5. Verify in Studio (MCP)

From a temporary Script that calls `shared.OffersAPI` (the MCP's own `shared` is a sandbox):
1. `Moment(player, "nonsense")` → `unknown`. Three `failed` right after joining → `count, count, early`.
2. `DevShift(player, 400)`, three `failed` → `count, count, true product:Extra Life`, and the client shows the "not on sale yet" notice. Three more → `gap`.
3. Set `LastCombat` to now and shift again → `combat`. Set `PaidRandomRestricted` to `nil` → `policy`. Own `DOUBLE_CURRENCY` (`GamepassAPI.SetStudioOverride(player, "VIP", true)`) → `short_of_currency` returns `nothing`. `levelled_fast` with `{ amount = 2 }` → `burst`.
4. With a window open the client shows nothing; close it and the next sent prompt appears.
5. Run the specs: `OfferRules.spec` passes.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873): every reason above came back as listed, and the notice was seen on screen with no window open. With the prize wheel window open, a sent prompt showed nothing. **Not exercised:** a real `PromptGamePassPurchase` / `PromptProductPurchase` (no real ids in the hub), `HOLD_ATTRIBUTES` (empty by default), a live server.

## 6. Origin

Extracted from a game I shipped (`src/shared/OfferConfig.lua` with its spec, `src/server/Offers.server.lua`, `src/client/Offers.client.lua`, `docs/monetization.md` "Purchase prompts"). Changes for the hub:
- The game's four moments, which picked stamina, evolve, XP and unlock products in code, became config rows with candidate lists. The `levels` burst became a `burst` field on any moment. Rules and numbers were split into `OfferRules` (pure) and `OfferPromptsConfig`.
- The game's checks became config. Its menu and death-screen checks are now `HOLD_ATTRIBUTES` and a dead humanoid. Its `LastHurt` / `LastBit` are now one `COMBAT_ATTRIBUTE`, in server time. Its policy attribute is now the one from `paid-random-items`.
- Ownership comes from `GamepassAPI.Knows` / `HasPass` and `ReceiptAPI.IsBlocked`, not from the game's own pass table.
- Left in the game: the 10 s of bite protection given while the prompt covers the screen, and the exception that answers the tree's own Unlock press over its window.
