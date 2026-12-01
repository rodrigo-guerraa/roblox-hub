local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Config = require(ReplicatedStorage:WaitForChild("PlaytimeGiftsConfig"))
local GiftMath = require(ReplicatedStorage:WaitForChild("GiftMath"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local Icons = require(ReplicatedStorage:WaitForChild("Icons"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))
local Notice = require(script.Parent:WaitForChild("Notice"))

local player = Players.LocalPlayer

local claimEvent = Remotes.event(Config.REMOTE_CLAIM)
local updateEvent = Remotes.event(Config.REMOTE_UPDATE)
local requestEvent = Remotes.event(Config.REMOTE_REQUEST)

local Colors, Theme = UIStyle.Colors, UIStyle.Theme

local state = nil
local receivedAt = 0
local claiming = false

local tile = UIStyle.hudButton({
	label = "Gift",
	icon = Icons.Gift,
	order = Config.HUD_ORDER,
	caption = true,
	tooltip = "Free gift",
})
local tileLabel = tile:FindFirstChild("Label", true)

local badge = UIStyle.panel(tile, {
	name = "Badge",
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.9, 0.1),
	size = UDim2.fromScale(0.34, 0.34),
	color = Colors.red,
	corner = 0.5,
	outlineWidth = 2.2,
	aspect = 1,
	z = 4,
	visible = false,
})
UIStyle.text(badge, { name = "Mark", text = "!", font = UIStyle.Fonts.title, color = Theme.white, outline = 2, z = 5 })

-- the template's timed-rewards window: a grid of gifts with their timers. Only the first can be claimed (one gift at
-- a time, as the server counts it); the others show when they will be ready and what they will pay
local GRID = 6

local win = UIStyle.window({
	name = "GiftUI",
	key = Config.WINDOW_KEY,
	title = "Rewards",
	color = UIStyle.TitleColors.Rewards,
	aspect = 1.4,
	height = 0.6,
})
local body = win.body

local grid = Instance.new("Frame")
grid.Name = "Grid"
grid.BackgroundTransparency = 1
grid.Size = UDim2.fromScale(1, 0.76)
grid.Parent = body
local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.fromScale(0.3, 0.47)
gridLayout.CellPadding = UDim2.fromScale(0.05, 0.04)
gridLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = grid

local cells = {}
for index = 1, GRID do
	local cell = Instance.new("TextButton")
	cell.Name = index == 1 and "ClaimButton" or "Gift" .. index
	cell.BackgroundTransparency = 1
	cell.AutoButtonColor = false
	cell.Text = ""
	cell.LayoutOrder = index
	cell.Parent = grid
	local image = UIStyle.image(cell, {
		name = "GiftImage",
		image = Icons.Gift,
		anchor = Vector2.new(0.5, 0),
		position = UDim2.fromScale(0.5, 0),
		size = UDim2.fromScale(1, 0.8),
	})
	local scale = Instance.new("UIScale")
	scale.Parent = image
	local timer = UIStyle.text(cell, {
		name = "Timer",
		font = UIStyle.Fonts.title,
		color = Theme.white,
		outline = 3,
		wrap = false,
		max = 40,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.52),
		size = UDim2.fromScale(0.95, 0.32),
		z = 2,
	})
	local reward = UIStyle.text(cell, {
		name = "Reward",
		font = UIStyle.Fonts.title,
		color = Colors.green,
		outline = 2,
		wrap = false,
		max = 24,
		anchor = Vector2.new(0.5, 1),
		position = UDim2.fromScale(0.5, 1),
		size = UDim2.fromScale(1, 0.2),
		z = 2,
	})
	if index == 1 then
		UIStyle.bounce(cell)
	end
	cells[index] = { cell = cell, image = image, scale = scale, timer = timer, reward = reward }
end
local claimButton = cells[1].cell
local giftScale = cells[1].scale

UIStyle.text(body, {
	name = "Heading",
	text = "Get FREE rewards for playing!",
	font = UIStyle.Fonts.title,
	color = Colors.gold,
	outline = 2.4,
	wrap = false,
	max = 32,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.79),
	size = UDim2.fromScale(0.98, 0.12),
})
local hint = UIStyle.text(body, {
	name = "Hint",
	text = "",
	font = UIStyle.Fonts.title,
	color = Colors.green,
	outline = 1.8,
	wrap = false,
	max = 22,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.91),
	size = UDim2.fromScale(0.98, 0.09),
})

local function secondsLeft()
	if not state then
		return Config.INTERVAL
	end
	if state.ready then
		return 0
	end
	return math.max(0, state.interval - state.progress - (os.clock() - receivedAt))
end

local function formatTime(seconds)
	seconds = math.ceil(seconds)
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function preview(number)
	return GiftMath.Payout(player:GetAttribute("IncomePerSecond") or 0, number)
end

local function refresh()
	local number = state and state.giftNumber or 1
	local ready = state ~= nil and state.ready
	local left = secondsLeft()
	local interval = state and state.interval or Config.INTERVAL
	for index, entry in ipairs(cells) do
		local cellReady = index == 1 and ready
		entry.timer.Text = cellReady and "CLAIM!" or formatTime(left + (index - 1) * interval)
		entry.timer.TextColor3 = cellReady and Colors.green or Theme.white
		entry.reward.Text = "+" .. NumberFormat.Money(preview(number + index - 1))
		entry.image.ImageTransparency = index == 1 and 0 or 0.25
	end
	UIStyle.setEnabled(claimButton, ready and not claiming)
	claimButton.BackgroundTransparency = 1
	hint.Text = string.format("Gift #%d: %s", number, ready and "ready to open!" or formatTime(left) .. " to go")
	if tileLabel then
		tileLabel.Text = ready and "CLAIM!" or formatTime(left)
	end
	badge.Visible = ready
end

updateEvent.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then
		return
	end
	local wasReady = state ~= nil and state.ready
	state = payload
	receivedAt = os.clock()
	claiming = false
	if payload.claimed then
		local from = Effects.CenterOf(win.overlay.Visible and claimButton or tile)
		SoundFX.play("victory")
		Effects.FlyCoins(from, 18)
		Effects.FloatText("+" .. NumberFormat.Money(payload.claimed), from - Vector2.new(0, 40))
	elseif payload.ready and not wasReady then
		SoundFX.play("pop")
		Notice.Show("Your free gift is ready!")
	end
	refresh()
end)

claimButton.Activated:Connect(function()
	if claiming or not UIStyle.isEnabled(claimButton) then
		return
	end
	claiming = true
	UIStyle.setEnabled(claimButton, false)
	claimEvent:FireServer()
end)

tile.Activated:Connect(win.toggle)

player:GetAttributeChangedSignal("IncomePerSecond"):Connect(refresh)

-- countdown, plus a wobble on the gift while it waits to be opened
task.spawn(function()
	local t = 0
	while true do
		task.wait(0.25)
		t += 0.25
		refresh()
		local ready = state ~= nil and state.ready
		local wobble = ready and (1 + 0.08 * math.sin(t * 6)) or 1
		TweenService:Create(giftScale, TweenInfo.new(0.25), { Scale = wobble }):Play()
		local icon = tile:FindFirstChild("Icon")
		if icon then
			icon.Rotation = ready and 10 * math.sin(t * 8) or 0
		end
	end
end)

requestEvent:FireServer()
refresh()
