-- The pure rules behind purchase prompts: which happenings of a moment may prompt, bursts, and the
-- limits every prompt must pass. Every function takes an optional config (defaults to OfferPromptsConfig).
local OfferPromptsConfig = require(script.Parent:WaitForChild("OfferPromptsConfig"))

local OfferRules = {}

local function finite(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function OfferRules.newState(now)
	return { joined = now, last = 0, shown = 0, counts = {}, bursts = {} }
end

-- counts one happening of a moment; true when this one is a turn on which a prompt may come
function OfferRules.count(state, moment, config)
	local spec = (config or OfferPromptsConfig).MOMENTS[moment]
	if not spec then
		return false
	end
	local count = (state.counts[moment] or 0) + 1
	state.counts[moment] = count
	return count % math.max(spec.every or 1, 1) == 0
end

-- notes `amount` happenings of a burst moment at `now`; true once enough fall inside its window
-- (the run then starts over). A moment without a burst always passes.
function OfferRules.burst(state, moment, now, amount, config)
	local spec = (config or OfferPromptsConfig).MOMENTS[moment]
	if not spec then
		return false
	end
	local burst = spec.burst
	if not burst then
		return true
	end
	local times = state.bursts[moment] or {}
	state.bursts[moment] = times
	local need = math.max(burst.count or 1, 1)
	local gained = finite(amount) and amount or 1
	for _ = 1, math.clamp(math.floor(gained), 0, need) do
		table.insert(times, now)
	end
	while times[1] and now - times[1] > (burst.window or 0) do
		table.remove(times, 1)
	end
	if #times >= need then
		table.clear(times)
		return true
	end
	return false
end

-- whether a prompt may be sent now, and the reason when not
function OfferRules.allowed(state, now, context, config)
	local limits = (config or OfferPromptsConfig).LIMITS
	if context.dead then
		return false, "dead"
	elseif context.hold then
		return false, "hold"
	elseif not context.policyKnown then
		return false, "policy"
	elseif context.sinceCombat < limits.combatSeconds then
		return false, "combat"
	elseif now - state.joined < limits.firstAfter then
		return false, "early"
	elseif state.shown >= limits.perVisit then
		return false, "visit"
	elseif state.last > 0 and now - state.last < limits.gap then
		return false, "gap"
	end
	return true, "ok"
end

-- a prompt was sent: it counts against the limits whether the player buys or closes it
function OfferRules.record(state, now)
	state.last = now
	state.shown += 1
end

return OfferRules
