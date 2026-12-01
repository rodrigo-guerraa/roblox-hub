--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PickupConfig = require(ReplicatedStorage:WaitForChild("PickupConfig"))
local PickupGrid = require(ReplicatedStorage:WaitForChild("PickupGrid"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

export type StoredItem = {
	id: number,
	x: number,
	y: number,
	z: number,
	kind: number,
	value: number,
	expires: number,
}
type Bucket = { tokens: number, at: number, carry: number }
type PrevPos = { model: Model, feet: Vector3 }
export type CollectHandler = (player: Player, items: { StoredItem }, points: number) -> ()

local SNAPSHOT_GAP = 2
local EXPIRE_TICK = 0.5

local remote = Remotes.event(PickupConfig.REMOTE_NAME)

local items: { [number]: StoredItem } = {}
local grid = PickupGrid.new(PickupConfig.CELL)
local free: { number } = {}
local nextId = 0
local added: { StoredItem } = {}
local removed: { number } = {}
local buckets: { [Player]: Bucket } = setmetatable({}, { __mode = "k" }) :: any
local prevPositions: { [Player]: PrevPos } = setmetatable({}, { __mode = "k" }) :: any
local lastSnapshot: { [Player]: number } = {}
local scratch: { number } = {}
local listeners: { CollectHandler } = {}
local expirable = 0

local function takeId(): number?
	local id = table.remove(free)
	if id then
		return id
	end
	if nextId >= PickupConfig.ID_LIMIT then
		return nil
	end
	nextId += 1
	return nextId
end

local function drop(item: StoredItem)
	items[item.id] = nil
	PickupGrid.remove(grid, item.id)
	table.insert(removed, item.id)
	if item.expires < math.huge then
		expirable = math.max(expirable - 1, 0)
	end
end

local function flush()
	if #removed == 0 and #added == 0 then
		return
	end
	remote:FireAllClients("Diff", PickupConfig.packIds(removed), PickupConfig.pack(added :: any))
	for _, id in removed do
		table.insert(free, id)
	end
	table.clear(removed)
	table.clear(added)
end

local function everything(): buffer
	local list = {}
	for _, item in items do
		table.insert(list, item)
	end
	return PickupConfig.pack(list :: any)
end

local function take(player: Player, model: Model, now: number): (number, { number }?, { StoredItem }?)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if not humanoid or not root or humanoid.Health <= 0 or model:GetAttribute("Dead") then
		prevPositions[player] = nil
		return 0, nil, nil
	end
	local feet = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	local prev = prevPositions[player]
	local from = feet
	if prev and prev.model == model and (feet - prev.feet).Magnitude <= PickupConfig.PICKUP.maxStep then
		from = prev.feet
	end
	prevPositions[player] = { model = model, feet = feet }
	local radius = PickupConfig.pickupRadius(model:GetAttribute(PickupConfig.REACH_ATTRIBUTE))
	PickupGrid.nearSegment(grid, from.X, from.Z, feet.X, feet.Z, radius, scratch)
	if #scratch == 0 then
		return 0, nil, nil
	end
	local hits: { StoredItem } = {}
	for _, id in scratch do
		local item = items[id]
		if
			item
			and PickupConfig.inSegment(from.X, from.Y, from.Z, feet.X, feet.Y, feet.Z, item.x, item.y, item.z, radius)
		then
			table.insert(hits, item)
		end
	end
	if #hits == 0 then
		return 0, nil, nil
	end
	local bucket = buckets[player]
	if not bucket then
		bucket = { tokens = PickupConfig.LIMIT.burst, at = now, carry = 0 }
		buckets[player] = bucket
	end
	local allowed, left = PickupConfig.allow(bucket.tokens, now - bucket.at, #hits)
	bucket.tokens, bucket.at = left, now
	if allowed <= 0 then
		return 0, nil, nil
	end
	local totalValue, ids, taken = 0, {}, {}
	for index = 1, allowed do
		local item = hits[index]
		drop(item)
		totalValue += item.value
		table.insert(ids, item.id)
		table.insert(taken, item)
	end
	local points
	points, bucket.carry = PickupConfig.whole(bucket.carry, totalValue)
	return points, ids, taken
end

local API = {}

function API.Add(position: Vector3, kindId: string?, value: number?, lifetime: number?): number?
	if typeof(position) ~= "Vector3" then
		return nil
	end
	local kindIndex = PickupConfig.ById[kindId or "Small"]
	local row = if kindIndex then PickupConfig.KINDS[kindIndex] else nil
	local id = if row then takeId() else nil
	if not row or not id or not kindIndex then
		return nil
	end
	local item: StoredItem = {
		id = id,
		x = position.X,
		y = position.Y,
		z = position.Z,
		kind = kindIndex,
		value = if type(value) == "number" and value == value and value >= 0 then value else row.value,
		expires = if type(lifetime) == "number" and lifetime > 0 then os.clock() + lifetime else math.huge,
	}
	items[id] = item
	PickupGrid.insert(grid, id, item.x, item.z)
	if item.expires < math.huge then
		expirable += 1
	end
	table.insert(added, item)
	return id
end

function API.Remove(id: number): boolean
	local item = items[id]
	if not item then
		return false
	end
	drop(item)
	return true
end

function API.Clear(): number
	local gone = 0
	for _, item in items do
		gone += 1
		table.insert(free, item.id)
	end
	table.clear(items)
	PickupGrid.clear(grid)
	expirable = 0
	for _, id in removed do
		table.insert(free, id)
	end
	table.clear(removed)
	table.clear(added)
	remote:FireAllClients("Snapshot", everything())
	return gone
end

function API.Count(): number
	return grid.count
end

function API.List(): { StoredItem }
	local list = {}
	for _, item in items do
		table.insert(list, table.clone(item))
	end
	return list
end

function API.OnCollect(handler: CollectHandler): () -> ()
	table.insert(listeners, handler)
	return function()
		local idx = table.find(listeners, handler)
		if idx then
			table.remove(listeners, idx)
		end
	end
end

(shared :: any).PickupAPI = API

if not PickupConfig.ENABLED then
	return
end

remote.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if now - (lastSnapshot[player] or -SNAPSHOT_GAP) < SNAPSHOT_GAP then
		return
	end
	lastSnapshot[player] = now
	remote:FireClient(player, "Snapshot", everything())
end)

Players.PlayerRemoving:Connect(function(player)
	lastSnapshot[player] = nil
	buckets[player] = nil
	prevPositions[player] = nil
end)

local expireTimer = 0
RunService.Heartbeat:Connect(function(dt)
	expireTimer += dt
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character.Parent then
			local points, ids, taken = take(player, character, now)
			if ids and taken then
				remote:FireClient(player, "Got", PickupConfig.packIds(ids))
				for _, handler in listeners do
					handler(player, taken, points)
				end
			end
		else
			prevPositions[player] = nil
		end
	end
	if expireTimer >= EXPIRE_TICK then
		expireTimer = 0
		if expirable > 0 then
			for _, item in items do
				if now >= item.expires then
					drop(item)
				end
			end
		end
	end
	flush()
end)
