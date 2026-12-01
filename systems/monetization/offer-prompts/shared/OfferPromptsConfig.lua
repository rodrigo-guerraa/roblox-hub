-- When the game raises Roblox's own purchase prompt by itself, at moments the game reports through
-- shared.OffersAPI.Moment. The server keeps every limit; the client only raises the prompt it is sent.
local OfferPromptsConfig = {}

OfferPromptsConfig.LIMITS = {
	-- no prompt in the first minutes of a visit
	firstAfter = 180,
	-- at most one prompt every `gap` seconds, and `perVisit` in a visit; a prompt sent counts,
	-- bought or closed
	gap = 300,
	perVisit = 4,
	-- never within this many seconds of a fight (see COMBAT_ATTRIBUTE)
	combatSeconds = 8,
}

-- Moments, by name. Fields:
--   every   the prompt may come on every Nth time the moment happens (1 = each time)
--   burst   optional { count, window }: the moment only counts once `count` happen inside `window` s
--   offers  candidates in order; the first that can be sold to this player is prompted:
--           { pass = "<GamepassConfig key>" } skipped when owned (or not known yet) or policy-blocked
--           { product = <developer product id>, name = "..." } skipped when id is 0 or the receipt
--           would be blocked for this player
-- The names and offers below are examples: report your own moments where they really happen.
OfferPromptsConfig.MOMENTS = {
	-- the player pressed Buy without enough currency: a direct answer to a press, so not thinned out
	short_of_currency = { every = 1, offers = { { pass = "DOUBLE_CURRENCY" } } },
	-- progress came fast: offer the pass that speeds it up
	levelled_fast = { every = 1, burst = { count = 5, window = 90 }, offers = { { pass = "DOUBLE_CURRENCY" } } },
	-- a run of something hard ended in failure: every third time, a helping product
	failed = { every = 3, offers = { { product = 0, name = "Extra Life" } } },
}

-- Player attributes that hold every prompt while truthy (a main menu, a death screen, a cutscene)
OfferPromptsConfig.HOLD_ATTRIBUTES = {}
-- a number holding workspace:GetServerTimeNow() of the last hit given or taken, on the Player or
-- its character; "" = the game has no fights
OfferPromptsConfig.COMBAT_ATTRIBUTE = "LastCombat"
-- set by monetization/paid-random-items once Roblox's policy lookup has answered
OfferPromptsConfig.POLICY_ATTRIBUTE = "PaidRandomRestricted"
-- Studio only: candidates with id 0 may be "prompted" (the client shows a notice) to test moments
OfferPromptsConfig.ALLOW_UNLISTED_IN_STUDIO = true

OfferPromptsConfig.REMOTE_OFFER = "Offer"

return OfferPromptsConfig
