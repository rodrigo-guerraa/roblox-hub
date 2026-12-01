-- Quests: Quick (three per visit, each replaced a moment after it pays) and Hourly (three a clock
-- hour, the same set on every server, saved). Progress comes from QuestAPI.Track on the server; the
-- templates below are neutral examples. Rules live in QuestRules (pure, spec'd).
local QuestConfig = {}

QuestConfig.SLOTS = 3
-- seconds a finished quick quest stays ticked before a new one takes its place
QuestConfig.QUICK_PAUSE = 20
QuestConfig.HOUR = 3600

-- the player's level, read from this Player attribute (1 when the game has none): amounts and
-- rewards grow with it
QuestConfig.LEVEL_ATTRIBUTE = "Level"
QuestConfig.MAX_LEVEL = 1000
-- currency a minute of quest work pays: base + perLevel x level, never under `least`
QuestConfig.RATE = { base = 10, perLevel = 0.25, least = 5 }
QuestConfig.GRANT_SOURCE = "quest"

-- Templates. Fields:
--   id       unique, saved in the hourly set: never reuse one for a different quest
--   event    what QuestAPI.Track reports ("Alive" = seconds alive is counted by the server itself,
--            and resets on death)
--   kinds    optional: the quest names one of these ({ id, one, many }); only that kind counts
--   text     string.format pattern: the amount, then the kind's name
--   amount   { base, step, every, max }: base + step for every `every` levels, at most max
--   per      counted units per shown unit (60 for a minute of "Alive")
--   clock    show the count as m:ss
--   minutes  minutes of play one shown unit is worth (quick); `total` fixes the whole quest (hourly)
QuestConfig.QUICK = {
	{
		id = "collect",
		event = "Collect",
		text = "Collect %d orbs",
		amount = { 12, 2, 25, 30 },
		per = 1,
		minutes = 0.08,
	},
	{
		id = "play",
		event = "Alive",
		text = "Play %d minutes",
		amount = { 2, 1, 100, 4 },
		per = 60,
		clock = true,
		minutes = 0.5,
	},
	{ id = "level", event = "Level", text = "Gain %d levels", amount = { 3, 1, 50, 8 }, per = 1, minutes = 0.4 },
	{ id = "spend", event = "Spend", text = "Spend %d coins", amount = { 100, 50, 10, 2000 }, per = 1, minutes = 0.01 },
	{
		id = "gather",
		event = "Gather",
		kinds = {
			{ id = "Wood", one = "log", many = "logs" },
			{ id = "Stone", one = "stone", many = "stones" },
		},
		text = "Gather %d %s",
		amount = { 5, 1, 20, 15 },
		per = 1,
		minutes = 0.15,
	},
}

QuestConfig.HOURLY = {
	{ id = "hCollect", event = "Collect", text = "Collect %d orbs", amount = { 70, 1, 4, 120 }, per = 1, total = 10 },
	{
		id = "hPlay",
		event = "Alive",
		text = "Play %d minutes",
		amount = { 20, 0, 1, 20 },
		per = 60,
		clock = true,
		total = 10,
	},
	{ id = "hLevel", event = "Level", text = "Gain %d levels", amount = { 10, 1, 20, 20 }, per = 1, total = 10 },
	{ id = "hSpend", event = "Spend", text = "Spend %d coins", amount = { 1000, 100, 5, 20000 }, per = 1, total = 10 },
}

QuestConfig.WINDOW_TABS = { "Quick", "Hourly" }
-- Player attributes that hide the panel while truthy (a main menu, a death screen)
QuestConfig.HIDE_ATTRIBUTES = {}
QuestConfig.ATTRIBUTE = "QuestsJson"
QuestConfig.REMOTE_DONE = "QuestDone"

return QuestConfig
