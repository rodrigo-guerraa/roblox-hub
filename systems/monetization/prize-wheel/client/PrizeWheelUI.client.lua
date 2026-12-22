-- The prize wheel, full screen as in the template: "Spins Left" on top, a wheel of colour wedges under a
-- pointer, SPIN and CLOSE under it, the spin packs stacked on the right and the odds on the left. It only
-- shows what the server decides: SPIN asks, the server rolls and grants, then names the prize, and only then
-- does the wheel turn to it. Tapping the wheel or closing ends the turn at once on the same prize.
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("PrizeWheelConfig"))
local WheelMath = require(ReplicatedStorage:WaitForChild("WheelMath"))
local PaidRandomItems = require(ReplicatedStorage:WaitForChild("PaidRandomItems"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local UIManager = require(ReplicatedStorage:WaitForChild("UIManager"))
local Icons = require(ReplicatedStorage:WaitForChild("Icons"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Gamepad = require(script.Parent:WaitForChild("Gamepad"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Notice = require(script.Parent:WaitForChild("Notice"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local Colors, Theme = UIStyle.Colors, UIStyle.Theme
local actionRemote = Remotes.event(Config.REMOTE_ACTION)
local resultRemote = Remotes.event(Config.REMOTE_RESULT)

local ANSWER_SECONDS = 3
-- the template's rainbow, one colour a wedge in turn
local WEDGE_COLORS = {
	Color3.fromRGB(240, 32, 40),
	Color3.fromRGB(200, 40, 230),
	Color3.fromRGB(56, 72, 236),
	Color3.fromRGB(32, 210, 236),
	Color3.fromRGB(64, 210, 40),
	Color3.fromRGB(255, 224, 24),
	Color3.fromRGB(255, 142, 24),
}
-- each wedge is filled by thin bars fanned from the centre; this many degrees apart
local BAR_DEGREES = 2

local odds = WheelMath.odds()
local chance = {}
for _, entry in odds do
	chance[entry.prize] = entry.percent
end
local top = WheelMath.top()
local segments = WheelMath.segments()

local function iconOf(prize)
	if prize.icon then
		return prize.icon
	end
	local amount = prize.amount or 0
	if prize.kind ~= "currency" then
		return Icons.Gift
	end
	return if prize == top then Icons.CashBag elseif amount >= 1000 then Icons.CoinStack else Icons.Coin
end

local tile, slot = UIStyle.hudButton({ label = "Wheel", icon = Icons.Star, order = Config.HUD_ORDER, tooltip = "Spin" })
local badge = UIStyle.panel(tile, {
	name = "Badge",
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.86, 0.14),
	size = UDim2.fromScale(0.4, 0.4),
	color = Colors.red,
	corner = 0.5,
	outlineWidth = 2.2,
	aspect = 1,
	z = 4,
	visible = false,
})
local badgeText = UIStyle.text(
	badge,
	{ name = "Count", text = "0", font = UIStyle.Fonts.title, color = Theme.white, outline = 2, z = 5 }
)

-- the screen: a dim backdrop over everything, registered like any window
local gui = UIStyle.screen("PrizeWheelUI", 5)
local overlay = Instance.new("Frame")
overlay.Name = "Overlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = Theme.dim
overlay.BackgroundTransparency = 0.45
overlay.Active = true
overlay.Visible = false
overlay.Parent = gui

local spinsTitle = UIStyle.text(overlay, {
	name = "SpinsLeft",
	text = "Spins Left: 0",
	font = UIStyle.Fonts.title,
	color = Theme.white,
	outline = 3,
	wrap = false,
	anchor = Vector2.new(0.5, 1),
	max = 56,
})

-- the wheel: a black-outlined disc of wedges that turns, with the pointer fixed over its top
local wheel = Instance.new("Frame")
wheel.Name = "Wheel"
wheel.AnchorPoint = Vector2.new(0.5, 0.5)
wheel.BackgroundTransparency = 1
wheel.Parent = overlay

local disc = Instance.new("Frame")
disc.Name = "Disc"
disc.AnchorPoint = Vector2.new(0.5, 0.5)
disc.Position = UDim2.fromScale(0.5, 0.5)
disc.Size = UDim2.fromScale(1, 1)
disc.BackgroundColor3 = Theme.white
disc.Parent = wheel
UIStyle.corner(disc, 0.5)

local count = math.max(#segments, 1)
local step = 360 / count
for index, prize in segments do
	local color = WEDGE_COLORS[(index - 1) % #WEDGE_COLORS + 1]
	if index == count and count > 1 and (index - 1) % #WEDGE_COLORS == 0 then
		-- the last wedge never matches the first one it touches
		color = WEDGE_COLORS[2]
	end
	local wedge = Instance.new("Frame")
	wedge.Name = prize.key
	wedge.BackgroundTransparency = 1
	wedge.Size = UDim2.fromScale(1, 1)
	wedge.Parent = disc
	local bars = math.max(2, math.ceil(step / BAR_DEGREES))
	for bar = 0, bars - 1 do
		-- a bar twice the radius long, turned round the centre; only its outer half is coloured
		local spoke = Instance.new("Frame")
		spoke.Name = "Spoke"
		spoke.AnchorPoint = Vector2.new(0.5, 0.5)
		spoke.Position = UDim2.fromScale(0.5, 0.5)
		spoke.Size = UDim2.fromScale(math.rad(step / bars) * 0.5 + 0.012, 1)
		spoke.BackgroundTransparency = 1
		spoke.Rotation = (index - 1) * step + (bar + 0.5) * step / bars
		spoke.Parent = wedge
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(1, 0.5)
		fill.BackgroundColor3 = color
		fill.BorderSizePixel = 0
		fill.Parent = spoke
	end
	-- the prize along the middle of its wedge: icon outside, amount inside, reading outwards
	local label = Instance.new("Frame")
	label.Name = "Label"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.26, 1)
	label.BackgroundTransparency = 1
	label.Rotation = (index - 0.5) * step
	label.ZIndex = 3
	label.Parent = disc
	UIStyle.image(label, {
		name = "Icon",
		image = iconOf(prize),
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.13),
		size = UDim2.fromScale(0.8, 0.2),
		z = 4,
	})
	UIStyle.text(label, {
		name = "Prize",
		text = "+" .. (prize.chip or prize.label),
		font = UIStyle.Fonts.title,
		color = Theme.white,
		outline = 2.4,
		wrap = false,
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.28),
		size = UDim2.fromScale(1, 0.09),
		max = 40,
		z = 4,
	})
end

local rim = Instance.new("Frame")
rim.Name = "Rim"
rim.AnchorPoint = Vector2.new(0.5, 0.5)
rim.Position = UDim2.fromScale(0.5, 0.5)
rim.Size = UDim2.fromScale(1, 1)
rim.BackgroundTransparency = 1
rim.ZIndex = 5
rim.Parent = wheel
UIStyle.corner(rim, 0.5)
UIStyle.stroke(rim, 5)

UIStyle.panel(wheel, {
	name = "Hub",
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.5, 0.5),
	size = UDim2.fromScale(0.1, 0.1),
	color = Theme.white,
	corner = 0.5,
	outlineWidth = 3,
	z = 6,
})

local pointer = UIStyle.text(wheel, {
	name = "Pointer",
	text = "▼",
	font = UIStyle.Fonts.symbol,
	color = Theme.white,
	outline = 3,
	outlineColor = Theme.outline,
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.5, 0),
	size = UDim2.fromScale(0.14, 0.14),
	max = 200,
	z = 7,
})

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.Text = ""
skip.BackgroundTransparency = 1
skip.Size = UDim2.fromScale(1, 1)
skip.ZIndex = 9
skip.Visible = false
skip.Parent = wheel

local spinButton = UIStyle.button(overlay, {
	name = "Spin",
	text = "SPIN",
	color = Colors.green,
	anchor = Vector2.new(1, 0),
	max = 36,
})
local closeButton = UIStyle.button(overlay, {
	name = "Close",
	text = "CLOSE",
	color = Colors.red,
	anchor = Vector2.new(0, 0),
	max = 36,
})
local status = UIStyle.text(overlay, {
	name = "Status",
	text = "",
	font = UIStyle.Fonts.title,
	color = Theme.white,
	outline = 2.6,
	wrap = false,
	anchor = Vector2.new(0.5, 0),
	max = 40,
})

-- right: a free spin (when on) and the packs, each a caption, a purple pill and its price
local packs = Instance.new("Frame")
packs.Name = "Packs"
packs.AnchorPoint = Vector2.new(1, 0.5)
packs.BackgroundTransparency = 1
packs.Parent = overlay
local packList = Instance.new("UIListLayout")
packList.SortOrder = Enum.SortOrder.LayoutOrder
packList.HorizontalAlignment = Enum.HorizontalAlignment.Center
packList.VerticalAlignment = Enum.VerticalAlignment.Center
packList.Parent = packs

local packEntries = {}
local function packEntry(name, order, caption, text, color, price)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	holder.Parent = packs
	UIStyle.text(holder, {
		name = "Caption",
		text = string.upper(caption or ""),
		font = UIStyle.Fonts.title,
		color = Theme.white,
		outline = 2,
		wrap = false,
		size = UDim2.fromScale(1, 0.24),
		max = 22,
	})
	local button = UIStyle.button(holder, {
		name = "Buy",
		text = text,
		icon = Icons.Star,
		color = color,
		position = UDim2.fromScale(0, 0.26),
		size = UDim2.fromScale(1, 0.48),
		max = 30,
	})
	UIStyle.text(holder, {
		name = "Price",
		text = price or "",
		font = UIStyle.Fonts.title,
		color = Colors.green,
		outline = 2,
		wrap = false,
		position = UDim2.fromScale(0, 0.76),
		size = UDim2.fromScale(1, 0.22),
		max = 20,
	})
	table.insert(packEntries, holder)
	return button
end

local freeButton = packEntry("FreeSpin", 0, "Free", "FREE SPIN", Colors.green, "")
freeButton.Parent.Visible = Config.FREE_SPIN.enabled
for index, product in Config.SPIN_PRODUCTS do
	local spins = product.spins or 1
	local button = packEntry(
		"Pack" .. index,
		index,
		product.tag,
		string.format("+%d Spin%s", spins, spins == 1 and "" or "s"),
		Colors.purple,
		UIStyle.ROBUX .. " " .. tostring(product.price)
	)
	button.Activated:Connect(function()
		if PaidRandomItems.IsRestricted(player) then
			Notice.Show(PaidRandomItems.MESSAGE)
		elseif product.id == 0 then
			Notice.Show(product.label .. " isn't on sale yet!")
		else
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
	end)
end

-- left: every prize with its exact chance, rarest first (the roll's own table)
local oddsPanel = UIStyle.panel(overlay, { name = "Odds", anchor = Vector2.new(0, 0.5), checker = true })
local list = UIStyle.scroll(oddsPanel, { name = "List", gap = 5 })
UIStyle.headed(oddsPanel, {
	title = "Odds",
	color = UIStyle.TitleColors.Wheel,
	share = 0.1,
	least = 28,
	most = 44,
	onFit = function(barHeight)
		list.Position = UDim2.fromOffset(4, barHeight + 4)
		list.Size = UDim2.new(1, -8, 1, -(barHeight + 8))
	end,
})
local note = UIStyle.text(overlay, {
	name = "Note",
	text = Config.NOTE,
	font = UIStyle.Fonts.title,
	color = Theme.white,
	outline = 1.8,
	alignX = Enum.TextXAlignment.Left,
	anchor = Vector2.new(0, 0),
	max = 16,
})

local rows = {}
for index, entry in odds do
	local prize, tier = entry.prize, WheelMath.rarity(entry.percent)
	local row = UIStyle.card(list, { name = prize.key, size = UDim2.fromScale(1, 0), order = index, corner = 0.22 })
	UIStyle.aspect(row, 3.6)
	UIStyle.image(row, {
		name = "Icon",
		image = iconOf(prize),
		anchor = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0.04, 0.5),
		size = UDim2.fromScale(0.2, 0.78),
		z = 2,
	})
	UIStyle.text(row, {
		name = "Prize",
		text = prize.label,
		font = UIStyle.Fonts.title,
		color = Theme.white,
		outline = 2,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		position = UDim2.fromScale(0.27, 0.1),
		size = UDim2.fromScale(0.46, 0.46),
		max = 20,
		z = 2,
	})
	UIStyle.text(row, {
		name = "Rarity",
		text = tier.name,
		font = UIStyle.Fonts.title,
		color = tier.color,
		outline = 1.6,
		outlineColor = Theme.outline,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		position = UDim2.fromScale(0.27, 0.56),
		size = UDim2.fromScale(0.46, 0.34),
		max = 16,
		z = 2,
	})
	UIStyle.text(row, {
		name = "Chance",
		text = WheelMath.formatPercent(entry.percent),
		font = UIStyle.Fonts.title,
		color = Theme.white,
		outline = 2,
		alignX = Enum.TextXAlignment.Right,
		wrap = false,
		position = UDim2.fromScale(0.72, 0.2),
		size = UDim2.fromScale(0.25, 0.6),
		max = 20,
		z = 2,
	})
	rows[prize] = row
end

-- pixel layout from the screen: the wheel in the middle, odds left, packs right; a phone keeps the same plan
local function place()
	local view = camera.ViewportSize
	local inset = GuiService:GetGuiInset().Y
	local phone = UIStyle.isPhone()
	local usable = view.Y - inset
	local diameter = math.floor(math.min(usable * (phone and 0.56 or 0.6), view.X * 0.4))
	local centreY = inset + usable * (phone and 0.47 or 0.46)
	local title = math.floor(math.clamp(usable * 0.07, 24, 52))
	local buttonHeight = math.floor(math.clamp(usable * 0.07, 44, 60))
	local side = math.floor(math.clamp(view.X * 0.21, 150, 300))
	-- on a TV the side panels stay inside the title-safe area
	local edge = math.max(phone and 10 or 24, (UIStyle.safeEdge()))

	wheel.Size = UDim2.fromOffset(diameter, diameter)
	wheel.Position = UDim2.fromOffset(view.X / 2, centreY)
	spinsTitle.Size = UDim2.fromOffset(diameter * 1.2, title)
	spinsTitle.Position = UDim2.fromOffset(view.X / 2, centreY - diameter * 0.57)
	local below = centreY + diameter / 2 + 8
	local buttonWidth = math.floor(math.max(diameter * 0.36, 110))
	spinButton.Size = UDim2.fromOffset(buttonWidth, buttonHeight)
	spinButton.Position = UDim2.fromOffset(view.X / 2 - 6, below)
	closeButton.Size = UDim2.fromOffset(buttonWidth, buttonHeight)
	closeButton.Position = UDim2.fromOffset(view.X / 2 + 6, below)
	status.Size = UDim2.fromOffset(diameter * 1.3, math.floor(buttonHeight * 0.6))
	status.Position = UDim2.fromOffset(view.X / 2, below + buttonHeight + 4)

	-- too many packs for the height (a phone with the free spin on): drop the captions, keep 44 px buttons
	local shown = 0
	for _, holder in packEntries do
		shown += holder.Visible and 1 or 0
	end
	local packHeight = math.floor(math.clamp(usable * 0.17, 92, 120))
	local compact = packHeight * shown > usable * 0.9
	if compact then
		packHeight = math.max(70, math.floor(usable * 0.9 / math.max(shown, 1)))
	end
	for _, holder in packEntries do
		holder.Size = UDim2.fromOffset(side, packHeight)
		holder.Caption.Visible = not compact
		holder.Buy.Position = UDim2.fromScale(0, compact and 0 or 0.26)
		holder.Buy.Size = UDim2.fromScale(1, compact and 0.64 or 0.48)
		holder.Price.Position = UDim2.fromScale(0, compact and 0.66 or 0.76)
		holder.Price.Size = UDim2.fromScale(1, compact and 0.3 or 0.22)
	end
	packs.Size = UDim2.fromOffset(side, usable * 0.92)
	packs.Position = UDim2.fromOffset(view.X - edge, centreY)

	local oddsHeight = math.floor(math.min(usable * (phone and 0.8 or 0.66), diameter * 1.2))
	oddsPanel.Size = UDim2.fromOffset(side, oddsHeight)
	oddsPanel.Position = UDim2.fromOffset(edge, centreY - (phone and 0 or 16))
	note.Visible = not phone
	note.Size = UDim2.fromOffset(side, if Gamepad.tenFoot then 44 else 32)
	note.Position = UDim2.fromOffset(edge, centreY - 16 + oddsHeight / 2 + 6)
end
place()
camera:GetPropertyChangedSignal("ViewportSize"):Connect(place)

local spinning, waiting, turn, won = false, false, nil, nil
local shownMessage = 0

local function markRow(prize)
	if won and rows[won] then
		rows[won].BackgroundColor3 = Theme.card
	end
	won = prize
	if prize and rows[prize] then
		rows[prize].BackgroundColor3 = Colors.gold
	end
end

local function indexOf(prize)
	for index, entry in segments do
		if entry == prize then
			return index
		end
	end
	return 1
end

local function clock(seconds)
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
end

-- how the next playtime spin is doing, or nil when none is coming today
local function playText()
	local ends = player:GetAttribute(Config.PLAY_ENDS_ATTRIBUTE)
	if type(ends) == "number" then
		return "Free spin in " .. clock(ends - workspace:GetServerTimeNow()) .. " of play"
	end
	local left = player:GetAttribute(Config.PLAY_LEFT_ATTRIBUTE)
	return if type(left) == "number" then "Free spin after " .. clock(left) .. " more of play" else nil
end

local function refresh()
	local spins = player:GetAttribute(Config.SPINS_ATTRIBUTE) or 0
	local restricted = PaidRandomItems.IsRestricted(player)
	slot.Visible = not restricted
	if restricted and overlay.Visible then
		overlay.Visible = false
	end
	badge.Visible = spins > 0
	badgeText.Text = spins > 99 and "99+" or tostring(spins)
	spinsTitle.Text = "Spins Left: " .. spins
	UIStyle.setEnabled(spinButton, spins > 0 and not spinning)
	local freeIn = (player:GetAttribute(Config.FREE_ATTRIBUTE) or 0) - os.time()
	if Config.FREE_SPIN.enabled then
		UIStyle.setText(freeButton, freeIn > 0 and "WAIT" or "FREE SPIN")
		UIStyle.setEnabled(freeButton, freeIn <= 0)
	end
	if os.clock() > shownMessage and not spinning then
		status.Text = if Config.FREE_SPIN.enabled and freeIn > 0
			then "Next spin in: (" .. clock(freeIn) .. ")"
			else playText() or (if spins == 0 then "Get spins on the right!" else "")
	end
end

local function finish()
	local current = turn
	if not current then
		return
	end
	turn = nil
	current.connection:Disconnect()
	disc.Rotation = current.to % 360
	skip.Visible = false
	spinning = false
	local prize = current.prize
	markRow(prize)
	SoundFX.play("victory")
	status.Text = "You won " .. prize.label .. "!"
	shownMessage = os.clock() + 4
	if overlay.Visible then
		local from = Effects.CenterOf(pointer)
		if prize.kind == "currency" then
			Effects.FlyCoins(from, 14)
		end
		Effects.FloatText("+" .. prize.label, from + Vector2.new(0, 40), Colors.gold, 28)
	else
		Notice.Show("You won " .. prize.label .. "!")
	end
	refresh()
end

-- turns the wheel clockwise, whole turns first, easing onto the prize the server already gave
local function start(prize)
	local index = indexOf(prize)
	local from = disc.Rotation % 360
	local centre = (index - 0.5) * step + (math.random() - 0.5) * step * 0.6
	local to = from + Config.TURNS * 360 + (-centre - from) % 360
	local began = os.clock()
	local lastWedge = math.floor(from / step)
	turn = { prize = prize, to = to }
	markRow(nil)
	skip.Visible = true
	status.Text = ""
	turn.connection = RunService.Heartbeat:Connect(function()
		local t = (os.clock() - began) / Config.SPIN_SECONDS
		local angle = from + (to - from) * WheelMath.ease(t)
		disc.Rotation = angle
		local wedge = math.floor(angle / step)
		if wedge ~= lastWedge then
			lastWedge = wedge
			SoundFX.play("click", { gap = 0.03 })
		end
		if t >= 1 then
			finish()
		end
	end)
end

local function hide()
	overlay.Visible = false
end

skip.Activated:Connect(finish)
closeButton.Activated:Connect(hide)

spinButton.Activated:Connect(function()
	if spinning or not UIStyle.isEnabled(spinButton) then
		return
	end
	spinning, waiting = true, true
	refresh()
	actionRemote:FireServer("Spin")
	task.delay(ANSWER_SECONDS, function()
		if waiting then
			waiting, spinning = false, false
			refresh()
		end
	end)
end)

freeButton.Activated:Connect(function()
	actionRemote:FireServer("FreeSpin")
end)

resultRemote.OnClientEvent:Connect(function(key)
	local prize = type(key) == "string" and WheelMath.byKey(key)
	if not prize then
		return
	end
	waiting = false
	finish()
	spinning = true
	start(prize)
	if not overlay.Visible then
		finish()
	end
end)

Remotes.event(Config.REMOTE_NOTICE).OnClientEvent:Connect(function(text)
	if type(text) == "string" then
		Notice.Show(text)
	end
end)

UIManager.register(Config.WINDOW_KEY, overlay)
-- a gamepad starts on SPIN (or, with no spins, the first pack) and B closes
Gamepad.register(Config.WINDOW_KEY, {
	root = overlay,
	close = hide,
	focus = function()
		return if UIStyle.isEnabled(spinButton) then spinButton else nil
	end,
})
overlay:GetPropertyChangedSignal("Visible"):Connect(function()
	if not overlay.Visible then
		finish()
	elseif PaidRandomItems.IsRestricted(player) then
		-- never shown to a restricted player, whoever asks to open it
		overlay.Visible = false
	else
		UIStyle.pop(wheel, 0.8)
		refresh()
	end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.Escape and overlay.Visible then
		hide()
	end
end)
tile.Activated:Connect(function()
	if overlay.Visible then
		hide()
	else
		UIManager.open(Config.WINDOW_KEY)
	end
end)
for _, name in { Config.SPINS_ATTRIBUTE, Config.FREE_ATTRIBUTE, PaidRandomItems.ATTRIBUTE } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end

refresh()
while true do
	task.wait(1)
	refresh()
end
