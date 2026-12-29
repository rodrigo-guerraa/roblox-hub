# Monetization lessons

## Receipts (developer products)
- Exactly **one** `MarketplaceService.ProcessReceipt` handler per server; dispatch every product inside it. (`BindReceiptHandler` is a newer alternative; ProcessReceipt still works.)
- **Dedupe by `PurchaseId` stored in the player's own save** (keep the last ~50 ids) — written in the same session-locked profile as the grant, so a crash can't double-grant or lose it. In-memory dedupe tables lose grants on crash.
- Return `NotProcessedYet` whenever the grant can't happen (player gone, data not loaded, nothing to grant, policy-blocked). Never charge for nothing: a "collect ×N" with empty plates returns NotProcessedYet.
- Test grants without spending: call the real handler (via a temporary Script) with fake receipts — check exact amounts, refusals, and that a repeated PurchaseId grants once.
- **Retiring a product:** products can't be deleted, only set off sale (`isForSale = false`). Keep honouring late receipts for a retired product in code, since a purchase can arrive after the change. Product names must be unique within a game.

## Products belong to one experience
- Developer products, passes, badges, DataStores, Studio's API-access setting and Open Cloud keys scoped to a universe all belong to **one experience (universe)**. A place copied to a new experience ("Copy of …", or a fresh publish) keeps every script and part but none of these: its product ids point at another experience, so buy buttons fail, and saves start empty (and don't save from Studio until API access is turned on there).
- Before launch, check which universe the place you are working in lives in (`game.GameId` in Studio) against the one the products were made in.
- To move a finished copy into the experience that owns the products, save it to Roblox over that experience's start place (**File → Save to Roblox As** or **Publish As**, pick the existing experience and place). The whole place moves exactly; the old one stays in the place's version history. Save a local `.rbxl` first. Experience settings (title, icon, thumbnails, avatar, server size, security) don't move with the place.

## Passes vs products
- Gamepass = permanent, bought once. Developer product = consumable, repeatable. They don't compete (a permanent 2× income pass vs a one-off "collect what's waiting ×N").
- **The account that creates passes (including via an API key acting as you) automatically owns them** — the owner can't test buying a pass; use an alt. Products can still be test-bought.
- A permanent item sold as a product lives only in your save (a lost save loses it); a pass lives on the Roblox account. Sell forever-multipliers as passes and timed boosts as products.
- Roblox can't discount a pass for one player: a bundle pass (VIP = 2x XP + 2x coins) should count as each part (on or off, never stacked), and the shop hides the bundle from anyone who owns a part.
- Studio prompts are free test purchases. Keep a Studio-only override for pass ownership, and switch off **every** pass that implies another (a VIP still doubled everything with only the two single passes switched off).

## Pass ownership checks
- `UserOwnsGamePassAsync` can fail or lag. Check on join (a few tries), keep the answer for the visit, and treat a failure as "unknown": not owned for now, retried every ~30 s. Never cache a failure as "not owned" for good.
- **Never grant from `PromptGamePassPurchaseFinished`:** a client can fire it, and Roblox's ownership answer lags the prompt. Use it only to start fresh ownership checks (every ~5 s for a few minutes) and grant when the check says owned.

## In-game purchase prompts
- The server decides when to offer and sends the client only a key; the client raises Roblox's prompt and sends nothing back (receipts and ownership checks do the granting).
- Limits that kept prompts tolerable: none in the first minutes or during onboarding, a gap between prompts and a per-visit cap, never in or just after combat, never for something owned, never over an open window or another prompt.
- The prompt covers the screen: give the character a few seconds of protection when one is sent.
- Pitch passes in context (stepping on a locked plate offers its pass, a welcome-back popup offers the offline booster) with a cooldown.

## Pricing
- Roblox keeps 30% and rounds the creator share down (reportedly a 1 R$ item earns nothing). Keep prices ≥ 2 R$.
- Any **repeatable** product that multiplies a value must have a cap or a price ladder. A flat-price "double your offline earnings" was buyable repeatedly, doubling each time; fixed as a ladder (e.g. 9/19/39/79/159 R$, up to ×32) that resets when collected and refuses past the end.
- Income-scaled payouts ("1 hour of your income") keep packs worth buying at every stage; show the real amount ("+$2.1M instantly"), not "1h of income".

## Limited-time offers
- **Count the window in time played, saved, and on the server.** A wall-clock hour is gone when a new player leaves for dinner, and a client clock can be changed. Publish only the end time and let the client count down.
- **Give receipts a few minutes of grace.** Roblox's prompt may have been open when the window closed; refusing that receipt punishes someone who did pay in time.
- **Decide who is "new" on the first load**, before anything is earned, or every returning player gets the starter pack the day you add it.
- **Work the "2x value" out from your real shop prices.** Never type it in.
- **One item that gives a random roll makes the whole pack a paid random item**: hide it from restricted players and refuse the receipt.

## Paid random items (policy)
- If currency can be bought with Robux, **every random roll paid with that currency is a paid random item**, as are Robux shortcuts into a roll and odds-changing passes.
- **Disclose every outcome with its exact odds before purchase**, summing to 100% (mark "rounded" if rounded); compute them with the same code the server rolls with. Odds-changing passes state their effect in numbers.
- Read `PolicyService:GetPolicyInfoForPlayerAsync(player).ArePaidRandomItemsRestricted` on join (retry; a failed lookup counts as restricted). For restricted players: block Robux→currency products and Robux→roll shortcuts (UI notice + server refuses the receipt), don't sell odds-changing passes, and leave pass-only outcomes out of their rolls. Then their currency is earned-only.
- Answer "yes" to paid random items in the Maturity & Compliance questionnaire.

## Young audience
- No rewards for inviting friends (incentivized invites), and none for liking the game (a game can't even check a like). A one-time group-membership reward checked with `IsInGroupAsync` on the server is fine. Favorite prompt once, at a high point (e.g. first rebirth), skipped if already favorited.
- The age label comes from the questionnaire; voice chat can be switched off via the API.

## Group-owned games
- Revenue lands in group funds; members are paid by recurring % payouts or one-time payouts by anyone with "Spend group funds".

## A grant is safe only once it is saved
- **Return `PurchaseGranted` after the save holding the grant has reached the DataStore**, not when it is in memory. Roblox never sends a confirmed receipt again, so a server that dies in between costs the player what they paid for. `core/data`'s `ConfirmPurchase` waits for it; until then answer `NotProcessedYet`, and the purchase id in the save stops a second grant.
- Nothing after the grant may error: an effect or a message that throws turns a good purchase into a retry. Put those behind `pcall` or do them later.
- A client can raise `PromptGamePassPurchaseFinished` itself. Use it as a hint to ask Roblox about ownership, and limit how often it can.

## Gifts
- Roblox sells a pass to the buyer's own account only, so a gifted pass needs a developer product of its own. Give **every** gift its own product: one shared by "for me" and "for a friend" can send a purchase to the wrong person.
- The friend may be gone when the receipt comes. Write the gift in the buyer's save, then send it to the friend's save with the purchase id, recorded there too. ProfileStore's `MessageAsync` reaches a player in any server or none.
- No random rolls as gifts: the friend's region may forbid them.
- Decide what happens when the friend already has it (a set amount of currency). `monetization/gifts` does all of this.

## Revives and wheels
- One revive button, used at once: free the first time, then paid. Nothing to stock up on, and nobody pays for a revive they forgot they had.
- Keep casino words (jackpot, bet, spin to win) off anything that rolls for Robux, and show the odds before a timed offer that contains a roll.
