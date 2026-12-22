-- The prize wheel: spins bought with Robux (and an optional free spin) roll one prize each. A spin
-- that can be bought is a paid random item: the odds are shown before purchase and restricted
-- players never see or spin it (see the README). Every number here is a neutral example.
local PrizeWheelConfig = {}

-- One spin rolls one enabled row by weight. Fields: key (unique, never reused), kind ("currency" is
-- built in; others need PrizeWheelAPI.RegisterPrizeKind), weight, amount, label (full name), chip
-- (short name on the wheel), featured (the top prize shown in the middle), enabled (false = off
-- everywhere: not rolled, not drawn, not in the odds).
PrizeWheelConfig.PRIZES = {
	{ key = "Coins100", kind = "currency", weight = 40.5, amount = 100, label = "100 coins", chip = "100" },
	{ key = "Coins250", kind = "currency", weight = 25, amount = 250, label = "250 coins", chip = "250" },
	{ key = "Coins500", kind = "currency", weight = 15, amount = 500, label = "500 coins", chip = "500" },
	{ key = "Coins1K", kind = "currency", weight = 10, amount = 1000, label = "1,000 coins", chip = "1K" },
	{ key = "Coins2500", kind = "currency", weight = 6, amount = 2500, label = "2,500 coins", chip = "2.5K" },
	{ key = "Coins5K", kind = "currency", weight = 3, amount = 5000, label = "5,000 coins", chip = "5K" },
	{
		key = "Coins25K",
		kind = "currency",
		weight = 0.5,
		amount = 25000,
		label = "25,000 coins",
		chip = "25K",
		featured = true,
	},
}

-- Developer products that sell spins. id 0 = not on sale yet; price is display-only; tag is the caption over
-- the pack (optional).
PrizeWheelConfig.SPIN_PRODUCTS = {
	{ id = 0, spins = 1, price = 25, label = "1 Spin", tag = "Small pack" },
	{ id = 0, spins = 5, price = 99, label = "5 Spins", tag = "Popular" },
	{ id = 0, spins = 12, price = 199, label = "12 Spins", tag = "Best deal" },
}
-- the ReceiptAPI kind of those products: add it to PaidRandomItemsConfig.BLOCKED_PRODUCT_KINDS
PrizeWheelConfig.PRODUCT_KIND = "spins"

-- one free spin every `every` seconds (saved), off by default
PrizeWheelConfig.FREE_SPIN = { enabled = false, every = 24 * 3600 }
-- free spins the server gives by itself, all off by default (perDay, day or spins = 0 is off)
PrizeWheelConfig.FREE_SPINS = {
	-- a spin per `every` seconds of active play (alive, and moved `moved` studs within the last `idle`
	-- seconds), at most `perDay` in a UTC day; progress is saved between visits
	playtime = { every = 30 * 60, perDay = 0, idle = 60, moved = 4 },
	-- every hourly quest of an hour done (liveops/quests): once per hour, at most `perDay` a UTC day
	quests = { spins = 1, perDay = 0 },
	-- day `day` of the daily streak (liveops/daily-reward), and every `day` days after when `repeats`
	streak = { day = 7, spins = 0, repeats = true },
	-- a restricted player has no wheel: each quest, streak or GiveSpins spin pays this much currency instead
	restrictedCurrency = 300,
}
-- seconds between two spin requests from one player
PrizeWheelConfig.SPIN_GAP = 0.5
PrizeWheelConfig.GRANT_SOURCE = "prize_wheel"

-- how rare a prize looks, from its chance in percent: a word and a colour, never part of the roll
PrizeWheelConfig.RARITIES = {
	{ name = "Legendary", below = 1, color = Color3.fromRGB(255, 196, 40) },
	{ name = "Epic", below = 5, color = Color3.fromRGB(176, 96, 255) },
	{ name = "Rare", below = 10, color = Color3.fromRGB(58, 150, 255) },
	{ name = "Uncommon", below = 25, color = Color3.fromRGB(80, 196, 72) },
	{ name = "Common", below = math.huge, color = Color3.fromRGB(150, 150, 166) },
}
-- printed under the odds, e.g. what a prize pays instead when the player already has it
PrizeWheelConfig.NOTE = "Every chance is exact and is the chance the server rolls with."

-- the needle's run: whole turns before it settles on the prize, and how long that takes
PrizeWheelConfig.SPIN_SECONDS = 4
PrizeWheelConfig.TURNS = 3

PrizeWheelConfig.WINDOW_KEY = "Wheel"
PrizeWheelConfig.HUD_ORDER = 5
PrizeWheelConfig.REMOTE_ACTION = "WheelAction"
PrizeWheelConfig.REMOTE_RESULT = "WheelResult"
PrizeWheelConfig.REMOTE_NOTICE = "WheelNotice"
PrizeWheelConfig.SPINS_ATTRIBUTE = "WheelSpins"
PrizeWheelConfig.FREE_ATTRIBUTE = "WheelFreeAt"
-- the next playtime spin: its server time while play counts, or the seconds still to play while it waits
PrizeWheelConfig.PLAY_ENDS_ATTRIBUTE = "WheelPlayEnds"
PrizeWheelConfig.PLAY_LEFT_ATTRIBUTE = "WheelPlayLeft"

return PrizeWheelConfig
