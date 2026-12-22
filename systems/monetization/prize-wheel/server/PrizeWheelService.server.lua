-- The prize wheel. The server owns everything: it sells spins through ReceiptAPI, takes a spin, rolls,
-- grants the prize and only then tells the client which prize to land on, so closing the window or
-- skipping the animation changes nothing. Restricted players (paid random items) can neither buy nor spin.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("PrizeWheelConfig"))
local FreeSpins = require(ReplicatedStorage:WaitForChild("FreeSpins"))
local WheelMath = require(ReplicatedStorage:WaitForChild("WheelMath"))
local NumberFormat = require(ReplicatedStorage:WaitForChild("NumberFormat"))
local PaidRandomItems = require(ReplicatedStorage:WaitForChild("PaidRandomItems"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local actionRemote = Remotes.event(Config.REMOTE_ACTION)
local resultRemote = Remotes.event(Config.REMOTE_RESULT)
local noticeRemote = Remotes.event(Config.REMOTE_NOTICE)

local HOOK_TIMEOUT = 15

local random = Random.new()
local lastRequest = {}
local prizeKinds = {}
local activity = {}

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
	data.wheelFree = FreeSpins.clean(data.wheelFree)
	return data
end

local function publish(player)
	local data = saveOf(player)
	if data then
		player:SetAttribute(Config.SPINS_ATTRIBUTE, data.wheelSpins)
		player:SetAttribute(Config.FREE_ATTRIBUTE, Config.FREE_SPIN.enabled and data.wheelFreeAt or nil)
	end
end

local function set(player, name, value)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

-- a running countdown is one end time the client counts to by itself; it is moved only when it drifts
local function publishPlay(player, data, counting)
	local left = nil
	if not PaidRandomItems.IsRestricted(player) then
		left = FreeSpins.playLeft(data.wheelFree, FreeSpins.today(os.time()))
	end
	if left and counting then
		local ends = workspace:GetServerTimeNow() + left
		local current = player:GetAttribute(Config.PLAY_ENDS_ATTRIBUTE)
		if type(current) ~= "number" or math.abs(current - ends) > 1 then
			player:SetAttribute(Config.PLAY_ENDS_ATTRIBUTE, ends)
		end
		set(player, Config.PLAY_LEFT_ATTRIBUTE, nil)
	else
		set(player, Config.PLAY_ENDS_ATTRIBUTE, nil)
		set(player, Config.PLAY_LEFT_ATTRIBUTE, left and math.ceil(left) or nil)
	end
end

-- spins the server gives (never asked for by a client). A restricted player cannot use the wheel, so
-- they get currency instead. Returns whether anything was given
local function award(player, data, spins, why)
	if spins < 1 then
		return false
	end
	local reason = if type(why) == "string" and why ~= "" then ": " .. why else ""
	-- before the policy answers, the spins are banked: spinning them stays blocked until it does
	if player:GetAttribute(PaidRandomItems.ATTRIBUTE) == true then
		local economy = shared.EconomyAPI
		local amount = spins * Config.FREE_SPINS.restrictedCurrency
		if not economy or amount <= 0 then
			return false
		end
		economy.Grant(player, amount, Config.GRANT_SOURCE)
		noticeRemote:FireClient(player, "+" .. NumberFormat.Short(amount) .. reason)
		return true
	end
	data.wheelSpins += spins
	publish(player)
	noticeRemote:FireClient(player, "+" .. spins .. (if spins == 1 then " wheel spin" else " wheel spins") .. reason)
	return true
end

prizeKinds.currency = function(player, prize)
	local economy = shared.EconomyAPI
	if not economy or type(prize.amount) ~= "number" or prize.amount <= 0 then
		return false
	end
	economy.Grant(player, prize.amount, Config.GRANT_SOURCE)
	return true
end

-- active play: alive, and moved lately (standing in a corner overnight earns nothing)
local function playing(player, now)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character.PrimaryPart
	if not root or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local rule = Config.FREE_SPINS.playtime
	local seen = activity[player]
	if not seen then
		-- standing where the visit began does not count until the player has moved
		seen = { at = root.Position, movedAt = -math.huge }
		activity[player] = seen
	elseif (root.Position - seen.at).Magnitude >= rule.moved then
		seen.at = root.Position
		seen.movedAt = now
	end
	return now - seen.movedAt <= rule.idle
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

-- Gives `amount` whole spins to a player whose save is loaded, with a toast ("+2 wheel spins: why").
-- Call it from server code that has checked the reason. A restricted player gets
-- FREE_SPINS.restrictedCurrency for each instead. Returns whether anything was given.
function API.GiveSpins(player, amount, why)
	local data = saveOf(player)
	if not data or type(amount) ~= "number" or amount ~= amount or amount == math.huge then
		return false
	end
	return award(player, data, math.floor(amount), why)
end

-- Studio only: add seconds of counted play, so a playtime spin can be tested without the wait
function API.DevPlay(player, seconds)
	local data = saveOf(player)
	if not RunService:IsStudio() or not data or type(seconds) ~= "number" then
		return false
	end
	data.wheelFree.played = math.max(data.wheelFree.played + seconds, 0)
	return true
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

-- the other systems are optional: whichever is installed reports to the wheel
task.spawn(function()
	local deadline = os.clock() + HOOK_TIMEOUT
	local quests, daily = false, false
	while not (quests and daily) and os.clock() < deadline do
		if not quests and shared.QuestAPI and shared.QuestAPI.OnHourlyDone then
			quests = true
			shared.QuestAPI.OnHourlyDone(function(player, hour)
				local data = saveOf(player)
				if data then
					local spins = FreeSpins.quests(data.wheelFree, hour, FreeSpins.today(os.time()))
					award(player, data, spins, "every hourly quest done")
				end
			end)
		end
		if not daily and shared.DailyRewardAPI and shared.DailyRewardAPI.OnClaim then
			daily = true
			shared.DailyRewardAPI.OnClaim(function(player, day)
				local data = saveOf(player)
				if data then
					award(player, data, FreeSpins.streak(day), "day " .. day .. " of your streak")
				end
			end)
		end
		task.wait(0.5)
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
	activity[player] = nil
end)

while Config.FREE_SPINS.playtime.perDay > 0 do
	local before = os.clock()
	task.wait(1)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local data = saveOf(player)
		if data then
			local counting = not PaidRandomItems.IsRestricted(player) and playing(player, now)
			local today = FreeSpins.today(os.time())
			if counting and FreeSpins.play(data.wheelFree, now - before, today) > 0 then
				award(player, data, 1, Config.FREE_SPINS.playtime.every // 60 .. " minutes played")
			end
			publishPlay(player, data, counting)
		end
	end
end
