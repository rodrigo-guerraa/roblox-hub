-- Gifts bought with Robux, from the request to the friend's save.
-- 1. Ask: the buyer names a row and a player; the server checks both, remembers it and raises the prompt.
-- 2. The receipt writes the gift in the buyer's save (`giftsOut`) in the step that records the purchase.
-- 3. Once that is in the DataStore the gift goes to the friend's save (`giftsIn`): directly when they are in
--    this server, else as a message, wherever they are.
-- 4. The friend's server hands it over when it can be used.
-- The purchase id travels along and is recorded in the friend's save, so a step repeated after a crash gives
-- nothing twice.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("GiftConfig"))
local Rules = require(ReplicatedStorage:WaitForChild("GiftRules"))
local PaidRandomItems = require(ReplicatedStorage:WaitForChild("PaidRandomItems"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local remote = Remotes.event(Config.REMOTE)

local kinds = {}
local askedAt = {}
local sending = {}
local retryAt = {}

local function saveOf(player)
	local api = shared.DataServiceAPI
	local data = api and api.GetData(player)
	return data and Rules.clean(data) or nil
end

-- currency that can buy random rolls follows the same switch as the currency packs, for both players
local function blocked(player, item)
	return PaidRandomItems.IsProductBlocked(player, item.id, item.kind)
end

local function usable(friend, item)
	local kind = kinds[item.kind]
	if not kind or not Rules.sellable(item) or blocked(friend, item) then
		return false
	end
	local ok, can = pcall(kind.can, friend, item)
	return ok and can == true
end

local API = {}

-- can(friend, item): may it be bought for them now. give(friend, item): hands it over without yielding, true
-- when something was given. ready(friend, item), optional: false makes an arrived gift wait.
function API.RegisterKind(kind, handlers)
	assert(type(handlers.can) == "function" and type(handlers.give) == "function", "a gift kind needs can and give")
	kinds[kind] = handlers
end

function API.CanGift(friend, key)
	local item = Rules.find(key)
	return item ~= nil and saveOf(friend) ~= nil and usable(friend, item)
end

function API.State(player)
	local save = saveOf(player)
	return save and { pending = save.giftPending, out = save.giftsOut, incoming = save.giftsIn } or nil
end

shared.GiftAPI = API

API.RegisterKind("currency", {
	can = function(_, item)
		return type(item.amount) == "number" and item.amount > 0
	end,
	give = function(friend, item)
		shared.EconomyAPI.Grant(friend, item.amount, Config.GRANT_SOURCE)
		return true
	end,
})

API.RegisterKind("pass", {
	can = function(friend, item)
		local passes = shared.GamepassAPI
		return passes ~= nil and passes.Knows(friend, item.pass) and not passes.HasPass(friend, item.pass)
	end,
	give = function(friend, item)
		return shared.GamepassAPI.Give(friend, item.pass)
	end,
	ready = function(friend)
		return shared.GamepassAPI ~= nil and shared.GamepassAPI.IsLoaded(friend)
	end,
})

local function friendFor(player, userId)
	if type(userId) ~= "number" or userId ~= userId then
		return nil
	end
	local friend = Players:GetPlayerByUserId(userId)
	-- a gift to oneself is for tests alone in Studio
	if not friend or (friend == player and not RunService:IsStudio()) or not saveOf(friend) then
		return nil
	end
	return friend
end

local function ask(player, save, key, userId)
	local item = Rules.find(key)
	local friend = friendFor(player, userId)
	if not item or not friend or blocked(player, item) or not usable(friend, item) then
		return
	end
	if #save.giftsOut >= Config.MAX_OUT or Rules.paidLately(save.giftPending[key], os.time()) then
		remote:FireClient(player, "Wait")
		return
	end
	save.giftPending[key] = { to = friend.UserId, name = friend.DisplayName }
	MarketplaceService:PromptProductPurchase(player, item.id)
end

local function options(player, userId)
	local friend = friendFor(player, userId)
	local keys = {}
	for _, item in friend and Config.ITEMS or {} do
		if usable(friend, item) and not blocked(player, item) then
			table.insert(keys, item.key)
		end
	end
	remote:FireClient(player, "Options", userId, keys)
end

remote.OnServerEvent:Connect(function(player, what, first, second)
	local now = os.clock()
	if (what ~= "Ask" and what ~= "Options") or now - (askedAt[player] or -math.huge) < Config.ASK_COOLDOWN then
		return
	end
	askedAt[player] = now
	local save = saveOf(player)
	if not save then
		return
	end
	if what == "Ask" then
		ask(player, save, first, second)
	elseif type(first) == "number" and first == first then
		options(player, first)
	end
end)

-- the prompt closed: a refusal forgets the friend, a payment keeps them for the receipt
MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, purchased)
	local player = Players:GetPlayerByUserId(userId)
	local save = player and saveOf(player)
	for _, item in save and Config.ITEMS or {} do
		local entry = item.id == productId and save.giftPending[item.key] or nil
		if type(entry) == "table" then
			if purchased == true then
				entry.paid = os.time()
			elseif not Rules.paidLately(entry, os.time()) then
				save.giftPending[item.key] = nil
			end
		end
	end
end)

-- the receipt: the caller records the purchase id in the same step, so nothing here may yield
local function take(player, item, receipt)
	local save = saveOf(player)
	if not save then
		return false
	end
	local entry = save.giftPending[item.key]
	save.giftPending[item.key] = nil
	-- paid for, but nobody is remembered: it is the buyer's own rather than lost
	local to = type(entry) == "table" and type(entry.to) == "number" and entry.to or player.UserId
	table.insert(save.giftsOut, { id = receipt.PurchaseId, key = item.key, to = to })
	if to ~= player.UserId then
		remote:FireClient(player, "Sent", item.key, tostring(entry.name))
	end
	return true
end

-- puts a gift in a player's save, once per purchase; false while the save is not there
local function receive(player, gift)
	local save = saveOf(player)
	if not save then
		return false
	end
	-- a row this build does not know (an older server) stays where it is
	if gift.id == nil or not Rules.find(gift.key) then
		return false
	end
	local data = shared.DataServiceAPI
	local id = Rules.arrivalId(gift.id)
	if data.HasPurchase(player, id) then
		return true
	end
	if not data.RecordPurchase(player, id) then
		return false
	end
	table.insert(save.giftsIn, { id = gift.id, key = gift.key, from = gift.from })
	return true
end

local function send(player, gift)
	local data = shared.DataServiceAPI
	-- not before the buyer's own copy is safe: a receipt that came again would find no gift noted
	if not data.ConfirmPurchase(player, gift.id) then
		return false
	end
	local parcel = { kind = Config.MESSAGE, id = gift.id, key = gift.key }
	if gift.to ~= player.UserId then
		parcel.from = player.DisplayName
	end
	local friend = Players:GetPlayerByUserId(gift.to)
	if friend and saveOf(friend) then
		return receive(friend, parcel) and data.ConfirmPurchase(friend, Rules.arrivalId(gift.id))
	end
	return data.SendMessage(gift.to, parcel)
end

local function sendNext(player, gift)
	sending[player] = true
	local ok, sent = pcall(send, player, gift)
	sending[player] = nil
	if not ok then
		warn("GiftService: sending", gift.key, "failed:", sent)
	end
	if player.Parent ~= Players then
		return
	end
	if not ok or sent ~= true then
		retryAt[player] = os.clock() + Config.RETRY_SECONDS
		return
	end
	local save = saveOf(player)
	local index = save and table.find(save.giftsOut, gift)
	if index then
		table.remove(save.giftsOut, index)
	end
end

local function open(player, gift, item)
	local ok, given = pcall(kinds[item.kind].give, player, item)
	if not ok then
		warn("GiftService: giving", item.key, "failed:", given)
	end
	local paid = nil
	if not (ok and given == true) then
		paid = type(item.fallback) == "number" and item.fallback or 0
		if paid > 0 then
			shared.EconomyAPI.Grant(player, paid, Config.GRANT_SOURCE)
		end
	end
	remote:FireClient(player, "Got", item.key, gift.from, paid)
end

local function ready(player, item)
	local kind = item and kinds[item.kind]
	return kind ~= nil and shared.EconomyAPI ~= nil and (not kind.ready or kind.ready(player, item) == true)
end

-- once a second for each player: sends what they bought and hands over one gift they were given
local function step(player)
	local save = saveOf(player)
	if not save then
		return
	end
	local out = save.giftsOut[1]
	if out and not sending[player] and os.clock() >= (retryAt[player] or 0) then
		task.spawn(sendNext, player, out)
	end
	for index, gift in save.giftsIn do
		local item = Rules.find(gift.key)
		if ready(player, item) then
			-- out of the save before it is given, both in this one step
			table.remove(save.giftsIn, index)
			open(player, gift, item)
			return
		end
	end
end

Players.PlayerRemoving:Connect(function(player)
	askedAt[player] = nil
	retryAt[player] = nil
end)

repeat
	task.wait()
until shared.DataServiceAPI and shared.ReceiptAPI

shared.DataServiceAPI.OnMessage(Config.MESSAGE, receive)
for _, item in Config.ITEMS do
	if Rules.sellable(item) then
		-- the buyer's policy is checked by kind, like any other product
		local kind = PaidRandomItems.IsProductKindBlocked(item.id, item.kind) and item.kind or Config.PRODUCT_KIND
		shared.ReceiptAPI.Register(item.id, function(player, receipt)
			return take(player, item, receipt)
		end, kind)
	end
end

while true do
	task.wait(1)
	for _, player in Players:GetPlayers() do
		local ok, problem = pcall(step, player)
		if not ok then
			warn("GiftService:", problem)
		end
	end
end
