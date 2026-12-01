local Icons = require(script.Parent:WaitForChild("Icons"))

local C = Color3.fromRGB

return {
	Title = "MY GAME",

	Currency = {
		icon = Icons.Coin,
		prefix = "$",
		rateSuffix = "/s",
		showIncome = true,
		attribute = "Currency",
		incomeAttribute = "IncomePerSecond",
	},

	-- the level label and bar under the currency pill; shown only while the player has the `attribute` attribute
	Level = {
		enabled = true,
		prefix = "Lvl ",
		attribute = "Level",
		xpAttribute = "LevelXP",
		xpNeededAttribute = "LevelXPNeeded",
	},

	-- a Settings tile and window (MUSIC and SFX switches); when on, it replaces the Music mute tile
	Settings = {
		enabled = true,
		buttonOrder = 9,
	},

	LoadingScreen = {
		enabled = true,
		icon = Icons.Star,
		timeout = 10,
		-- each entry: "EventName", or { event = "UpdateX", request = "RequestX" } to re-pull a payload another script consumed
		waitEvents = {},
		waitAttributes = { "Currency" },
		topColor = C(64, 150, 255),
		bottomColor = C(36, 96, 214),
		barColor = C(92, 214, 46),
	},

	Music = {
		enabled = true,
		muteButton = true,
		buttonOrder = 9,
		tracks = {
			{ id = "rbxassetid://1842776748", volume = 0.22 },
			{ id = "rbxassetid://1836676241", volume = 0.22 },
			{ id = "rbxassetid://1839151320", volume = 0.22 },
		},
		ambience = nil,
	},

	-- extra or replacement SoundFX entries: name = { id, volume?, pitch? }
	Sounds = {},
}
