--!strict
-- Wind in the grass, a flock crossing the sky by day, falling leaves, blown sand and fireflies at night.
-- Drawn round this client's own camera and sized by how far back it sits, so it reads the same zoomed in or out.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WorldLifeConfig = require(ReplicatedStorage:WaitForChild("WorldLifeConfig"))
local UIStyle = require(script.Parent:WaitForChild("UIStyle"))

local LEAF_COLORS = {
	Color3.fromRGB(116, 138, 62),
	Color3.fromRGB(150, 128, 58),
	Color3.fromRGB(142, 88, 48),
	Color3.fromRGB(92, 118, 58),
}
local LEAF = Vector3.new(0.5, 0.05, 0.24)
-- a leaf grows with the view only this far: past it, it is a plate
local LEAF_MOST = 2
-- how much of the view's reach the leaves fall in: spread wider, few are ever on screen
local LEAF_REACH = 0.6
local SAND = Color3.fromRGB(222, 190, 136)
local GLOW = Color3.fromRGB(206, 255, 128)
local BIRD = Color3.fromRGB(58, 50, 46)
-- where parts wait when there is nothing to draw
local AWAY = CFrame.new(0, -2000, 0)
-- a camera this far (studs) from its subject is what the sizes are made for
local NEAR_VIEW = 18

local folder = Instance.new("Folder")
folder.Name = "WorldLife"
folder.Parent = workspace

local random = Random.new()

local function ghost(class: string, size: Vector3, color: Color3): BasePart
	local part = Instance.new(class) :: BasePart
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Size = size
	part.Color = color
	part.CFrame = AWAY
	part.Parent = folder
	return part
end

-- the emitters: a wide unseen box kept round the camera's subject
local function cloud(height: number): (BasePart, ParticleEmitter)
	local box = ghost("Part", Vector3.new(80, height, 80), Color3.new(1, 1, 1))
	box.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.Rate = 0
	emitter.Parent = box
	return box, emitter
end

local sandBox, sand = cloud(7)
sand.Texture = "rbxasset://textures/particles/smoke_main.dds"
sand.Color = ColorSequence.new(SAND)
sand.LightEmission = 0
sand.LightInfluence = 0.8
sand.Lifetime = NumberRange.new(2.5, 4)
sand.Speed = NumberRange.new(0, 0)
sand.Rotation = NumberRange.new(0, 360)
sand.RotSpeed = NumberRange.new(-25, 25)
sand.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.3, 0.72),
	NumberSequenceKeypoint.new(0.7, 0.78),
	NumberSequenceKeypoint.new(1, 1),
})

local fireflyBox, fireflies = cloud(9)
fireflies.Texture = "rbxasset://textures/particles/sparkles_main.dds"
fireflies.Color = ColorSequence.new(GLOW)
fireflies.LightEmission = 1
fireflies.LightInfluence = 0
fireflies.Brightness = 3
fireflies.Lifetime = NumberRange.new(3.5, 6)
fireflies.Speed = NumberRange.new(0.5, 1.6)
fireflies.SpreadAngle = Vector2.new(180, 180)
-- each one glows and dims twice while it drifts
fireflies.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.2, 0),
	NumberSequenceKeypoint.new(0.45, 0.9),
	NumberSequenceKeypoint.new(0.7, 0),
	NumberSequenceKeypoint.new(1, 1),
})

local moved: { BasePart } = {}
local frames: { CFrame } = {}
local function place(part: BasePart, frame: CFrame)
	table.insert(moved, part)
	table.insert(frames, frame)
end

-- Leaves --------------------------------------------------------------------------------------------

type Leaf = {
	part: BasePart,
	live: boolean,
	position: Vector3,
	floor: number,
	fall: number,
	offset: number,
	size: number,
	due: number,
}

local landParams = RaycastParams.new()
landParams.FilterType = Enum.RaycastFilterType.Include
landParams.FilterDescendantsInstances = { workspace.Terrain }

local leaves: { Leaf } = {}
for index = 1, WorldLifeConfig.LEAVES do
	local part = ghost("Part", LEAF, LEAF_COLORS[index % #LEAF_COLORS + 1])
	-- a flat oval, not a plank
	local oval = Instance.new("SpecialMesh")
	oval.MeshType = Enum.MeshType.Sphere
	oval.Parent = part
	table.insert(leaves, {
		part = part,
		live = false,
		position = Vector3.zero,
		floor = 0,
		fall = 2,
		offset = random:NextNumber(0, 20),
		size = 0,
		due = random:NextNumber(0, 6),
	})
end

local function dropLeaf(leaf: Leaf, middle: Vector3, reach: number, scale: number)
	local angle, out = random:NextNumber(0, 2 * math.pi), reach * math.sqrt(random:NextNumber())
	local x, z = middle.X + math.cos(angle) * out, middle.Z + math.sin(angle) * out
	local hit = workspace:Raycast(Vector3.new(x, middle.Y + 40, z), Vector3.new(0, -120, 0), landParams)
	if not hit then
		return
	end
	leaf.floor = hit.Position.Y
	leaf.position = hit.Position + Vector3.new(0, random:NextNumber(10, 22) * math.max(scale, 1), 0)
	leaf.fall = random:NextNumber(1.6, 2.8) * scale
	local size = math.min(scale, LEAF_MOST)
	if math.abs(leaf.size - size) > 0.2 then
		leaf.size = size
		leaf.part.Size = LEAF * size
	end
	leaf.live = true
end

local function stepLeaves(
	dt: number,
	clock: number,
	middle: Vector3,
	reach: number,
	scale: number,
	count: number,
	wind: Vector3
)
	for index, leaf in leaves do
		if not leaf.live then
			leaf.due -= dt
			if index <= count and leaf.due <= 0 then
				dropLeaf(leaf, middle, reach, scale)
				leaf.due = random:NextNumber(0.5, 4)
			end
			continue
		end
		local t = clock + leaf.offset
		-- it slides from side to side as it comes down, and slows at the end of each slide
		local slide = math.sin(t * 2.1)
		leaf.position += (wind * 0.35 + Vector3.new(math.cos(t * 0.7), 0, math.sin(t * 0.7)) * slide * 2.4 * scale) * dt - Vector3.new(
			0,
			leaf.fall * (1.25 - 0.7 * math.abs(slide)) * dt,
			0
		)
		if leaf.position.Y < leaf.floor or (leaf.position - middle).Magnitude > reach * 1.6 then
			leaf.live = false
			place(leaf.part, AWAY)
		else
			place(leaf.part, CFrame.new(leaf.position) * CFrame.Angles(slide * 0.8, t * 1.3, math.cos(t * 2.1) * 0.6))
		end
	end
end

-- The flock -----------------------------------------------------------------------------------------

type Bird = { body: BasePart, left: BasePart, right: BasePart, place: Vector3, offset: number }

local FLOCK = WorldLifeConfig.FLOCK
local HALF = FLOCK.span / 2
local birds: { Bird } = {}
for index = 1, FLOCK.birds do
	-- a V: the leader, then pairs further back and wider
	local rank = index // 2
	local side = if index % 2 == 0 then 1 else -1
	table.insert(birds, {
		body = ghost("Part", Vector3.new(0.7, 0.6, 3.4), BIRD),
		left = ghost("WedgePart", Vector3.new(0.12, 1.9, HALF), BIRD),
		right = ghost("WedgePart", Vector3.new(0.12, 1.9, HALF), BIRD),
		place = Vector3.new(rank * side * 9 + random:NextNumber(-1.5, 1.5), random:NextNumber(-2, 2), rank * 8),
		offset = random:NextNumber(0, 3),
	})
end

local flock: CFrame? = nil
local flown = 0
local restUntil = os.clock() + 4

local function startFlock(middle: Vector3)
	local heading = random:NextNumber(0, 2 * math.pi)
	local forward = Vector3.new(math.sin(heading), 0, math.cos(heading))
	local aside = Vector3.new(forward.Z, 0, -forward.X) * random:NextNumber(-90, 90)
	local height = random:NextNumber(FLOCK.above.Min, FLOCK.above.Max)
	local start = middle + aside - forward * FLOCK.from + Vector3.new(0, height, 0)
	flock = CFrame.lookAt(start, start + forward)
	flown = 0
end

-- a wedge laid flat is a wing: its tall end at the body, its point at the tip, swept back
local function wing(body: CFrame, side: number, lift: number): CFrame
	return body
		* CFrame.new(side * 0.3, 0.2, -0.3)
		* CFrame.Angles(0, 0, side * lift)
		* CFrame.new(side * HALF / 2, 0, 0)
		* CFrame.Angles(0, -side * math.pi / 2, 0)
		* CFrame.Angles(0, 0, side * math.pi / 2)
end

local function stepFlock(dt: number, clock: number, middle: Vector3, day: boolean)
	local lead = flock
	if not lead then
		if day and clock >= restUntil then
			startFlock(middle)
		end
		return
	end
	flown += FLOCK.speed * dt
	if flown > FLOCK.from * 2 then
		flock = nil
		restUntil = clock + random:NextNumber(FLOCK.rest.Min, FLOCK.rest.Max)
		for _, bird in birds do
			place(bird.body, AWAY)
			place(bird.left, AWAY)
			place(bird.right, AWAY)
		end
		return
	end
	lead *= CFrame.new(0, 0, -FLOCK.speed * dt)
	flock = lead
	for _, bird in birds do
		local t = clock + bird.offset
		-- a few beats, then a glide on level wings
		local beating = math.clamp(math.sin(t * 0.8) * 3 + 1.2, 0, 1)
		local lift = 0.12 + math.sin(t * 6.5) * 0.55 * beating
		local body = lead
			* CFrame.new(bird.place + Vector3.new(0, math.sin(t * 0.9) * 1.2 - math.sin(t * 6.5) * 0.2 * beating, 0))
		place(bird.body, body)
		place(bird.left, wing(body, -1, lift))
		place(bird.right, wing(body, 1, lift))
	end
end

-- Every frame ---------------------------------------------------------------------------------------

local air = WorldLifeConfig.air(nil, 1)
local lastLook = -1
local day = 1

RunService.RenderStepped:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local clock = os.clock()
	local middle = camera.Focus.Position
	local back = (camera.CFrame.Position - middle).Magnitude
	local scale = math.clamp(back / NEAR_VIEW, 0.7, 4)
	local reach = math.clamp(back * 2.2, 36, 130)
	local share = if UIStyle.isPhone() then WorldLifeConfig.PHONE else 1

	if clock - lastLook > 0.25 then
		lastLook = clock
		day = WorldLifeConfig.daylight(Lighting.ClockTime, WorldLifeConfig.SUNRISE, WorldLifeConfig.SUNSET)
		air = WorldLifeConfig.air(WorldLifeConfig.areaAt(middle), day)
		workspace.GlobalWind = WorldLifeConfig.WIND.direction * WorldLifeConfig.windAt(clock)

		sand.Rate = WorldLifeConfig.SAND_RATE * air.sand * share
		sand.Size = NumberSequence.new(4 * scale, 8 * scale)
		sand.Acceleration = workspace.GlobalWind * 0.5
		sandBox.Size = Vector3.new(reach * 2, 5 * scale, reach * 2)
		sandBox.CFrame = CFrame.new(middle - workspace.GlobalWind * 1.5)
		fireflies.Rate = WorldLifeConfig.FIREFLY_RATE * air.fireflies * share
		fireflies.Size = NumberSequence.new(0.4 * scale)
		fireflyBox.Size = Vector3.new(reach * 1.4, 6 * scale, reach * 1.4)
		fireflyBox.CFrame = CFrame.new(middle + Vector3.new(0, 2 * scale, 0))
	end

	stepLeaves(
		dt,
		clock,
		middle,
		reach * LEAF_REACH,
		scale,
		math.floor(#leaves * air.leaves * share + 0.5),
		workspace.GlobalWind
	)
	stepFlock(dt, clock, middle, day > 0.4)
	if #moved > 0 then
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moved)
		table.clear(frames)
	end
end)
