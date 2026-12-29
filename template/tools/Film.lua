--!strict
-- The server half of the film rig (Studio only; the edit side is the hub's tools/video). During Play, from the MCP:
--   require(game.ServerStorage.Tools.Film:Clone()).load("Example")
-- It builds a scene's cast and hands it to the client with fresh copies of the stage and the scene. Nothing
-- touches a save or the place file, and all of it is gone when Play stops.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Film = {}

local KIT = "FilmKit"

-- `path` names a model from the game's root ("ServerStorage.Models.Hero"); `build` makes one in code
type Role = { key: string, path: string?, build: (() -> Model)? }

local function find(path: string): Instance?
	local at: Instance? = game
	for name in string.gmatch(path, "[^%.]+") do
		at = at and at:FindFirstChild(name)
	end
	return at
end

local function actor(role: Role): Model
	local model: Model
	if role.build then
		model = role.build()
	else
		local source = find(role.path or "")
		assert(source and source:IsA("Model"), `no model at {role.path} for {role.key}`)
		model = source:Clone()
	end
	if not model.PrimaryPart then
		model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart", true)
	end
	assert(model.PrimaryPart, role.key .. " has no part")
	-- the stage moves it, not the game: no script, no Humanoid, nothing to bump into
	for _, item in model:GetDescendants() do
		if item:IsA("LuaSourceContainer") or item:IsA("Humanoid") or item:IsA("BillboardGui") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
	-- a rig hangs from its root by its joints; anything else is held part by part
	local jointed = model:FindFirstChildWhichIsA("Motor6D", true) ~= nil
		or model:FindFirstChildWhichIsA("Bone", true) ~= nil
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = not jointed or item == model.PrimaryPart
		end
	end
	model.Name = role.key
	return model
end

function Film.unload()
	local old = ReplicatedStorage:FindFirstChild(KIT)
	if old then
		old:Destroy()
	end
end

function Film.load(sceneName: string): string
	assert(RunService:IsStudio(), "the film rig is for Studio")
	Film.unload()
	-- by name: this module runs as a clone, which has no parent
	local tools = ServerStorage:WaitForChild("Tools")
	local kit = Instance.new("Folder")
	kit.Name = KIT
	tools:WaitForChild("FilmStage"):Clone().Parent = kit
	local scene = tools:WaitForChild("FilmScenes"):WaitForChild(sceneName):Clone()
	scene.Name = "Scene"
	scene.Parent = kit
	local cast = Instance.new("Folder")
	cast.Name = "Cast"
	cast.Parent = kit
	local roles = (require :: any)(scene:Clone()).cast :: { Role }
	for _, role in roles do
		actor(role).Parent = cast
	end
	-- so the client can tell a cast that is still on its way from a complete one
	cast:SetAttribute("Size", #cast:GetDescendants())
	kit.Parent = ReplicatedStorage
	return `{sceneName}: {#roles} actors`
end

return Film
