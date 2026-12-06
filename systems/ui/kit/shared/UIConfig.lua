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

	-- console and TV (client/Gamepad.lua). B closes the top window and View focuses the HUD menu; `buttons` adds
	-- the game's own actions, named in texts as {action} (Gamepad.format) and drawn by UIStyle.glyph
	Gamepad = {
		buttons = {},
		-- keyboard shortcut -> the gamepad button that opens the same screen, e.g. [Enum.KeyCode.B] = Enum.KeyCode.DPadRight
		keyAliases = {},
		-- on a TV (GuiService:IsTenFootInterface) text may grow this much past its cap, where its box has room
		tvTextScale = 1.3,
		-- and the HUD keeps this share of the width and height clear at the edges (the title-safe area)
		tvSafeEdge = 0.05,
	},

	-- extra or replacement SoundFX entries: name = { id, volume?, pitch? }
	Sounds = {},
}
