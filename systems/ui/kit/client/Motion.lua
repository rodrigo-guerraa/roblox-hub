--!strict
-- UI motion presets. Each one moves its own channel only: PulseScale, PopScale, Rotation,
-- BackgroundColor3 or a child it adds, so they layer with presses, pops and fits. With the player's
-- reduced-motion setting on, nothing pulses, shakes, slides or sweeps: things are simply in place.
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local SoundFX = require(script.Parent:WaitForChild("SoundFX"))

local Motion = {}

local QUAD_OUT = Enum.EasingStyle.Quad

local function tween(
	object: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
): Tween
	local made = TweenService:Create(
		object,
		TweenInfo.new(seconds, style or QUAD_OUT, direction or Enum.EasingDirection.Out),
		goal
	)
	made:Play()
	return made
end

local function scaleNamed(object: Instance, name: string): UIScale
	local found = object:FindFirstChild(name)
	if found and found:IsA("UIScale") then
		return found
	end
	local scale = Instance.new("UIScale")
	scale.Name = name
	scale.Parent = object
	return scale
end

function Motion.reduced(): boolean
	return GuiService.ReducedMotionEnabled
end

-- one running loop or run of breaths per object: a new one ends the old
local pulses: { [Instance]: () -> () } = setmetatable({}, { __mode = "k" }) :: any

export type PulseOptions = { scale: number?, half: number?, stroke: UIStroke? }

-- a looping breathe; returns stop(). It ends by itself when the object hides
function Motion.pulse(object: GuiObject, options: PulseOptions?): () -> ()
	local opts: PulseOptions = options or {}
	if pulses[object] then
		pulses[object]()
	end
	if Motion.reduced() then
		return function() end
	end
	local scale = scaleNamed(object, "PulseScale")
	local info = TweenInfo.new(opts.half or 0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	scale.Scale = 1
	local breathe = TweenService:Create(scale, info, { Scale = opts.scale or 1.05 })
	breathe:Play()
	local stroke = opts.stroke
	local glow: Tween? = nil
	local thickness, transparency = 0, 0
	if stroke then
		thickness, transparency = stroke.Thickness, stroke.Transparency
		local made = TweenService:Create(
			stroke,
			info,
			{ Thickness = thickness * 2, Transparency = math.min(transparency + 0.35, 1) }
		)
		made:Play()
		glow = made
	end
	local hidden: RBXScriptConnection? = nil
	local stopped = false
	local function stop()
		if stopped then
			return
		end
		stopped = true
		pulses[object] = nil
		if hidden then
			hidden:Disconnect()
		end
		breathe:Cancel()
		tween(scale, 0.15, { Scale = 1 })
		if glow and stroke then
			glow:Cancel()
			tween(stroke, 0.15, { Thickness = thickness, Transparency = transparency })
		end
	end
	hidden = object:GetPropertyChangedSignal("Visible"):Connect(function()
		if not object.Visible then
			stop()
		end
	end)
	pulses[object] = stop
	return stop
end

-- `count` single breaths (each `half` seconds out and the same back), then rest: a "ready" cue that never loops
function Motion.pulseTimes(object: GuiObject, count: number, amount: number?, half: number?)
	if pulses[object] then
		pulses[object]()
	end
	if Motion.reduced() then
		return
	end
	local scale = scaleNamed(object, "PulseScale")
	scale.Scale = 1
	local breaths = TweenService:Create(
		scale,
		TweenInfo.new(half or 0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, math.max(count, 1) - 1, true),
		{ Scale = amount or 1.05 }
	)
	local function stop()
		pulses[object] = nil
		breaths:Cancel()
		scale.Scale = 1
	end
	pulses[object] = stop
	breaths.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and pulses[object] == stop then
			pulses[object] = nil
		end
	end)
	breaths:Play()
end

local nudging: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local NUDGE = { -4, 4, -2, 0 }

-- the "no" shake: a turn, never a move, so layouts stay put
function Motion.nudge(object: GuiObject)
	SoundFX.play("deny", { gap = 0.2 })
	if nudging[object] or Motion.reduced() then
		return
	end
	nudging[object] = true
	local base = object.Rotation
	task.spawn(function()
		for _, degrees in NUDGE do
			tween(object, 0.06, { Rotation = base + degrees }, Enum.EasingStyle.Linear).Completed:Wait()
		end
		object.Rotation = base
		nudging[object] = nil
	end)
end

local flashing: { [Instance]: { base: Color3, token: number } } = setmetatable({}, { __mode = "k" }) :: any

-- a colour blink on the background, back to the colour it had (or to `base`, when the caller is changing it)
function Motion.flash(object: GuiObject, color: Color3, seconds: number?, base: Color3?)
	local entry = flashing[object]
	if not entry then
		entry = { base = object.BackgroundColor3, token = 0 }
		flashing[object] = entry
	end
	if base then
		entry.base = base
	end
	entry.token += 1
	local mine = entry.token
	tween(object, 0.06, { BackgroundColor3 = color })
	task.delay(0.06, function()
		if entry.token ~= mine then
			return
		end
		local back = tween(object, seconds or 0.3, { BackgroundColor3 = entry.base })
		back.Completed:Connect(function()
			if entry.token == mine then
				flashing[object] = nil
			end
		end)
	end)
end

local counting: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

-- counts a label from one number to another; a newer count on the same label, or cancel(), ends it
function Motion.countUp(
	label: TextLabel,
	from: number,
	to: number,
	seconds: number?,
	format: ((number) -> string)?
): () -> ()
	local write: (number) -> string = format or function(value)
		return tostring(math.floor(value + 0.5))
	end
	local mine = (counting[label] or 0) + 1
	counting[label] = mine
	if Motion.reduced() then
		label.Text = write(to)
		return function() end
	end
	local length = seconds or 0.7
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function()
		if counting[label] ~= mine or not label.Parent then
			connection:Disconnect()
			return
		end
		local t = math.clamp((os.clock() - started) / length, 0, 1)
		local eased = 1 - (1 - t) ^ 3
		label.Text = write(from + (to - from) * eased)
		if t >= 1 then
			connection:Disconnect()
		end
	end)
	return function()
		if counting[label] == mine then
			counting[label] = mine + 1
		end
	end
end

function Motion.stagger<T>(list: { T }, gap: number, fn: (T, number) -> ())
	for index, item in list do
		if index == 1 then
			fn(item, index)
		else
			task.delay((index - 1) * gap, fn, item, index)
		end
	end
end

local homes: { [Instance]: UDim2 } = setmetatable({}, { __mode = "k" }) :: any

-- a card arriving from below: no fade (a frame has none without a CanvasGroup), a short rise and a pop
function Motion.dealIn(object: GuiObject, fromOffsetY: number?, delay: number?)
	if Motion.reduced() then
		return
	end
	local home = homes[object] or object.Position
	homes[object] = home
	local scale = scaleNamed(object, "PopScale")
	scale.Scale = 0.9
	object.Position = home + UDim2.fromScale(0, fromOffsetY or 0.05)
	task.delay(delay or 0, function()
		if homes[object] ~= home then
			return
		end
		local info = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		TweenService:Create(scale, info, { Scale = 1 }):Play()
		local arrive = TweenService:Create(object, info, { Position = home })
		arrive.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and homes[object] == home then
				homes[object] = nil
			end
		end)
		arrive:Play()
	end)
end

-- a light band crossing the object once: rare prizes only. It is a child frame, since a gradient's
-- transparency on the object itself would hide the object
function Motion.shine(object: GuiObject, seconds: number?)
	local old = object:FindFirstChild("ShineBand")
	if old then
		old:Destroy()
	end
	if Motion.reduced() then
		return
	end
	local band = Instance.new("Frame")
	band.Name = "ShineBand"
	band.Size = UDim2.fromScale(1, 1)
	band.BackgroundColor3 = Color3.new(1, 1, 1)
	band.BorderSizePixel = 0
	band.ZIndex = object.ZIndex + 1
	band.Active = false
	local corner = object:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = band
	end
	local gradient = Instance.new("UIGradient")
	gradient.Name = "Shine"
	gradient.Rotation = 20
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, 1),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(0.55, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Offset = Vector2.new(-1, 0)
	gradient.Parent = band
	band.Parent = object
	local sweep = tween(
		gradient,
		seconds or 0.6,
		{ Offset = Vector2.new(1, 0) },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.InOut
	)
	sweep.Completed:Connect(function()
		band:Destroy()
	end)
end

return Motion
