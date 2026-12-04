local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PickupPlacement = require(ReplicatedStorage.PickupPlacement)

local SHAPES = {
	cluster = { chance = 0.55, least = 3, most = 6, radius = 9 },
	trail = { chance = 0.35, least = 4, most = 7, spacing = 4.5, bend = 0.3 },
}

local function tally(deck)
	local counts = {}
	for _, kind in deck do
		counts[kind] = (counts[kind] or 0) + 1
	end
	return counts
end

return function()
	describe("PickupPlacement.deck", function()
		it("deals exactly the count in the shares, largest remainders first", function()
			local deck = PickupPlacement.deck(100, { 0.6, 0.27, 0.1, 0.03 })
			expect(#deck).to.equal(100)
			local counts = tally(deck)
			expect(counts[1]).to.equal(60)
			expect(counts[2]).to.equal(27)
			expect(counts[3]).to.equal(10)
			expect(counts[4]).to.equal(3)
			counts = tally(PickupPlacement.deck(7, { 1, 1 }))
			expect(counts[1]).to.equal(4)
			expect(counts[2]).to.equal(3)
		end)

		it("puts every kind in when there is room, taken from the largest", function()
			local counts = tally(PickupPlacement.deck(10, { 0.6, 0.27, 0.1, 0.03 }))
			expect(counts[1]).to.equal(5)
			expect(counts[2]).to.equal(3)
			expect(counts[3]).to.equal(1)
			expect(counts[4]).to.equal(1)
			expect(#PickupPlacement.deck(2, { 0.6, 0.27, 0.1, 0.03 })).to.equal(2)
		end)

		it("is empty for nothing, junk or no shares", function()
			expect(#PickupPlacement.deck(0, { 1 })).to.equal(0)
			expect(#PickupPlacement.deck(-5, { 1 })).to.equal(0)
			expect(#PickupPlacement.deck(0 / 0, { 1 })).to.equal(0)
			expect(#PickupPlacement.deck(math.huge, { 1 })).to.equal(0)
			expect(#PickupPlacement.deck("10", { 1 })).to.equal(0)
			expect(#PickupPlacement.deck(10, {})).to.equal(0)
			expect(#PickupPlacement.deck(10, { 0, 0 })).to.equal(0)
		end)
	end)

	describe("PickupPlacement.group", function()
		it("makes clusters within the radius and trails at the spacing, capped at `most`", function()
			local random = Random.new(7)
			local seen = { cluster = 0, trail = 0, single = 0 }
			for _ = 1, 400 do
				local wanted, offsets = PickupPlacement.group(random, SHAPES, 5)
				expect(wanted >= 1 and wanted <= 5).to.equal(true)
				if wanted == 1 and #offsets == 1 then
					seen.single += 1
					expect(offsets[1]).to.equal(Vector2.zero)
				elseif #offsets == wanted * 3 then
					seen.cluster += 1
					for _, offset in offsets do
						expect(offset.Magnitude <= SHAPES.cluster.radius + 1e-3).to.equal(true)
					end
				else
					seen.trail += 1
					expect(#offsets).to.equal(wanted)
					expect(offsets[1]).to.equal(Vector2.zero)
					for index = 2, #offsets do
						local step = (offsets[index] - offsets[index - 1]).Magnitude
						expect(math.abs(step - SHAPES.trail.spacing) < 1e-3).to.equal(true)
					end
				end
			end
			expect(seen.cluster > 0 and seen.trail > 0 and seen.single > 0).to.equal(true)
		end)

		it("wants nothing when nothing is left", function()
			local wanted, offsets = PickupPlacement.group(Random.new(1), SHAPES, 0)
			expect(wanted).to.equal(0)
			expect(#offsets).to.equal(0)
		end)
	end)

	describe("PickupPlacement.seed", function()
		it("stays in the circle and follows the weight", function()
			local random = Random.new(3)
			local right = 0
			for _ = 1, 300 do
				local x, z = PickupPlacement.seed(random, 100, -50, 40, function(px)
					return if px > 100 then 4 else 1
				end, 4, 30)
				expect(x ~= nil and z ~= nil).to.equal(true)
				expect(Vector2.new(x - 100, z + 50).Magnitude <= 40 + 1e-3).to.equal(true)
				if x > 100 then
					right += 1
				end
			end
			expect(right > 200).to.equal(true)
		end)

		it("gives up where the weight is zero or junk, and is even with no weight", function()
			local random = Random.new(5)
			expect(PickupPlacement.seed(random, 0, 0, 10, function()
				return 0
			end, 1, 20)).to.equal(nil)
			expect(PickupPlacement.seed(random, 0, 0, 10, function()
				return 0 / 0
			end, 1, 20)).to.equal(nil)
			local x = PickupPlacement.seed(random, 0, 0, 10, nil, 1, 1)
			expect(type(x)).to.equal("number")
		end)
	end)

	describe("PickupPlacement.around", function()
		it("lands within the ring, never on the spot", function()
			local random = Random.new(11)
			for _ = 1, 200 do
				local x, z = PickupPlacement.around(random, 10, 20, { 12, 40 })
				local distance = Vector2.new(x - 10, z - 20).Magnitude
				expect(distance >= 12 - 1e-3 and distance <= 40 + 1e-3).to.equal(true)
			end
		end)
	end)
end
