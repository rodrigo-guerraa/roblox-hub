--!strict
-- The pure rules of the first-steps chain: order, skip-ahead, the returning-player check and what the
-- strip shows. Every function takes an optional config (defaults to OnboardingConfig) so specs can use
-- their own steps.
local OnboardingConfig = require(script.Parent:WaitForChild("OnboardingConfig"))

export type Step = {
	id: string,
	text: string,
	touch: string?,
	events: { string }?,
	kinds: { string }?,
	attribute: string?,
	tag: string?,
	folder: string?,
	tile: string?,
	goal: number,
	count: boolean,
	reward: number,
	funnel: number,
}
-- saved as `onboarding`: steps finished, whether the chain is over, whether the save was checked
export type Saved = { step: number, done: boolean, seen: boolean }
export type Have = { [string]: number }
export type View = {
	index: number,
	total: number,
	id: string,
	have: number,
	goal: number,
	count: boolean,
	reward: number,
}

local OnboardingChain = {}

local function steps(config: any): { Step }
	return (config or OnboardingConfig).STEPS
end

local function finite(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function OnboardingChain.new(): Saved
	return { step = 0, done = false, seen = false }
end

-- whatever the save holds, as a state the rules can trust
function OnboardingChain.clean(saved: any, config: any?): Saved
	local state = OnboardingChain.new()
	if type(saved) ~= "table" then
		return state
	end
	local total = #steps(config)
	if finite(saved.step) then
		state.step = math.clamp(math.floor(saved.step), 0, total)
	end
	state.done = saved.done == true or state.step >= total
	state.seen = saved.seen == true
	return state
end

-- a save with something to show for itself is not a new player's
function OnboardingChain.returning(data: any, config: any?): boolean
	if type(data) ~= "table" then
		return false
	end
	for _, field in (config or OnboardingConfig).RETURNING_FIELDS do
		local value = data[field]
		if (finite(value) and value > 0) or (type(value) == "table" and next(value) ~= nil) then
			return true
		end
	end
	return false
end

-- the check a save goes through once; true when this is a new player's first arrival
function OnboardingChain.arrive(state: Saved, data: any, config: any?): boolean
	if state.seen then
		return false
	end
	state.seen = true
	if state.step == 0 and not state.done and OnboardingChain.returning(data, config) then
		state.done = true
		return false
	end
	return not state.done
end

function OnboardingChain.active(state: Saved): boolean
	return state.seen and not state.done
end

function OnboardingChain.current(state: Saved, config: any?): Step?
	return if OnboardingChain.active(state) then steps(config)[state.step + 1] else nil
end

-- counts something the player did towards every step still ahead, so a thing done early is not
-- asked for again when its turn comes
function OnboardingChain.track(state: Saved, have: Have, event: string, kind: string?, amount: number?, config: any?)
	local count = if amount == nil then 1 else amount
	if not OnboardingChain.active(state) or not finite(count) or count <= 0 then
		return
	end
	local list = steps(config)
	for index = state.step + 1, #list do
		local step = list[index]
		local wanted = step.events and table.find(step.events, event) ~= nil
		local kindOk = step.kinds == nil or (kind ~= nil and table.find(step.kinds, kind) ~= nil)
		if wanted and kindOk then
			have[step.id] = math.min((have[step.id] or 0) + count, step.goal)
		end
	end
end

-- an attribute step follows the value the player has now (losing a level takes it back)
function OnboardingChain.setValue(state: Saved, have: Have, attribute: string, value: any, config: any?)
	if not OnboardingChain.active(state) or not finite(value) then
		return
	end
	local list = steps(config)
	for index = state.step + 1, #list do
		local step = list[index]
		if step.attribute == attribute then
			have[step.id] = math.clamp(math.floor(value), 0, step.goal)
		end
	end
end

-- moves the chain on past every step that is met, in order; returns the steps finished just now.
-- The saved step moves before anything is paid, so a step pays once.
function OnboardingChain.settle(state: Saved, have: Have, config: any?): { Step }
	local list = steps(config)
	local finished = {}
	while OnboardingChain.active(state) do
		local step = list[state.step + 1]
		if not step or (have[step.id] or 0) < step.goal then
			break
		end
		state.step += 1
		table.insert(finished, step)
		if state.step >= #list then
			state.done = true
		end
	end
	return finished
end

-- the player dismissed it: over for good, nothing paid
function OnboardingChain.skip(state: Saved): boolean
	if not OnboardingChain.active(state) then
		return false
	end
	state.done = true
	return true
end

-- dev tools: stand at step `index` (1 = the first) as if the ones before it were done
function OnboardingChain.jump(state: Saved, index: number, config: any?)
	local total = #steps(config)
	state.seen = true
	state.step = math.clamp(math.floor(index) - 1, 0, total)
	state.done = state.step >= total
end

-- what the client is told to show; nil when there is nothing to show
function OnboardingChain.view(state: Saved, have: Have, config: any?): View?
	local step = OnboardingChain.current(state, config)
	if not step then
		return nil
	end
	return {
		index = state.step + 1,
		total = #steps(config),
		id = step.id,
		have = math.floor(have[step.id] or 0),
		goal = step.goal,
		count = step.count,
		reward = step.reward,
	}
end

function OnboardingChain.totalReward(config: any?): number
	local total = 0
	for _, step in steps(config) do
		total += step.reward
	end
	return total
end

-- every Player attribute some step follows
function OnboardingChain.attributes(config: any?): { string }
	local out = {}
	for _, step in steps(config) do
		if step.attribute and not table.find(out, step.attribute) then
			table.insert(out, step.attribute)
		end
	end
	return out
end

-- whether a window key is one a step counts (the client may report only those)
function OnboardingChain.watchesWindow(key: any, config: any?): boolean
	if type(key) ~= "string" then
		return false
	end
	for _, step in steps(config) do
		if step.events and table.find(step.events, "Opened") and step.kinds and table.find(step.kinds, key) then
			return true
		end
	end
	return false
end

return OnboardingChain
