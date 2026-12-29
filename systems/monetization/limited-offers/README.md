# monetization/limited-offers: packs on sale only for a while

## 1. What it does

**Player-facing:** an OFFER tile with a countdown appears while something is on sale: a starter pack in a new player's first hour, or a few packs side by side after a milestone. Its card pops up once by itself, shows what is inside, what the same things cost apart and when it ends. After the purchase: confetti, a banner, and a one-time offer is gone for good.

**Technical:**
- **The window is the server's and counts time played** (saved), not the wall clock: leaving does not burn it and changing the device's clock does nothing. The client only gets the end time in an attribute.
- **Receipts are checked against the window.** They are granted while it is open and for `grace` seconds more (Roblox's prompt may have been open when it ended). After that, or for a one-time offer already bought, the answer is `NotProcessedYet`: nothing is granted, and Roblox refunds a purchase that is never processed.
- **Everything in a pack is given in one step.** The offer is marked bought first; if an item has nothing to give (already owned) or its handler errors, its `fallback` currency is paid; if nothing at all could be given, the receipt stays unprocessed.
- **"Join" offers are for new players only.** A save that already has progress (`RETURNING_FIELDS`) when the offer is added never sees it.
- **Paid random items:** a pack with wheel spins in it, or with currency while `BLOCKED_PRODUCT_KINDS.currency` is on, is one. A restricted player (or one whose policy is not known yet) is not shown that offer, and its receipt is refused.
- **The value badge is worked out**, from each item's `worth` against the price, and only shown from 2x. Put in what your shop really charges for the same thing; an invented "was" price is misleading advertising.
- **Pop-ups take turns with purchase prompts:** with `offer-prompts` installed the card uses `OffersAPI.Claim`, so the two never stack up on a player.

## 2. Depends on

- `systems/core`: remotes, data, economy (`Grant`).
- `systems/ui/kit`: `UIStyle`, `UIManager`, `Effects`, `Motion`, `Notice`, `SoundFX`, `Icons`.
- `monetization/receipts`, `monetization/paid-random-items`.
- Optional: `monetization/prize-wheel` (the `spins` item kind: an offer that holds spins is not shown without it), `monetization/offer-prompts` (the pop-up's limits).

## 3. Install

| File | Destination |
| --- | --- |
| `server/LimitedOfferService.server.lua` | `src/server/` |
| `client/LimitedOffersUI.client.lua` | `src/client/` |
| `shared/LimitedOffersConfig.lua`, `shared/LimitedOfferRules.lua` | `src/shared/` |
| `tests/LimitedOfferRules.spec.lua` | `tests/` |

**DataTemplate:** add `limitedOffers = {}` (additive). It holds `{ opened, played, bought, shown }` per offer key.

**Config (`LimitedOffersConfig.lua`):** `OFFERS` (every field is explained in the file), `RETURNING_FIELDS`, `RANDOM_KINDS`, the pop-up's timing, `HUD_ORDER`. Replace the two example offers.

**Ids:** create one developer product per pack and paste its id. An offer is shown in a live game only when all its packs have one; in Studio the cards also show with id 0.

**Milestones:** call `shared.LimitedOffersAPI.Open(player, "BigPacks")` on the server where the milestone happens.

### `shared.LimitedOffersAPI` (server)

| Function | Purpose |
| --- | --- |
| `Open(player, key)` → `boolean` | Open a milestone offer, once ever. Not on join, or players who passed the milestone long ago get it too |
| `IsOpen(player, key)` → `boolean` | |
| `RegisterItemKind(kind, handler(player, item) -> boolean)` | A new kind of thing in a pack (an item, a timed boost). It must not yield; return `false` when there is nothing to give, which pays the item's `fallback`. Until every kind in an offer has a handler, the offer is not shown and its receipts wait |
| `State(player)`, `DevSet(player, key, { opened?, played?, bought?, shown? })` | The saved entries as JSON; Studio only: change one |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `LimitedOffer` | server → client | `("Show", offerKey)` once per offer, `("Bought", productKey)` after a grant. The server has no handler, so firing it from a client reaches nothing. |

Attributes: `LimitedEnds_<offerKey>` (server time the offer ends; unset = not on sale to this player).

## 5. Verify in Studio (MCP)

Give the packs stand-in ids (in `.sandbox/` only), then from a temporary Script:
1. **New player:** with `totalEarned` 0 and no `limitedOffers` in the save, `LimitedEnds_StarterPack` is about an hour ahead and the tile counts down. With `totalEarned` above 0 it never appears.
2. **Receipt:** `shared.ReceiptAPI.HandleReceipt({ ProductId = <id>, PlayerId = <you>, PurchaseId = "s1" })` → `PurchaseGranted`, currency and spins up by the pack's amounts, the attribute gone. The same receipt again grants nothing more. A new `PurchaseId` → `NotProcessedYet`.
3. **Window:** `DevSet(player, key, { played = seconds - 5 })` and wait: the card closes at 0:00, a receipt within `grace` is granted, one after it is not.
4. **Milestone:** `Open(player, "BigPacks")` → `true`, then `false`. Each pack can be bought more than once while it is open.
5. **Restricted:** `PaidRandomRestricted = true` hides the tile and card, and a receipt → `NotProcessedYet`.
6. **Pop-up:** `OffersAPI.DevShift(player, 400)`: the card opens once, not over an open window.
7. **Forged:** fire `LimitedOffer` at the server with anything: nothing changes.
8. `LimitedOfferRules.spec` passes; `LayoutCheck.sweep()` on both cards at desktop, tablet and phone sizes.

**Verified on 2026-12-22** on the server only, in rbx-headless (a stand-in save, every other system installed): steps 1 to 5 and 7, the pop-up's limits (none in the first 3 minutes, none during onboarding, no second one inside the gap) and the specs.

**Verified on 2026-12-29** in Studio (a local place with every system, solo Play): the tile's countdown, which shows the offer that ends first; both cards opened and counted down; `LayoutCheck.sweep()` clean at 749 x 388 (phone), 1375 x 1032 (tablet), 1242 x 592 and 1919 x 1079. The phone check found the "in the shop" line at 10 px under the buy button, fixed since. **Not exercised:** a tap on the buy button, a real purchase, and a save across a rejoin.

## 6. Origin

Two features of one of my games, a first-hour starter pack and timed packs after an unlock, made into one system. Changes for the hub:
- One list of offers instead of two hard-coded ones; what a pack holds is a list of item kinds with handlers. The game's own kinds (an unlock, boosts, extra lives, levels) stay there.
- The game opened its timed offer from the unlock itself; here any server code calls `Open`.
- The value came from the game's own shop table; here it is each item's `worth`.
- The cards are rebuilt on this kit's look, and the HUD tile replaces the game's own spot in its shop.
