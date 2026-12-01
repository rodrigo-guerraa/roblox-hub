-- The prize wheel window: the odds list, a ring of prize cards round the top prize, SPIN, and the
-- spin packs. It only shows what the server decides: SPIN asks, the server rolls and grants, then
-- names the prize, and only then does the highlight run round the ring to it. Tapping the ring or
-- closing the window ends the run at once on the same prize.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("PrizeWheelConfig"))
local WheelMath = require(ReplicatedStorage:WaitForChild("WheelMath"))
local PaidRandomItems = require(ReplicatedStorage:WaitForChild("PaidRandomItems"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local Icons = require(ReplicatedStorage:WaitForChild("Icons"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Notice = require(script.Parent:WaitForChild("Notice"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))

local player = Players.LocalPlayer
local Colors, Theme = UIStyle.Colors, UIStyle.Theme
local actionRemote = Remotes.event(Config.REMOTE_ACTION)
local resultRemote = Remotes.event(Config.REMOTE_RESULT)

local ANSWER_SECONDS = 3
local LIT = Color3.fromRGB(255, 214, 64)

local odds = WheelMath.odds()
local chance = {}
for _, entry in odds do
	chance[entry.prize] = entry.percent
end
local top = WheelMath.top()
local ringPrizes = {}
for _, prize in WheelMath.segments() do
	if prize ~= top then
		table.insert(ringPrizes, prize)
	end
end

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

local tile, slot =
	UIStyle.hudButton({ label = "Wheel", icon = Icons.Star, color = Colors.pink, order = Config.HUD_ORDER })
local badge = UIStyle.panel(tile, {
	name = "Badge",
	anchor = Vector2.new(0.5, 0.5),
	position = UDim2.fromScale(0.86, 0.18),
	size = UDim2.fromScale(0.4, 0.4),
	color = Colors.gold,
	corner = 0.5,
	outlineWidth = 2,
	aspect = 1,
	z = 4,
	visible = false,
})
local badgeText = UIStyle.text(
	badge,
	{ name = "Count", text = "0", font = UIStyle.Fonts.title, color = Theme.white, outline = 2, z = 5 }
)

local win = UIStyle.window({
	name = "PrizeWheelUI",
	key = Config.WINDOW_KEY,
	title = "PRIZE WHEEL",
	color = Colors.pink,
	icon = Icons.Star,
	aspect = 1.8,
})
local body = win.body

-- left: every prize with its exact chance, rarest first
local left =
	UIStyle.card(body, { name = "Odds", position = UDim2.fromScale(0, 0.02), size = UDim2.fromScale(0.27, 0.84) })
UIStyle.text(left, {
	name = "Heading",
	text = "ODDS",
	font = UIStyle.Fonts.title,
	color = Theme.ink,
	wrap = false,
	position = UDim2.fromScale(0.06, 0.02),
	size = UDim2.fromScale(0.88, 0.1),
	max = 28,
})
local list = UIStyle.scroll(
	left,
	{ name = "List", position = UDim2.fromScale(0.04, 0.13), size = UDim2.fromScale(0.92, 0.85), gap = 4 }
)
UIStyle.text(body, {
	name = "Note",
	text = Config.NOTE,
	color = Theme.inkSoft,
	alignX = Enum.TextXAlignment.Left,
	position = UDim2.fromScale(0, 0.88),
	size = UDim2.fromScale(0.27, 0.12),
	max = 14,
})

local rows = {}
for index, entry in odds do
	local prize, tier = entry.prize, WheelMath.rarity(entry.percent)
	local row = UIStyle.panel(list, {
		name = prize.key,
		size = UDim2.fromScale(1, 0),
		order = index,
		aspect = 4,
		color = Theme.well,
		corner = 0.2,
		outlineWidth = 0,
	})
	UIStyle.panel(row, {
		name = "Stripe",
		size = UDim2.fromScale(0.035, 0.8),
		anchor = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0.02, 0.5),
		color = tier.color,
		corner = 0.5,
		outlineWidth = 0,
	})
	UIStyle.image(row, {
		name = "Icon",
		image = iconOf(prize),
		anchor = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0.08, 0.5),
		size = UDim2.fromScale(0.16, 0.8),
	})
	UIStyle.text(row, {
		name = "Prize",
		text = prize.label,
		font = UIStyle.Fonts.title,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		position = UDim2.fromScale(0.27, 0.08),
		size = UDim2.fromScale(0.48, 0.5),
		max = 18,
	})
	UIStyle.text(row, {
		name = "Rarity",
		text = tier.name,
		color = tier.color,
		alignX = Enum.TextXAlignment.Left,
		wrap = false,
		outline = 1,
		position = UDim2.fromScale(0.27, 0.56),
		size = UDim2.fromScale(0.48, 0.36),
		max = 14,
	})
	UIStyle.text(row, {
		name = "Chance",
		text = WheelMath.formatPercent(entry.percent),
		font = UIStyle.Fonts.title,
		alignX = Enum.TextXAlignment.Right,
		wrap = false,
		position = UDim2.fromScale(0.74, 0.2),
		size = UDim2.fromScale(0.23, 0.6),
		max = 18,
	})
	rows[prize] = row
end

-- middle: the ring of prize cards round the top prize, SPIN under it
local ring = Instance.new("Frame")
ring.Name = "Ring"
ring.BackgroundTransparency = 1
ring.AnchorPoint = Vector2.new(0.5, 0)
ring.Position = UDim2.fromScale(0.5, 0)
ring.Size = UDim2.fromScale(0.42, 0.76)
ring.Parent = body
UIStyle.aspect(ring, 1)

local slots = {}
local function prizeCard(prize, props)
	local tier = WheelMath.rarity(chance[prize])
	local card = UIStyle.panel(ring, {
		name = prize.key,
		anchor = Vector2.new(0.5, 0.5),
		position = props.position,
		size = props.size,
		color = Theme.card:Lerp(tier.color, 0.22),
		corner = props.corner or 0.16,
		outlineWidth = props.outline or 2.5,
		outlineColor = tier.color,
		gloss = true,
		z = props.z or 2,
	})
	local scale = Instance.new("UIScale")
	scale.Name = "LitScale"
	scale.Parent = card
	UIStyle.image(card, {
		name = "Icon",
		image = iconOf(prize),
		anchor = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, props.iconY or 0.3),
		size = UDim2.fromScale(props.iconSize or 0.4, props.iconSize or 0.4),
		z = (props.z or 2) + 1,
	})
	UIStyle.text(card, {
		name = "Prize",
		text = props.title or prize.chip or prize.label,
		font = UIStyle.Fonts.title,
		color = Theme.white,
		outline = 2,
		wrap = false,
		position = UDim2.fromScale(0.05, props.nameY or 0.52),
		size = UDim2.fromScale(0.9, 0.22),
		max = 22,
		z = (props.z or 2) + 1,
	})
	UIStyle.text(card, {
		name = "Chance",
		text = WheelMath.formatPercent(chance[prize]),
		font = UIStyle.Fonts.title,
		color = Theme.ink,
		wrap = false,
		position = UDim2.fromScale(0.08, props.chanceY or 0.75),
		size = UDim2.fromScale(0.84, 0.22),
		max = 16,
		z = (props.z or 2) + 1,
	})
	local entry = {
		prize = prize,
		card = card,
		scale = scale,
		stroke = card:FindFirstChildOfClass("UIStroke"),
		color = tier.color,
	}
	table.insert(slots, entry)
	return entry
end

for index, prize in ringPrizes do
	local angle = math.rad((index - 1) * 360 / math.max(#ringPrizes, 1))
	local size = math.min(0.27, 2.1 / math.max(#ringPrizes, 1))
	prizeCard(prize, {
		position = UDim2.fromScale(0.5 + 0.37 * math.sin(angle), 0.5 - 0.37 * math.cos(angle)),
		size = UDim2.fromScale(size, size),
	})
end
if top then
	prizeCard(top, {
		position = UDim2.fromScale(0.5, 0.5),
		size = UDim2.fromScale(0.36, 0.36),
		corner = 0.5,
		outline = 4,
		title = "TOP PRIZE",
		iconY = 0.36,
		iconSize = 0.44,
		nameY = 0.6,
		chanceY = 0.8,
		z = 4,
	})
end

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.Text = ""
skip.BackgroundTransparency = 1
skip.Size = UDim2.fromScale(1, 1)
skip.ZIndex = 9
skip.Visible = false
skip.Parent = ring

local spinButton = UIStyle.button(body, {
	name = "Spin",
	text = "SPIN!",
	font = UIStyle.Fonts.title,
	color = Colors.green,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.78),
	size = UDim2.fromScale(0.3, 0.14),
	max = 40,
})
local spinsLabel = UIStyle.text(body, {
	name = "SpinsLeft",
	text = "You have 0 spins",
	color = Theme.inkSoft,
	wrap = false,
	anchor = Vector2.new(0.5, 0),
	position = UDim2.fromScale(0.5, 0.92),
	size = UDim2.fromScale(0.36, 0.08),
	max = 20,
})

-- right: the top prize's chance, a free spin and the spin packs
local right = Instance.new("Frame")
right.Name = "Packs"
right.BackgroundTransparency = 1
right.Position = UDim2.fromScale(0.73, 0.02)
right.Size = UDim2.fromScale(0.27, 0.96)
right.Parent = body
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0.025, 0)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Parent = right
UIStyle.text(right, {
	name = "Headline",
	text = top and ("TOP PRIZE " .. WheelMath.formatPercent(chance[top])) or "",
	font = UIStyle.Fonts.title,
	color = Colors.amber,
	outline = 2,
	wrap = false,
	size = UDim2.fromScale(1, 0.1),
	order = 0,
	max = 24,
})
local freeButton = UIStyle.button(right, {
	name = "FreeSpin",
	text = "FREE SPIN",
	font = UIStyle.Fonts.title,
	color = Colors.teal,
	size = UDim2.fromScale(1, 0.18),
	order = 1,
	max = 26,
	visible = Config.FREE_SPIN.enabled,
})
local packButtons = {}
for index, product in Config.SPIN_PRODUCTS do
	local button = UIStyle.button(right, {
		name = "Pack" .. index,
		text = product.label .. "  R$ " .. product.price,
		font = UIStyle.Fonts.title,
		color = Colors.orange,
		size = UDim2.fromScale(1, 0.18),
		order = 1 + index,
		max = 26,
	})
	button.Activated:Connect(function()
		if PaidRandomItems.IsRestricted(player) then
			Notice.Show(PaidRandomItems.MESSAGE)
		elseif product.id == 0 then
			Notice.Show(product.label .. " isn't on sale yet!")
		else
			MarketplaceService:PromptProductPurchase(player, product.id)
		end
	end)
	packButtons[index] = button
end

-- a phone's window is short: widen it, give the rows and buttons more height, and drop the ring
-- cards' icons so their text stays readable (the full odds stay in the list)
local function place()
	local phone = UIStyle.isPhone()
	local shape = win.frame:FindFirstChildOfClass("UIAspectRatioConstraint")
	if shape then
		shape.AspectRatio = phone and 2.4 or 1.8
	end
	for _, row in rows do
		local rowShape = row:FindFirstChildOfClass("UIAspectRatioConstraint")
		if rowShape then
			rowShape.AspectRatio = phone and 2.6 or 4
		end
	end
	local note = body:FindFirstChild("Note")
	if note then
		note.Visible = not phone
	end
	left.Size = UDim2.fromScale(0.27, phone and 0.98 or 0.84)
	right.Headline.Visible = not phone
	for _, button in right:GetChildren() do
		if button:IsA("GuiButton") then
			button.Size = UDim2.fromScale(1, phone and 0.235 or 0.18)
		end
	end
	ring.Size = UDim2.fromScale(0.42, phone and 0.74 or 0.76)
	spinButton.Position = UDim2.fromScale(0.5, phone and 0.73 or 0.78)
	spinButton.Size = UDim2.fromScale(0.3, phone and 0.2 or 0.14)
	spinsLabel.Position = UDim2.fromScale(0.5, phone and 0.93 or 0.92)
	spinsLabel.Size = UDim2.fromScale(0.36, 0.07)
	for _, entry in slots do
		if entry.prize ~= top then
			entry.card.Icon.Visible = not phone
			entry.card.Prize.Position = UDim2.fromScale(0.05, phone and 0.08 or 0.52)
			entry.card.Prize.Size = UDim2.fromScale(0.9, phone and 0.44 or 0.22)
			entry.card.Chance.Position = UDim2.fromScale(0.08, phone and 0.52 or 0.75)
			entry.card.Chance.Size = UDim2.fromScale(0.84, phone and 0.4 or 0.22)
		end
	end
end
place()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)

local spinning, waiting, turn, lit, won = false, false, nil, #slots, nil

local function light(index)
	local before = slots[lit]
	if before then
		before.scale.Scale = 1
		if before.stroke then
			before.stroke.Color = before.color
		end
		before.card.BackgroundColor3 = Theme.card:Lerp(before.color, 0.22)
	end
	lit = index
	local now = slots[index]
	if now then
		now.scale.Scale = 1.08
		if now.stroke then
			now.stroke.Color = Theme.white
		end
		now.card.BackgroundColor3 = LIT
	end
end

local function markRow(prize)
	if won and rows[won] then
		rows[won].BackgroundColor3 = Theme.well
	end
	won = prize
	if prize and rows[prize] then
		rows[prize].BackgroundColor3 = LIT
	end
end

local function slotOf(prize)
	for index, entry in slots do
		if entry.prize == prize then
			return index
		end
	end
	return 1
end

local function clock(seconds)
	seconds = math.max(math.ceil(seconds), 0)
	return string.format("%d:%02d:%02d", seconds // 3600, seconds % 3600 // 60, seconds % 60)
end

local function refresh()
	local spins = player:GetAttribute(Config.SPINS_ATTRIBUTE) or 0
	local restricted = PaidRandomItems.IsRestricted(player)
	slot.Visible = not restricted
	if restricted and win.overlay.Visible then
		win.hide()
	end
	badge.Visible = spins > 0
	badgeText.Text = spins > 99 and "99+" or tostring(spins)
	spinsLabel.Text = string.format("You have %d spin%s", spins, spins == 1 and "" or "s")
	UIStyle.setEnabled(spinButton, spins > 0 and not spinning)
	if Config.FREE_SPIN.enabled then
		local freeIn = (player:GetAttribute(Config.FREE_ATTRIBUTE) or 0) - os.time()
		UIStyle.setText(freeButton, freeIn > 0 and ("FREE IN " .. clock(freeIn)) or "FREE SPIN")
		UIStyle.setEnabled(freeButton, freeIn <= 0)
	end
end

local function finish()
	local current = turn
	if not current then
		return
	end
	turn = nil
	current.connection:Disconnect()
	light(current.target)
	skip.Visible = false
	spinning = false
	local prize = current.prize
	markRow(prize)
	SoundFX.play("victory")
	Notice.Show("You won " .. prize.label .. "!")
	if win.overlay.Visible then
		local from = Effects.CenterOf(slots[current.target].card)
		if prize.kind == "currency" then
			Effects.FlyCoins(from, 14)
		end
		Effects.FloatText("+" .. prize.label, from - Vector2.new(0, 30), Colors.gold, 28)
	end
	refresh()
end

local function start(prize)
	local target = slotOf(prize)
	local from = lit
	local hops = WheelMath.hops(from, target, #slots, Config.TURNS)
	local began, lastStep = os.clock(), 0
	turn = { prize = prize, target = target }
	markRow(nil)
	skip.Visible = true
	turn.connection = RunService.Heartbeat:Connect(function()
		local t = (os.clock() - began) / Config.SPIN_SECONDS
		local step = math.min(hops, math.floor(WheelMath.ease(t) * hops))
		if step ~= lastStep then
			lastStep = step
			light(WheelMath.slotAfter(from, step, #slots))
			SoundFX.play("click", { gap = 0.03 })
		end
		if t >= 1 then
			finish()
		end
	end)
end

skip.Activated:Connect(finish)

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
	if not win.overlay.Visible then
		finish()
	end
end)

win.overlay:GetPropertyChangedSignal("Visible"):Connect(function()
	if not win.overlay.Visible then
		finish()
	elseif PaidRandomItems.IsRestricted(player) then
		-- never shown to a restricted player, whoever asks to open it
		win.hide()
	end
end)
tile.Activated:Connect(win.toggle)
for _, name in { Config.SPINS_ATTRIBUTE, Config.FREE_ATTRIBUTE, PaidRandomItems.ATTRIBUTE } do
	player:GetAttributeChangedSignal(name):Connect(refresh)
end

light(#slots)
refresh()
while true do
	task.wait(1)
	if Config.FREE_SPIN.enabled then
		refresh()
	end
end
