--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PickupConfig = require(ReplicatedStorage:WaitForChild("PickupConfig"))
local PickupGrid = require(ReplicatedStorage:WaitForChild("PickupGrid"))
local PickupPlacement = require(ReplicatedStorage:WaitForChild("PickupPlacement"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"))

export type StoredItem = {
	id: number,
	x: number,
	y: number,
	z: number,
	kind: number,
	value: number,
	expires: number,
	field: number?,
}
export type FieldSpec = {
	center: Vector3,
	radius: number,
	stock: number,
	weight: ((x: number, z: number) -> number)?,
	maxWeight: number?,
	valueScale: number?,
}
type Field = {
	center: Vector3,
	radius: number,
	stock: number,
	weight: ((x: number, z: number) -> number)?,
	maxWeight: number,
	valueScale: number,
	count: number,
}
type Respawn = { at: number, field: number, x: number, z: number, kind: number }
type Bucket = { tokens: number, at: number, carry: number }
type PrevPos = { model: Model, feet: Vector3 }
export type CollectHandler = (player: Player, items: { StoredItem }, points: number) -> ()

local SNAPSHOT_GAP = 2
local EXPIRE_TICK = 0.5
local FIELD_TRIES_PER_ITEM = 12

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
local fields: { [number]: Field } = {}
local nextField = 0
local respawns: { Respawn } = {}
local random = Random.new()
local place = PickupConfig.PLACE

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
	local field = item.field and fields[item.field]
	if field then
		field.count = math.max(field.count - 1, 0)
	end
end

local function create(position: Vector3, kindIndex: number, value: number, lifetime: number?, field: number?): number?
	local id = takeId()
	if not id then
		return nil
	end
	local item: StoredItem = {
		id = id,
		x = position.X,
		y = position.Y,
		z = position.Z,
		kind = kindIndex,
		value = value,
		expires = if lifetime then os.clock() + lifetime else math.huge,
		field = field,
	}
	items[id] = item
	PickupGrid.insert(grid, id, item.x, item.z)
	if item.expires < math.huge then
		expirable += 1
	end
	local owner = field and fields[field]
	if owner then
		owner.count += 1
	end
	table.insert(added, item)
	return id
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude

-- placement looks past the players' characters
local function ignoreCharacters()
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	rayParams.FilterDescendantsInstances = list
	overlapParams.FilterDescendantsInstances = list
end

-- open, level, dry ground with room above it, or nil
local function open(x: number, z: number, top: number): Vector3?
	local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -place.castDepth, 0), rayParams)
	if not hit or hit.Normal.Y < place.flat or hit.Material == Enum.Material.Water then
		return nil
	end
	local above = hit.Position + Vector3.new(0, place.clear + 0.5, 0)
	if #workspace:GetPartBoundsInRadius(above, place.clear, overlapParams) > 0 then
		return nil
	end
	return hit.Position
end

-- one item of a field's stock at (x, z), if the spot is in the field, open and clear of other items
local function put(fieldId: number, x: number, z: number, kindIndex: number): boolean
	local field = fields[fieldId]
	local row = PickupConfig.KINDS[kindIndex]
	if not field or not row then
		return false
	end
	if Vector2.new(x - field.center.X, z - field.center.Z).Magnitude > field.radius then
		return false
	end
	if PickupGrid.any(grid, x, z, place.apart) then
		return false
	end
	local ground = open(x, z, field.center.Y + place.castHeight)
	if not ground then
		return false
	end
	local position = ground + Vector3.new(0, place.hover + row.size / 2, 0)
	return create(position, kindIndex, row.value * field.valueScale, nil, fieldId) ~= nil
end

-- a cluster, a trail or one alone from a weighted start; the kinds come off the end of `deck`
local function group(fieldId: number, deck: { number }): number
	local field = fields[fieldId]
	if not field or #deck == 0 then
		return 0
	end
	local x, z = PickupPlacement.seed(
		random,
		field.center.X,
		field.center.Z,
		field.radius,
		field.weight,
		field.maxWeight,
		place.seedTries
	)
	if not x or not z then
		return 0
	end
	local wanted, offsets = PickupPlacement.group(random, place, #deck)
	local placed = 0
	for _, offset in offsets do
		if placed >= wanted or #deck == 0 then
			break
		end
		if put(fieldId, x + offset.X, z + offset.Y, deck[#deck]) then
			table.remove(deck)
			placed += 1
		end
	end
	return placed
end

local function waiting(fieldId: number): number
	local count = 0
	for _, entry in respawns do
		if entry.field == fieldId then
			count += 1
		end
	end
	return count
end

local function fill(fieldId: number): number
	local field = fields[fieldId]
	if not field then
		return 0
	end
	ignoreCharacters()
	local shares = {}
	for index, kind in PickupConfig.KINDS do
		shares[index] = kind.share
	end
	local deck = PickupPlacement.deck(field.stock - field.count - waiting(fieldId), shares)
	random:Shuffle(deck)
	local placed = 0
	local tries = #deck * FIELD_TRIES_PER_ITEM
	while #deck > 0 and tries > 0 do
		tries -= 1
		placed += group(fieldId, deck)
	end
	return placed
end

-- a taken item comes back as the kind it was, near where it lay; with no room there, anywhere in its field
local function comeBack(entry: Respawn): boolean
	if not fields[entry.field] then
		return true
	end
	ignoreCharacters()
	for _ = 1, PickupConfig.RESPAWN.tries do
		local x, z = PickupPlacement.around(random, entry.x, entry.z, PickupConfig.RESPAWN.near)
		if put(entry.field, x, z, entry.kind) then
			return true
		end
	end
	return group(entry.field, { entry.kind }) > 0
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
		if item.field and fields[item.field] then
			table.insert(respawns, {
				at = now + random:NextNumber(PickupConfig.RESPAWN.min, PickupConfig.RESPAWN.max),
				field = item.field,
				x = item.x,
				z = item.z,
				kind = item.kind,
			})
		end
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
	local kindIndex = PickupConfig.ById[kindId or PickupConfig.KINDS[1].id]
	local row = if kindIndex then PickupConfig.KINDS[kindIndex] else nil
	if not row or not kindIndex then
		return nil
	end
	return create(
		position,
		kindIndex,
		if type(value) == "number" and value == value and value >= 0 and value < math.huge then value else row.value,
		if type(lifetime) == "number" and lifetime > 0 then lifetime else nil,
		nil
	)
end

-- Lays `stock` items in groups on open ground within `radius` studs of `center` (the ground is looked
-- for from PLACE.castHeight above its Y), kinds in the rows' shares, and brings each taken one back
-- later near where it lay. `weight(x, z)`, at most `maxWeight`, makes groups likelier somewhere;
-- `valueScale` multiplies every item's value. Returns the field's id.
function API.AddField(spec: FieldSpec): number?
	if
		type(spec) ~= "table"
		or typeof(spec.center) ~= "Vector3"
		or type(spec.radius) ~= "number"
		or not (spec.radius > 0 and spec.radius < math.huge)
		or type(spec.stock) ~= "number"
		or not (spec.stock >= 0 and spec.stock < math.huge)
	then
		return nil
	end
	nextField += 1
	fields[nextField] = {
		center = spec.center,
		radius = spec.radius,
		stock = math.floor(spec.stock),
		weight = spec.weight,
		maxWeight = if type(spec.maxWeight) == "number" and spec.maxWeight > 0 then spec.maxWeight else 1,
		valueScale = if type(spec.valueScale) == "number" and spec.valueScale >= 0 then spec.valueScale else 1,
		count = 0,
	}
	fill(nextField)
	return nextField
end

-- removes a field and its items; they do not come back
function API.RemoveField(fieldId: number): boolean
	if not fields[fieldId] then
		return false
	end
	for _, item in items do
		if item.field == fieldId then
			drop(item)
		end
	end
	fields[fieldId] = nil
	for index = #respawns, 1, -1 do
		if respawns[index].field == fieldId then
			table.remove(respawns, index)
		end
	end
	return true
end

-- tops every field up to its stock now (after Clear, or after items were removed one by one)
function API.FillFields(): number
	local placed = 0
	for fieldId in fields do
		placed += fill(fieldId)
	end
	return placed
end

-- per field: its stock, how many lie now and how many were taken and are due back
function API.FieldCounts(): { [number]: { stock: number, count: number, waiting: number } }
	local out = {}
	for fieldId, field in fields do
		out[fieldId] = { stock = field.stock, count = field.count, waiting = waiting(fieldId) }
	end
	return out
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
	table.clear(respawns)
	for _, field in fields do
		field.count = 0
	end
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
		for index = #respawns, 1, -1 do
			local entry = respawns[index]
			if now >= entry.at then
				if comeBack(entry) then
					table.remove(respawns, index)
				else
					entry.at = now + PickupConfig.RESPAWN.retry
				end
			end
		end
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
