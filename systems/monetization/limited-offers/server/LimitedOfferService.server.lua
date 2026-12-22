-- Limited offers. The server owns the window: it opens it, counts the time played, says when it ends, grants
-- the receipt only while it is open (plus the grace) and refuses packs with a paid random item in them to
-- restricted players. The client sends nothing; buying is Roblox's own prompt.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("LimitedOffersConfig"))
local Rules = require(ReplicatedStorage:WaitForChild("LimitedOfferRules"))
local PaidRandomItems = require(ReplicatedStorage:WaitForChild("PaidRandomItems"))
local PaidRandomItemsConfig = require(ReplicatedStorage:WaitForChild("PaidRandomItemsConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local remote = Remotes.event(Config.REMOTE)
local unlisted = RunService:IsStudio() and Config.ALLOW_UNLISTED_IN_STUDIO == true

local itemKinds = {}
local joined = {}
local tried = {}

-- the player's saved entries made sane, one per offer in the config, or nil while the save is not loaded
local function entriesOf(player)
	local api = shared.DataServiceAPI
	local data = api and api.GetData(player)
	if not data then
		return nil
	end
	if type(data.limitedOffers) ~= "table" then
		data.limitedOffers = {}
	end
	local entries = data.limitedOffers
	for _, offer in Config.OFFERS do
		local returning = entries[offer.key] == nil and Rules.returning(data, Config.RETURNING_FIELDS)
		entries[offer.key] = Rules.entry(offer, entries[offer.key], returning)
	end
	return entries
end

local function blocked(player, product)
	return Rules.isRandom(product, Config.RANDOM_KINDS, PaidRandomItemsConfig.BLOCKED_PRODUCT_KINDS)
		and PaidRandomItems.IsRestricted(player)
end

local function grantable(product)
	for _, item in product.items do
		if not itemKinds[item.kind] then
			return false
		end
	end
	return true
end

-- shown to this player at all: every pack can be sold to them and granted
local function sellable(player, offer)
	for _, product in offer.products do
		if (product.id == 0 and not unlisted) or blocked(player, product) or not grantable(product) then
			return false
		end
	end
	return true
end

-- the client counts down by itself from the end time, so it is moved only when it drifts
local function publish(player, entries)
	for _, offer in Config.OFFERS do
		local name = Config.ENDS_ATTRIBUTE .. offer.key
		local left = if sellable(player, offer) then Rules.left(offer, entries[offer.key]) else 0
		local current = player:GetAttribute(name)
		if left <= 0 then
			if current ~= nil then
				player:SetAttribute(name, nil)
			end
		else
			local ends = workspace:GetServerTimeNow() + left
			if type(current) ~= "number" or math.abs(current - ends) > 1 then
				player:SetAttribute(name, ends)
			end
		end
	end
end

itemKinds.currency = function(player, item)
	if not shared.EconomyAPI or type(item.amount) ~= "number" or item.amount <= 0 then
		return false
	end
	shared.EconomyAPI.Grant(player, item.amount, Config.GRANT_SOURCE)
	return true
end

local function giveItem(player, item)
	local ok, given = pcall(itemKinds[item.kind], player, item)
	if not ok then
		warn("LimitedOfferService: giving", item.label, "failed:", given)
	end
	if ok and given == true then
		return true
	end
	if type(item.fallback) == "number" and item.fallback > 0 and shared.EconomyAPI then
		shared.EconomyAPI.Grant(player, item.fallback, Config.GRANT_SOURCE)
		return true
	end
	return false
end

local function grant(player, offer, product)
	local entries = entriesOf(player)
	if not entries or not shared.EconomyAPI or blocked(player, product) or not grantable(product) then
		return false
	end
	local entry = entries[offer.key]
	if not Rules.isOpen(offer, entry, offer.grace) then
		return false
	end
	-- marked before anything is given, so a handler that yields cannot let a second receipt in
	local before = entry.bought
	entry.bought = true
	local given = 0
	for _, item in product.items do
		if giveItem(player, item) then
			given += 1
		else
			warn("LimitedOfferService:", product.key, "gave nothing for", item.label, "(add a fallback)")
		end
	end
	entries = entriesOf(player)
	if given == 0 then
		if entries then
			entries[offer.key].bought = before
		end
		return false
	end
	if entries then
		publish(player, entries)
	end
	remote:FireClient(player, "Bought", product.key)
	return true
end

local API = {}

-- A new kind of thing in a pack: handler(player, item) -> true when it was given, false when there is nothing
-- to give (already owned), which pays the item's `fallback`. It must not yield. Until every kind in an offer
-- has its handler, the offer is not shown and its receipts wait.
function API.RegisterItemKind(kind, handler)
	if type(kind) == "string" and type(handler) == "function" then
		itemKinds[kind] = handler
	end
end

-- The player has just reached the milestone: opens the offer's window, once ever. Call it where the milestone
-- happens, not on join, or players who passed it long ago get the offer too. Returns whether it opened.
function API.Open(player, key)
	local entries = entriesOf(player)
	local offer = Rules.find(Config.OFFERS, key)
	if not entries or not offer or not Rules.open(entries[offer.key]) then
		return false
	end
	publish(player, entries)
	return true
end

function API.IsOpen(player, key)
	local entries = entriesOf(player)
	local offer = Rules.find(Config.OFFERS, key)
	return entries ~= nil and offer ~= nil and Rules.isOpen(offer, entries[offer.key])
end

function API.State(player)
	return HttpService:JSONEncode(entriesOf(player) or {})
end

-- Studio only: set parts of an offer's entry ({ opened?, played?, bought?, shown? }); returns the state
function API.DevSet(player, key, fields)
	local entries = entriesOf(player)
	if RunService:IsStudio() and entries and entries[key] and type(fields) == "table" then
		for name, value in fields do
			if type(entries[key][name]) == type(value) then
				entries[key][name] = value
			end
		end
		publish(player, entriesOf(player))
	end
	return API.State(player)
end

shared.LimitedOffersAPI = API

-- the pop-up takes a turn under the purchase prompts' limits when that system is installed
local function mayPopUp(player, now)
	local offers = shared.OffersAPI
	if offers and offers.Claim then
		return (offers.Claim(player))
	end
	return now - (joined[player] or now) >= Config.POPUP_AFTER
end

local function popUp(player, entries, now)
	if now - (tried[player] or -math.huge) < Config.POPUP_RETRY then
		return
	end
	for _, offer in Config.OFFERS do
		local entry = entries[offer.key]
		if not entry.shown and Rules.isOpen(offer, entry) and sellable(player, offer) then
			tried[player] = now
			if mayPopUp(player, now) then
				entry.shown = true
				remote:FireClient(player, "Show", offer.key)
			end
			return
		end
	end
end

task.spawn(function()
	repeat
		task.wait()
	until shared.ReceiptAPI
	for _, offer in Config.OFFERS do
		for _, product in offer.products do
			if product.id ~= 0 then
				shared.ReceiptAPI.Register(product.id, function(player)
					return grant(player, offer, product)
				end, Config.PRODUCT_KIND)
			end
		end
	end
end)

-- wheel spins come with the wheel; without it, a pack that holds them is never offered
task.spawn(function()
	repeat
		task.wait(0.5)
	until shared.PrizeWheelAPI and shared.PrizeWheelAPI.GiveSpins
	if not itemKinds.spins then
		API.RegisterItemKind("spins", function(player, item)
			return shared.PrizeWheelAPI.GiveSpins(player, item.amount)
		end)
	end
end)

local function onPlayer(player)
	joined[player] = os.clock()
	repeat
		task.wait()
	until shared.DataServiceAPI
	-- read at once: whether the player is new is decided before they have earned anything
	if shared.DataServiceAPI.WaitForData(player) and player.Parent == Players then
		local entries = entriesOf(player)
		if entries then
			publish(player, entries)
		end
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	joined[player] = nil
	tried[player] = nil
end)

local last = os.clock()
while true do
	task.wait(1)
	local now = os.clock()
	local elapsed = now - last
	last = now
	for _, player in Players:GetPlayers() do
		local entries = entriesOf(player)
		if entries then
			for _, offer in Config.OFFERS do
				Rules.step(offer, entries[offer.key], elapsed)
			end
			publish(player, entries)
			popUp(player, entries, now)
		end
	end
end
