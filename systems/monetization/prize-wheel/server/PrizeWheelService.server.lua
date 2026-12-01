-- The prize wheel. The server owns everything: it sells spins through ReceiptAPI, takes a spin, rolls,
-- grants the prize and only then tells the client which prize to land on, so closing the window or
-- skipping the animation changes nothing. Restricted players (paid random items) can neither buy nor spin.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("PrizeWheelConfig"))
local WheelMath = require(ReplicatedStorage:WaitForChild("WheelMath"))
local PaidRandomItems = require(ReplicatedStorage:WaitForChild("PaidRandomItems"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local actionRemote = Remotes.event(Config.REMOTE_ACTION)
local resultRemote = Remotes.event(Config.REMOTE_RESULT)

local random = Random.new()
local lastRequest = {}
local prizeKinds = {}

local function count(value)
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return math.floor(value)
end

-- the save with the wheel's fields made sane, or nil while it is not loaded
local function saveOf(player)
	local api = shared.DataServiceAPI
	local data = api and api.GetData(player)
	if not data then
		return nil
	end
	data.wheelSpins = count(data.wheelSpins)
	data.wheelFreeAt = count(data.wheelFreeAt)
	return data
end

local function publish(player)
	local data = saveOf(player)
	if data then
		player:SetAttribute(Config.SPINS_ATTRIBUTE, data.wheelSpins)
		player:SetAttribute(Config.FREE_ATTRIBUTE, Config.FREE_SPIN.enabled and data.wheelFreeAt or nil)
	end
end

prizeKinds.currency = function(player, prize)
	local economy = shared.EconomyAPI
	if not economy or type(prize.amount) ~= "number" or prize.amount <= 0 then
		return false
	end
	economy.Grant(player, prize.amount, Config.GRANT_SOURCE)
	return true
end

local API = {}

-- handler(player, prize) -> true when it gave something. A prize whose handler gives nothing (or
-- errors) still used the spin; give such rows a fallback inside the handler.
function API.RegisterPrizeKind(kind, handler)
	if type(kind) == "string" and type(handler) == "function" then
		prizeKinds[kind] = handler
	end
end

function API.GetSpins(player)
	local data = saveOf(player)
	return data and data.wheelSpins or 0
end

-- Studio only: add spins without a receipt
function API.DevGiveSpins(player, amount)
	local data = saveOf(player)
	if not RunService:IsStudio() or not data or type(amount) ~= "number" then
		return false
	end
	data.wheelSpins += math.max(math.floor(amount), 0)
	publish(player)
	return true
end

-- Studio only: roll n times without granting, for checking the odds against the table
function API.DevRolls(n)
	local tally = {}
	if RunService:IsStudio() then
		for _ = 1, math.clamp(n, 0, 100000) do
			local prize = WheelMath.roll(random)
			if prize then
				tally[prize.key] = (tally[prize.key] or 0) + 1
			end
		end
	end
	return tally
end

shared.PrizeWheelAPI = API

local function give(player, prize)
	local handler = prizeKinds[prize.kind]
	if not handler then
		warn("PrizeWheelService: no handler for prize kind", prize.kind)
		return
	end
	local ok, err = pcall(handler, player, prize)
	if not ok then
		warn("PrizeWheelService: granting", prize.key, "failed:", err)
	end
end

local function spin(player, data)
	if PaidRandomItems.IsRestricted(player) or data.wheelSpins < 1 then
		return
	end
	local prize = WheelMath.roll(random)
	if not prize then
		return
	end
	-- the spin is taken before the prize is given, so a second request in the same instant finds none
	data.wheelSpins -= 1
	give(player, prize)
	publish(player)
	resultRemote:FireClient(player, prize.key)
end

local function freeSpin(player, data)
	local free = Config.FREE_SPIN
	if not free.enabled or PaidRandomItems.IsRestricted(player) or os.time() < data.wheelFreeAt then
		return
	end
	data.wheelFreeAt = os.time() + free.every
	data.wheelSpins += 1
	publish(player)
end

actionRemote.OnServerEvent:Connect(function(player, kind)
	local now = os.clock()
	if type(kind) ~= "string" or now - (lastRequest[player] or 0) < Config.SPIN_GAP then
		return
	end
	lastRequest[player] = now
	local data = saveOf(player)
	if not data then
		return
	end
	if kind == "Spin" then
		spin(player, data)
	elseif kind == "FreeSpin" then
		freeSpin(player, data)
	end
end)

-- spin packs: refused (NotProcessedYet) for a restricted player even if a prompt slipped through
local function grantSpins(product)
	return function(player)
		local data = saveOf(player)
		if not data or PaidRandomItems.IsRestricted(player) then
			return false
		end
		data.wheelSpins += product.spins
		publish(player)
		return true
	end
end

task.spawn(function()
	repeat
		task.wait()
	until shared.ReceiptAPI
	for _, product in Config.SPIN_PRODUCTS do
		if product.id ~= 0 and product.spins >= 1 then
			shared.ReceiptAPI.Register(product.id, grantSpins(product), Config.PRODUCT_KIND)
		end
	end
end)

local function onPlayer(player)
	repeat
		task.wait()
	until shared.DataServiceAPI
	if shared.DataServiceAPI.WaitForData(player) and player.Parent == Players then
		publish(player)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)
