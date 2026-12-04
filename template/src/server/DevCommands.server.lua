--!strict
-- Studio only: serves tools/DevTools.lua as ServerStorage.DevCommand (usage at the top of that file).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RunService:IsStudio() then
	return
end

local tools = ServerStorage:FindFirstChild("Tools")
local module = tools and tools:FindFirstChild("DevTools")
if not module then
	return
end
local DevTools = require(module) :: any

local bindable = Instance.new("BindableFunction")
bindable.Name = "DevCommand"
bindable.OnInvoke = function(command: any, playerName: any, ...: any): any
	local handler = if type(command) == "string" then DevTools[command] else nil
	if type(handler) ~= "function" then
		return "unknown command " .. tostring(command)
	end
	local player = if type(playerName) == "string" then Players:FindFirstChild(playerName) else Players:GetPlayers()[1]
	if not player then
		return "no player"
	end
	return handler(player, ...)
end
bindable.Parent = ServerStorage
