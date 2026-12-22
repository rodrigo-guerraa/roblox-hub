--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PickupConfig = require(ReplicatedStorage:WaitForChild("PickupConfig"))
local PickupGrid = require(ReplicatedStorage:WaitForChild("PickupGrid"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

local soundScript = script.Parent:FindFirstChild("SoundFX")
local SoundFX: any = if soundScript and soundScript:IsA("ModuleScript") then require(soundScript) else nil
local effectsScript = script.Parent:FindFirstChild("Effects")
local Effects: any = if effectsScript and effectsScript:IsA("ModuleScript") then require(effectsScript) else nil

type ClientItem = {
	id: number,
	x: number,
	y: number,
	z: number,
	kind: number,
	part: BasePart?,
	phase: number,
	got: boolean,
	vx: number?,
	vy: number?,
	vz: number?,
	capturedUntil: number?,
	absorbed: boolean?,
}

type Pop = {
	part: BasePart,
	kind: number,
	x: number,
	y: number,
	z: number,
	started: number,
}

local player = Players.LocalPlayer
local remote = Remotes.event(PickupConfig.REMOTE_NAME)
local draw = PickupConfig.DRAW
local magnet = PickupConfig.MAGNET

local STREAK_SECONDS = 1.5
local STREAK_STEP = 0.05
local STREAK_MOST = 8
local SYNC_RETRY = 4

local folder = Instance.new("Folder")
folder.Name = "WorldPickups"
folder.Parent = workspace

local items: { [number]: ClientItem } = {}
local grid = PickupGrid.new(PickupConfig.CELL)
local drawn: { [number]: ClientItem } = {}
local pools: { [number]: { BasePart } } = {}
local popping: { Pop } = {}
local synced = false
local streak, lastGot = 0, 0
local near: { number } = {}
local magnetScratch: { number } = {}
local inMagnet: { [number]: boolean } = {}
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}
local prevCharacter: Model? = nil
local prevFeet: Vector3? = nil

local function build(index: number): BasePart
	local kind = PickupConfig.KINDS[index]
	local part = Instance.new("Part")
	part.Name = kind.id
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = kind.color
	part.Transparency = kind.transparency
	part.Size = Vector3.one * kind.size
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	if kind.light then
		local light = Instance.new("PointLight")
		light.Color = kind.color
		light.Range = kind.light.range
		light.Brightness = kind.light.brightness
		light.Shadows = false
		light.Parent = part
	end
	if kind.sparkle then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(kind.color)
		emitter.LightEmission = 0.8
		emitter.Rate = 3
		emitter.Lifetime = NumberRange.new(0.6, 1)
		emitter.Speed = NumberRange.new(1, 2.5)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Size = NumberSequence.new(0.45, 0)
		emitter.Parent = part
	end
	return part
end

local function acquire(item: ClientItem)
	local pool = pools[item.kind]
	local part = pool and table.remove(pool) or build(item.kind)
	local kind = PickupConfig.KINDS[item.kind]
	part.Size = Vector3.one * kind.size
	part.Transparency = kind.transparency
	part.CFrame = CFrame.new(item.x, item.y, item.z)
	part.Parent = folder
	item.part = part
	drawn[item.id] = item
end

local function park(index: number, part: BasePart)
	part.Parent = nil
	local pool = pools[index]
	if not pool then
		pool = {}
		pools[index] = pool
	end
	table.insert(pool, part)
end

local function release(item: ClientItem)
	local part = item.part
	item.part = nil
	item.vx, item.vy, item.vz = nil, nil, nil
	item.capturedUntil = nil
	item.absorbed = nil
	drawn[item.id] = nil
	if part then
		park(item.kind, part)
	end
end

local function pop(item: ClientItem)
	local part = item.part
	item.part = nil
	drawn[item.id] = nil
	if not part then
		return
	end
	if item.absorbed then
		park(item.kind, part)
		return
	end
	if part.Parent ~= folder then
		part.Parent = folder
	end
	table.insert(popping, {
		part = part,
		kind = item.kind,
		x = item.vx or item.x,
		y = item.vy or item.y,
		z = item.vz or item.z,
		started = os.clock(),
	})
end

local function forget(id: number)
	local item = items[id]
	if not item then
		return
	end
	items[id] = nil
	PickupGrid.remove(grid, id)
	if item.got then
		pop(item)
	else
		release(item)
	end
end

local function learn(row: PickupConfig.Item)
	if not PickupConfig.KINDS[row.kind] then
		return
	end
	forget(row.id)
	items[row.id] = {
		id = row.id,
		x = row.x,
		y = row.y,
		z = row.z,
		kind = row.kind,
		part = nil,
		phase = (row.x * 0.37 + row.z * 0.53) % (math.pi * 2),
		got = false,
	}
	PickupGrid.insert(grid, row.id, row.x, row.z)
end

local function celebrate(ids: { number })
	local best: ClientItem? = nil
	for _, id in ids do
		local item = items[id]
		if item then
			item.got = true
			if not best or item.kind > best.kind then
				best = item
			end
		end
	end
	if not best then
		return
	end
	local now = os.clock()
	streak = if now - lastGot <= STREAK_SECONDS then math.min(streak + 1, STREAK_MOST) else 0
	lastGot = now
	local kind = PickupConfig.KINDS[best.kind]
	local pitch = kind.pitch * (1 + streak * STREAK_STEP)
	if SoundFX and SoundFX.Sounds and SoundFX.Sounds.pop then
		SoundFX.play("pop", { gap = 0.07, pitch = pitch, volume = 0.35 + 0.08 * best.kind })
	end
	if kind.light then
		if Effects and Effects.Burst then
			Effects.Burst(Vector3.new(best.vx or best.x, best.vy or best.y, best.vz or best.z), kind.color, 14)
		end
		if SoundFX and SoundFX.Sounds and SoundFX.Sounds.pop then
			task.delay(0.09, SoundFX.play, "pop", { gap = 0, pitch = pitch * 1.5, volume = 0.6 })
		end
	end
end

remote.OnClientEvent:Connect(function(what: any, first: any, second: any)
	if what == "Snapshot" then
		for id in items do
			forget(id)
		end
		for _, row in PickupConfig.unpack(first) do
			learn(row)
		end
		synced = true
	elseif not synced then
		return
	elseif what == "Got" then
		celebrate(PickupConfig.unpackIds(first))
	elseif what == "Diff" then
		for _, id in PickupConfig.unpackIds(first) do
			forget(id)
		end
		for _, row in PickupConfig.unpack(second) do
			learn(row)
		end
	end
end)

task.spawn(function()
	while not synced do
		remote:FireServer()
		task.wait(SYNC_RETRY)
	end
end)

local function focus(): Vector3
	local character = player.Character
	local root = character and character.PrimaryPart
	if root then
		return root.Position
	end
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function stepTowards(
	px: number,
	py: number,
	pz: number,
	gx: number,
	gy: number,
	gz: number,
	step: number
): (number, number, number, number)
	local dx, dy, dz = gx - px, gy - py, gz - pz
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist <= step or dist <= 1e-6 then
		return gx, gy, gz, 0
	end
	local inv = step / dist
	return px + dx * inv, py + dy * inv, pz + dz * inv, dist - step
end

local elapsed = 0
local frame = 0
RunService.RenderStepped:Connect(function(dt)
	elapsed += dt
	if elapsed >= draw.every then
		elapsed = 0
		local at = focus()
		local far = (draw.radius + draw.slack) ^ 2
		for _, item in drawn do
			local dx, dz = item.x - at.X, item.z - at.Z
			if dx * dx + dz * dz > far then
				release(item)
			end
		end
		for _, id in PickupGrid.near(grid, at.X, at.Z, draw.radius, near) do
			local item = items[id]
			if item and not item.part then
				acquire(item)
			end
		end
	end

	local character = player.Character
	local root = character and character.PrimaryPart
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local alive = character ~= nil
		and root ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and not character:GetAttribute("Dead")
	local feet, sweepFrom, bodyTarget = Vector3.zero, Vector3.zero, nil :: Vector3?
	local pickupRadius, magnetRadius, bodySpeed = 0, 0, 0
	if alive and character and root and humanoid then
		feet = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
		bodyTarget = root.Position
		local reach = character:GetAttribute(PickupConfig.REACH_ATTRIBUTE)
		pickupRadius = PickupConfig.pickupRadius(reach)
		magnetRadius = PickupConfig.magnetRadius(reach)
		if prevCharacter == character and prevFeet and (feet - prevFeet).Magnitude <= PickupConfig.PICKUP.maxStep then
			sweepFrom = prevFeet
			bodySpeed = if dt > 0 then (feet - prevFeet).Magnitude / dt else 0
		else
			sweepFrom = feet
			bodySpeed = root.AssemblyLinearVelocity.Magnitude
		end
		prevCharacter = character
		prevFeet = feet
	else
		prevCharacter = nil
		prevFeet = nil
	end

	table.clear(inMagnet)
	local now = os.clock()
	if alive then
		PickupGrid.nearSegment(grid, sweepFrom.X, sweepFrom.Z, feet.X, feet.Z, magnetRadius, magnetScratch)
		for _, id in magnetScratch do
			local item = items[id]
			if item and item.part then
				if
					PickupConfig.inSegment(
						sweepFrom.X,
						sweepFrom.Y,
						sweepFrom.Z,
						feet.X,
						feet.Y,
						feet.Z,
						item.x,
						item.y,
						item.z,
						pickupRadius
					)
				then
					item.capturedUntil = now + magnet.holdSeconds
					inMagnet[id] = true
				elseif
					PickupConfig.inSegment(
						sweepFrom.X,
						sweepFrom.Y,
						sweepFrom.Z,
						feet.X,
						feet.Y,
						feet.Z,
						item.x,
						item.y,
						item.z,
						magnetRadius
					)
				then
					inMagnet[id] = true
				end
			end
		end
	end

	frame += 1
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	local look = if camera then camera.CFrame.LookVector else Vector3.zAxis

	table.clear(moveParts)
	table.clear(moveFrames)
	local turn = now * draw.bobSpeed
	for _, item in drawn do
		local part = item.part
		if not part then
			continue
		end
		local kind = PickupConfig.KINDS[item.kind]
		local homeY = item.y + math.sin(turn + item.phase) * draw.bob
		if alive and bodyTarget and item.capturedUntil and now < item.capturedUntil then
			local px, py, pz = item.vx or item.x, item.vy or homeY, item.vz or item.z
			local step = math.max(magnet.pullSpeed, bodySpeed * magnet.speedFactor + 28) * dt
			local nx, ny, nz, left = stepTowards(px, py, pz, bodyTarget.X, bodyTarget.Y, bodyTarget.Z, step)
			item.vx, item.vy, item.vz = nx, ny, nz
			if left <= magnet.absorbRadius then
				item.absorbed = true
				part.Parent = nil
			else
				item.absorbed = false
				if part.Parent ~= folder then
					part.Parent = folder
				end
				part.Size = Vector3.one * (kind.size * math.clamp(left / 3, 0.45, 1))
				part.Transparency = kind.transparency
				table.insert(moveParts, part)
				table.insert(moveFrames, CFrame.new(nx, ny, nz))
			end
		elseif alive and bodyTarget and inMagnet[item.id] then
			item.capturedUntil = nil
			item.absorbed = false
			if part.Parent ~= folder then
				part.Parent = folder
			end
			part.Size = Vector3.one * kind.size
			part.Transparency = kind.transparency
			local distSq = PickupConfig.segmentFlatDistSq(sweepFrom.X, sweepFrom.Z, feet.X, feet.Z, item.x, item.z)
			local leanFrac = PickupConfig.magnetLean(math.sqrt(distSq), pickupRadius, magnetRadius)
			local gx = item.x + (bodyTarget.X - item.x) * leanFrac
			local gy = homeY + (bodyTarget.Y - homeY) * leanFrac
			local gz = item.z + (bodyTarget.Z - item.z) * leanFrac
			local step = math.max(magnet.pullSpeed * 0.75, bodySpeed * 1.1 + 16) * dt
			local nx, ny, nz = stepTowards(item.vx or item.x, item.vy or homeY, item.vz or item.z, gx, gy, gz, step)
			item.vx, item.vy, item.vz = nx, ny, nz
			table.insert(moveParts, part)
			table.insert(moveFrames, CFrame.new(nx, ny, nz))
		elseif item.vx ~= nil then
			item.capturedUntil = nil
			item.absorbed = false
			if part.Parent ~= folder then
				part.Parent = folder
			end
			part.Size = Vector3.one * kind.size
			part.Transparency = kind.transparency
			local step = magnet.returnSpeed * dt
			local nx, ny, nz, left =
				stepTowards(item.vx, item.vy :: number, item.vz :: number, item.x, homeY, item.z, step)
			if left <= 0.05 then
				item.vx, item.vy, item.vz = nil, nil, nil
				table.insert(moveParts, part)
				table.insert(moveFrames, CFrame.new(item.x, homeY, item.z))
			else
				item.vx, item.vy, item.vz = nx, ny, nz
				table.insert(moveParts, part)
				table.insert(moveFrames, CFrame.new(nx, ny, nz))
			end
		else
			local dx, dy, dz = item.x - eye.X, item.y - eye.Y, item.z - eye.Z
			local every = PickupConfig.idleEvery(dx, dy, dz, dx * look.X + dy * look.Y + dz * look.Z)
			-- the id spreads the waiting items over the frames
			if (item.id + frame) % every == 0 then
				table.insert(moveParts, part)
				table.insert(moveFrames, CFrame.new(item.x, homeY, item.z))
			end
		end
	end

	for index = #popping, 1, -1 do
		local entry = popping[index]
		local alpha = math.clamp((now - entry.started) / magnet.popSeconds, 0, 1)
		if alpha >= 1 then
			table.remove(popping, index)
			park(entry.kind, entry.part)
		else
			local kind = PickupConfig.KINDS[entry.kind]
			local eased = alpha * alpha
			local gx, gy, gz
			if bodyTarget then
				gx, gy, gz = bodyTarget.X, bodyTarget.Y, bodyTarget.Z
			else
				gx, gy, gz = entry.x, entry.y + 1.2, entry.z
			end
			local px = entry.x + (gx - entry.x) * eased
			local py = entry.y + (gy - entry.y) * eased
			local pz = entry.z + (gz - entry.z) * eased
			local scale = if bodyTarget then (1 - 0.75 * eased) else (1 + 1.2 * alpha)
			entry.part.Size = Vector3.one * (kind.size * scale)
			entry.part.Transparency = kind.transparency + (1 - kind.transparency) * alpha
			table.insert(moveParts, entry.part)
			table.insert(moveFrames, CFrame.new(px, py, pz))
		end
	end

	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
