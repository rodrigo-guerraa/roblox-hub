--!strict
export type Grid = {
	size: number,
	count: number,
	cells: { [number]: { [number]: boolean } },
	xs: { [number]: number },
	zs: { [number]: number },
}

local PickupGrid = {}

PickupGrid.SPAN = 4096

function PickupGrid.new(size: number): Grid
	return { size = size, count = 0, cells = {}, xs = {}, zs = {} }
end

function PickupGrid.cell(size: number, x: number, z: number): (number, number)
	return math.floor(x / size), math.floor(z / size)
end

function PickupGrid.key(cx: number, cz: number): number
	return (cx + PickupGrid.SPAN / 2) * PickupGrid.SPAN + (cz + PickupGrid.SPAN / 2)
end

function PickupGrid.remove(grid: Grid, id: number): boolean
	local x, z = grid.xs[id], grid.zs[id]
	if not x or not z then
		return false
	end
	local key = PickupGrid.key(PickupGrid.cell(grid.size, x, z))
	local cell = grid.cells[key]
	if cell then
		cell[id] = nil
		if next(cell) == nil then
			grid.cells[key] = nil
		end
	end
	grid.xs[id] = nil
	grid.zs[id] = nil
	grid.count -= 1
	return true
end

function PickupGrid.insert(grid: Grid, id: number, x: number, z: number)
	PickupGrid.remove(grid, id)
	local key = PickupGrid.key(PickupGrid.cell(grid.size, x, z))
	local cell = grid.cells[key]
	if not cell then
		cell = {}
		grid.cells[key] = cell
	end
	cell[id] = true
	grid.xs[id] = x
	grid.zs[id] = z
	grid.count += 1
end

function PickupGrid.nearSegment(
	grid: Grid,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	radius: number,
	out: { number }?
): { number }
	local found = out or {}
	table.clear(found)
	if ax ~= ax or az ~= az or bx ~= bx or bz ~= bz or radius ~= radius or radius < 0 then
		return found
	end
	local lowX, lowZ = PickupGrid.cell(grid.size, math.min(ax, bx) - radius, math.min(az, bz) - radius)
	local highX, highZ = PickupGrid.cell(grid.size, math.max(ax, bx) + radius, math.max(az, bz) + radius)
	local sx, sz = bx - ax, bz - az
	local lenSq = sx * sx + sz * sz
	local limit = radius * radius
	for cx = lowX, highX do
		for cz = lowZ, highZ do
			local cell = grid.cells[PickupGrid.key(cx, cz)]
			if cell then
				for id in cell do
					local ox, oz = grid.xs[id], grid.zs[id]
					local t = if lenSq > 0 then math.clamp(((ox - ax) * sx + (oz - az) * sz) / lenSq, 0, 1) else 0
					local dx, dz = ox - (ax + sx * t), oz - (az + sz * t)
					if dx * dx + dz * dz <= limit then
						table.insert(found, id)
					end
				end
			end
		end
	end
	return found
end

function PickupGrid.near(grid: Grid, x: number, z: number, radius: number, out: { number }?): { number }
	return PickupGrid.nearSegment(grid, x, z, x, z, radius, out)
end

function PickupGrid.any(grid: Grid, x: number, z: number, radius: number): boolean
	if x ~= x or z ~= z or radius ~= radius or radius < 0 then
		return false
	end
	local lowX, lowZ = PickupGrid.cell(grid.size, x - radius, z - radius)
	local highX, highZ = PickupGrid.cell(grid.size, x + radius, z + radius)
	local limit = radius * radius
	for cx = lowX, highX do
		for cz = lowZ, highZ do
			local cell = grid.cells[PickupGrid.key(cx, cz)]
			if cell then
				for id in cell do
					local dx, dz = grid.xs[id] - x, grid.zs[id] - z
					if dx * dx + dz * dz <= limit then
						return true
					end
				end
			end
		end
	end
	return false
end

function PickupGrid.clear(grid: Grid)
	table.clear(grid.cells)
	table.clear(grid.xs)
	table.clear(grid.zs)
	grid.count = 0
end

return PickupGrid
