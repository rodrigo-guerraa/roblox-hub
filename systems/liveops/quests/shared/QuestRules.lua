-- The pure rules of quests: amounts and rewards by level, dealing quick quests, the hourly set every
-- server agrees on, and the hourly save. Every function takes an optional config (defaults to QuestConfig).
local QuestConfig = require(script.Parent:WaitForChild("QuestConfig"))

local QuestRules = {}

local function cfg(config)
	return config or QuestConfig
end

local function finite(value)
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function find(list, id)
	for _, row in list do
		if row.id == id then
			return row
		end
	end
	return nil
end

function QuestRules.template(id, config)
	local c = cfg(config)
	return find(c.QUICK, id) or find(c.HOURLY, id)
end

function QuestRules.cleanLevel(level, config)
	if not finite(level) then
		return 1
	end
	return math.clamp(math.floor(level), 1, cfg(config).MAX_LEVEL)
end

function QuestRules.rate(level, config)
	local rate = cfg(config).RATE
	return rate.base + rate.perLevel * QuestRules.cleanLevel(level, config)
end

-- the amount a template asks at this level, as shown ("Collect 14")
function QuestRules.amount(row, level, config)
	local base, step, every, max = row.amount[1], row.amount[2], row.amount[3], row.amount[4]
	return math.min(base + step * (QuestRules.cleanLevel(level, config) // math.max(every, 1)), max)
end

local function kindOf(row, kindId)
	for _, kind in row.kinds or {} do
		if kind.id == kindId then
			return kind
		end
	end
	return nil
end

-- a quest made from a template for this level (and kind, for a template that names one)
function QuestRules.build(id, level, kindId, config)
	local row = QuestRules.template(id, config)
	if not row then
		return nil
	end
	local kind = kindOf(row, kindId)
	if row.kinds and not kind then
		return nil
	end
	local shown = QuestRules.amount(row, level, config)
	local minutes = row.total or (shown * (row.minutes or 0))
	local least = cfg(config).RATE.least
	return {
		id = id,
		kind = kind and kind.id or nil,
		text = string.format(row.text, shown, kind and (shown == 1 and kind.one or kind.many) or ""),
		goal = shown * row.per,
		have = 0,
		per = row.per,
		clock = row.clock == true,
		reward = math.max(math.floor(minutes * QuestRules.rate(level, config) + 0.5), least),
		done = false,
	}
end

-- whether a reported event moves a quest on
function QuestRules.matches(quest, event, kind, config)
	local row = QuestRules.template(quest.id, config)
	if not row or row.event ~= event or quest.done then
		return false
	end
	return quest.kind == nil or quest.kind == kind
end

-- moves a quest on; true when this reached its goal (it is marked done, so it pays once)
function QuestRules.advance(quest, amount)
	if quest.done or not finite(amount) or amount <= 0 then
		return false
	end
	quest.have = math.min(quest.have + amount, quest.goal)
	if quest.have >= quest.goal then
		quest.done = true
		return true
	end
	return false
end

local function pick(list, roll)
	local clamped = finite(roll) and math.clamp(roll, 0, 0.999999) or 0
	return list[math.floor(clamped * #list) + 1]
end

-- One new quick quest: a template the player does not hold (`taken`), not the one it replaces while
-- there is another choice (`avoid`), naming a kind no other quest names when it can. Rolls are 0..1.
function QuestRules.quick(context, templateRoll, kindRoll, config)
	local options = {}
	for _, row in cfg(config).QUICK do
		if not context.taken[row.id] then
			table.insert(options, row)
		end
	end
	if #options > 1 and context.avoid then
		for index, row in options do
			if row.id == context.avoid then
				table.remove(options, index)
				break
			end
		end
	end
	if #options == 0 then
		return nil
	end
	local row = pick(options, templateRoll)
	local kindId = nil
	if row.kinds then
		local fresh = {}
		for _, kind in row.kinds do
			if not (context.kinds and context.kinds[kind.id]) then
				table.insert(fresh, kind)
			end
		end
		kindId = pick(#fresh > 0 and fresh or row.kinds, kindRoll).id
	end
	return QuestRules.build(row.id, context.level, kindId, config)
end

-- the hour number every server agrees on, from Unix seconds
function QuestRules.hourOf(seconds, config)
	return finite(seconds) and math.floor(seconds / cfg(config).HOUR) or 0
end

-- The hourly templates of an hour: the same on every server, because they come from the hour number
-- alone (a small fixed generator, exact in doubles).
function QuestRules.hourlySet(hour, config)
	local c = cfg(config)
	local seed = (finite(hour) and math.floor(math.abs(hour)) or 0) % 2147483646 + 1
	local pool = {}
	for _, row in c.HOURLY do
		table.insert(pool, row.id)
	end
	local set = {}
	for _ = 1, math.min(c.SLOTS, #pool) do
		for _ = 1, 3 do
			seed = (seed * 48271) % 2147483647
		end
		table.insert(set, table.remove(pool, seed % #pool + 1))
	end
	return set
end

function QuestRules.hourly(hour, level, config)
	local list = {}
	for _, id in QuestRules.hourlySet(hour, config) do
		table.insert(list, QuestRules.build(id, level, nil, config))
	end
	return list
end

function QuestRules.allDone(list)
	for _, quest in list do
		if not quest.done then
			return false
		end
	end
	return #list > 0
end

-- what is saved: the hour, the level the amounts were set for, and per quest the count and whether
-- it was paid. Goals and rewards are worked out again from the hour and that level.
function QuestRules.pack(hour, level, list, config)
	local have, paid = {}, {}
	for index, quest in list do
		have[index] = quest.have
		paid[index] = quest.done
	end
	return { hour = hour, level = QuestRules.cleanLevel(level, config), have = have, paid = paid }
end

-- this hour's quests from a save: the saved ones if they are this hour's, else a fresh set for
-- `level`. Returns the list and the level it was made for.
function QuestRules.restore(saved, hour, level, config)
	if type(saved) ~= "table" or saved.hour ~= hour or not finite(saved.level) then
		return QuestRules.hourly(hour, level, config), QuestRules.cleanLevel(level, config)
	end
	local made = QuestRules.cleanLevel(saved.level, config)
	local list = QuestRules.hourly(hour, made, config)
	local have = type(saved.have) == "table" and saved.have or {}
	local paid = type(saved.paid) == "table" and saved.paid or {}
	for index, quest in list do
		if paid[index] == true then
			quest.have = quest.goal
			quest.done = true
		elseif finite(have[index]) and have[index] > 0 then
			quest.have = math.min(have[index], quest.goal)
		end
	end
	return list, made
end

return QuestRules
