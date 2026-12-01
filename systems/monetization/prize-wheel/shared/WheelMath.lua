-- The wheel's pure maths. The roll and the printed odds both come from OddsDisclosure over the same
-- rows, so what the window shows is exactly what the server rolls. Every function takes an optional
-- config (defaults to PrizeWheelConfig).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OddsDisclosure = require(ReplicatedStorage:WaitForChild("OddsDisclosure"))
local PrizeWheelConfig = require(script.Parent:WaitForChild("PrizeWheelConfig"))

local WheelMath = {}

local function prizes(config)
	return (config or PrizeWheelConfig).PRIZES
end

-- a row can be won: switched on, a positive chance, a key and a kind
function WheelMath.prizeOn(prize)
	return type(prize) == "table"
		and prize.enabled ~= false
		and type(prize.weight) == "number"
		and prize.weight > 0
		and type(prize.key) == "string"
		and type(prize.kind) == "string"
end

-- the enabled rows in config order: also the segments of the wheel
function WheelMath.segments(config)
	local out = {}
	for _, prize in prizes(config) do
		if WheelMath.prizeOn(prize) then
			table.insert(out, prize)
		end
	end
	return out
end

-- one OddsDisclosure group per prize, so every row's chance is weight / total
local function oddsTable(config)
	local groups, weights = {}, {}
	for _, prize in WheelMath.segments(config) do
		table.insert(groups, { key = prize.key, items = { { name = prize.key, prize = prize } } })
		weights[prize.key] = prize.weight
	end
	return groups, weights
end

local function always()
	return true
end

-- every prize with its exact chance in percent, rarest first; sums to 100
function WheelMath.odds(config)
	local groups, weights = oddsTable(config)
	local out = {}
	for _, entry in OddsDisclosure.Items(groups, weights, always) do
		table.insert(out, { prize = entry.item.prize, percent = entry.percent })
	end
	table.sort(out, function(a, b)
		if a.percent ~= b.percent then
			return a.percent < b.percent
		end
		return a.prize.key < b.prize.key
	end)
	return out
end

function WheelMath.chanceOf(key, config)
	for _, entry in WheelMath.odds(config) do
		if entry.prize.key == key then
			return entry.percent
		end
	end
	return 0
end

-- the server's roll, over the same table the odds come from; nil when nothing can be won
function WheelMath.roll(rng, config)
	local groups, weights = oddsTable(config)
	local item = OddsDisclosure.Roll(groups, weights, always, rng)
	return item and item.prize or nil
end

function WheelMath.byKey(key, config)
	for _, prize in WheelMath.segments(config) do
		if prize.key == key then
			return prize
		end
	end
	return nil
end

-- the prize in the wheel's middle: the `featured` row, else the rarest
function WheelMath.top(config)
	local segments = WheelMath.segments(config)
	for _, prize in segments do
		if prize.featured then
			return prize
		end
	end
	local odds = WheelMath.odds(config)
	return odds[1] and odds[1].prize or nil
end

function WheelMath.rarity(percent, config)
	local tiers = (config or PrizeWheelConfig).RARITIES
	for _, tier in tiers do
		if percent < tier.below then
			return tier
		end
	end
	return tiers[#tiers]
end

-- How many slots the highlight steps from `from` to land on `target` (1-based, `count` slots): at
-- least `turns` whole turns, then on to the target; never zero.
function WheelMath.hops(from, target, count, turns)
	if count < 1 then
		return 0
	end
	local gap = (target - from) % count
	local total = math.max(turns, 0) * count + gap
	return if total == 0 then count else total
end

-- the slot the highlight is on after `step` hops from `from`
function WheelMath.slotAfter(from, step, count)
	return (from - 1 + step) % count + 1
end

-- an ease-out over the run, so the highlight slows into the prize
function WheelMath.ease(t)
	return 1 - (1 - math.clamp(t, 0, 1)) ^ 4
end

-- "12.5%", "0.5%", "40%": as many decimals as the chance needs, at most two
function WheelMath.formatPercent(percent)
	local text = string.format("%.2f", percent)
	text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "")
	return text .. "%"
end

return WheelMath
