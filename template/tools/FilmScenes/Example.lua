--!strict
-- A neutral scene for the film rig: a small ball sees a big box, and grows. Copy it for your own.
local Scene = {}

local rgb, v3 = Color3.fromRGB, Vector3.new

local function box(): Model
	local model = Instance.new("Model")
	local part = Instance.new("Part")
	part.Size = v3(6, 6, 6)
	part.Color = rgb(214, 92, 72)
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = model
	model.PrimaryPart = part
	return model
end

-- your own models: { key = "hero", path = "ServerStorage.Models.Hero" }
Scene.cast = { { key = "box", build = box } }

Scene.portrait = true
Scene.look = { light = { ClockTime = 15, Brightness = 3 } }
local EVENING = { light = { ClockTime = 17.6, Brightness = 2 } }

local function ball(set: any, at: Vector3, size: number, squash: number)
	local tall = size * (1 - squash)
	set.part(
		"ball",
		"Ball",
		v3(size + squash, tall, size + squash),
		CFrame.new(at + v3(0, tall / 2, 0)),
		rgb(80, 170, 235)
	)
end

Scene.shots = {
	{
		seconds = 1.5,
		update = function(set: any, t: number)
			local ground = set.ground(0, 0)
			local hop = math.abs(math.sin(t * 6)) * 1.2
			ball(set, ground + v3(-6 + t * 3, hop, 0), 1.5, if hop < 0.2 then 0.3 else 0)
			set.camera(ground + v3(0, 3, -16), ground + v3(0, 1.5, 0), 50)
		end,
	},
	{
		seconds = 1.5,
		update = function(set: any, t: number)
			local ground = set.ground(0, 0)
			set.actors.box:stand(ground + v3(4, 0, 0), t * 20)
			ball(set, ground + v3(-3, 0, 0), 1.5, 0)
			set.camera(ground + v3(-2, 4, -22 + t), ground + v3(0, 3, 0), 50)
		end,
	},
	{
		seconds = 2,
		look = EVENING,
		update = function(set: any, t: number)
			local ground = set.ground(0, 0)
			local size = 1.5 + 12 * set.Ease.back(t, 0.5, 0.9)
			set.actors.box:stand(ground + v3(9, 0, 0), 30)
			ball(set, ground + v3(-3, 0, 0), size, 0)
			set.puff("dust", ground + v3(-3, 0, 0), t - 0.5, 8, rgb(210, 200, 180), 0.9)
			local shake = set.Ease.shake(t, 1) * (1 - set.Ease.ramp(t, 0.5, 1)) * (if t > 0.5 then 1 else 0)
			set.camera(ground + v3(0, 5, -34) + shake, ground + v3(0, 6, 0), 55)
		end,
	},
}

return Scene
