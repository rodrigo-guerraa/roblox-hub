--!strict
-- The free spins the server gives by itself: active play, a full set of hourly quests, the daily
-- streak. Pure, so the server and the specs share it. Saved as `wheelFree`; `day` is a UTC date and
-- the daily counts belong to it. Every function takes optional rules (PrizeWheelConfig.FREE_SPINS).
local PrizeWheelConfig = require(script.Parent:WaitForChild("PrizeWheelConfig"))

local FreeSpins = {}

export type Saved = {
	day: string,
	played: number,
	playGiven: number,
	questHour: number,
	questGiven: number,
}

export type Rules = {
	playtime: { every: number, perDay: number, idle: number, moved: number },
	quests: { spins: number, perDay: number },
	streak: { day: number, spins: number, repeats: boolean },
	restrictedCurrency: number,
}

-- one step never counts more than this many seconds, so a stalled server gives nothing away
FreeSpins.MAX_STEP = 5

local function count(value: any): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return value
end

-- a sane copy of a saved table (anything broken counts as nothing done)
function FreeSpins.clean(saved: any): Saved
	local raw = if type(saved) == "table" then saved else {}
	return {
		day = if type(raw.day) == "string" then raw.day else "",
		played = count(raw.played),
		playGiven = math.floor(count(raw.playGiven)),
		questHour = math.floor(count(raw.questHour)),
		questGiven = math.floor(count(raw.questGiven)),
	}
end

function FreeSpins.today(now: number): string
	return os.date("!%Y-%m-%d", now) :: string
end

-- a new UTC day clears the day's counts; progress towards the next playtime spin is kept
function FreeSpins.rollDay(state: Saved, today: string)
	if state.day ~= today then
		state.day = today
		state.playGiven = 0
		state.questGiven = 0
	end
end

-- counts `elapsed` seconds of active play; returns the spins earned (0 or 1). Nothing is counted
-- once the day's cap is reached
function FreeSpins.play(state: Saved, elapsed: number, today: string, rules: Rules?): number
	local rule = (rules or PrizeWheelConfig.FREE_SPINS).playtime
	FreeSpins.rollDay(state, today)
	if state.playGiven >= rule.perDay or elapsed ~= elapsed or elapsed <= 0 then
		return 0
	end
	state.played += math.min(elapsed, FreeSpins.MAX_STEP)
	if state.played < rule.every then
		return 0
	end
	state.played = math.min(state.played - rule.every, rule.every)
	state.playGiven += 1
	return 1
end

-- seconds of active play before the next playtime spin, or nil when today's are all given (or off)
function FreeSpins.playLeft(state: Saved, today: string, rules: Rules?): number?
	local rule = (rules or PrizeWheelConfig.FREE_SPINS).playtime
	local given = if state.day == today then state.playGiven else 0
	if given >= rule.perDay then
		return nil
	end
	return math.max(rule.every - state.played, 0)
end

-- every hourly quest of `hour` is done: the spins it pays (once per hour, capped per day)
function FreeSpins.quests(state: Saved, hour: number, today: string, rules: Rules?): number
	local rule = (rules or PrizeWheelConfig.FREE_SPINS).quests
	FreeSpins.rollDay(state, today)
	if rule.spins < 1 or hour == state.questHour or state.questGiven >= rule.perDay then
		return 0
	end
	state.questHour = hour
	state.questGiven += 1
	return rule.spins
end

-- the spins a claim on day `day` of the daily streak pays
function FreeSpins.streak(day: number, rules: Rules?): number
	local rule = (rules or PrizeWheelConfig.FREE_SPINS).streak
	if rule.day < 1 or rule.spins < 1 or day < 1 then
		return 0
	end
	return if day == rule.day or (rule.repeats and day % rule.day == 0) then rule.spins else 0
end

return FreeSpins
