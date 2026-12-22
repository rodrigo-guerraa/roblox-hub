-- Offers a player can buy only for a while: a starter pack in their first hour, a set of packs after a
-- milestone. The window counts time in the game, saved, never the wall clock. Every number and pack here
-- is a neutral example.
local LimitedOffersConfig = {}

-- One offer:
--   key       permanent: it names the saved entry
--   opens     "join": on a new player's first visit. "milestone": when LimitedOffersAPI.Open is called
--   seconds   how long it is offered, in time played
--   grace     a receipt is still granted this long after, since Roblox's prompt may have been open
--   once      true: one purchase closes the offer for good
--   products  one (a list of contents beside the price) or up to three (side by side, best last)
-- One product: id (0 = not created yet), price (display only), title and items. An item's `kind` is
-- "currency", "spins" (monetization/prize-wheel) or one added with RegisterItemKind; `fallback` is currency
-- paid when its handler has nothing to give (already owned). `worth` is what the same thing really costs in
-- your shop, in Robux: the "2x VALUE" badge is worked out from it, so never make it up (0 = leave it out).
LimitedOffersConfig.OFFERS = {
	{
		key = "StarterPack",
		title = "Starter Pack",
		reason = "Only in your first hour!",
		opens = "join",
		seconds = 60 * 60,
		grace = 300,
		once = true,
		products = {
			{
				key = "StarterPack",
				id = 0,
				price = 79,
				title = "Starter Pack",
				items = {
					{ kind = "currency", amount = 6000, label = "6,000 coins", icon = "CoinStack", worth = 90 },
					{ kind = "spins", amount = 5, label = "5 wheel spins", icon = "Star", worth = 99 },
				},
			},
		},
	},
	{
		key = "BigPacks",
		title = "Limited Offer",
		reason = "Well done! These packs are only here for a while.",
		opens = "milestone",
		seconds = 30 * 60,
		grace = 300,
		once = false,
		products = {
			{
				key = "BigPackSmall",
				id = 0,
				price = 79,
				title = "Coin Pack",
				items = {
					{ kind = "currency", amount = 10000, label = "10,000 coins", icon = "CoinStack", worth = 150 },
				},
			},
			{
				key = "BigPackLarge",
				id = 0,
				price = 199,
				title = "Mega Pack",
				items = {
					{ kind = "currency", amount = 30000, label = "30,000 coins", icon = "CashBag", worth = 450 },
					{ kind = "spins", amount = 5, label = "5 wheel spins", icon = "Star", worth = 99 },
				},
			},
		},
	},
}

-- a save with any of these set (a positive number or a non-empty table) belongs to a returning player, whose
-- first hour is long gone: a "join" offer added later never opens for them
LimitedOffersConfig.RETURNING_FIELDS = { "totalEarned" }

-- item kinds that are always a paid random item. PaidRandomItemsConfig.BLOCKED_PRODUCT_KINDS counts too, so
-- "currency" follows the same switch as your currency packs
LimitedOffersConfig.RANDOM_KINDS = { spins = true }

-- The card pops up by itself once per offer. With monetization/offer-prompts installed it takes a turn under
-- that system's limits; without it, this many seconds into the visit
LimitedOffersConfig.POPUP_AFTER = 180
LimitedOffersConfig.POPUP_RETRY = 5
-- a pop-up that arrives over an open window waits this long for a quiet moment, then gives up
LimitedOffersConfig.POPUP_WAIT = 60
-- under this many seconds left the countdown turns red
LimitedOffersConfig.HURRY = 300
-- Studio only: offers whose products all have id 0 are shown too, so the cards can be seen
LimitedOffersConfig.ALLOW_UNLISTED_IN_STUDIO = true

LimitedOffersConfig.HUD_ORDER = 2
LimitedOffersConfig.PRODUCT_KIND = "limited_offer"
LimitedOffersConfig.GRANT_SOURCE = "limited_offer"
LimitedOffersConfig.REMOTE = "LimitedOffer"
-- + the offer's key: when it ends, in server time (nil = not on offer to this player)
LimitedOffersConfig.ENDS_ATTRIBUTE = "LimitedEnds_"

return LimitedOffersConfig
