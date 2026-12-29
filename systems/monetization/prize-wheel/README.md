# monetization/prize-wheel: a prize wheel with honest odds

| Desktop | Phone |
| --- | --- |
| ![The wheel window on a desktop](../../../docs/images/prize-wheel-desktop.jpg) | ![The wheel window on a phone](../../../docs/images/prize-wheel-phone.jpg) |

## 1. What it does

**Player-facing:** a WHEEL tile (with the spin count as a red badge) opens the wheel, full screen over a dim backdrop as in the simulator template:
- **Top:** "Spins Left: N".
- **Middle:** a wheel of colour wedges (one per prize, its icon and "+amount" along the wedge) under a white pointer, drawn without images. SPIN (green) and CLOSE (red) under it, and a status line ("You won ...", "Next spin in: (...)" while a free spin waits, "Get spins on the right!" with none).
- **Left:** the ODDS panel: every prize with its exact chance, rarest first, each tagged with a rarity word and colour.
- **Right:** a free spin, if on, and the spin packs stacked, each a caption (`tag` in the config), a purple "+N Spins" pill and its Robux price.

SPIN turns the wheel clockwise, three whole turns, easing onto the prize's wedge with a click per wedge. The prize's row turns gold, "You won ..." shows under the buttons and coins fly from the pointer. Tapping the wheel ends the turn at once on the same prize, and closing does too.

**Technical:**
- **The server rolls and grants first.** `WheelAction("Spin")` carries nothing. The server needs a loaded save, a spin and an unrestricted player, and accepts one request per `SPIN_GAP` (0.5 s). Any request, junk included, uses up that player's own gap: a burst of junk only delays that player's next spin and never grants anything. It takes the spin, rolls, grants the prize, and only then sends `WheelResult(prizeKey)`. The animation is decoration: closing the window or skipping changes nothing, and the coins are already in the balance when the run starts.
- **The odds are the roll's own table.** `WheelMath.odds` and `WheelMath.roll` both run through `paid-random-items`' `OddsDisclosure` over the same enabled rows, so what the window prints is exactly what the server rolls. A spec checks the shipped table sums to 100% and is exact at two decimals.
- **Paid random item policy:** spins are bought with Robux, so a restricted player (`PaidRandomRestricted` not exactly `false`, unknown included):
  - never sees the tile or the window;
  - has spin and free-spin requests ignored;
  - has spin-pack receipts answered `NotProcessedYet` by the wheel's own handler, on top of the `BLOCKED_PRODUCT_KINDS` hook.
- **Free spins the server gives** (`FREE_SPINS`, all off by default): one per so many minutes of active play (alive and moving; progress saved, capped per UTC day), one for a full set of hourly quests, one on the streak's spin day. The rules are pure (`FreeSpins`, with a spec). No client request is involved, so there is nothing to forge. Other server code gives spins with `GiveSpins`. A restricted player gets `restrictedCurrency` for each quest, streak or `GiveSpins` spin instead, and no playtime spins.
- **Rarity** is only a word and a colour from the chance (`RARITIES`), never part of the roll.
- **Prize kinds:** `"currency"` (through `EconomyAPI.Grant`) is built in; add your own with `PrizeWheelAPI.RegisterPrizeKind`.
- The layout is worked out in pixels from the screen: the wheel takes about 60% of the height, the odds and packs a fifth of the width each; on a phone the note under the odds is dropped. Every button is at least 44 px.

## 2. Depends on

- `systems/core`: remotes, data, economy (`Grant`).
- `systems/ui/kit`: `UIStyle`, `UIManager`, `Effects`, `Notice`, `SoundFX`, `Icons`, `Gamepad` (the focus starts on SPIN, or on the first pack with no spins left; B closes; on a TV the side panels keep the title-safe edge).
- Optional: `liveops/quests` and `liveops/daily-reward` for their free spins (the wheel finds `OnHourlyDone` and `OnClaim` by itself).
- `monetization/receipts` (spin packs), `monetization/paid-random-items` (`OddsDisclosure`, `PaidRandomItems`).

## 3. Install

| File | Destination |
| --- | --- |
| `server/PrizeWheelService.server.lua` | `src/server/` |
| `client/PrizeWheelUI.client.lua` | `src/client/` |
| `shared/PrizeWheelConfig.lua` | `src/shared/` |
| `shared/WheelMath.lua` | `src/shared/` |
| `shared/FreeSpins.lua` | `src/shared/` |
| `tests/WheelMath.spec.lua`, `tests/FreeSpins.spec.lua` | `tests/` |

**DataTemplate:** add `wheelSpins = 0`, `wheelFreeAt = 0` and `wheelFree = {}` (additive; a missing or broken field counts as nothing done).

**PaidRandomItemsConfig:** add `spins = true` to `BLOCKED_PRODUCT_KINDS`. If your currency can be bought with Robux, a wheel prize paid in it is fine; a spin bought with that currency would itself be a paid random item.

**Config (`PrizeWheelConfig.lua`):**

| Key | Default | Meaning |
| --- | --- | --- |
| `PRIZES` | seven currency rows, 0.5% to 40.5% | `{ key, kind, weight, amount, label, chip, featured?, enabled?, icon? }`. Keys are permanent. Keep the weights summing to 100 so every chance is exact |
| `SPIN_PRODUCTS` | 1 / 5 / 12 spins, ids `0` | Developer products; `id 0` = not on sale (the button says so) |
| `FREE_SPIN` | `{ enabled = false, every = 86400 }` | One free spin every `every` seconds, saved |
| `FREE_SPINS` | all off | `playtime = { every, perDay, idle, moved }`, `quests = { spins, perDay }`, `streak = { day, spins, repeats }`, `restrictedCurrency`. Budget them together: every free spin a day is one the player need not buy |
| `RARITIES` | Legendary < 1% … Common | Word and colour by chance |
| `NOTE` | | Printed under the odds (e.g. what a prize pays instead) |
| `SPIN_SECONDS` / `TURNS` | `4` / `3` | The highlight's run |

**Ids:** create the spin products and paste their ids. **Answer yes to paid random items** in the Creator Dashboard's Maturity & Compliance questionnaire before selling spins.

### `shared.PrizeWheelAPI` (server)

| Function | Purpose |
| --- | --- |
| `RegisterPrizeKind(kind, handler(player, prize) -> boolean)` | Grant a new kind of prize (an item, a timed boost). The spin is used either way, so give fallbacks inside the handler |
| `GetSpins(player)` | Spins held |
| `GiveSpins(player, n, why?)` → `boolean` | Give spins from server code (a milestone, an event), with a toast. The caller decides that it is earned, and only once |
| `DevPlay(player, seconds)` | Studio only: count play time towards the next playtime spin |
| `DevGiveSpins(player, n)`, `DevRolls(n)` | Studio only: add spins; roll `n` times without granting and tally the keys |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `WheelAction` | client → server | `"Spin"` or `"FreeSpin"`, nothing else. Anything else, too fast, restricted, or with no spin is ignored |
| `WheelResult` | server → client | `prizeKey`, after the prize is granted |
| `WheelNotice` | server → client | The toast's text when the server gives spins |

Attributes: `WheelSpins`, `WheelFreeAt` (Unix time of the next free spin, only while `FREE_SPIN.enabled`), `WheelPlayEnds` (server time of the next playtime spin while play counts) or `WheelPlayLeft` (seconds of play still needed while it does not).

## 5. Verify in Studio (MCP)

Give the first spin product a stand-in id (in `.sandbox/` only) and switch the free spin on. Then:
1. **Receipt:** a temporary Script calls `shared.ReceiptAPI.HandleReceipt({ ProductId = <id>, PlayerId = <you>, PurchaseId = "t1" })` → `PurchaseGranted`, `WheelSpins` + 1. The same receipt again → granted, no second spin. With `PaidRandomRestricted = true` a new receipt → `NotProcessedYet`.
2. **Odds:** `DevRolls(20000)` lands within a fraction of a percent of the printed chances.
3. **Spin (real click):** coins rise by the prize, `WheelSpins` − 1, the highlight stops on the card `WheelResult` named, and its row is marked.
4. **Forged:** fire `WheelAction` with `"spin"`, `5`, `{}`, `"Grant"`, `WheelResult` at the server, and ten `"Spin"` in one frame: spins and currency change only by one real spin.
5. **Restricted:** `PaidRandomRestricted = true` hides the tile, and `Spin` / `FreeSpin` are ignored.
6. **Free spin (real clicks):** the first click adds one spin; the second is refused and the button reads `FREE IN 23:59:59`.
7. **Given spins:** with `FREE_SPINS` switched on in `.sandbox/` only: `GiveSpins(player, 2, "test")` adds 2 with a toast, and with `PaidRandomRestricted = true` pays currency instead. `DevPlay` to just under `every`, then walk: one spin, then the next countdown; standing still for `idle` seconds stops it. `QuestAPI.DevFinish` on all three hourly quests gives one spin, once per hour.
8. Run the specs: `WheelMath.spec` and `FreeSpins.spec` pass. `LayoutCheck.sweep()` at desktop and phone sizes.

**Verified on 2026-12-01** in the hub sandbox (Baseplate, Rojo 34873): all of the above. 20,000 dev rolls gave the 0.5% prize 97 times and the 40.5% prize 8,101 times. A real spin landed on the server's prize (500), and the coins were already in the balance when the run started. LayoutCheck at 1242 x 580 flagged nothing. At 749 x 388 (phone emulator) the only flag was the window's close button (34 px), which comes from `ui/kit` and is the same in every hub window. **Not exercised:** tapping the ring or closing the window mid-run (both end on the same `finish`; neither was clicked), a real Robux purchase, a custom prize kind, a gamepad.

## 6. Origin

Extracted from a game I shipped (`src/client/WheelScreen.client.lua`; the wheel parts of `src/server/Purchases.server.lua`; `ProductConfig.PRIZES`, `odds`, `roll`, `rarity`, `wheelSegments`, `wheelStop` / `wheelAt` and their specs; `docs/monetization.md` wheel sections). Changes for the hub:
- Prizes are currency rows only. Left in the game: its levels, boost, creature and skin kinds, with their fallback coins; `RegisterPrizeKind` is the hook for those.
- The roll and the odds go through `OddsDisclosure` instead of the game's own weight walk. The highlight maths (`hops`, `slotAfter`, `ease`) replaced `wheelStop` / `wheelAt`.
- The window is a `UIStyle.window` with the game's three columns. Left in the game: the 3D preview of the top prize and the full-screen blur. Added: the phone re-layout.
- Spins are sold by the wheel itself through `ReceiptAPI.Register`, with kind `spins`, instead of the game's single receipt handler.
- Left in the game: the game's coin-counter hold, so the counter here rises as soon as the server grants.

**Template look (2026-12-01):** the ring of cards was replaced by the full-screen wheel above; the server, the remotes, the odds table and the restricted-player rules did not change. Verified in the hub sandbox (Rojo 34873) at 749 x 388 (phone emulator) and 1920 x 1080: real spins landed on the server's prize (+100, +250) with the coins already in the balance when the wheel started; junk payloads changed nothing; `PaidRandomRestricted = true` closed the wheel, kept it closed and hid the tile; LayoutCheck clean at phone, tablet and 1920 x 1080. With real mouse clicks (emulator off): tapping the wheel mid-turn snapped it to the server's prize (2,500) and the balance rose once; CLOSE mid-turn closed it, used one spin, raised the balance once (+500) and the toast named the same prize. With the free spin on in a temporary sandbox config, the first claim gave one spin and the second was refused ("Next spin in: (23:59:58)", the button WAIT). LayoutCheck clean at all five sizes (749 x 388 phone, 1375 x 1032 tablet, 1366 x 768, 1920 x 1080, 2560 x 1080); on a phone with the free spin on, the packs drop their captions so every button stays 44 px. **Not exercised:** a real purchase.

**Free spins (2026-12-22):** `FreeSpins`, `GiveSpins` and the playtime, quest and streak sources come from one of my games. Left there: its own milestone spins (call `GiveSpins` from yours), its budget and its save migration. Changed: the quest and streak systems offer hooks instead of calling the wheel, and every source is off until a game sets its numbers. **Verified on 2026-12-22** on the server only, in rbx-headless (a stand-in save, every other system installed): step 7, junk amounts to `GiveSpins`, a streak spin from a real claim (a second claim refused), spinning a given spin, and forged remotes.

**Free spins in Studio (2026-12-29):** with a spin per minute of play switched on, the status line counted down while walking ("Free spin in 0:00:33 of play") and stood still otherwise ("Free spin after 0:01:00 more of play"), exactly one spin was paid, and `GiveSpins` showed its toast. LayoutCheck clean at phone, tablet and 1080p sizes. The quest and streak sources, the same day: a full set of hourly quests paid one spin, once an hour, and stopped at the daily cap; with `day = 2` the streak paid on days 2 and 4 with its toast, not on 1, 3 or 5, and a missed day started again without a spin.
