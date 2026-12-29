-- What a player can buy for another player in the server. Every row is a developer product of its own, used
-- only for gifts, so a purchase for oneself can never be mistaken for one. The rows are neutral examples.
local GiftConfig = {}

-- One row:
--   key       permanent: it names the saved gift
--   id        0 = not created yet (cannot be bought)
--   price     display only
--   kind      "currency" (`amount`), "pass" (`pass`: a GamepassConfig key) or one added with GiftAPI.RegisterKind
--   fallback  currency paid instead when the friend can no longer use the gift by the time it arrives
-- A row that holds a random roll (wheel spins, a mystery box) is a paid random item: leave it out.
GiftConfig.ITEMS = {
	{ key = "GiftCurrency", id = 0, price = 15, title = "5,000 coins", kind = "currency", amount = 5000 },
	{ key = "GiftVip", id = 0, price = 55, title = "VIP", kind = "pass", pass = "VIP", fallback = 20000 },
}

-- kinds that are never a gift, whatever the list above says
GiftConfig.RANDOM_KINDS = { spins = true }

GiftConfig.REMOTE = "GiftAction"
GiftConfig.MESSAGE = "gift"
GiftConfig.PRODUCT_KIND = "gift"
GiftConfig.GRANT_SOURCE = "gift"

GiftConfig.ASK_COOLDOWN = 0.5
-- a prompt Roblox says was paid holds its place this long for the receipt that follows
GiftConfig.PAID_SECONDS = 120
GiftConfig.RETRY_SECONDS = 20
-- a buyer with this many gifts still undelivered waits
GiftConfig.MAX_OUT = 20

return GiftConfig
