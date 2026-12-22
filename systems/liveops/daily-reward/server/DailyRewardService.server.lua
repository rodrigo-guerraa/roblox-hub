-- The daily reward. The save holds the streak; the attributes only show what a claim would pay. The
-- client's one request, DailyClaim, carries nothing: the server decides whether and what to pay.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("DailyRewardConfig"))
local DailyStreak = require(ReplicatedStorage:WaitForChild("DailyStreak"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local claimRemote = Remotes.event(Config.REMOTE_CLAIM)
local claimedRemote = Remotes.event(Config.REMOTE_CLAIMED)

local lastClaim = {}
-- Studio only: days added to the clock, so tomorrow can be tested today
local dayOffset = 0
local claimed = {}

local function now()
	return os.time() + dayOffset * 86400
end

local function saveOf(player)
	local api = shared.DataServiceAPI
	return api and api.GetData(player)
end

local function show(player)
	local data = saveOf(player)
	if not data then
		return
	end
	local today, yesterday = DailyStreak.dates(now())
	local ready, day, amount = DailyStreak.next(data.dailyReward, today, yesterday)
	player:SetAttribute(Config.ATTRIBUTE_READY, ready)
	player:SetAttribute(Config.ATTRIBUTE_DAY, day)
	player:SetAttribute(Config.ATTRIBUTE_AMOUNT, amount)
end

local API = {}

function API.Refresh(player)
	show(player)
end

-- callback(player, day) after a claim was paid; `day` is the streak's day
function API.OnClaim(callback)
	if type(callback) == "function" then
		table.insert(claimed, callback)
	end
end

-- Studio only: move the clock on whole days for everyone (a missed day resets the streak)
function API.DevShiftDays(days)
	if not RunService:IsStudio() or type(days) ~= "number" then
		return false
	end
	dayOffset += math.floor(days)
	for _, player in Players:GetPlayers() do
		show(player)
	end
	return true
end

shared.DailyRewardAPI = API

claimRemote.OnServerEvent:Connect(function(player)
	local clock = os.clock()
	if clock - (lastClaim[player] or 0) < Config.CLAIM_GAP then
		return
	end
	lastClaim[player] = clock
	local data = saveOf(player)
	local economy = shared.EconomyAPI
	if not data or not economy then
		return
	end
	local today, yesterday = DailyStreak.dates(now())
	local ready, day, amount = DailyStreak.next(data.dailyReward, today, yesterday)
	if not ready then
		return
	end
	-- written before it is paid, so a second request finds nothing to claim
	data.dailyReward = { date = today, streak = day }
	economy.Grant(player, amount, Config.GRANT_SOURCE)
	show(player)
	claimedRemote:FireClient(player, day, amount)
	for _, callback in claimed do
		task.spawn(callback, player, day)
	end
end)

local function onPlayer(player)
	repeat
		task.wait()
	until shared.DataServiceAPI
	if shared.DataServiceAPI.WaitForData(player) and player.Parent == Players then
		show(player)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	lastClaim[player] = nil
end)

-- a new UTC day can start during a visit
while true do
	task.wait(30)
	for _, player in Players:GetPlayers() do
		show(player)
	end
end
