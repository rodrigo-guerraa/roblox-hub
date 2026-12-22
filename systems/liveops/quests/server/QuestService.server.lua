-- Quests: counts progress from what the game reports (QuestAPI.Track) and from time alive, pays a
-- finished quest at once through EconomyAPI.Grant, and shows the state in the QuestsJson Player
-- attribute. Clients send nothing: there is no claim and no progress request.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("QuestConfig"))
local QuestRules = require(ReplicatedStorage:WaitForChild("QuestRules"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local doneRemote = Remotes.event(Config.REMOTE_DONE)

local states = {}
local random = Random.new()
-- Studio dev tools move the quest clock on by whole hours
local clockOffset = 0
local hourlyDone = {}

local function now()
	return os.time() + clockOffset
end

local function getData(player)
	local api = shared.DataServiceAPI
	return api and api.GetData(player) or nil
end

local function levelOf(player)
	return QuestRules.cleanLevel(player:GetAttribute(Config.LEVEL_ATTRIBUTE))
end

local function alive(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function waiting(player)
	local onboarding = shared.OnboardingAPI
	return onboarding ~= nil and onboarding.Active(player)
end

local function rollQuick(player, state, index)
	local taken, kinds = {}, {}
	for other, quest in pairs(state.quick) do
		if other ~= index then
			taken[quest.id] = true
			if quest.kind then
				kinds[quest.kind] = true
			end
		end
	end
	local old = state.quick[index]
	local quest = QuestRules.quick({
		level = levelOf(player),
		taken = taken,
		kinds = kinds,
		avoid = old and old.id or nil,
	}, random:NextNumber(), random:NextNumber())
	if quest then
		state.quick[index] = quest
	end
	state.replaceAt[index] = 0
	state.dirty = true
end

local function rollAllQuick(player, state)
	state.quick = {}
	for index = 1, Config.SLOTS do
		rollQuick(player, state, index)
	end
end

local function saveHourly(player, state)
	local data = getData(player)
	if data then
		data.quests = QuestRules.pack(state.hour, state.hourLevel, state.hourly)
	end
end

-- the hourly set belongs to an hour: a new hour throws the old progress away
local function refreshHour(player, state)
	local hour = QuestRules.hourOf(now())
	if hour == state.hour then
		return
	end
	state.hour = hour
	state.hourLevel = levelOf(player)
	state.hourly = QuestRules.hourly(hour, state.hourLevel)
	state.dirty = true
	saveHourly(player, state)
end

local function publish(player, state)
	state.dirty = false
	local function rows(list)
		local out = {}
		for _, quest in ipairs(list) do
			table.insert(out, {
				text = quest.text,
				-- a clock moves every second: shown in steps of 5 s so the attribute does not churn
				have = quest.clock and quest.have - quest.have % 5 or quest.have,
				goal = quest.goal,
				per = quest.per,
				clock = quest.clock,
				reward = quest.reward,
				done = quest.done,
			})
		end
		return out
	end
	local json = HttpService:JSONEncode({
		quick = rows(state.quick),
		hourly = rows(state.hourly),
		resetAt = (state.hour + 1) * Config.HOUR - clockOffset,
	})
	if json ~= state.shown then
		state.shown = json
		player:SetAttribute(Config.ATTRIBUTE, json)
	end
end

-- moves one quest on; at its goal it is marked done before it is paid, so it pays once
local function advance(player, state, quest, amount, hourly, index)
	local economy = shared.EconomyAPI
	if quest.done or not economy or not getData(player) then
		return
	end
	local before = quest.have
	local finished = QuestRules.advance(quest, amount)
	if quest.have == before then
		return
	end
	if not quest.clock or finished or quest.have // 5 ~= before // 5 then
		state.dirty = true
	end
	if finished then
		if not hourly then
			state.replaceAt[index] = os.clock() + Config.QUICK_PAUSE
		end
		economy.Grant(player, quest.reward, Config.GRANT_SOURCE)
		doneRemote:FireClient(player, quest.text, quest.reward)
	end
	if hourly then
		saveHourly(player, state)
		if finished and QuestRules.allDone(state.hourly) then
			for _, callback in hourlyDone do
				task.spawn(callback, player, state.hour)
			end
		end
	end
end

local function track(player, event, kind, amount)
	local state = states[player]
	if not state or waiting(player) then
		return
	end
	for index, quest in pairs(state.quick) do
		if QuestRules.matches(quest, event, kind) then
			advance(player, state, quest, amount, false, index)
		end
	end
	for index, quest in ipairs(state.hourly) do
		if QuestRules.matches(quest, event, kind) then
			advance(player, state, quest, amount, true, index)
		end
	end
end

local API = {}

-- Something happened that a quest may count: (player, event, kind?, amount?). Call it where the
-- thing really happens on the server, never on a client's word.
function API.Track(player, event, kind, amount)
	if type(event) ~= "string" or (amount ~= nil and type(amount) ~= "number") then
		return
	end
	track(player, event, type(kind) == "string" and kind or nil, amount or 1)
end

-- callback(player, hour) when a player finishes the last hourly quest of an hour (hour is a number that grows)
function API.OnHourlyDone(callback)
	if type(callback) == "function" then
		table.insert(hourlyDone, callback)
	end
end

-- three new quick quests (also used when the onboarding chain ends)
function API.Roll(player)
	local state = states[player]
	if not state then
		return "no quests"
	end
	rollAllQuick(player, state)
	publish(player, state)
	return state.shown
end

function API.State(player)
	local state = states[player]
	return state and state.shown or "no quests"
end

-- Studio only: finish a quest through the real pay path; returns what it paid
function API.DevFinish(player, tab, index)
	local state = states[player]
	local quest = state and (tab == "hourly" and state.hourly or state.quick)[index]
	if not RunService:IsStudio() or not quest or quest.done then
		return 0
	end
	advance(player, state, quest, quest.goal - quest.have, tab == "hourly", index)
	publish(player, state)
	return quest.done and quest.reward or 0
end

-- Studio only: move the quest clock on by whole hours for everyone; returns the new hour number
function API.DevHour(hours)
	if not RunService:IsStudio() then
		return QuestRules.hourOf(now())
	end
	clockOffset += Config.HOUR * math.max(math.floor(hours or 1), 1)
	for player, state in pairs(states) do
		refreshHour(player, state)
		publish(player, state)
	end
	return QuestRules.hourOf(now())
end

shared.QuestAPI = API

local function onPlayer(player)
	repeat
		task.wait()
	until shared.DataServiceAPI
	local data = shared.DataServiceAPI.WaitForData(player)
	if not data or player.Parent ~= Players or states[player] then
		return
	end
	local hour = QuestRules.hourOf(now())
	local list, made = QuestRules.restore(data.quests, hour, levelOf(player))
	local state = {
		quick = {},
		replaceAt = {},
		hourly = list,
		hour = hour,
		hourLevel = made,
		wasDead = false,
		dirty = true,
		shown = "",
	}
	states[player] = state
	rollAllQuick(player, state)
	saveHourly(player, state)
	publish(player, state)
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayer, player)
end
Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

if shared.OnboardingAPI then
	shared.OnboardingAPI.OnClose(API.Roll)
else
	task.spawn(function()
		local deadline = os.clock() + 15
		repeat
			task.wait(0.5)
		until shared.OnboardingAPI or os.clock() > deadline
		if shared.OnboardingAPI then
			shared.OnboardingAPI.OnClose(API.Roll)
		end
	end)
end

local last = os.clock()
while true do
	task.wait(0.25)
	local started = os.clock()
	local dt = started - last
	last = started
	for player, state in pairs(states) do
		if alive(player) then
			state.wasDead = false
			track(player, "Alive", nil, dt)
			for index, at in pairs(state.replaceAt) do
				if at > 0 and started >= at then
					rollQuick(player, state, index)
				end
			end
		elseif not state.wasDead then
			-- "play N minutes" means without dying
			state.wasDead = true
			for _, quest in pairs(state.quick) do
				local row = QuestRules.template(quest.id)
				if row and row.event == "Alive" and not quest.done and quest.have > 0 then
					quest.have = 0
					state.dirty = true
				end
			end
		end
		refreshHour(player, state)
		if state.dirty then
			publish(player, state)
		end
	end
end
