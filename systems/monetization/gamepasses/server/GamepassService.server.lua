local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GamepassConfig = require(ReplicatedStorage:WaitForChild("GamepassConfig"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local REQUEST_COOLDOWN = 2
local CHECK = GamepassConfig.CHECK

-- per player, per pass key: { owned = true | false | nil (not known yet), nextCheck, confirmUntil, checking }
local passes = {}
local loaded = {}
local shownMap = {}
local lastRequest = {}
-- Studio only: pretend a pass is owned (true) or not (false)
local overrides = {}

local studioForce = RunService:IsStudio() and GamepassConfig.FORCE_OWNED_IN_STUDIO == true
-- a blank test save (core/data) also plays without the passes the developer's account owns
local blankTest = RunService:IsStudio() and workspace:GetAttribute("NewPlayer") == true
local changed = Instance.new("BindableEvent")
local ownershipEvent = Remotes.event("GamepassOwnership")
local requestEvent = Remotes.event("RequestGamepasses")

-- passes given in the game (a gift) live in the save: they are not on the Roblox account
local function givenTo(player)
	local data = shared.DataServiceAPI and shared.DataServiceAPI.GetData(player)
	return data and type(data.givenPasses) == "table" and data.givenPasses or {}
end

-- the passes this player owns themselves or was given (bundles not yet expanded)
local function ownedOwn(player)
	local own = {}
	local states = passes[player]
	local forced = overrides[player] or {}
	local given = givenTo(player)
	for _, def in ipairs(GamepassConfig.Passes) do
		if forced[def.key] ~= nil then
			own[def.key] = forced[def.key]
		elseif given[def.key] == true or (studioForce and not blankTest) then
			own[def.key] = true
		elseif blankTest then
			own[def.key] = false
		else
			local state = states and states[def.key]
			own[def.key] = state ~= nil and state.owned == true
		end
	end
	return own
end

local API = {}

API.Changed = changed.Event

function API.HasPass(player, key)
	return GamepassConfig.Effective(ownedOwn(player))[key] == true
end

-- whether ownership of this key is settled: Roblox answered, the pass is not on sale, or a bundle
-- that includes it is owned. An unknown pass counts as not owned; code that sells it should wait.
function API.Knows(player, key)
	if studioForce or (overrides[player] and overrides[player][key] ~= nil) or API.HasPass(player, key) then
		return true
	end
	local state = passes[player] and passes[player][key]
	return state ~= nil and state.owned ~= nil
end

function API.GetOwnership(player)
	local have = GamepassConfig.Effective(ownedOwn(player))
	local map = {}
	for _, def in ipairs(GamepassConfig.Passes) do
		map[def.key] = have[def.key] == true
	end
	return map
end

function API.IsLoaded(player)
	return loaded[player] == true
end

function API.WaitForOwnership(player, timeout)
	local deadline = os.clock() + (timeout or 10)
	while not loaded[player] and player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	return loaded[player] == true
end

-- pushes the attributes and the map, and fires Changed for every key that became owned
function API.Refresh(player)
	if not loaded[player] or player.Parent ~= Players then
		return
	end
	local map = API.GetOwnership(player)
	local before = shownMap[player] or {}
	shownMap[player] = map
	for _, def in ipairs(GamepassConfig.Passes) do
		player:SetAttribute(GamepassConfig.Attribute(def.key), map[def.key])
	end
	ownershipEvent:FireClient(player, map)
	for key, owns in pairs(map) do
		if owns and not before[key] then
			changed:Fire(player, key)
		end
	end
end

-- gives a pass inside the game, kept in the save: false if the player has it already or the save is not loaded
function API.Give(player, key)
	local data = shared.DataServiceAPI and shared.DataServiceAPI.GetData(player)
	if not data or not GamepassConfig.ByKey[key] or API.HasPass(player, key) then
		return false
	end
	if type(data.givenPasses) ~= "table" then
		data.givenPasses = {}
	end
	data.givenPasses[key] = true
	API.Refresh(player)
	return true
end

-- Studio only: `on` true/false pretends the pass is owned or not; nil goes back to Roblox's answer
function API.SetStudioOverride(player, key, on)
	if not RunService:IsStudio() or not GamepassConfig.ByKey[key] then
		return false
	end
	overrides[player] = overrides[player] or {}
	overrides[player][key] = on
	API.Refresh(player)
	return API.HasPass(player, key)
end

shared.GamepassAPI = API

-- one lookup; an answer is kept, a failure leaves the pass "not known yet"
local function check(player, def, state)
	if state.checking then
		return
	end
	state.checking = true
	local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, def.id)
	state.checking = false
	if player.Parent ~= Players or passes[player] == nil then
		return
	end
	local now = os.clock()
	if ok and type(owns) == "boolean" then
		-- "no" straight after a purchase can be Roblox's cache: it is asked again until confirmUntil
		if owns or now >= state.confirmUntil then
			state.owned = owns
		end
		state.nextCheck = now + (owns and math.huge or CHECK.confirmEvery)
	else
		warn("GamepassService: ownership check failed for", player.Name, def.key)
		state.nextCheck = now + CHECK.retry
	end
	API.Refresh(player)
end

local function onPlayerAdded(player)
	local states = {}
	passes[player] = states
	local pending = 0
	for _, def in ipairs(GamepassConfig.Passes) do
		-- a pass not on sale is known: nobody owns it
		local state = { owned = nil, nextCheck = 0, confirmUntil = 0, checking = false }
		if def.id == 0 then
			state.owned = false
		end
		states[def.key] = state
		if def.id ~= 0 and not studioForce then
			pending += 1
			task.spawn(function()
				for attempt = 1, CHECK.attempts do
					check(player, def, state)
					if attempt == 1 then
						pending -= 1
					end
					if state.owned ~= nil or player.Parent ~= Players then
						return
					end
					task.wait(2 * attempt)
				end
			end)
		end
	end
	while pending > 0 and player.Parent == Players do
		task.wait()
	end
	-- a given pass counts from the start, so the save is waited for too
	local deadline = os.clock() + 5
	while not shared.DataServiceAPI and os.clock() < deadline do
		task.wait()
	end
	if shared.DataServiceAPI then
		shared.DataServiceAPI.WaitForData(player)
	end
	if player.Parent == Players and passes[player] == states then
		loaded[player] = true
		API.Refresh(player)
		changed:Fire(player, nil)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(function(player)
	passes[player] = nil
	loaded[player] = nil
	shownMap[player] = nil
	lastRequest[player] = nil
	overrides[player] = nil
end)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- the client asks for the map again; any pass not known yet is looked up on the next tick
requestEvent.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < REQUEST_COOLDOWN then
		return
	end
	lastRequest[player] = now
	for _, state in pairs(passes[player] or {}) do
		if state.owned == nil then
			state.nextCheck = 0
		end
	end
	API.Refresh(player)
end)

-- A client can raise this signal itself, so it grants nothing: it only starts a fresh lookup, and
-- the pass follows from Roblox's answer alone.
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	local def = GamepassConfig.ById(passId)
	local state = def and passes[player] and passes[player][def.key]
	if not state or purchased ~= true or state.owned == true then
		return
	end
	local now = os.clock()
	state.confirmUntil = now + CHECK.confirm
	-- raised over and over it starts no more lookups than the loop below would
	if now - (state.askedAt or -math.huge) >= CHECK.confirmEvery then
		state.askedAt = now
		task.spawn(check, player, def, state)
	end
end)

-- unknown passes are asked again every CHECK.retry seconds; a fresh purchase every confirmEvery
while true do
	task.wait(1)
	local now = os.clock()
	for player, states in pairs(passes) do
		for key, state in pairs(states) do
			local def = GamepassConfig.ByKey[key]
			local waiting = state.owned == nil or now < state.confirmUntil
			if def and def.id ~= 0 and state.owned ~= true and waiting and now >= state.nextCheck then
				task.spawn(check, player, def, state)
			end
		end
	end
end
