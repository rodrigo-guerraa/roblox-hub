--!strict
-- Studio-only test commands (template tool, ServerStorage.Tools). src/server/DevCommands.server.lua
-- serves them as ServerStorage.DevCommand. From the Studio MCP, Server datamodel, during Play:
--   return game.ServerStorage.DevCommand:Invoke("RunSpecs")
--   return game.ServerStorage.DevCommand:Invoke("TestBegin")            the first player
--   return game.ServerStorage.DevCommand:Invoke("TestEnd", "Player2")   a player by name
-- Each command takes the player first. Add the game's own below (start a match, grant an item, fake a
-- receipt) so every test is one call instead of a hand-written script.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DevTools = {}

-- Save fields a test may change. Tests run on the developer's own Studio save: TestBegin copies these
-- fields and TestEnd puts them back, so a test that spends, levels or dies costs nothing.
DevTools.TEST_FIELDS = { "currency", "totalEarned" }

type Test = { snapshot: string, keeper: thread? }
local tests: { [Player]: Test } = {}

local function dataOf(player: Player): any
	local api = (shared :: any).DataServiceAPI
	return if api then api.GetData(player) else nil
end

-- after TestEnd: refresh what the client reads from the save (the default economy mirrors `currency`)
local function afterRestore(player: Player, data: any)
	if type(data.currency) == "number" and player:GetAttribute("Currency") ~= nil then
		player:SetAttribute("Currency", data.currency)
	end
end

-- copies TEST_FIELDS and, unless `mortal`, keeps the character at full health until TestEnd. A second
-- TestBegin keeps the first copy, so a test can switch modes without losing the real state.
function DevTools.TestBegin(player: Player, mortal: boolean?): string
	local data = dataOf(player)
	if not data then
		return "no data (is core/data installed and loaded?)"
	end
	local old = tests[player]
	if old and old.keeper then
		task.cancel(old.keeper)
	end
	local snapshot = if old then old.snapshot else nil
	if not snapshot then
		local copy = {}
		for _, field in DevTools.TEST_FIELDS do
			copy[field] = data[field]
		end
		snapshot = HttpService:JSONEncode(copy)
	end
	local entry: Test = { snapshot = snapshot :: string, keeper = nil }
	if not mortal then
		entry.keeper = task.spawn(function()
			while player.Parent do
				local character = player.Character
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid.Health > 0 then
					humanoid.Health = humanoid.MaxHealth
				end
				task.wait(0.2)
			end
		end)
	end
	tests[player] = entry
	return if mortal then "test started, mortal" else "test started, protected"
end

-- puts the copied fields back; run it as soon as a batch of tests is done, not at the end of a session
function DevTools.TestEnd(player: Player): string
	local entry = tests[player]
	if not entry then
		return "no test running"
	end
	local data = dataOf(player)
	if not data then
		return "no data"
	end
	tests[player] = nil
	if entry.keeper then
		task.cancel(entry.keeper)
	end
	local copy = HttpService:JSONDecode(entry.snapshot)
	local restored = {}
	for _, field in DevTools.TEST_FIELDS do
		data[field] = copy[field]
		table.insert(restored, field)
	end
	afterRestore(player, data)
	return "restored " .. table.concat(restored, ", ")
end

-- every spec under ReplicatedStorage.Tests as one line: the console cuts a full TestEZ report off
function DevTools.RunSpecs(_player: Player?): string
	local packages = ReplicatedStorage:FindFirstChild("DevPackages")
	local testez = packages and packages:FindFirstChild("TestEZ")
	local folder = ReplicatedStorage:FindFirstChild("Tests")
	if not testez or not folder then
		return "no DevPackages.TestEZ or Tests (run wally install)"
	end
	local TestEZ = require(testez) :: any
	local roots = {}
	for _, child in folder:GetChildren() do
		if (child:IsA("ModuleScript") and child.Name:match("%.spec$")) or child:IsA("Folder") then
			table.insert(roots, child)
		end
	end
	local results = TestEZ.TestBootstrap:run(roots, { report = function() end })
	local line = `{results.successCount} passed, {results.failureCount} failed, {results.skippedCount} skipped`
	for index, err in results.errors do
		if index > 5 then
			break
		end
		line ..= " | " .. tostring(err):sub(1, 300)
	end
	return line
end

-- the live save as JSON
function DevTools.ReadSave(player: Player): string
	local data = dataOf(player)
	return if data then HttpService:JSONEncode(data) else "no data"
end

-- console tests: the Studio MCP sends gamepad buttons as keyboard events, so the last input type never becomes a
-- gamepad. "on" makes the ui/kit's Gamepad act as if one were in hand (focus, glyphs), "off" as if not, "auto"
-- follows the real device. Gamepad button key codes sent with user_keyboard_input still reach it.
function DevTools.Gamepad(player: Player, state: string?): string
	player:SetAttribute("DevGamepad", if state == "on" or state == "off" then state else nil)
	return "gamepad " .. (if state == "on" or state == "off" then state else "auto")
end

-- parks a fresh copy of a client tool (LayoutCheck, WalkTest) where the client can require it
function DevTools.Park(_player: Player?, name: string): string
	local tool = script.Parent:FindFirstChild(name)
	if not tool or not tool:IsA("ModuleScript") then
		return "no tool " .. tostring(name)
	end
	local old = ReplicatedStorage:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local copy = tool:Clone()
	copy.Parent = ReplicatedStorage
	return copy:GetFullName()
end

return DevTools
