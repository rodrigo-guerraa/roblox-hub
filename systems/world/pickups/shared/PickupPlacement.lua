--!strict
-- Pure rules for laying a field's stock (PickupAPI.AddField): which kinds, in what groups, where.
-- The server checks each spot against the world; nothing here touches it.
local PickupPlacement = {}

export type Cluster = { chance: number, least: number, most: number, radius: number }
export type Trail = { chance: number, least: number, most: number, spacing: number, bend: number }
export type Shapes = { cluster: Cluster, trail: Trail }

local function finite(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- The kinds of `count` items in the given shares (largest remainders first), with every kind at least
-- once when there is room. A field is dealt from this and a taken item comes back as the kind it was,
-- so the mix never drifts.
function PickupPlacement.deck(count: any, shares: { number }): { number }
	local total = if finite(count) then math.max(math.floor(count), 0) else 0
	local sum = 0
	for _, share in shares do
		sum += if finite(share) then math.max(share, 0) else 0
	end
	if total == 0 or sum <= 0 then
		return {}
	end
	local counts, rests = {}, {}
	local left = total
	for index, share in shares do
		local exact = total * (if finite(share) then math.max(share, 0) else 0) / sum
		counts[index] = math.floor(exact + 1e-9)
		left -= counts[index]
		rests[index] = { index = index, rest = math.max(exact - counts[index], 0) }
	end
	table.sort(rests, function(a, b)
		if a.rest ~= b.rest then
			return a.rest > b.rest
		end
		return a.index < b.index
	end)
	for extra = 1, left do
		local index = rests[(extra - 1) % #rests + 1].index
		counts[index] += 1
	end
	if total >= #shares then
		for index in shares do
			if counts[index] == 0 then
				local largest = 1
				for other, amount in counts do
					if amount > counts[largest] then
						largest = other
					end
				end
				counts[largest] -= 1
				counts[index] = 1
			end
		end
	end
	local deck = {}
	for index, amount in counts do
		for _ = 1, amount do
			table.insert(deck, index)
		end
	end
	return deck
end

-- A group is a loose cluster, a short trail or one item alone. Returns how many items it wants (at
-- most `most`) and the offsets from its start to try in order; a spot that fails is skipped.
function PickupPlacement.group(random: Random, shapes: Shapes, most: number): (number, { Vector2 })
	if not finite(most) or most < 1 then
		return 0, {}
	end
	local roll = random:NextNumber()
	local cluster, trail = shapes.cluster, shapes.trail
	local offsets = {}
	if roll < cluster.chance then
		local wanted = math.min(random:NextInteger(cluster.least, cluster.most), most)
		for _ = 1, wanted * 3 do
			local angle = random:NextNumber(0, math.pi * 2)
			local distance = cluster.radius * math.sqrt(random:NextNumber())
			table.insert(offsets, Vector2.new(math.cos(angle) * distance, math.sin(angle) * distance))
		end
		return wanted, offsets
	elseif roll < cluster.chance + trail.chance then
		local wanted = math.min(random:NextInteger(trail.least, trail.most), most)
		local heading = random:NextNumber(0, math.pi * 2)
		local x, z = 0, 0
		for _ = 1, wanted do
			table.insert(offsets, Vector2.new(x, z))
			heading += random:NextNumber(-trail.bend, trail.bend)
			x += math.cos(heading) * trail.spacing
			z += math.sin(heading) * trail.spacing
		end
		return wanted, offsets
	end
	return 1, { Vector2.zero }
end

-- A group's start in the circle of `radius` round (cx, cz), likelier where `weight(x, z)` is high
-- (rejection sampling against `maxWeight`). No weight means even. Nil after `tries` misses.
function PickupPlacement.seed(
	random: Random,
	cx: number,
	cz: number,
	radius: number,
	weight: ((x: number, z: number) -> number)?,
	maxWeight: number,
	tries: number
): (number?, number?)
	for _ = 1, tries do
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = radius * math.sqrt(random:NextNumber())
		local x, z = cx + math.cos(angle) * distance, cz + math.sin(angle) * distance
		if not weight then
			return x, z
		end
		local w = weight(x, z)
		if finite(w) and w > 0 and random:NextNumber() * maxWeight <= w then
			return x, z
		end
	end
	return nil, nil
end

-- A point `near[1]` to `near[2]` studs from (x, z) in any direction: where a taken item comes back,
-- never on the spot it was taken from.
function PickupPlacement.around(random: Random, x: number, z: number, near: { number }): (number, number)
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = random:NextNumber(near[1], near[2])
	return x + math.cos(angle) * distance, z + math.sin(angle) * distance
end

return PickupPlacement
