-- First steps: counts each step from what really happened (OnboardingAPI.Track, its own watch of
-- movement and of step attributes), pays each step once, logs Roblox's onboarding funnel and shows the
-- current step in a Player attribute. A client can only skip, or report a watched window opening.
local AnalyticsService = game:GetService("AnalyticsService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("OnboardingConfig"))
local Chain = require(ReplicatedStorage:WaitForChild("OnboardingChain"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local stepRemote = Remotes.event(Config.REMOTE_STEP)
local entries = {}
local closeHandlers = {}

local API = {}

local function getData(player)
	local api = shared.DataServiceAPI
	return api and api.GetData(player) or nil
end

local function funnel(player, entry, step, name)
	table.insert(entry.logged, step)
	pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
	end)
end

-- the player's entry, made from the save the first time it is asked for (never yields)
local function ensure(player)
	local entry = entries[player]
	if entry then
		return entry
	end
	local data = getData(player)
	if not data or player.Parent ~= Players then
		return nil
	end
	local state = Chain.clean(data.onboarding)
	data.onboarding = state
	entry = { state = state, have = {}, shown = "", lastSpot = nil, lastRequest = 0, logged = {} }
	entries[player] = entry
	if Chain.arrive(state, data) then
		funnel(player, entry, Config.FUNNEL_JOINED, Config.FUNNEL_JOINED_NAME)
	end
	return entry
end

local function publish(player, entry)
	local view = Chain.view(entry.state, entry.have)
	local json = view and HttpService:JSONEncode(view) or ""
	if json ~= entry.shown then
		entry.shown = json
		player:SetAttribute(Config.ATTRIBUTE, view and json or nil)
	end
end

local function close(player, entry, finished)
	publish(player, entry)
	for _, handler in closeHandlers do
		task.spawn(handler, player, finished)
	end
end

-- pays every step that is met, in order, each once
local function update(player, entry)
	local economy = shared.EconomyAPI
	if not economy or not getData(player) then
		return
	end
	local wasActive = Chain.active(entry.state)
	for _, step in Chain.settle(entry.state, entry.have) do
		if step.reward > 0 then
			economy.Grant(player, step.reward, Config.REWARD_SOURCE)
		end
		funnel(player, entry, step.funnel, step.id)
		stepRemote:FireClient(player, step.id, step.reward, entry.state.done)
	end
	if wasActive and not Chain.active(entry.state) then
		close(player, entry, true)
	else
		publish(player, entry)
	end
end

local function rootOf(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
end

local function watch(player, entry)
	local root = rootOf(player)
	if root then
		local spot = root.Position * Vector3.new(1, 0, 1)
		local moved = entry.lastSpot and (spot - entry.lastSpot).Magnitude or 0
		entry.lastSpot = spot
		if moved > 0.05 and moved <= Config.MOVE_JUMP then
			Chain.track(entry.state, entry.have, "Move", nil, moved)
		end
	else
		entry.lastSpot = nil
	end
	for _, attribute in Chain.attributes() do
		Chain.setValue(entry.state, entry.have, attribute, player:GetAttribute(attribute))
	end
	update(player, entry)
end

-- Something happened that a step may count: (player, event, kind?, amount?). Call it where the thing
-- really happens on the server, never on a client's word.
function API.Track(player, event, kind, amount)
	local entry = entries[player]
	if not entry or not Chain.active(entry.state) or type(event) ~= "string" then
		return
	end
	if amount ~= nil and type(amount) ~= "number" then
		return
	end
	Chain.track(entry.state, entry.have, event, type(kind) == "string" and kind or nil, amount)
	update(player, entry)
end

-- true while the chain runs: other systems hold back (quests, purchase prompts)
function API.Active(player)
	local entry = ensure(player)
	return entry ~= nil and Chain.active(entry.state)
end

-- true for a new player who has not finished a step yet (a menu can send them straight in)
function API.FirstVisit(player)
	local entry = ensure(player)
	return entry ~= nil and Chain.active(entry.state) and entry.state.step == 0
end

-- handler(player, finished): the chain ended this visit (finished = false when skipped)
function API.OnClose(handler)
	table.insert(closeHandlers, handler)
end

-- Studio only: back to a new player's save (`old`: an unchecked save, re-judged on the next visit)
function API.Reset(player, old)
	local entry = ensure(player)
	if not RunService:IsStudio() or not entry then
		return "unavailable"
	end
	entry.state.step = 0
	entry.state.done = false
	entry.state.seen = old ~= true
	table.clear(entry.have)
	table.clear(entry.logged)
	if not old then
		funnel(player, entry, Config.FUNNEL_JOINED, Config.FUNNEL_JOINED_NAME)
	end
	publish(player, entry)
	return API.State(player)
end

-- Studio only: stand at step `index` (1 = the first; past the last = finished, nothing paid)
function API.Jump(player, index)
	local entry = ensure(player)
	if not RunService:IsStudio() or not entry or type(index) ~= "number" or index ~= index then
		return "unavailable"
	end
	Chain.jump(entry.state, index)
	table.clear(entry.have)
	publish(player, entry)
	return API.State(player)
end

function API.State(player)
	local entry = entries[player]
	if not entry then
		return "no entry"
	end
	return HttpService:JSONEncode({
		state = entry.state,
		have = entry.have,
		funnel = entry.logged,
		view = Chain.view(entry.state, entry.have),
	})
end

shared.OnboardingAPI = API

-- the client may ask to skip (pays nothing, cannot be undone) or say a watched window opened
Remotes.event(Config.REMOTE_GUIDE).OnServerEvent:Connect(function(player, kind, key)
	local entry = entries[player]
	if not entry or not Chain.active(entry.state) or type(kind) ~= "string" then
		return
	end
	local now = os.clock()
	if now - entry.lastRequest < Config.SKIP_GAP then
		return
	end
	if kind == "Skip" then
		entry.lastRequest = now
		if Chain.skip(entry.state) then
			close(player, entry, false)
		end
	elseif kind == "Opened" and Chain.watchesWindow(key) then
		entry.lastRequest = now
		API.Track(player, "Opened", key)
	end
end)

local function onPlayer(player)
	repeat
		task.wait()
	until shared.DataServiceAPI
	if shared.DataServiceAPI.WaitForData(player) then
		local entry = ensure(player)
		if entry then
			publish(player, entry)
		end
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	entries[player] = nil
end)

while true do
	task.wait(Config.WATCH_INTERVAL)
	for player, entry in entries do
		if Chain.active(entry.state) then
			watch(player, entry)
		end
	end
end
