-- First steps on screen: one objective in a strip at the top centre, a beam and a bobbing arrow to
-- what the step is about, or a pulsing HUD tile. It only shows what the server says (the
-- OnboardingJson attribute); it can send "Skip", and "Opened" for a window a step watches.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("OnboardingConfig"))
local Chain = require(ReplicatedStorage:WaitForChild("OnboardingChain"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))
local UIManager = require(ReplicatedStorage:WaitForChild("UIManager"))
local Effects = require(script.Parent:WaitForChild("Effects"))
local Notice = require(script.Parent:WaitForChild("Notice"))
local SoundFX = require(script.Parent:WaitForChild("SoundFX"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))
local Gamepad = require(script.Parent:WaitForChild("Gamepad"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera
local Colors, Theme = UIStyle.Colors, UIStyle.Theme
local guideRemote = Remotes.event(Config.REMOTE_GUIDE)
local STRIP = Config.STRIP

local byId = {}
for _, step in Config.STEPS do
	byId[step.id] = step
end

local gui = UIStyle.screen("OnboardingGuide", 4)
gui.Enabled = false
-- a TV is read from across a room: the strip's pixel layout is drawn half as big again
local TV = if Gamepad.tenFoot then 1.5 else 1
if TV > 1 then
	local scale = Instance.new("UIScale")
	scale.Name = "TvScale"
	scale.Scale = TV
	scale.Parent = gui
end

-- the template's white pill with a black outline and the faint checker
local strip = UIStyle.panel(gui, { name = "Step", anchor = Vector2.new(0.5, 0), corner = 0.3, checker = true })

local function plain(name, size, color, font, alignX)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font or UIStyle.Fonts.body
	label.Text = ""
	label.TextSize = size
	label.TextColor3 = color or Theme.ink
	label.TextXAlignment = alignX or Enum.TextXAlignment.Left
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Parent = strip
	return label
end

local taskLabel = plain("Task", 16, Theme.ink, UIStyle.Fonts.title)
taskLabel.Position = UDim2.fromOffset(10, 5)
taskLabel.Size = UDim2.new(1, -(STRIP.skipWidth + 14), 0, 20)
local number = plain("Number", 12, Theme.inkSoft, UIStyle.Fonts.title)
number.Position = UDim2.fromOffset(10, 29)
number.Size = UDim2.fromOffset(54, 14)
local well = Instance.new("Frame")
well.Name = "Bar"
well.Position = UDim2.fromOffset(66, 34)
well.Size = UDim2.new(1, -(66 + STRIP.skipWidth + 96), 0, 5)
well.BackgroundColor3 = Theme.well
well.BorderSizePixel = 0
well.Parent = strip
UIStyle.corner(well, 0.5)
local fill = Instance.new("Frame")
fill.Name = "Fill"
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Colors.green
fill.BorderSizePixel = 0
fill.Parent = well
UIStyle.corner(fill, 0.5)
local count = plain("Count", 12, Theme.inkSoft, UIStyle.Fonts.title, Enum.TextXAlignment.Right)
count.AnchorPoint = Vector2.new(1, 0)
count.Position = UDim2.new(1, -(STRIP.skipWidth + 48), 0, 29)
count.Size = UDim2.fromOffset(40, 14)
local reward = plain("Reward", 15, Colors.green, UIStyle.Fonts.title, Enum.TextXAlignment.Right)
UIStyle.textStroke(reward, 1.4)
reward.AnchorPoint = Vector2.new(1, 0)
reward.Position = UDim2.new(1, -(STRIP.skipWidth + 6), 0, 27)
reward.Size = UDim2.fromOffset(40, 16)

local skip = Instance.new("TextButton")
skip.Name = "Skip"
skip.AnchorPoint = Vector2.new(1, 0)
skip.Position = UDim2.fromScale(1, 0)
skip.Size = UDim2.new(0, STRIP.skipWidth, 1, 0)
skip.BackgroundTransparency = 1
skip.AutoButtonColor = false
skip.Font = UIStyle.Fonts.title
skip.Text = "SKIP"
skip.TextSize = 12
skip.TextColor3 = Colors.red
skip.ZIndex = 2
skip.Parent = strip

-- two presses within SKIP_ARMED seconds: a stray tap never throws the guide away
local armed = 0
skip.Activated:Connect(function()
	local now = os.clock()
	if now - armed <= Config.SKIP_ARMED then
		guideRemote:FireServer("Skip")
		return
	end
	armed = now
	skip.Text = "SURE?"
	skip.TextColor3 = Colors.orange
	task.delay(Config.SKIP_ARMED, function()
		if os.clock() - armed >= Config.SKIP_ARMED then
			skip.Text = "SKIP"
			skip.TextColor3 = Colors.red
		end
	end)
end)

-- the world pointer: a beam from the character to the target and an arrow bobbing over it
local from = Instance.new("Attachment")
from.Name = "OnboardingFrom"
from.Parent = workspace.Terrain
local to = Instance.new("Attachment")
to.Name = "OnboardingTo"
to.Parent = workspace.Terrain
local beam = Instance.new("Beam")
beam.Name = "OnboardingBeam"
beam.Attachment0 = from
beam.Attachment1 = to
beam.FaceCamera = true
beam.Width0 = 0.6
beam.Width1 = 1.2
beam.Segments = 1
beam.Color = ColorSequence.new(Colors.gold)
beam.LightEmission = 0.5
beam.LightInfluence = 0
beam.Transparency = NumberSequence.new(0.7, 0.1)
beam.Enabled = false
beam.Parent = workspace.Terrain

local marker = Instance.new("BillboardGui")
marker.Name = "OnboardingMarker"
marker.Size = UDim2.fromOffset(54, 54)
marker.AlwaysOnTop = true
marker.LightInfluence = 0
marker.MaxDistance = 400
marker.ResetOnSpawn = false
marker.Enabled = false
marker.Parent = playerGui
local arrow = Instance.new("TextLabel")
arrow.Name = "Arrow"
arrow.BackgroundTransparency = 1
arrow.Size = UDim2.fromScale(1, 1)
arrow.Font = Enum.Font.GothamBold
arrow.Text = "▼"
arrow.TextScaled = true
arrow.TextColor3 = Colors.gold
arrow.Parent = marker
UIStyle.stroke(arrow, 2, Theme.outline, Enum.ApplyStrokeMode.Contextual)

local view = nil
local holdUntil = 0
local target = nil
local pulsed = nil

local function textOf(step)
	if step.gamepad and Gamepad.active() then
		return Gamepad.format(step.gamepad)
	end
	return (UserInputService.TouchEnabled and step.touch) or step.text
end

local function hidden()
	for _, name in Config.HIDE_ATTRIBUTES do
		if player:GetAttribute(name) then
			return true
		end
	end
	return false
end

local function showing()
	return view ~= nil and not hidden() and #UIManager.getOpenPanels() == 0
end

local function render()
	if not view or os.clock() < holdUntil then
		return
	end
	taskLabel.Text = textOf(byId[view.id])
	taskLabel.TextColor3 = Theme.ink
	number.Text = string.format("STEP %d/%d", view.index, view.total)
	fill.BackgroundColor3 = Colors.green
	fill.Size = UDim2.fromScale(math.clamp(view.have / math.max(view.goal, 1), 0, 1), 1)
	count.Text = view.count and (view.have .. "/" .. view.goal) or ""
	reward.Text = view.reward > 0 and ("+" .. view.reward) or ""
end

local function layout()
	local left, right = UIStyle.topLane(8)
	-- sizes are before the TV scale, screen positions after it
	local width = math.min(UIStyle.isPhone() and STRIP.phoneWidth or STRIP.width, (right - left) / TV)
	local half = width * TV / 2
	local x = math.clamp(camera.ViewportSize.X / 2, left + half, math.max(right - half, left + half))
	strip.Size = UDim2.fromOffset(width, STRIP.height)
	strip.Position = UDim2.fromOffset(x / TV, UIStyle.topLaneY(6, strip) / TV)
end

local function enforce()
	gui.Enabled = showing() or (os.clock() < holdUntil and not hidden())
	if gui.Enabled then
		layout()
	end
end

local function flat(offset)
	return Vector3.new(offset.X, 0, offset.Z).Magnitude
end

local function partOf(instance)
	if instance:IsA("BasePart") then
		return instance
	elseif instance:IsA("Model") then
		return instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

local function nearest(origin, candidates)
	local best, bestGap = nil, math.huge
	for _, candidate in candidates do
		local part = partOf(candidate)
		if part and part:IsDescendantOf(workspace) and part.Transparency < 1 then
			local gap = flat(part.Position - origin)
			if gap < bestGap then
				best, bestGap = part, gap
			end
		end
	end
	return best
end

-- the template's tiles are bare icons: the pointed-at one grows and shrinks on its own UIScale
local function setPulse(button)
	if pulsed == button then
		return
	end
	if pulsed then
		local old = pulsed:FindFirstChild("OnboardingPulse", true)
		if old then
			old:Destroy()
		end
	end
	pulsed = button
	if button then
		local holder = button:FindFirstChild("Icon") or button
		local scale = Instance.new("UIScale")
		scale.Name = "OnboardingPulse"
		scale.Parent = holder
		TweenService:Create(
			scale,
			TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.22 }
		):Play()
	end
end

local function rootPart()
	local character = player.Character
	return character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
end

local function retarget()
	local step = view and showing() and byId[view.id]
	local root = rootPart()
	local found = nil
	if step and root then
		if step.tag then
			found = nearest(root.Position, CollectionService:GetTagged(step.tag))
		elseif step.folder then
			local folder = workspace:FindFirstChild(step.folder)
			found = folder and nearest(root.Position, folder:GetChildren())
		end
	end
	target = found
	marker.Adornee = found
	marker.Enabled = found ~= nil
	beam.Enabled = found ~= nil
	local dock = playerGui:FindFirstChild("HudDock")
	local tile = step and step.tile and dock and dock:FindFirstChild(step.tile .. "Button", true)
	setPulse(tile or nil)
end

RunService.RenderStepped:Connect(function()
	if not beam.Enabled then
		return
	end
	local root = rootPart()
	if not root or not target or not target.Parent then
		beam.Enabled = false
		marker.Enabled = false
		return
	end
	from.WorldPosition = root.Position + Vector3.new(0, 1, 0)
	to.WorldPosition = target.Position + Vector3.new(0, target.Size.Y / 2 + 1, 0)
	marker.StudsOffsetWorldSpace = Vector3.new(0, target.Size.Y / 2 + 2.6 + math.sin(os.clock() * 5) * 0.4, 0)
end)

local function onState()
	local raw = player:GetAttribute(Config.ATTRIBUTE)
	local decoded = nil
	if type(raw) == "string" then
		local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok and type(value) == "table" and type(value.id) == "string" and byId[value.id] then
			decoded = value
		end
	end
	view = decoded
	render()
	enforce()
	retarget()
end

-- a step paid: tick it, pop, a sound; the coins fly on their own when the balance moves
Remotes.event(Config.REMOTE_STEP).OnClientEvent:Connect(function(id, coins, last)
	local step = type(id) == "string" and byId[id]
	if not step or type(coins) ~= "number" then
		return
	end
	holdUntil = os.clock() + Config.DONE_HOLD
	taskLabel.Text = "✓  " .. textOf(step)
	taskLabel.TextColor3 = Colors.green
	fill.BackgroundColor3 = Colors.green
	fill.Size = UDim2.fromScale(1, 1)
	count.Text = "done"
	reward.Text = coins > 0 and ("+" .. coins) or ""
	enforce()
	UIStyle.pop(strip, 0.88)
	SoundFX.play("pop")
	if gui.Enabled and coins > 0 then
		Effects.FloatText("+" .. coins, Effects.CenterOf(strip) + Vector2.new(0, STRIP.height), Colors.gold, 24)
	end
	if last == true then
		if Config.FINISH_BANNER ~= "" then
			Effects.Banner(Config.FINISH_BANNER, Colors.gold)
		end
		SoundFX.play("fanfare")
		if Config.FINISH_NOTICE ~= "" then
			task.delay(Config.DONE_HOLD + 1, Notice.Show, Config.FINISH_NOTICE)
		end
	end
	task.delay(Config.DONE_HOLD + 0.05, function()
		render()
		enforce()
	end)
end)

-- a step that watches a window: say when it opens (the server ignores what no step needs)
local openWindows = {}
UIManager.panelsChanged:Connect(function()
	for _, step in Config.STEPS do
		for _, key in step.kinds or {} do
			local open = Chain.watchesWindow(key) and UIManager.isOpen(key)
			if open and not openWindows[key] and view then
				guideRemote:FireServer("Opened", key)
			end
			openWindows[key] = open
		end
	end
	enforce()
	retarget()
end)

player:GetAttributeChangedSignal(Config.ATTRIBUTE):Connect(onState)
for _, name in Config.HIDE_ATTRIBUTES do
	player:GetAttributeChangedSignal(name):Connect(function()
		enforce()
		retarget()
	end)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
-- the step names the controls of the device in hand
Gamepad.changed:Connect(render)

onState()
-- targets move, get collected and stream in: look again a few times a second
while true do
	task.wait(0.4)
	if view or pulsed or beam.Enabled then
		if gui.Enabled then
			layout()
		end
		retarget()
	end
end
