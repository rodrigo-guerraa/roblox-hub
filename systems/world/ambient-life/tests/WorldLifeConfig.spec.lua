return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local WorldLifeConfig = require(ReplicatedStorage.WorldLifeConfig)

	describe("the air of an area", function()
		it("is set for the area a place falls in", function()
			local area = WorldLifeConfig.areaAt(Vector3.zero)
			expect(area == nil or WorldLifeConfig.AREAS[area] ~= nil).to.equal(true)
		end)

		it("has fireflies only at night", function()
			expect(WorldLifeConfig.air("Forest", 1).fireflies).to.equal(0)
			expect(WorldLifeConfig.air("Forest", 0).fireflies).to.equal(1)
		end)

		it("is empty where there is no area", function()
			expect(WorldLifeConfig.air(nil, 0).fireflies).to.equal(0)
			expect(WorldLifeConfig.air("Nowhere", 0).leaves).to.equal(0)
		end)
	end)

	describe("daylight", function()
		it("is full at noon, none at midnight and half at sunrise", function()
			expect(WorldLifeConfig.daylight(12, 6, 18)).to.equal(1)
			expect(WorldLifeConfig.daylight(0, 6, 18)).to.equal(0)
			expect(WorldLifeConfig.daylight(6, 6, 18)).to.equal(0.5)
		end)
	end)

	describe("the wind", function()
		it("stays between calm and gust", function()
			local wind = WorldLifeConfig.WIND
			for clock = 0, 400, 0.7 do
				local strength = WorldLifeConfig.windAt(clock)
				expect(strength >= wind.calm and strength <= wind.gust).to.equal(true)
			end
		end)
	end)
end
