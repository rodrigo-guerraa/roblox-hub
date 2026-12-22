--[[
	Runs the TestEZ specs of the pure shared modules outside Studio, under Lune:

		lune run scripts/specs.luau                 every spec in tests/
		lune run scripts/specs.luau Config   only those (names without .spec.lua)

	Run it from the repo's root. It exits with 1 when a spec fails or cannot load.

	What it is: `src/shared/*.lua` loaded as ModuleScripts under a stand-in ReplicatedStorage, with
	Lune's Roblox datatypes (Vector3, Color3, Instance ...) and a small TestEZ (describe, it, expect).
	What it is not: the engine. Nothing here fires a signal, renders or yields a frame, so a spec that
	needs that is listed in ENGINE_ONLY and skipped, by name, in the last line. The full run is still
	Studio's: `game.ServerStorage.DevCommand:Invoke("RunSpecs")` during Play.
]]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")

-- specs that need the engine itself, and what they need
local ENGINE_ONLY: { [string]: string } = {
	UIManager = "property signals on a Frame",
}

local root = process.cwd:gsub("[/\\]+$", "")
if not fs.isDir(root .. "/tests") or not fs.isDir(root .. "/src/shared") then
	print("run this from the repo's root (tests/ and src/shared/ not found in " .. root .. ")")
	process.exit(1)
end

local only: { [string]: boolean } = {}
for _, name in process.args do
	only[name] = true
end

-- Every module is read up front: Lune's file calls yield, and a `require` can run inside a
-- metamethod (`ReplicatedStorage.Config`), where yielding is not allowed.
local sources: { [string]: string } = {}
for _, file in fs.readDir(root .. "/src/shared") do
	local name = file:match("^(.+)%.lua$")
	if name then
		sources[name] = fs.readFile(root .. "/src/shared/" .. file)
	end
end

local ReplicatedStorage = { Name = "ReplicatedStorage" }
local modules: { [string]: any } = {}
local function moduleOf(name: string): any
	if not modules[name] and sources[name] then
		modules[name] = { Name = name, ClassName = "ModuleScript", Parent = ReplicatedStorage }
	end
	return modules[name]
end
function ReplicatedStorage:WaitForChild(name: string)
	return moduleOf(name) or error("no shared module named " .. tostring(name), 2)
end
function ReplicatedStorage:FindFirstChild(name: string)
	return moduleOf(name)
end
setmetatable(ReplicatedStorage, {
	__index = function(_, name)
		return moduleOf(name)
	end,
})

local HttpService = { Name = "HttpService" }
function HttpService:JSONEncode(value: any): string
	return serde.encode("json", value)
end
function HttpService:JSONDecode(text: string): any
	return serde.decode("json", text)
end

-- any other service: every method returns nothing, and it says it runs in Studio
local function stub(name: string): any
	return setmetatable({ Name = name }, {
		__index = function(_, key)
			if key == "IsStudio" then
				return function()
					return true
				end
			end
			return function()
				return nil
			end
		end,
	})
end

local services: { [string]: any } = { ReplicatedStorage = ReplicatedStorage, HttpService = HttpService }
local game = {
	PlaceId = 0,
	GameId = 0,
	GetService = function(_, name: string)
		services[name] = services[name] or stub(name)
		return services[name]
	end,
}

-- Lune has no Random. This one is seeded and repeatable but does not give Roblox's numbers, so a spec may
-- check ranges and shares with it, never an exact draw.
local Random = {}
Random.__index = Random
function Random.new(seed: number?): any
	return setmetatable({ state = math.floor(seed or os.clock() * 1e6) % 2147483647 }, Random)
end
function Random:NextNumber(least: number?, most: number?): number
	-- MINSTD: exact in a double, since the product stays under 2^53
	self.state = (self.state * 48271 + 11) % 2147483647
	local low = least or 0
	return low + (self.state / 2147483647) * ((most or 1) - low)
end
function Random:NextInteger(least: number, most: number): number
	return least + math.floor(self:NextNumber() * (most - least + 1))
end

local environment: { [string]: any }
local loaded: { [any]: { value: any } } = {}
local function requireModule(module: any): any
	if type(module) ~= "table" or not sources[module.Name] then
		error("require needs a shared module, got " .. tostring(module), 2)
	end
	local hit = loaded[module]
	if hit then
		return hit.value
	end
	local scope = table.clone(environment)
	scope.script = module
	local value = luau.load(sources[module.Name], { debugName = module.Name, environment = scope })()
	loaded[module] = { value = value }
	return value
end

environment = {
	game = game,
	workspace = setmetatable({ Gravity = 196.2 }, {
		__index = function()
			return function()
				return 0
			end
		end,
	}),
	require = requireModule,
	task = task,
	typeof = typeof,
	tick = os.clock,
	shared = {},
	Random = Random,
	Instance = roblox.Instance,
	Enum = roblox.Enum,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Rect = roblox.Rect,
	NumberRange = roblox.NumberRange,
	NumberSequence = roblox.NumberSequence,
	NumberSequenceKeypoint = roblox.NumberSequenceKeypoint,
	ColorSequence = roblox.ColorSequence,
	ColorSequenceKeypoint = roblox.ColorSequenceKeypoint,
}

-- The parts of TestEZ's `expect` the specs use: to.equal, to.be.ok, to.be.near, to.be.a, to.throw
-- and `never` before any of them.
local function expectation(value: any, negated: boolean): any
	local function check(passed: boolean, message: string)
		if passed == negated then
			error(message, 3)
		end
	end
	local chain
	chain = setmetatable({}, {
		__index = function(_, key)
			if key == "to" or key == "be" then
				return chain
			elseif key == "never" then
				return expectation(value, not negated)
			elseif key == "equal" then
				return function(other)
					check(value == other, string.format("expected %s, got %s", tostring(other), tostring(value)))
				end
			elseif key == "ok" then
				return function()
					check(value ~= nil and value ~= false, "expected a value, got " .. tostring(value))
				end
			elseif key == "near" then
				return function(other, limit)
					check(
						type(value) == "number" and math.abs(value - other) <= (limit or 1e-7),
						string.format("expected %s to be near %s", tostring(value), tostring(other))
					)
				end
			elseif key == "a" or key == "an" then
				return function(kind)
					check(typeof(value) == kind, string.format("expected a %s, got a %s", kind, typeof(value)))
				end
			elseif key == "throw" then
				return function()
					check(not pcall(value), "expected the function to throw")
				end
			end
			error("this runner has no matcher named " .. tostring(key), 2)
		end,
	})
	return chain
end

local passed, failed = 0, 0
local path: { string } = {}

function environment.expect(value: any)
	return expectation(value, false)
end

function environment.describe(name: string, body: () -> ())
	table.insert(path, name)
	body()
	table.remove(path)
end

function environment.it(name: string, body: () -> ())
	local ok, problem = xpcall(body, function(message)
		return tostring(message) .. "\n" .. debug.traceback()
	end)
	if ok then
		passed += 1
		return
	end
	failed += 1
	local text = tostring(problem)
	local line = text:match('%[string "[%w_]+%.spec"%]:%d+') or ""
	print(
		string.format("FAIL %s > %s\n     %s  %s", table.concat(path, " > "), name, text:match("^[^\n]*") or "", line)
	)
end

function environment.itSKIP() end

local names: { string } = {}
local skipped: { string } = {}
for _, file in fs.readDir(root .. "/tests") do
	local name = file:match("^(.+)%.spec%.lua$")
	if name and (next(only) == nil or only[name]) then
		if ENGINE_ONLY[name] then
			table.insert(skipped, string.format("%s (%s)", name, ENGINE_ONLY[name]))
		else
			table.insert(names, name)
		end
	end
end
table.sort(names)
table.sort(skipped)

for _, name in names do
	local source = fs.readFile(root .. "/tests/" .. name .. ".spec.lua")
	local scope = table.clone(environment)
	scope.script = { Name = name .. ".spec" }
	local ok, problem = pcall(function()
		local spec = luau.load(source, { debugName = name .. ".spec", environment = scope })()
		table.insert(path, name)
		spec()
		table.remove(path)
	end)
	if not ok then
		failed += 1
		path = {}
		print(string.format("FAIL %s could not run\n     %s", name, tostring(problem):match("^[^\n]*") or ""))
	end
end

if #names == 0 and #skipped == 0 then
	print("no spec matches " .. table.concat(process.args, ", "))
	process.exit(1)
end

local summary = string.format("%d passed, %d failed", passed, failed)
if #skipped > 0 then
	summary ..= ", not run here (Studio only): " .. table.concat(skipped, ", ")
end
print(summary)
process.exit(if failed > 0 then 1 else 0)
