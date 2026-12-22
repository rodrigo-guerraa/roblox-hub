--!strict
export type Kind = {
	id: string,
	name: string,
	size: number,
	color: Color3,
	transparency: number,
	light: { range: number, brightness: number }?,
	sparkle: boolean,
	value: number,
	-- share of a field's stock (PickupAPI.AddField); items added one by one ignore it
	share: number,
	pitch: number,
}

export type Item = { id: number, x: number, y: number, z: number, kind: number }

local PickupConfig = {}

PickupConfig.ENABLED = true
PickupConfig.REMOTE_NAME = "WorldPickups"
PickupConfig.REACH_ATTRIBUTE = "PickupReach"

local C = Color3.fromRGB

PickupConfig.KINDS = {
	{
		id = "Small",
		name = "Small orb",
		size = 0.9,
		color = C(150, 215, 235),
		transparency = 0.3,
		sparkle = false,
		value = 0.5,
		share = 0.6,
		pitch = 1,
	},
	{
		id = "Medium",
		name = "Medium orb",
		size = 1.25,
		color = C(120, 235, 255),
		transparency = 0.12,
		sparkle = false,
		value = 1,
		share = 0.27,
		pitch = 1.12,
	},
	{
		id = "Large",
		name = "Large orb",
		size = 1.7,
		color = C(110, 255, 225),
		transparency = 0,
		sparkle = false,
		value = 2,
		share = 0.1,
		pitch = 1.26,
	},
	{
		id = "Radiant",
		name = "Radiant orb",
		size = 2.3,
		color = C(255, 205, 80),
		transparency = 0,
		light = { range = 14, brightness = 1.6 },
		sparkle = true,
		value = 5,
		share = 0.03,
		pitch = 1.5,
	},
} :: { Kind }

PickupConfig.ById = {} :: { [string]: number }
for index, kind in PickupConfig.KINDS do
	PickupConfig.ById[kind.id] = index
end

PickupConfig.PICKUP = {
	base = 3,
	perReach = 0.35,
	least = 4,
	most = 11,
	height = 2,
	maxStep = 35,
}

PickupConfig.MAGNET = {
	extra = 5,
	lean = 0.55,
	leanPower = 1.3,
	pullSpeed = 48,
	speedFactor = 1.55,
	returnSpeed = 24,
	absorbRadius = 1.4,
	holdSeconds = 0.35,
	popSeconds = 0.12,
}

PickupConfig.LIMIT = { burst = 20, perSecond = 2 }

-- Fields (PickupAPI.AddField): a stock laid in groups on open ground and kept topped up.
PickupConfig.PLACE = {
	-- the ground is found by a ray from `castHeight` above the field's centre, `castDepth` long
	castHeight = 200,
	castDepth = 400,
	-- above the ground under the item's lowest point
	hover = 1,
	-- the ground's up-facing share (1 = level, 0.9 = about 26 degrees)
	flat = 0.9,
	-- room kept above the ground from any other part, and from another item
	clear = 2,
	apart = 3,
	seedTries = 30,
	-- a group is a loose cluster, a short trail, or one item alone
	cluster = { chance = 0.55, least = 3, most = 6, radius = 9 },
	trail = { chance = 0.35, least = 4, most = 7, spacing = 4.5, bend = 0.3 },
}

-- a taken field item is back after `min` to `max` seconds, `near[1]` to `near[2]` studs from where it lay
PickupConfig.RESPAWN = { min = 40, max = 70, near = { 12, 40 }, tries = 8, retry = 5 }
PickupConfig.DRAW = { radius = 260, slack = 30, every = 0.25, bob = 0.22, bobSpeed = 1.6 }
-- an item at rest further than `near` studs from the camera, or more than `behind` studs behind it, is moved only
-- every `every`th frame (1 = always every frame). Its bob comes from the clock, so it is seen less often, not slower
PickupConfig.IDLE = { every = 4, near = 90, behind = 8 }
PickupConfig.CELL = 32
PickupConfig.ID_LIMIT = 65535

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

function PickupConfig.kind(index: any): Kind?
	return if type(index) == "number" then PickupConfig.KINDS[index] else nil
end

function PickupConfig.whole(carry: number, amount: number): (number, number)
	local total = (if finite(carry) then math.max(carry, 0) else 0)
		+ (if finite(amount) then math.max(amount, 0) else 0)
	local points = math.floor(total + 1e-6)
	return points, math.max(total - points, 0)
end

function PickupConfig.pickupRadius(reach: any): number
	local pickup = PickupConfig.PICKUP
	local length = if finite(reach) then math.max(reach, 0) else 0
	return math.clamp(pickup.base + pickup.perReach * length, pickup.least, pickup.most)
end

function PickupConfig.magnetRadius(reach: any): number
	return PickupConfig.pickupRadius(reach) + PickupConfig.MAGNET.extra
end

function PickupConfig.inHeight(feetY: number, itemY: number, radius: number): boolean
	return math.abs(itemY - feetY) <= radius + PickupConfig.PICKUP.height
end

function PickupConfig.segmentT(ax: number, az: number, bx: number, bz: number, px: number, pz: number): number
	local sx, sz = bx - ax, bz - az
	local length = sx * sx + sz * sz
	if length <= 0 then
		return 0
	end
	return math.clamp(((px - ax) * sx + (pz - az) * sz) / length, 0, 1)
end

function PickupConfig.segmentFlatDistSq(
	ax: number,
	az: number,
	bx: number,
	bz: number,
	px: number,
	pz: number
): (number, number)
	local t = PickupConfig.segmentT(ax, az, bx, bz, px, pz)
	local dx = px - (ax + (bx - ax) * t)
	local dz = pz - (az + (bz - az) * t)
	return dx * dx + dz * dz, t
end

function PickupConfig.inSegment(
	ax: number,
	ay: number,
	az: number,
	bx: number,
	by: number,
	bz: number,
	ox: number,
	oy: number,
	oz: number,
	radius: number
): boolean
	if not finite(radius) or radius < 0 then
		return false
	end
	local distSq, t = PickupConfig.segmentFlatDistSq(ax, az, bx, bz, ox, oz)
	if distSq > radius * radius then
		return false
	end
	return PickupConfig.inHeight(ay + (by - ay) * t, oy, radius)
end

function PickupConfig.magnetLean(homeDist: number, pickupRadius: number, magnetRadius: number): number
	local span = magnetRadius - pickupRadius
	if not finite(homeDist) or span <= 0 or homeDist >= magnetRadius then
		return 0
	end
	if homeDist <= pickupRadius then
		return 1
	end
	local frac = (magnetRadius - homeDist) / span
	return (frac ^ PickupConfig.MAGNET.leanPower) * PickupConfig.MAGNET.lean
end

-- `dx, dy, dz` from the camera to the item, `ahead` that offset along the camera's look (negative behind it)
function PickupConfig.idleEvery(dx: number, dy: number, dz: number, ahead: number): number
	local idle = PickupConfig.IDLE
	local far = dx * dx + dy * dy + dz * dz > idle.near * idle.near
	return if far or ahead < -idle.behind then math.max(idle.every, 1) else 1
end

function PickupConfig.allow(tokens: number, elapsed: number, wanted: number): (number, number)
	local limit = PickupConfig.LIMIT
	local have = math.min(tokens + math.max(elapsed, 0) * limit.perSecond, limit.burst)
	local taken = math.clamp(math.floor(have), 0, math.max(wanted, 0))
	return taken, have - taken
end

-- Nine bytes per pickup: id (u16), x/y/z in eighths of a stud (i16), kind (u8).
local RECORD = 9
local FIXED = 8

function PickupConfig.pack(list: { Item }): buffer
	local data = buffer.create(#list * RECORD)
	for index, item in list do
		local at = (index - 1) * RECORD
		buffer.writeu16(data, at, item.id)
		buffer.writei16(data, at + 2, math.clamp(math.floor(item.x * FIXED + 0.5), -32768, 32767))
		buffer.writei16(data, at + 4, math.clamp(math.floor(item.y * FIXED + 0.5), -32768, 32767))
		buffer.writei16(data, at + 6, math.clamp(math.floor(item.z * FIXED + 0.5), -32768, 32767))
		buffer.writeu8(data, at + 8, item.kind)
	end
	return data
end

function PickupConfig.unpack(data: any): { Item }
	local list = {}
	if type(data) ~= "buffer" or buffer.len(data) % RECORD ~= 0 then
		return list
	end
	for index = 0, buffer.len(data) // RECORD - 1 do
		local at = index * RECORD
		table.insert(list, {
			id = buffer.readu16(data, at),
			x = buffer.readi16(data, at + 2) / FIXED,
			y = buffer.readi16(data, at + 4) / FIXED,
			z = buffer.readi16(data, at + 6) / FIXED,
			kind = buffer.readu8(data, at + 8),
		})
	end
	return list
end

function PickupConfig.packIds(ids: { number }): buffer
	local data = buffer.create(#ids * 2)
	for index, id in ids do
		buffer.writeu16(data, (index - 1) * 2, id)
	end
	return data
end

function PickupConfig.unpackIds(data: any): { number }
	local ids = {}
	if type(data) ~= "buffer" or buffer.len(data) % 2 ~= 0 then
		return ids
	end
	for index = 0, buffer.len(data) // 2 - 1 do
		table.insert(ids, buffer.readu16(data, index * 2))
	end
	return ids
end

return PickupConfig
