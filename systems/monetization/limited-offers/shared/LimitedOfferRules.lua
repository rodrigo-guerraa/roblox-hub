--!strict
-- The pure rules of limited offers: when a window opens, how long is left, what is a paid random item and
-- what a pack is worth. The server and the card use the same ones.
local LimitedOfferRules = {}

export type Item = {
	kind: string,
	amount: number?,
	label: string,
	icon: string?,
	worth: number?,
	fallback: number?,
}
export type Product = { key: string, id: number, price: number, title: string, items: { Item } }
export type Offer = {
	key: string,
	title: string,
	reason: string?,
	opens: string,
	seconds: number,
	grace: number,
	once: boolean,
	products: { Product },
}
export type Entry = { opened: boolean, played: number, bought: boolean, shown: boolean }

local function positive(value: any): boolean
	return type(value) == "number" and value == value and value > 0
end

function LimitedOfferRules.returning(save: any, fields: { string }): boolean
	if type(save) ~= "table" then
		return false
	end
	for _, field in fields do
		local value = save[field]
		if positive(value) or (type(value) == "table" and next(value) ~= nil) then
			return true
		end
	end
	return false
end

-- the offer's saved entry made sane, or a fresh one: a "join" offer is open for a new player and already over
-- for a returning one; a "milestone" offer waits
function LimitedOfferRules.entry(offer: Offer, saved: any, returning: boolean): Entry
	if type(saved) ~= "table" then
		local over = offer.opens == "join" and returning
		return {
			opened = offer.opens == "join",
			played = if over then offer.seconds + offer.grace else 0,
			bought = false,
			shown = false,
		}
	end
	local played = saved.played
	local sane = type(played) == "number" and played == played and played >= 0
	return {
		opened = saved.opened == true,
		-- a broken count ends the window rather than starting it again
		played = if sane then played else offer.seconds + offer.grace,
		bought = saved.bought == true,
		shown = saved.shown == true,
	}
end

-- whether it can be bought now; `extra` seconds past the end still count (the grace, for receipts)
function LimitedOfferRules.isOpen(offer: Offer, entry: Entry, extra: number?): boolean
	if not entry.opened or (offer.once and entry.bought) then
		return false
	end
	return entry.played < offer.seconds + math.max(extra or 0, 0)
end

function LimitedOfferRules.left(offer: Offer, entry: Entry): number
	return if LimitedOfferRules.isOpen(offer, entry) then offer.seconds - entry.played else 0
end

-- opens a milestone's window, once ever
function LimitedOfferRules.open(entry: Entry): boolean
	if entry.opened then
		return false
	end
	entry.opened, entry.played, entry.shown = true, 0, false
	return true
end

-- counts time in the game, through the grace so that it ends too
function LimitedOfferRules.step(offer: Offer, entry: Entry, elapsed: number)
	if positive(elapsed) and LimitedOfferRules.isOpen(offer, entry, offer.grace) then
		entry.played += elapsed
	end
end

-- a pack with anything in it that buys a random roll is a paid random item as a whole
function LimitedOfferRules.isRandom(product: Product, ...: { [string]: boolean }): boolean
	for _, kinds in { ... } do
		for _, item in product.items do
			if kinds[item.kind] == true then
				return true
			end
		end
	end
	return false
end

-- what the contents cost apart, in Robux, and how many whole times the price that is
function LimitedOfferRules.value(product: Product): (number, number)
	local total = 0
	for _, item in product.items do
		total += if positive(item.worth) then item.worth :: number else 0
	end
	return total, if positive(product.price) then math.floor(total / product.price) else 0
end

function LimitedOfferRules.find(offers: { Offer }, key: any): Offer?
	for _, offer in offers do
		if offer.key == key then
			return offer
		end
	end
	return nil
end

function LimitedOfferRules.clock(seconds: number): string
	local whole = math.max(math.ceil(seconds), 0)
	if whole >= 3600 then
		return string.format("%d:%02d:%02d", whole // 3600, whole % 3600 // 60, whole % 60)
	end
	return string.format("%d:%02d", whole // 60, whole % 60)
end

return LimitedOfferRules
