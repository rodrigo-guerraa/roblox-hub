# monetization/gifts: buy something for another player

## 1. What it does

**Player-facing:** a player picks someone in the server, picks a gift that person can use, and pays. The friend gets it with a line saying who it is from, even if they left in the meantime: then it is waiting the next time they play, in any server.

**Technical:**
- **Every gift is a developer product of its own**, used for nothing else. Roblox only sells a game pass to the buyer's own account, so a gifted pass needs one anyway; doing it for every row means a purchase for oneself can never go to a friend because of a prompt left open.
- **The server decides.** The client names a row and a user id. The server checks that the friend is here, loaded and can use it, remembers it in the buyer's save (`giftPending`) and raises the prompt itself.
- **Nothing is lost or given twice.** The receipt moves the gift to the buyer's `giftsOut` in the step that records the purchase. Only when that is in the DataStore does it go to the friend's `giftsIn`: directly, or with `DataServiceAPI.SendMessage` when they are not in this server. It is recorded there under the purchase id, so a step repeated after a crash changes nothing.
- **A gift that can no longer be used** (they bought the same pass meanwhile) pays the row's `fallback` currency.
- **A paid receipt with nobody remembered** goes to the buyer rather than nowhere.
- **Never a random roll.** Wheel spins or a mystery box as a gift would be a paid random item bought for someone whose region may forbid it: `RANDOM_KINDS` refuses them. Currency gifts follow the paid-random-items switch for both players.

## 2. Depends on

- `systems/core`: remotes, format, data (`ConfirmPurchase`, `SendMessage`, `OnMessage`), economy.
- `systems/ui/kit`: `Notice`, `Effects`.
- `monetization/receipts`, `monetization/paid-random-items`.
- Optional: `monetization/gamepasses` (the `pass` kind).

## 3. Install

| File | Destination |
| --- | --- |
| `server/GiftService.server.lua` | `src/server/` |
| `client/GiftNotices.client.lua` | `src/client/` |
| `shared/GiftConfig.lua`, `shared/GiftRules.lua` | `src/shared/` |
| `tests/GiftRules.spec.lua` | `tests/` |

**DataTemplate:** add `giftPending = {}`, `giftsOut = {}`, `giftsIn = {}`, and `givenPasses = {}` for gifted passes (all additive).

**Config (`GiftConfig.lua`):** replace the two example rows. Create one developer product per row and paste its id; a row with id 0 cannot be bought.

**The screen is yours:** gifts belong in your game's own shop, so this ships only the toasts. A friend picker needs two calls:

```lua
local gifts = Remotes.event("GiftAction")
gifts.OnClientEvent:Connect(function(what, userId, keys)
	if what == "Options" then showGifts(userId, keys) end -- the rows that friend can use now
end)
gifts:FireServer("Options", friend.UserId)      -- when a friend is picked
gifts:FireServer("Ask", "GiftVip", friend.UserId) -- the server raises Roblox's prompt
```

### `shared.GiftAPI` (server)

| Function | Purpose |
| --- | --- |
| `RegisterKind(kind, { can, give, ready? })` | A new kind of gift. `can(friend, item)` says whether it may be bought for them now. `give(friend, item)` hands it over **without yielding** and returns `true` if something was given. `ready(friend, item)` returning `false` makes an arrived gift wait, for example until they have a character. |
| `CanGift(friend, key)` → `boolean` | |
| `State(player)` | The live saved lists: `{ pending, out, incoming }` |

## 4. Remotes

| Remote | Direction | Payload |
| --- | --- | --- |
| `GiftAction` | client → server | `("Options", userId)`, `("Ask", key, userId)`. One per 0.5 s; anything else is ignored. |
| `GiftAction` | server → client | `("Options", userId, keys)`, `("Sent", key, friendName)`, `("Got", key, fromName, fallbackPaid?)`, `("Wait")` |

## 5. Verify in Studio (MCP)

Give the rows stand-in ids (in `.sandbox/` only). In Studio a gift to yourself is allowed, for solo tests.
1. **Forged:** fire `GiftAction` with numbers for keys, unknown keys, a string or NaN user id, a player who isn't here, `"Got"`: nothing changes.
2. **A gift:** `("Ask", "GiftCurrency", <you>)`, then a fake receipt through `shared.ReceiptAPI.HandleReceipt` → `PurchaseGranted`, and the currency arrives within a few seconds. The same receipt again gives nothing more.
3. **Closed prompt:** `State(player).pending` is empty again.
4. **A pass:** `Pass_VIP` turns true for the friend, not for the buyer. Asking again is refused.
5. **Cannot be used:** give the pass another way before it arrives: the fallback is paid once.
6. **Two players:** the friend leaves between the prompt and the receipt, rejoins, and has the gift.
7. `GiftRules.spec` passes.

**Verified on 2026-12-29** on the server only, in rbx-headless with a stand-in save, every other system installed and two players: steps 1 to 5, a receipt refused while the save has not landed and confirmed later without a second gift, a restricted friend, and a friend who left (the message was sent with the right contents).

**In Studio on 2026-12-29** (a local place with every system, solo Play, gifts to myself, stand-in ids): steps 1, 2, 4 and the toasts for a gift sent, received, and not usable. All 195 specs passed there. **Not verified:** Roblox's real prompt, a real purchase, and delivery between two players in real servers.

## 6. Origin

The gift option of one of my games' stores. Changed for the hub: every row has its own product (there, a row could be bought for oneself or for a friend, which needed a "clear" request before each own purchase), kinds are registered instead of a fixed list, and a gifted pass is kept by `gamepasses`. The game's store screens stay there.
