-- The daily reward: a Daily HUD tile with a "!" while a reward waits, and a window with a week of
-- day cards, the streak and CLAIM. It shows what the server publishes (DailyReady / DailyDay /
-- DailyAmount) and sends one request with nothing in it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("DailyRewardConfig"))
local DailyStreak = require(ReplicatedStorage:WaitForChild("DailyStreak"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Icons = require(ReplicatedStorage:WaitForChild("Icons"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))

local player = Players.LocalPlayer
local Colors, Theme = UIStyle.Colors, UIStyle.Theme
local claimRemote = Remotes.event(Config.REMOTE_CLAIM)
local CARDS = 7

local tile = UIStyle.hudButton({ label = "Daily", icon = Icons.Gift, color = Colors.teal, order = Config.HUD_ORDER })
local badge = UIStyle.panel(tile, {
	name = "Badge",
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.88, 0.16),
	size = UDim2.fromScale(0.34, 0.34),
	color = Colors.gold,
	corner = 0.5,
	outlineWidth = 2,
	aspect = 1,
	z = 4,
	visible = false,
})
UIStyle.text(badge, { name = "Mark", text = "!", font = UIStyle.Fonts.title, color = Theme.white, outline = 2, z = 5 })

local win = UIStyle.window({
	name = "DailyRewardUI",
	key = Config.WINDOW_KEY,
	title = "DAILY REWARD",
	color = Colors.teal,
	icon = Icons.Gift,
	aspect = 1.9,
})
local body = win.body

local streakLabel = UIStyle.text(body, {
	name = "Streak",
	text = "",
	font = UIStyle.Fonts.title,
	color = Theme.ink,
	wrap = false,
	position = UDim2.fromScale(0.05, 0.03),
	size = UDim2.fromScale(0.9, 0.12),
	max = 34,
})

local row = Instance.new("Frame")
row.Name = "Days"
row.BackgroundTransparency = 1
row.Position = UDim2.fromScale(0, 0.18)
row.Size = UDim2.fromScale(1, 0.48)
row.Parent = body
local list = Instance.new("UIListLayout")
list.FillDirection = Enum.FillDirection.Horizontal
list.HorizontalAlignment = Enum.HorizontalAlignment.Center
list.VerticalAlignment = Enum.VerticalAlignment.Center
list.Padding = UDim.new(0.012, 0)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = row

local cards = {}
for index = 1, CARDS do
	local card = UIStyle.card(row, { name = "Day" .. index, size = UDim2.fromScale(0.13, 1), order = index })
	local scale = Instance.new("UIScale")
	scale.Name = "TodayScale"
	scale.Parent = card
	local dayLabel = UIStyle.text(card, {
		name = "Day",
		text = "DAY " .. index,
		font = UIStyle.Fonts.title,
		color = Theme.inkSoft,
		wrap = false,
		position = UDim2.fromScale(0.05, 0.04),
		size = UDim2.fromScale(0.9, 0.2),
		max = 22,
	})
	local icon = UIStyle.image(card, {
		name = "Icon",
		image = index == CARDS and Icons.CashBag or Icons.Coin,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.48),
		size = UDim2.fromScale(0.62, 0.34),
	})
	local amount = UIStyle.text(card, {
		name = "Amount",
		text = "",
		font = UIStyle.Fonts.title,
		color = Colors.amber,
		outline = 2,
		wrap = false,
		position = UDim2.fromScale(0.05, 0.72),
		size = UDim2.fromScale(0.9, 0.2),
		max = 24,
	})
	local tick = UIStyle.text(card, {
		name = "Tick",
		text = "✓",
		font = Enum.Font.GothamBold,
		color = Colors.green,
		outline = 2,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.48),
		size = UDim2.fromScale(0.7, 0.4),
		visible = false,
		z = 3,
	})
	cards[index] = { card = card, scale = scale, day = dayLabel, icon = icon, amount = amount, tick = tick }
end

local hint = UIStyle.text(body, {
	name = "Hint",
	text = "",
	color = Theme.inkSoft,
	wrap = false,
	position = UDim2.fromScale(0.05, 0.68),
	size = UDim2.fromScale(0.9, 0.09),
	max = 22,
})
local claimButton = UIStyle.button(body, {
	name = "Claim",
	text = "CLAIM",
	font = UIStyle.Fonts.title,
	color = Colors.green,
	icon = Icons.Coin,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.78),
	size = UDim2.fromScale(0.36, 0.21),
	max = 40,
})

local claiming = false
local pulse = nil

local function state()
	local ready = player:GetAttribute(Config.ATTRIBUTE_READY) == true
	local day = player:GetAttribute(Config.ATTRIBUTE_DAY)
	return ready, type(day) == "number" and day or 1
end

local function clock(seconds)
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
end

local function refresh()
	local ready, day = state()
	-- the day a claim would be next: today's if ready, else tomorrow's
	local nextDay = ready and day or day + 1
	local first = math.max(1, nextDay - CARDS + 1)
	local rewards = Config.REWARDS
	for index, entry in cards do
		local number = first + index - 1
		local claimed = number < nextDay
		local today = number == nextDay
		entry.day.Text = "DAY " .. number
		entry.amount.Text = NumberFormat.Short(rewards[math.min(number, #rewards)])
		entry.tick.Visible = claimed
		entry.icon.ImageTransparency = claimed and 0.6 or 0
		entry.card.BackgroundColor3 = today and Color3.fromRGB(255, 240, 180) or Theme.card
		local stroke = entry.card:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = today and Colors.gold or Theme.cardLine
			stroke.Thickness = today and 4 or 2
		end
		if today and ready and pulse ~= entry.scale then
			if pulse then
				pulse.Scale = 1
			end
			pulse = entry.scale
		end
	end
	if not ready and pulse then
		pulse.Scale = 1
		pulse = nil
	end
	local streak = ready and day - 1 or day
	streakLabel.Text = streak > 0 and string.format("%d DAY STREAK!", streak) or "START YOUR STREAK!"
	hint.Text = ready and "Come back every day: the reward grows!"
		or ("Next reward in " .. clock(DailyStreak.untilNext(os.time())))
	UIStyle.setText(claimButton, ready and "CLAIM" or "CLAIMED")
	UIStyle.setEnabled(claimButton, ready and not claiming)
	badge.Visible = ready
end

claimButton.Activated:Connect(function()
	if claiming or not UIStyle.isEnabled(claimButton) then
		return
	end
	claiming = true
	UIStyle.setEnabled(claimButton, false)
	claimRemote:FireServer()
	task.delay(3, function()
		claiming = false
		refresh()
	end)
end)

Remotes.event(Config.REMOTE_CLAIMED).OnClientEvent:Connect(function(day, amount)
	claiming = false
	if type(day) ~= "number" or type(amount) ~= "number" then
		return
	end
	local from = Effects.CenterOf(win.overlay.Visible and claimButton or tile)
	SoundFX.play("victory")
	Effects.FlyCoins(from, 16)
	Effects.FloatText("+" .. NumberFormat.Short(amount), from - Vector2.new(0, 40))
	if day >= 2 then
		Effects.Banner(day .. " DAY STREAK!", Colors.teal)
	end
	refresh()
end)

tile.Activated:Connect(win.toggle)
for _, name in { Config.ATTRIBUTE_READY, Config.ATTRIBUTE_DAY, Config.ATTRIBUTE_AMOUNT } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end

-- once a visit, when a reward waits and nothing else is on screen
task.spawn(function()
	if not Config.AUTO_OPEN then
		return
	end
	local deadline = os.clock() + 20
	while os.clock() < deadline do
		task.wait(1)
		local ready = state()
		if ready and player:GetAttribute("OnboardingJson") == nil then
			local loading = player.PlayerGui:FindFirstChild("LoadingScreen")
			if not loading then
				win.open()
				return
			end
		end
	end
end)

refresh()
local ticks = 0
while true do
	task.wait(0.1)
	ticks += 1
	local t = ticks / 10
	if pulse then
		pulse.Scale = 1 + 0.05 * math.sin(t * 6)
	end
	if ticks % 10 == 0 then
		refresh()
	end
	local icon = tile:FindFirstChild("Icon")
	if icon then
		icon.Rotation = badge.Visible and 10 * math.sin(t * 8) or 0
	end
end
