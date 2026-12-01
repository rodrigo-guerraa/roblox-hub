local GamepassConfig = {}

-- every pass counts as owned in Studio playtests (never in a live server)
GamepassConfig.FORCE_OWNED_IN_STUDIO = false

GamepassConfig.ATTRIBUTE_PREFIX = "Pass_"

-- Ownership lookups. A failed UserOwnsGamePassAsync is "not known yet" (counts as not owned) and is
-- asked again every `retry` seconds; after a purchase prompt says "bought", the lookup repeats every
-- `confirmEvery` seconds for up to `confirm` seconds, because Roblox's own answer can lag behind it.
GamepassConfig.CHECK = { attempts = 3, retry = 30, confirm = 300, confirmEvery = 5 }

-- id 0 = not on sale yet. price is display-only and must match the Creator Dashboard.
-- `includes` makes a bundle: owning it counts as owning each listed key too.
GamepassConfig.Passes = {
	{ key = "DOUBLE_CURRENCY", id = 0, price = 49, title = "2x Money", description = "Double all your earnings" },
	{
		key = "OFFLINE_BOOSTER",
		id = 0,
		price = 15,
		title = "Offline Booster",
		description = "Earn full income while you're away",
	},
	{
		key = "VIP",
		id = 0,
		price = 55,
		title = "VIP",
		description = "2x Money and the Offline Booster in one pass",
		includes = { "DOUBLE_CURRENCY", "OFFLINE_BOOSTER" },
	},
}

GamepassConfig.ByKey = {}
for _, def in ipairs(GamepassConfig.Passes) do
	GamepassConfig.ByKey[def.key] = def
end

function GamepassConfig.Attribute(key)
	return GamepassConfig.ATTRIBUTE_PREFIX .. key
end

-- what a player has, from the passes they own themselves: a bundle adds its keys. A key is on or
-- off; owning a bundle and one of its passes never counts twice.
function GamepassConfig.Effective(owned, passes)
	local out = {}
	for _, def in ipairs(passes or GamepassConfig.Passes) do
		if owned[def.key] == true then
			out[def.key] = true
			for _, key in ipairs(def.includes or {}) do
				out[key] = true
			end
		end
	end
	return out
end

-- the config row for a pass id (nil for 0 or an unknown id)
function GamepassConfig.ById(id)
	if type(id) ~= "number" or id == 0 then
		return nil
	end
	for _, def in ipairs(GamepassConfig.Passes) do
		if def.id == id then
			return def
		end
	end
	return nil
end

return GamepassConfig
