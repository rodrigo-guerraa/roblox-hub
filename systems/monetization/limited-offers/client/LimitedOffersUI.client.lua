-- The limited offers' cards and their HUD tile. Everything shown follows the server: an offer is on sale while
-- its LimitedEnds_<key> attribute is set. The server asks for one pop-up per offer; the tile opens it again.
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("LimitedOffersConfig"))
local Rules = require(ReplicatedStorage:WaitForChild("LimitedOfferRules"))
local Icons = require(ReplicatedStorage:WaitForChild("Icons"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local UIManager = require(ReplicatedStorage:WaitForChild("UIManager"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Motion = require(script.Parent:WaitForChild("Motion"))
local Notice = require(script.Parent:WaitForChild("Notice"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local player = Players.LocalPlayer
local Colors, Theme, Fonts = UIStyle.Colors, UIStyle.Theme, UIStyle.Fonts

local SHINE_EVERY = 3
local cards = {}

local function secondsLeft(key)
	local ends = player:GetAttribute(Config.ENDS_ATTRIBUTE .. key)
	return if type(ends) == "number" then math.max(ends - workspace:GetServerTimeNow(), 0) else 0
end

local function buy(offer, product)
	if secondsLeft(offer.key) <= 0 then
		return
	elseif product.id == 0 then
		Notice.Show(product.title .. " isn't on sale yet!")
	else
		MarketplaceService:PromptProductPurchase(player, product.id)
	end
end

local function title(parent, name, text, y, height, props)
	props = props or {}
	return UIStyle.text(parent, {
		name = name,
		text = text,
		font = Fonts.title,
		color = props.color or Theme.white,
		outline = props.outline or 2,
		rich = props.rich,
		wrap = false,
		alignX = props.alignX,
		position = UDim2.fromScale(props.x or 0.05, y),
		size = UDim2.fromScale(props.width or 0.9, height),
		max = props.max or 30,
		z = props.z or 2,
	})
end

local function itemRow(parent, item, y, height)
	local row = UIStyle.card(parent, {
		name = item.kind,
		position = UDim2.fromScale(0, y),
		size = UDim2.fromScale(1, height),
	})
	UIStyle.image(row, {
		name = "Icon",
		image = Icons[item.icon] or Icons.Gift,
		anchor = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0.03, 0.5),
		size = UDim2.fromScale(0.16, 0.8),
		z = 2,
	})
	title(row, "Label", item.label, 0.2, 0.6, { x = 0.22, width = 0.74, alignX = Enum.TextXAlignment.Left, max = 26 })
	return row
end

local function priceBlock(parent, offer, product, from, height, green)
	local total, times = Rules.value(product)
	if times >= 2 then
		title(
			parent,
			"Value",
			times .. "x VALUE",
			from,
			height * 0.21,
			{ color = Colors.orange, outline = 2.6, max = 34 }
		)
		title(
			parent,
			"Apart",
			"<s>" .. UIStyle.ROBUX .. " " .. total .. "</s> in the shop",
			from + height * 0.22,
			height * 0.19,
			{ rich = true, max = 20 }
		)
	end
	local button = UIStyle.button(parent, {
		name = "Buy",
		text = UIStyle.ROBUX .. " " .. product.price,
		color = if green then Colors.green else Colors.gold,
		anchor = Vector2.new(0.5, 1),
		position = UDim2.fromScale(0.5, from + height),
		size = UDim2.fromScale(0.86, height * 0.46),
		max = 34,
	})
	button.Activated:Connect(function()
		buy(offer, product)
	end)
	return button
end

-- one pack: what is in it on the left, the deal on the right
local function buildSingle(body, offer)
	local product = offer.products[1]
	local list = Instance.new("Frame")
	list.Name = "Items"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromScale(0.01, 0.25)
	list.Size = UDim2.fromScale(0.54, 0.72)
	list.Parent = body
	local dealt = {}
	local slotHeight = 1 / math.max(#product.items, 3)
	for index, item in product.items do
		table.insert(dealt, itemRow(list, item, (index - 1) * slotHeight, slotHeight * 0.88))
	end
	local deal = UIStyle.card(body, {
		name = "Deal",
		position = UDim2.fromScale(0.59, 0.25),
		size = UDim2.fromScale(0.4, 0.7),
		corner = 0.1,
	})
	local button = priceBlock(deal, offer, product, 0.08, if offer.once then 0.72 else 0.84, true)
	if offer.once then
		title(deal, "Once", "One time only", 0.85, 0.1, { max = 18 })
	end
	table.insert(dealt, deal)
	return dealt, { button }, deal
end

-- two or three packs side by side, the best one last
local function buildColumns(body, offer)
	local dealt, buttons = {}, {}
	local gap, most = 0.03, 0
	for _, product in offer.products do
		most = math.max(most, #product.items)
	end
	local width = (0.98 - gap * (#offer.products - 1)) / #offer.products
	for index, product in offer.products do
		local best = index == #offer.products
		local column = UIStyle.card(body, {
			name = product.key,
			position = UDim2.fromScale(0.01 + (index - 1) * (width + gap), 0.25),
			size = UDim2.fromScale(width, 0.72),
			corner = 0.08,
			outlineColor = if best then Colors.gold else nil,
		})
		title(column, "Title", product.title, 0.03, 0.12, { color = Colors.gold, outline = 2.6 })
		local rows = Instance.new("Frame")
		rows.Name = "Items"
		rows.BackgroundTransparency = 1
		rows.Position = UDim2.fromScale(0.05, 0.18)
		rows.Size = UDim2.fromScale(0.9, 0.32)
		rows.ZIndex = 2
		rows.Parent = column
		local slotHeight = 1 / math.max(most, 2)
		for place, item in product.items do
			itemRow(rows, item, (place - 1) * slotHeight, slotHeight * 0.86)
		end
		table.insert(buttons, priceBlock(column, offer, product, 0.51, 0.44, best))
		table.insert(dealt, column)
	end
	return dealt, buttons, dealt[#dealt]
end

local function build(offer)
	local buttons = {}
	local win = UIStyle.window({
		name = "LimitedOffer_" .. offer.key,
		key = "LimitedOffer_" .. offer.key,
		title = offer.title,
		color = Colors.orange,
		aspect = 1.6,
		focus = function()
			return buttons[#buttons]
		end,
	})
	local ends = title(win.body, "Ends", "", 0.01, 0.12, { color = Colors.gold, outline = 2.6 })
	title(win.body, "Reason", offer.reason or "", 0.13, 0.08, { max = 22 })
	local dealt, best
	if #offer.products == 1 then
		dealt, buttons, best = buildSingle(win.body, offer)
	else
		dealt, buttons, best = buildColumns(win.body, offer)
	end

	local stops, run = {}, 0
	win.overlay:GetPropertyChangedSignal("Visible"):Connect(function()
		for _, stop in stops do
			stop()
		end
		table.clear(stops)
		run += 1
		if not win.overlay.Visible then
			return
		end
		SoundFX.play("reveal")
		for index, object in dealt do
			Motion.dealIn(object, 0.06, 0.08 * index)
		end
		table.insert(stops, Motion.pulse(buttons[#buttons], { scale = 1.05, half = 0.7 }))
		local mine = run
		task.spawn(function()
			task.wait(0.8)
			while mine == run do
				Motion.shine(best, 0.7)
				task.wait(SHINE_EVERY)
			end
		end)
	end)
	cards[offer.key] = { win = win, ends = ends }
end

for _, offer in Config.OFFERS do
	build(offer)
end

local tile, slot = UIStyle.hudButton({
	label = "Offer",
	icon = Icons.Gift,
	order = Config.HUD_ORDER,
	tooltip = "Limited offer",
	caption = true,
})
local tileText = tile:FindFirstChild("Label")

-- the offer that ends first, and its seconds left
local function soonest()
	local key, least = nil, math.huge
	for _, offer in Config.OFFERS do
		local left = secondsLeft(offer.key)
		if left > 0 and left < least then
			key, least = offer.key, left
		end
	end
	return key, least
end

local function refresh()
	for key, card in cards do
		local left = secondsLeft(key)
		card.ends.Text = "ENDS IN " .. Rules.clock(left)
		card.ends.TextColor3 = if left < Config.HURRY then Colors.red else Colors.gold
		if left <= 0 and card.win.overlay.Visible then
			card.win.hide()
		end
	end
	local key, left = soonest()
	slot.Visible = key ~= nil
	if key then
		tileText.Text = Rules.clock(left)
	end
end

tile.Activated:Connect(function()
	local key = soonest()
	if key then
		cards[key].win.toggle()
	end
end)

local function productOf(key)
	for _, offer in Config.OFFERS do
		for _, product in offer.products do
			if product.key == key then
				return product, cards[offer.key]
			end
		end
	end
	return nil
end

local function celebrate(key)
	local product, card = productOf(key)
	if not product then
		return
	end
	SoundFX.play("fanfare")
	Effects.Confetti(60)
	Effects.Banner(string.upper(product.title) .. "!", Colors.gold)
	if card.win.overlay.Visible then
		task.delay(0.5, card.win.hide)
	end
end

local waiting = {}
local function show(key)
	local card = cards[key]
	if not card or waiting[key] then
		return
	end
	waiting[key] = true
	local deadline = os.clock() + Config.POPUP_WAIT
	while os.clock() < deadline and secondsLeft(key) > 0 do
		if #UIManager.getOpenPanels() == 0 and not GuiService.MenuIsOpen then
			card.win.open()
			break
		end
		task.wait(0.5)
	end
	waiting[key] = nil
end

Remotes.event(Config.REMOTE).OnClientEvent:Connect(function(what, key)
	if type(key) ~= "string" then
		return
	elseif what == "Show" then
		show(key)
	elseif what == "Bought" then
		celebrate(key)
	end
end)

while true do
	refresh()
	task.wait(0.5)
end
