--!strict
-- Studio-only walk driver (template tool, ServerStorage.Tools). It walks the local character without
-- key presses: keys held through the MCP are dropped whenever Studio loses focus, and Humanoid:Move
-- called from execute_luau is overwritten by the control script every frame. Here Move runs in a
-- render step just after the control script. From the Studio MCP during Play:
--   Server:  return game.ServerStorage.DevCommand:Invoke("Park", nil, "WalkTest")
--   Client:  return require(game.ReplicatedStorage.WalkTest).walk(Vector3.new(0, 0, -1), 3)
--   Client:  return require(game.ReplicatedStorage.WalkTest).to(Vector3.new(40, 0, 0), 10)
--   Client:  return require(game.ReplicatedStorage.WalkTest).jump()
-- Each call yields until the move is over and returns one line of numbers. Movement breaks most often
-- at a run: put the character in the game's run state before walking when the game has one.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BIND = "WalkTestMove"
local STUCK_SPEED = 0.5
local STUCK_SECONDS = 0.7

local WalkTest = {}

local moveDir = Vector3.zero
local jumpFrames = 0

local function parts(): (Humanoid?, BasePart?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and (character.PrimaryPart or character:FindFirstChild("HumanoidRootPart"))
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

local function bind()
	RunService:UnbindFromRenderStep(BIND)
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Input.Value + 1, function()
		local humanoid = parts()
		if not humanoid then
			return
		end
		humanoid:Move(moveDir, false)
		if jumpFrames > 0 then
			jumpFrames -= 1
			humanoid.Jump = true
		end
	end)
end

local function unbind()
	moveDir = Vector3.zero
	jumpFrames = 0
	RunService:UnbindFromRenderStep(BIND)
	local humanoid = parts()
	if humanoid then
		humanoid:Move(Vector3.zero, false)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- drives until `seconds` pass, `steer` returns nil (arrived) or the character stands still for
-- STUCK_SECONDS after the first second; returns a report line
local function drive(seconds: number, steer: (root: BasePart) -> Vector3?): string
	local humanoid, root = parts()
	if not humanoid or not root then
		return "no character"
	end
	local start = root.Position
	local started = os.clock()
	local top, still, stuck, arrived = 0, 0, false, false
	bind()
	local ok, problem = pcall(function()
		while os.clock() - started < seconds do
			local dir = steer(root)
			if not dir then
				arrived = true
				break
			end
			moveDir = dir
			local dt = RunService.RenderStepped:Wait()
			local speed = flat(root.AssemblyLinearVelocity).Magnitude
			top = math.max(top, speed)
			if os.clock() - started > 1 and speed < STUCK_SPEED then
				still += dt
				if still > STUCK_SECONDS then
					stuck = true
					break
				end
			else
				still = 0
			end
		end
	end)
	unbind()
	if not ok then
		return "error: " .. tostring(problem)
	end
	local elapsed = os.clock() - started
	local moved = flat(root.Position - start).Magnitude
	return string.format(
		"%s after %.1f s: moved %.1f studs (avg %.1f, top %.1f studs/s, WalkSpeed %.1f), rose %.1f, at %s",
		if arrived then "arrived" elseif stuck then "STUCK" else "walked",
		elapsed,
		moved,
		moved / math.max(elapsed, 1e-3),
		top,
		humanoid.WalkSpeed,
		root.Position.Y - start.Y,
		tostring(Vector3.new(math.round(root.Position.X), math.round(root.Position.Y), math.round(root.Position.Z)))
	)
end

-- walks a world direction (y ignored) for `seconds` from where the character stands
function WalkTest.walk(direction: Vector3, seconds: number?): string
	local dir = flat(direction)
	if dir.Magnitude < 1e-3 then
		return "no direction"
	end
	dir = dir.Unit
	return drive(seconds or 3, function()
		return dir
	end)
end

-- walks toward a world point until within `within` studs (flat), or `seconds` pass
function WalkTest.to(target: Vector3, seconds: number?, within: number?): string
	local near = within or 2
	return drive(seconds or 10, function(root)
		local offset = flat(target - root.Position)
		return if offset.Magnitude <= near then nil else offset.Unit
	end)
end

-- one jump from where the character stands: the peak height and the time in the air
function WalkTest.jump(): string
	local humanoid, root = parts()
	if not humanoid or not root then
		return "no character"
	end
	local y0 = root.Position.Y
	local peak, left, landed = 0, nil :: number?, nil :: number?
	local started = os.clock()
	jumpFrames = 2
	bind()
	while os.clock() - started < 3 do
		RunService.RenderStepped:Wait()
		local rise = root.Position.Y - y0
		peak = math.max(peak, rise)
		if not left and rise > 0.2 then
			left = os.clock()
		elseif left and not landed and rise < 0.2 and humanoid.FloorMaterial ~= Enum.Material.Air then
			landed = os.clock()
			break
		end
	end
	unbind()
	if not left then
		return "did not leave the ground (JumpPower or JumpHeight 0, or not standing?)"
	end
	return string.format(
		"rose %.2f studs, %.2f s in the air%s",
		peak,
		(landed or os.clock()) - left,
		if landed then "" else " (not landed after 3 s)"
	)
end

return WalkTest
