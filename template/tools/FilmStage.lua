--!strict
-- The client half of the film rig (Studio only; guide: the hub's tools/video). A scene is a list of shots, each
-- a function of its own time alone: the same moment always gives the same picture, so a shot can be filmed
-- slowly, stopped, or filmed again. For a portrait scene the camera is rolled a quarter turn, so a landscape
-- window films a portrait picture. A row of black and white cells on the top edge carries the shot and the time
-- of every frame, for tools/video/videokit.py to read.
--   local stage = require(game.ReplicatedStorage.FilmKit.FilmStage)
--   stage.open(); stage.hold(2, 0.4); stage.play({ 1, 2 }, 0.5); stage.close()
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local rad, sin, cos, pi = math.rad, math.sin, math.cos, math.pi

local STEP = "FilmStage"
-- time ticks a second in the frame code, and its cells (videokit.py has the same)
local TICKS = 120
local CELLS = 20
local CUT = Color3.fromRGB(255, 0, 255)
local ENDS = Color3.fromRGB(0, 255, 255)
local AWAY = CFrame.new(0, -3000, 0)

local Stage = {}

-- Timing ---------------------------------------------------------------------------------------------

local Ease = {}
Stage.Ease = Ease
function Ease.ramp(t: number, from: number, to: number): number
	return math.clamp((t - from) / (to - from), 0, 1)
end
function Ease.smooth(t: number, from: number, to: number): number
	local q = Ease.ramp(t, from, to)
	return q * q * (3 - 2 * q)
end
function Ease.out(t: number, from: number, to: number): number
	return 1 - (1 - Ease.ramp(t, from, to)) ^ 3
end
function Ease.into(t: number, from: number, to: number): number
	return Ease.ramp(t, from, to) ^ 3
end
-- overshoots and settles
function Ease.back(t: number, from: number, to: number): number
	local q = Ease.ramp(t, from, to) - 1
	return 1 + 2.7 * q ^ 3 + 1.7 * q ^ 2
end
-- 0 to 1 and back to 0
function Ease.bump(t: number, from: number, to: number): number
	return sin(pi * Ease.ramp(t, from, to))
end
function Ease.shake(t: number, seed: number): Vector3
	return Vector3.new(
		sin(t * 61 + seed) + sin(t * 37 + seed * 2),
		sin(t * 53 + seed * 3) + sin(t * 41 + seed),
		sin(t * 47 + seed * 5)
	) * 0.5
end

-- Actors ---------------------------------------------------------------------------------------------

local Actor = {}
Actor.__index = Actor

local function newActor(model: Model, folder: Instance): any
	local self: any = setmetatable({}, Actor)
	self.model = model
	self.base = model:GetScale()
	self.size = 1
	self.joints = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("Bone") then
			self.joints[item.Name] = self.joints[item.Name] or item
		end
	end
	model.Parent = folder
	return self
end

function Actor.scale(self: any, size: number)
	if math.abs(size - self.size) > 1e-3 then
		self.size = size
		self.model:ScaleTo(self.base * size)
	end
end

-- puts the model's pivot somewhere for this frame; an actor a shot does not place is out of the picture
function Actor.at(self: any, frame: CFrame)
	self.seen = true
	self.model:PivotTo(frame)
end

-- stands it on a point, looking `facing` degrees to the left of -Z
function Actor.stand(self: any, ground: Vector3, facing: number?)
	self:at(CFrame.new(ground) * CFrame.Angles(0, rad(facing or 0), 0))
	local box, size = self.model:GetBoundingBox()
	self.model:PivotTo(self.model:GetPivot() + Vector3.new(0, ground.Y - (box.Position.Y - size.Y / 2), 0))
end

-- poses a Motor6D or Bone by name. Joints keep their last pose, so set every one a shot uses in every frame
function Actor.pose(self: any, joint: string, turn: CFrame)
	local item = self.joints[joint]
	if item then
		item.Transform = turn
	end
end

-- The picture ----------------------------------------------------------------------------------------

local gui: ScreenGui? = nil
local slate: TextLabel? = nil
local cells: { Frame } = {}
local actors: { [string]: any } = {}
local parts: { [string]: BasePart } = {}
local touched: { [string]: boolean } = {}
local folder: Folder? = nil
local undo: { () -> () } = {}
local scene: any = nil
local problem: string? = nil
-- the shot, its time, whether the picture is still settling, and whether the frame code is shown
local now: () -> (number, number, boolean?, boolean?) = function()
	return 1, 0
end

-- what a shot's function is given
local set: any = { Ease = Ease, actors = actors }

function set.ground(x: number, z: number): Vector3
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { folder :: any }
	local hit = Workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -900, 0), params)
	return if hit then hit.Position else Vector3.new(x, 0, z)
end

-- `fov` is the finished picture's height in degrees
function set.camera(eye: Vector3, target: Vector3, fov: number, roll: number?)
	local camera = Workspace.CurrentCamera
	local portrait = scene.portrait ~= false
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = if portrait then math.deg(2 * math.atan(math.tan(rad(fov) / 2) * 9 / 16)) else fov
	camera.CFrame = CFrame.lookAt(eye, target) * CFrame.Angles(0, 0, rad(roll or 0) + (if portrait then pi / 2 else 0))
end

-- a shape ("Block", "Ball", "Cylinder", "Wedge") for this frame only: one that is not asked for again is gone
function set.part(
	key: string,
	shape: string,
	size: Vector3,
	at: CFrame,
	colour: Color3,
	material: Enum.Material?,
	see: number?
): BasePart
	local part: any = parts[key]
	if not part then
		if shape == "Wedge" then
			part = Instance.new("WedgePart")
		else
			local made = Instance.new("Part")
			if shape == "Ball" then
				-- a sphere mesh can be stretched, a Ball part cannot
				local mesh = Instance.new("SpecialMesh")
				mesh.MeshType = Enum.MeshType.Sphere
				mesh.Parent = made
			elseif shape == "Cylinder" then
				made.Shape = Enum.PartType.Cylinder
			end
			part = made
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = folder
		parts[key] = part
	end
	touched[key] = true
	part.Size = size
	part.CFrame = at
	part.Color = colour
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = see or 0
	part.CastShadow = (see or 0) < 0.3
	return part
end

-- a lamp for this frame only: a night scene needs three or four a shot
function set.light(key: string, at: Vector3, colour: Color3, bright: number, range: number)
	local part = set.part(key, "Block", Vector3.one * 0.1, CFrame.new(at), colour, nil, 1)
	local lamp = part:FindFirstChildOfClass("PointLight") or Instance.new("PointLight")
	lamp.Color = colour
	lamp.Brightness = bright
	lamp.Range = math.min(range, 60)
	lamp.Shadows = true
	lamp.Parent = part
end

-- a burst of soft balls that swell and fade, `t` seconds after it went off
function set.puff(key: string, at: Vector3, t: number, size: number, colour: Color3, life: number?, count: number?)
	local long = life or 0.7
	if t < 0 or t > long then
		return
	end
	local q = t / long
	local random = Random.new(#key * 7919 + string.byte(key, -1))
	for number = 1, count or 12 do
		local way = random:NextNumber(0, 2 * pi)
		local far = random:NextNumber(0.35, 1) * size * (1 - (1 - q) ^ 3)
		local big = random:NextNumber(0.35, 0.8) * size * (0.4 + 0.6 * q)
		local up = random:NextNumber(0.1, 0.6) * size * q + big * 0.2
		local place = CFrame.new(at + Vector3.new(cos(way) * far, up, sin(way) * far))
		set.part(key .. number, "Ball", Vector3.one * big, place, colour, nil, 0.15 + 0.85 * q ^ 1.5)
	end
end

local function change(thing: any, name: string, value: any)
	local was = thing[name]
	table.insert(undo, function()
		thing[name] = was
	end)
	thing[name] = value
end

-- a look: { light = { Lighting property }, air = { Atmosphere property } }. Set every frame, since a game's day
-- cycle keeps sending its own hour
local function light(look: any)
	for name, value in look.light or {} do
		(Lighting :: any)[name] = value
	end
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	if air then
		for name, value in look.air or {} do
			(air :: any)[name] = value
		end
	end
end

local function code(shot: number, seconds: number, valid: boolean, shown: boolean)
	local tick = math.floor(seconds * TICKS + 0.5)
	local ones = 0
	local function cell(number: number, on: boolean)
		cells[number].Visible = shown
		cells[number].BackgroundColor3 = if on then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
	end
	-- no white cell, no code: the edit leaves the frames of a picture that is still settling out
	cell(1, valid)
	cell(2, false)
	for bit = 0, 16 do
		local on = bit32.extract(if bit < 5 then shot else tick, if bit < 5 then bit else bit - 5) == 1
		ones += if on then 1 else 0
		cell(3 + bit, on)
	end
	cell(CELLS, ones % 2 == 0)
end

local function draw()
	local shot, seconds, settling, plain = now()
	local plan = scene.shots[shot]
	table.clear(touched)
	for _, actor in actors do
		actor.seen = false
	end
	light(plan.look or scene.look or {})
	plan.update(set, seconds)
	for key, part in parts do
		if not touched[key] then
			part.CFrame = AWAY
		end
	end
	for _, actor in actors do
		if not actor.seen then
			actor.model:PivotTo(AWAY)
		end
	end
	code(shot, seconds, not settling, not plain)
end

function Stage.close()
	RunService:UnbindFromRenderStep(STEP)
	for number = #undo, 1, -1 do
		undo[number]()
	end
	table.clear(undo)
	table.clear(parts)
	table.clear(actors)
	table.clear(cells)
	if folder then
		folder:Destroy()
		folder = nil
	end
	if gui then
		gui:Destroy()
		gui, slate = nil, nil
	end
end

local function openGui(home: Instance)
	local made = Instance.new("ScreenGui")
	made.Name = STEP
	made.DisplayOrder = 10000
	made.ScreenInsets = Enum.ScreenInsets.None
	made.ResetOnSpawn = false
	-- the middle of the top edge, where a crop to 16:9 always keeps it
	for number = 1, CELLS do
		local cell = Instance.new("Frame")
		cell.BorderSizePixel = 0
		cell.AnchorPoint = Vector2.new(0.5, 0)
		cell.Size = UDim2.new(0.03, 1, 0.014, 0)
		cell.Position = UDim2.fromScale(0.5 + (number - (CELLS + 1) / 2) * 0.03, 0)
		cell.Parent = made
		cells[number] = cell
	end
	local cover = Instance.new("TextLabel")
	cover.Name = "Slate"
	cover.Size = UDim2.fromScale(1, 1)
	cover.BorderSizePixel = 0
	cover.TextColor3 = Color3.new(1, 1, 1)
	cover.Font = Enum.Font.GothamBold
	cover.TextSize = 44
	cover.Visible = false
	cover.ZIndex = 10
	cover.Parent = made
	made.Parent = home
	gui, slate = made, cover
end

-- Scene fields: portrait (false = landscape), look, shots = { { seconds, update(set, t), look? } }, and to keep the
-- game out of the picture: hide = { names of Workspace children }, pause = { names of LocalScripts to stop, such
-- as one that moves the camera; they come back with the next Play }
function Stage.open()
	Stage.close()
	local kit = ReplicatedStorage:WaitForChild("FilmKit")
	scene = (require :: any)(kit:WaitForChild("Scene"))
	problem = nil
	local player = Players.LocalPlayer
	local home = player:WaitForChild("PlayerGui")
	local made = Instance.new("Folder")
	made.Name = "FilmSet"
	made.Parent = Workspace
	folder = made
	local cast = kit:WaitForChild("Cast")
	local deadline = os.clock() + 10
	while #cast:GetDescendants() < (cast:GetAttribute("Size") or 0) do
		assert(os.clock() < deadline, "the cast has not arrived: load the scene again")
		task.wait()
	end
	for _, model in cast:GetChildren() do
		if model:IsA("Model") then
			actors[model.Name] = newActor(model:Clone(), made)
		end
	end

	-- everything a look may change is put back by `close`
	local air = Lighting:FindFirstChildOfClass("Atmosphere")
	local looks = { scene.look or {} }
	for _, shot in scene.shots do
		table.insert(looks, shot.look or {})
	end
	local kept: { [string]: boolean } = {}
	for _, look in looks do
		for name in look.light or {} do
			if not kept[name] then
				kept[name] = true
				change(Lighting, name, (Lighting :: any)[name])
			end
		end
		for name in if air then look.air or {} else {} do
			if not kept["air" .. name] then
				kept["air" .. name] = true
				change(air, name, (air :: any)[name])
			end
		end
	end
	local camera = Workspace.CurrentCamera
	change(camera, "CameraType", Enum.CameraType.Scriptable)
	change(camera, "FieldOfView", camera.FieldOfView)
	for _, kind in Enum.CoreGuiType:GetEnumItems() do
		if kind ~= Enum.CoreGuiType.All then
			local on = StarterGui:GetCoreGuiEnabled(kind)
			table.insert(undo, function()
				StarterGui:SetCoreGuiEnabled(kind, on)
			end)
		end
	end
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
	openGui(home)
	for _, name in scene.pause or {} do
		local script = player:WaitForChild("PlayerScripts"):FindFirstChild(name, true)
		if script and script:IsA("LocalScript") then
			script.Enabled = false
		end
	end

	local gone: { [Instance]: Instance } = {}
	local screens: { [LayerCollector]: boolean } = {}
	table.insert(undo, function()
		for thing, parent in gone do
			thing.Parent = parent
		end
		for screen in screens do
			screen.Enabled = true
		end
	end)
	local function remove(thing: Instance?)
		if thing and thing.Parent then
			gone[thing] = thing.Parent
			thing.Parent = nil
		end
	end
	-- frame by frame, because a game's own screens and characters come and go
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Last.Value + 10, function()
		for _, screen in home:GetChildren() do
			if screen:IsA("LayerCollector") and screen ~= gui and screen.Enabled then
				screens[screen] = true
				screen.Enabled = false
			end
		end
		for _, name in scene.hide or {} do
			remove(Workspace:FindFirstChild(name))
		end
		-- nobody's character, and above all nobody's name, may walk through a video
		for _, other in Players:GetPlayers() do
			remove(other.Character)
		end
		local ok, message = (pcall :: any)(draw)
		if not ok and not problem then
			problem = tostring(message)
			warn("[FilmStage] " .. tostring(message))
		end
	end)
end

-- the first error a shot raised since `open`, or nil
function Stage.problem(): string?
	return problem
end

-- keeps one moment on screen, for looking at it
function Stage.hold(shot: number, seconds: number)
	now = function()
		return shot, seconds
	end
end

-- Plays shots one after the other at `speed`, each after `settle` seconds on its first moment (light, shadows and
-- far ground take a while after a jump); returns how long it will take. For a recorder that films without sound
-- and may drop frames, such as the MCP's video_capture: the code on every frame says where it belongs.
function Stage.play(shots: { number }, speed: number, settle: number?): number
	local rest = settle or 2.5
	local began = os.clock()
	local total = 0
	for _, shot in shots do
		total += rest + scene.shots[shot].seconds / speed
	end
	now = function(): (number, number, boolean?)
		local at = os.clock() - began
		for _, shot in shots do
			local long = scene.shots[shot].seconds / speed
			if at < rest + long then
				return shot, math.max(at - rest, 0) * speed, at < rest
			end
			at -= rest + long
		end
		local last = shots[#shots]
		return last, scene.shots[last].seconds, true
	end
	return total
end

-- Plays shots at full speed for a screen recorder, with sound: a count down, a cyan screen at both ends and a
-- magenta one between shots, which tools/video/make_trailer.py cuts on. Yields until it is done.
function Stage.record(shots: { number }, countdown: number?, settle: number?)
	local cover = slate :: TextLabel
	local rest = settle or 2.5
	cover.Visible = true
	for left = countdown or 8, 1, -1 do
		cover.BackgroundColor3 = Color3.fromRGB(20, 24, 28)
		cover.Text = `START RECORDING NOW\n\nfilming in {left}`
		task.wait(1)
	end
	cover.Text = ""
	cover.BackgroundColor3 = ENDS
	task.wait(1)
	for _, shot in shots do
		cover.BackgroundColor3 = CUT
		cover.Visible = true
		now = function()
			return shot, 0, true, true
		end
		task.wait(rest)
		local began = os.clock()
		local long = scene.shots[shot].seconds
		now = function()
			return shot, math.min(os.clock() - began, long), false, true
		end
		cover.Visible = false
		task.wait(long)
		cover.Visible = true
	end
	cover.BackgroundColor3 = ENDS
	task.wait(1)
	cover.BackgroundColor3 = Color3.fromRGB(20, 24, 28)
	cover.Text = "DONE\n\nstop recording"
end

return Stage
