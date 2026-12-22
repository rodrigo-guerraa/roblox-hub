-- Raises Roblox's own purchase prompt at moments the game reports (shared.OffersAPI.Moment). The
-- server counts the moments, keeps every limit and picks what to offer; the client is only told what
-- to prompt, so it can neither farm prompts nor grant itself anything.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("OfferPromptsConfig"))
local OfferRules = require(ReplicatedStorage:WaitForChild("OfferRules"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local offerRemote = Remotes.event(Config.REMOTE_OFFER)
local unlisted = RunService:IsStudio() and Config.ALLOW_UNLISTED_IN_STUDIO == true

local states = {}

local function passBlocked(player, key)
	local module = ReplicatedStorage:FindFirstChild("PaidRandomItems")
	return module ~= nil and require(module).IsPassBlocked(player, key)
end

-- the candidate as { kind, id, label }, or nil when it cannot be sold to this player now
local function resolve(player, candidate)
	if type(candidate) ~= "table" then
		return nil
	end
	if type(candidate.pass) == "string" then
		local module = ReplicatedStorage:FindFirstChild("GamepassConfig")
		local def = module and require(module).ByKey[candidate.pass]
		local passes = shared.GamepassAPI
		-- with no answer yet, assume it is owned: better no prompt than one for something they have
		if not def or not passes or not passes.Knows(player, def.key) or passes.HasPass(player, def.key) then
			return nil
		end
		if passBlocked(player, def.key) or (def.id == 0 and not unlisted) then
			return nil
		end
		return { kind = "pass", id = def.id, label = def.title or def.key }
	elseif type(candidate.product) == "number" then
		local id = candidate.product
		if id == 0 and not unlisted then
			return nil
		end
		local receipts = shared.ReceiptAPI
		if id ~= 0 and receipts and receipts.IsBlocked(player, id) then
			return nil
		end
		return { kind = "product", id = id, label = candidate.name or "this" }
	end
	return nil
end

local function pick(player, offers)
	for _, candidate in offers or {} do
		local offer = resolve(player, candidate)
		if offer then
			return offer
		end
	end
	return nil
end

local function lastCombat(player)
	local name = Config.COMBAT_ATTRIBUTE
	if name == "" then
		return -math.huge
	end
	local latest = -math.huge
	for _, holder in { player, player.Character } do
		local value = holder and holder:GetAttribute(name)
		if type(value) == "number" then
			latest = math.max(latest, value)
		end
	end
	return latest
end

local function contextOf(player)
	local hold = false
	for _, name in Config.HOLD_ATTRIBUTES do
		hold = hold or (player:GetAttribute(name) and true or false)
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return {
		hold = hold,
		dead = humanoid == nil or humanoid.Health <= 0,
		sinceCombat = workspace:GetServerTimeNow() - lastCombat(player),
		policyKnown = player:GetAttribute(Config.POLICY_ATTRIBUTE) ~= nil,
	}
end

local API = {}

-- Something happened that may be worth a prompt. options: { amount = n (a burst moment's count),
-- offers = { candidates } (instead of the moment's own list) }. Returns whether a prompt was sent,
-- and what was offered or why not.
function API.Moment(player, moment, options)
	local state = states[player]
	local spec = Config.MOMENTS[moment]
	if not state or not spec then
		return false, "unknown"
	end
	local onboarding = shared.OnboardingAPI
	if onboarding and onboarding.Active(player) then
		return false, "onboarding"
	end
	options = type(options) == "table" and options or {}
	local now = os.clock()
	if not OfferRules.burst(state, moment, now, options.amount) then
		return false, "burst"
	end
	if not OfferRules.count(state, moment) then
		return false, "count"
	end
	local offer = pick(player, options.offers or spec.offers)
	if not offer then
		return false, "nothing"
	end
	local ok, why = OfferRules.allowed(state, now, contextOf(player))
	if not ok then
		return false, why
	end
	OfferRules.record(state, now)
	offerRemote:FireClient(player, offer.kind, offer.id, offer.label)
	return true, offer.kind .. ":" .. offer.label
end

-- Another system is about to open a sales card of its own: whether it may now, under the same limits as a
-- prompt. A yes counts as a prompt sent.
function API.Claim(player)
	local state = states[player]
	if not state then
		return false, "unknown"
	end
	local onboarding = shared.OnboardingAPI
	if onboarding and onboarding.Active(player) then
		return false, "onboarding"
	end
	local now = os.clock()
	local ok, why = OfferRules.allowed(state, now, contextOf(player))
	if ok then
		OfferRules.record(state, now)
	end
	return ok, why
end

function API.State(player)
	local state = states[player]
	if not state then
		return "{}"
	end
	local now = os.clock()
	return HttpService:JSONEncode({
		visit = math.floor(now - state.joined),
		sinceLast = state.last > 0 and math.floor(now - state.last) or -1,
		shown = state.shown,
		counts = state.counts,
	})
end

-- Studio only: move the visit's clock on by `seconds`, so the time limits can be tested without waiting
function API.DevShift(player, seconds)
	local state = states[player]
	if not RunService:IsStudio() or not state or type(seconds) ~= "number" then
		return false
	end
	state.joined -= seconds
	if state.last > 0 then
		state.last -= seconds
	end
	return true
end

-- Studio only: start the counters and limits again
function API.DevReset(player)
	if not RunService:IsStudio() or not states[player] then
		return false
	end
	states[player] = OfferRules.newState(os.clock())
	return true
end

shared.OffersAPI = API

local function onPlayer(player)
	states[player] = states[player] or OfferRules.newState(os.clock())
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)
