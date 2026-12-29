--!strict
-- What moves in the air of the world, by area and hour. All of it is
-- drawn by each client round its own camera (WorldLife.client.lua): nothing is replicated or collides.
local WorldLifeConfig = {}

export type Air = { leaves: number, sand: number, fireflies: number }

-- 0..1 of the full amount, in each area
WorldLifeConfig.AREAS = {
	Default = { leaves = 0.4, sand = 0, fireflies = 0.6 },
	Forest = { leaves = 1, sand = 0, fireflies = 1 },
	Desert = { leaves = 0, sand = 1, fireflies = 0 },
} :: { [string]: Air }

-- studs a second: the wind breathes between `calm` and `gust`
WorldLifeConfig.WIND = { direction = Vector3.new(1, 0, 0.35).Unit, calm = 6, gust = 16 }

-- the full amounts; a phone draws `phone` of them
WorldLifeConfig.LEAVES = 24
WorldLifeConfig.SAND_RATE = 14
WorldLifeConfig.FIREFLY_RATE = 9
WorldLifeConfig.PHONE = 0.5

-- one flock at a time crosses the sky by day, then a rest of `rest` seconds
WorldLifeConfig.FLOCK = {
	birds = 5,
	speed = 30,
	span = 9,
	above = NumberRange.new(65, 100),
	from = 340,
	rest = NumberRange.new(10, 26),
}

local NONE: Air = { leaves = 0, sand = 0, fireflies = 0 }

-- the hours of Lighting.ClockTime between which birds fly and fireflies hide
WorldLifeConfig.SUNRISE = 6
WorldLifeConfig.SUNSET = 18

-- which row of AREAS a place belongs to; nil = nothing in the air there. A game with zones looks its own up here
function WorldLifeConfig.areaAt(_position: Vector3): string?
	return "Default"
end

-- 1 by day, 0 by night, easing over the hour round sunrise and sunset
function WorldLifeConfig.daylight(hour: number, sunrise: number, sunset: number): number
	return math.clamp(math.min(hour - sunrise, sunset - hour) + 0.5, 0, 1)
end

function WorldLifeConfig.air(areaId: string?, daylight: number): Air
	local area = if areaId then WorldLifeConfig.AREAS[areaId] else nil
	if not area then
		return NONE
	end
	return { leaves = area.leaves, sand = area.sand, fireflies = area.fireflies * (1 - daylight) }
end

-- the wind's strength at a moment: two slow waves that never line up, so no gust repeats
function WorldLifeConfig.windAt(clock: number): number
	local wind = WorldLifeConfig.WIND
	local wave = 0.5 + 0.3 * math.sin(clock * 0.37) + 0.2 * math.sin(clock * 0.97 + 1.3)
	return wind.calm + (wind.gust - wind.calm) * math.clamp(wave, 0, 1)
end

return WorldLifeConfig
