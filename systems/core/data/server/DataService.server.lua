local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DataConfig = require(ReplicatedStorage:WaitForChild("DataConfig"))
local PurchaseSave = require(script.Parent:WaitForChild("PurchaseSave"))

local playerData = {}
local loadedPlayers = {}
local failedPlayers = {}
local profiles = {}
local messageHandlers = {}
local sessions

local function isPlayer(value)
	return typeof(value) == "Instance" and value:IsA("Player")
end

-- a BindableEvent would deep-copy the data table, so listeners get the live table through this signal instead
local listeners = {}
local PlayerLoaded = {}

function PlayerLoaded:Connect(handler)
	assert(type(handler) == "function", "PlayerLoaded:Connect expects a function")
	local connection = { Connected = true }
	function connection.Disconnect()
		connection.Connected = false
		listeners[connection] = nil
	end
	listeners[connection] = handler
	return connection
end

function PlayerLoaded:Once(handler)
	assert(type(handler) == "function", "PlayerLoaded:Once expects a function")
	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		handler(...)
	end)
	return connection
end

function PlayerLoaded:Wait()
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

local function fireLoaded(player, data)
	local handlers = {}
	for _, handler in pairs(listeners) do
		table.insert(handlers, handler)
	end
	for _, handler in ipairs(handlers) do
		task.spawn(handler, player, data)
	end
end

local API = {}

API.PlayerLoaded = PlayerLoaded

function API.GetData(player)
	if not isPlayer(player) or not loadedPlayers[player.UserId] then
		return nil
	end
	return playerData[player.UserId]
end

function API.WaitForData(player)
	if not isPlayer(player) then
		return nil
	end
	local userId = player.UserId
	while not loadedPlayers[userId] do
		if failedPlayers[userId] or player.Parent ~= Players then
			return nil
		end
		task.wait()
	end
	if player.Parent ~= Players then
		return nil
	end
	return playerData[userId]
end

local function isPurchaseId(value)
	return (type(value) == "string" and value ~= "") or (type(value) == "number" and value == value)
end

function API.HasPurchase(player, purchaseId)
	local data = API.GetData(player)
	if not data or not isPurchaseId(purchaseId) or type(data.purchaseIds) ~= "table" then
		return false
	end
	return table.find(data.purchaseIds, purchaseId) ~= nil
end

function API.RecordPurchase(player, purchaseId)
	local data = API.GetData(player)
	if not data or not isPurchaseId(purchaseId) then
		return false
	end
	if type(data.purchaseIds) ~= "table" then
		data.purchaseIds = {}
	end
	if table.find(data.purchaseIds, purchaseId) then
		return true
	end
	table.insert(data.purchaseIds, purchaseId)
	while #data.purchaseIds > DataConfig.PURCHASE_HISTORY do
		table.remove(data.purchaseIds, 1)
	end
	return true
end

-- yields until a recorded purchase is in the DataStore; false when it could not be saved in time
function API.ConfirmPurchase(player, purchaseId)
	local profile = isPlayer(player) and profiles[player.UserId] or nil
	return profile ~= nil and PurchaseSave.Confirm(profile, purchaseId)
end

-- yields until `message` (a table with a `kind`) is stored for that player, whichever server they are in, or none
function API.SendMessage(userId, message)
	if type(userId) ~= "number" or type(message) ~= "table" or type(message.kind) ~= "string" then
		return false
	end
	return sessions ~= nil and sessions:MessageAsync(DataConfig.KEY_PREFIX .. userId, message)
end

-- handler(player, message) runs on the player's own server and returns true once it has dealt with the message
function API.OnMessage(kind, handler)
	messageHandlers[kind] = handler
end

shared.DataServiceAPI = API

local ProfileStore = require(script.Parent:WaitForChild("ProfileStore"))
local SaveMigrations = require(ReplicatedStorage:WaitForChild("SaveMigrations"))
local DataTemplate = require(ReplicatedStorage:WaitForChild("DataTemplate"))

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in pairs(value) do
		copy[deepCopy(key)] = deepCopy(inner)
	end
	return copy
end

local function newData()
	local data = deepCopy(DataTemplate)
	data.dataVersion = DataConfig.DATA_VERSION
	data.lastSeen = 0
	return data
end

-- with API access off, ProfileStore falls back to an in-memory store on its own
local storeName = DataConfig.STORE_NAME .. (RunService:IsStudio() and DataConfig.STUDIO_SUFFIX or "")
local profileStore = ProfileStore.New(storeName, newData())
-- the NewPlayer attribute on Workspace (Studio only): a blank save kept in memory, the real one is never opened
sessions = RunService:IsStudio() and workspace:GetAttribute("NewPlayer") == true and profileStore.Mock or profileStore

local function onPlayerAdded(player)
	local userId = player.UserId
	loadedPlayers[userId] = nil
	failedPlayers[userId] = nil

	local started = os.clock()
	local profile = sessions:StartSessionAsync(DataConfig.KEY_PREFIX .. userId, {
		-- with a Cancel of its own ProfileStore drops its time limit, so the limit is here
		Cancel = function()
			return player.Parent ~= Players or os.clock() - started > DataConfig.LOAD_SECONDS
		end,
	})

	if profile == nil then
		-- only for a player still here: the flag is by UserId, and would meet them when they rejoin
		if player.Parent == Players then
			failedPlayers[userId] = true
			player:Kick("Your data could not be loaded. Please rejoin.")
		end
		return
	end

	profile:AddUserId(userId)
	-- migrate before Reconcile, which would fill a missing dataVersion from the template
	local status, migrated = SaveMigrations.Migrate(profile.Data, DataConfig.DATA_VERSION)
	if status == "newer" or status == "missingStep" or status == "failed" then
		failedPlayers[userId] = player.Parent == Players or nil
		profile:EndSession()
		if status ~= "newer" then
			warn("DataService: save migration", status, "for", userId)
		end
		player:Kick(
			status == "newer" and "A newer version of the game is out! Please rejoin to play it."
				or "Your data couldn't be loaded right now. Please rejoin."
		)
		return
	elseif status == "reset" then
		profile.Data = newData()
	elseif status == "migrated" then
		profile.Data = migrated
	end
	profile:Reconcile()

	if type(profile.Data.lastSeen) ~= "number" or profile.Data.lastSeen == 0 then
		profile.Data.lastSeen = os.time()
	end

	profile.OnSessionEnd:Connect(function()
		profiles[userId] = nil
		playerData[userId] = nil
		loadedPlayers[userId] = nil
		player:Kick("Your data is now active on another server. Please rejoin.")
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	profiles[userId] = profile
	playerData[userId] = profile.Data
	loadedPlayers[userId] = true
	fireLoaded(player, profile.Data)

	profile:MessageHandler(function(message, processed)
		local kind = type(message) == "table" and message.kind or nil
		-- its system may still be starting; a kind nobody handles stays in the save for a build that does
		local deadline = os.clock() + 30
		while kind and not messageHandlers[kind] and os.clock() < deadline do
			task.wait(0.2)
		end
		local handler = messageHandlers[kind or ""]
		-- the answer and what it changed in the save are stored together
		if
			handler
			and profile:IsActive()
			and playerData[userId] == profile.Data
			and handler(player, message) == true
		then
			processed()
		end
	end)
end

local function onPlayerRemoving(player)
	local userId = player.UserId
	local data = playerData[userId]
	if data then
		data.lastSeen = os.time()
	end
	local profile = profiles[userId]
	profiles[userId] = nil
	playerData[userId] = nil
	loadedPlayers[userId] = nil
	failedPlayers[userId] = nil
	if profile then
		profile:EndSession()
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
