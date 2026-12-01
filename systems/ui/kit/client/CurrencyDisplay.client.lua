-- The template's money block at the bottom centre: a big green currency pill, a small white income pill above it and,
-- while the player has a `Level` attribute, a level label with a progress bar under it.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local UIConfig = require(ReplicatedStorage:WaitForChild("UIConfig"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Effects = require(script.Parent:WaitForChild("Effects"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local config = UIConfig.Currency
local levelConfig = UIConfig.Level or {}

local PILL_ASPECT = 4.2
local COUNT_SECONDS = 0.7
local EDGE = 10
local WHITE = UIStyle.Theme.white

local screenGui = UIStyle.screen("CurrencyDisplay", 2)

local panel = UIStyle.panel(screenGui, {
	name = "Panel",
	anchor = Vector2.new(0.5, 1),
	color = UIStyle.Colors.green,
	corner = 0.5,
	outlineWidth = 3.4,
})

local amountLabel = UIStyle.text(panel, {
	name = "Amount",
	text = config.prefix .. "0",
	font = UIStyle.Fonts.title,
	color = WHITE,
	outline = 3,
	max = 64,
	wrap = false,
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.5, 0.5),
	size = UDim2.fromScale(0.84, 0.72),
	z = 2,
})

local ratePill = UIStyle.pill(screenGui, {
	name = "Rate",
	anchor = Vector2.new(0.5, 1),
	visible = false,
	max = 32,
})
local rateLabel = ratePill:FindFirstChild("Label")
rateLabel.Name = "Income"
rateLabel.Text = config.prefix .. "0" .. config.rateSuffix

local levelRow = Instance.new("Frame")
levelRow.Name = "Level"
levelRow.AnchorPoint = Vector2.new(0.5, 1)
levelRow.BackgroundTransparency = 1
levelRow.Visible = false
levelRow.Parent = screenGui

local levelLabel = UIStyle.text(levelRow, {
	name = "Label",
	text = (levelConfig.prefix or "Lvl ") .. "0",
	font = UIStyle.Fonts.title,
	color = WHITE,
	outline = 2.2,
	wrap = false,
	alignX = Enum.TextXAlignment.Right,
	size = UDim2.fromScale(0.2, 1),
})
local levelBar, setLevelBar = UIStyle.bar(levelRow, {
	name = "Progress",
	color = UIStyle.Colors.cyan,
	anchor = Vector2.new(1, 0.5),
	position = UDim2.fromScale(1, 0.5),
	size = UDim2.fromScale(0.77, 0.8),
	outlineWidth = 2.2,
})
local levelCount = levelBar:FindFirstChild("Label")
if levelCount then
	levelCount.AnchorPoint = Vector2.new(1, 0.5)
	levelCount.Position = UDim2.fromScale(0.97, 0.5)
	levelCount.Size = UDim2.fromScale(0.4, 0.9)
	levelCount.TextXAlignment = Enum.TextXAlignment.Right
end

-- the whole block, untouched by the bump UIScale, for anything that has to stay clear of it
local footprint = Instance.new("Frame")
footprint.Name = "Footprint"
footprint.AnchorPoint = Vector2.new(0.5, 1)
footprint.BackgroundTransparency = 1
footprint.Parent = screenGui

local function place()
	local view = camera.ViewportSize
	local height = math.floor(math.clamp(view.Y * (UIStyle.isPhone() and 0.095 or 0.07), 34, 64))
	local width = math.floor(height * PILL_ASPECT)
	local bottom = view.Y - EDGE
	if levelRow.Visible then
		local rowHeight = math.floor(height * 0.46)
		levelRow.Size = UDim2.fromOffset(math.floor(width * 1.45), rowHeight)
		levelRow.Position = UDim2.new(0.5, 0, 0, bottom)
		bottom -= rowHeight + 6
	end
	panel.Size = UDim2.fromOffset(width, height)
	panel.Position = UDim2.new(0.5, 0, 0, bottom)
	local top = bottom - height
	if ratePill.Visible then
		local pillHeight = math.floor(height * 0.56)
		ratePill.Size = UDim2.fromOffset(math.floor(pillHeight * 3.6), pillHeight)
		ratePill.Position = UDim2.new(0.5, 0, 0, top - 4)
		top -= pillHeight + 4
	end
	footprint.Position = UDim2.new(0.5, 0, 0, view.Y - EDGE)
	footprint.Size =
		UDim2.fromOffset(math.max(width, levelRow.Visible and levelRow.Size.X.Offset or 0), view.Y - EDGE - top)
end
place()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(place)

Effects.setCurrencyTarget(panel)

local displayed = 0
local seeded = false
local countToken = 0

local function show(value)
	amountLabel.Text = config.prefix .. NumberFormat.Short(value)
end

-- gains roll up (timed to land with the flying coins), spends snap down with a red flash
local function setAmount(amount)
	amount = tonumber(amount) or 0
	countToken += 1
	local token = countToken
	if not seeded or amount <= displayed then
		if seeded and amount < displayed then
			amountLabel.TextColor3 = UIStyle.Colors.red
			TweenService:Create(amountLabel, TweenInfo.new(0.5), { TextColor3 = WHITE }):Play()
		end
		seeded = true
		displayed = amount
		show(amount)
		return
	end
	local from = displayed
	local started = os.clock()
	task.spawn(function()
		while token == countToken do
			local t = math.min(1, (os.clock() - started) / COUNT_SECONDS)
			displayed = from + (amount - from) * (1 - (1 - t) ^ 3)
			show(displayed)
			if t >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
	end)
end

local function setIncome()
	local income = player:GetAttribute(config.incomeAttribute)
	local visible = config.showIncome and type(income) == "number"
	if ratePill.Visible ~= visible then
		ratePill.Visible = visible
		place()
	end
	if visible then
		rateLabel.Text = config.prefix .. NumberFormat.Short(income) .. config.rateSuffix
	end
end

local function setLevel()
	local level = levelConfig.attribute and player:GetAttribute(levelConfig.attribute)
	local visible = levelConfig.enabled ~= false and type(level) == "number"
	if levelRow.Visible ~= visible then
		levelRow.Visible = visible
		place()
	end
	if not visible then
		return
	end
	levelLabel.Text = (levelConfig.prefix or "Lvl ") .. NumberFormat.Short(level)
	local xp = tonumber(player:GetAttribute(levelConfig.xpAttribute or "")) or 0
	local needed = tonumber(player:GetAttribute(levelConfig.xpNeededAttribute or "")) or 0
	if needed > 0 then
		setLevelBar(xp / needed, NumberFormat.Short(xp) .. "/" .. NumberFormat.Short(needed))
	else
		setLevelBar(0, "")
	end
end

player:GetAttributeChangedSignal(config.attribute):Connect(function()
	setAmount(player:GetAttribute(config.attribute))
end)
player:GetAttributeChangedSignal(config.incomeAttribute):Connect(setIncome)
for _, name in { levelConfig.attribute, levelConfig.xpAttribute, levelConfig.xpNeededAttribute } do
	if name then
		player:GetAttributeChangedSignal(name):Connect(setLevel)
	end
end

if player:GetAttribute(config.attribute) ~= nil then
	setAmount(player:GetAttribute(config.attribute))
end
setIncome()
setLevel()
