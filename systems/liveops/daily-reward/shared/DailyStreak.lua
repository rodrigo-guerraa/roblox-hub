-- The daily streak's pure rules. Saved as `dailyReward = { date = "YYYY-MM-DD" (UTC), streak = n }`.
local DailyRewardConfig = require(script.Parent:WaitForChild("DailyRewardConfig"))

local DailyStreak = {}

function DailyStreak.clean(saved)
	if type(saved) ~= "table" or type(saved.date) ~= "string" or type(saved.streak) ~= "number" then
		return { date = "", streak = 0 }
	end
	local streak = saved.streak == saved.streak and math.clamp(math.floor(saved.streak), 0, 1e6) or 0
	return { date = saved.date, streak = streak }
end

-- today's and yesterday's UTC dates for Unix time `now`
function DailyStreak.dates(now)
	return os.date("!%Y-%m-%d", now), os.date("!%Y-%m-%d", now - 86400)
end

-- seconds until the next UTC midnight, when the next claim opens
function DailyStreak.untilNext(now)
	return 86400 - now % 86400
end

-- can it be claimed today, which day of the streak that is, and what it pays
function DailyStreak.next(saved, today, yesterday, rewards)
	rewards = rewards or DailyRewardConfig.REWARDS
	local last = DailyStreak.clean(saved)
	local day
	if last.date == today then
		day = last.streak
	elseif last.date == yesterday then
		day = last.streak + 1
	else
		day = 1
	end
	day = math.max(day, 1)
	return last.date ~= today, day, rewards[math.min(day, #rewards)]
end

return DailyStreak
