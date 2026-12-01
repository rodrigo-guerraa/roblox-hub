local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WheelMath = require(ReplicatedStorage.WheelMath)
local PrizeWheelConfig = require(ReplicatedStorage.PrizeWheelConfig)

return function()
	local TEST = {
		RARITIES = PrizeWheelConfig.RARITIES,
		PRIZES = {
			{ key = "A", kind = "currency", weight = 60, amount = 1 },
			{ key = "B", kind = "currency", weight = 30, amount = 2 },
			{ key = "Off", kind = "currency", weight = 50, amount = 9, enabled = false },
			{ key = "Zero", kind = "currency", weight = 0, amount = 9 },
			{ key = "C", kind = "currency", weight = 10, amount = 3, featured = true },
		},
	}

	describe("the shipped config", function()
		it("has unique keys, odds that sum to 100, exact at two decimals", function()
			local seen, total = {}, 0
			for _, prize in PrizeWheelConfig.PRIZES do
				expect(seen[prize.key]).to.equal(nil)
				seen[prize.key] = true
			end
			for _, entry in WheelMath.odds() do
				total += entry.percent
				local hundredths = entry.percent * 100
				expect(math.abs(hundredths - math.floor(hundredths + 0.5)) < 1e-6).to.equal(true)
			end
			expect(math.abs(total - 100) < 1e-9).to.equal(true)
		end)

		it("sells spins for at least 2 Robux each pack", function()
			for _, product in PrizeWheelConfig.SPIN_PRODUCTS do
				expect(product.spins >= 1).to.equal(true)
				expect(product.price >= 2).to.equal(true)
			end
		end)
	end)

	describe("odds and the roll", function()
		it("lists only enabled rows with a chance, rarest first", function()
			local odds = WheelMath.odds(TEST)
			expect(#odds).to.equal(3)
			expect(odds[1].prize.key).to.equal("C")
			expect(odds[1].percent).to.equal(10)
			expect(odds[3].prize.key).to.equal("A")
			expect(odds[3].percent).to.equal(60)
			expect(WheelMath.chanceOf("Off", TEST)).to.equal(0)
		end)

		it("rolls only rows the odds list, close to their chances", function()
			local rng = Random.new(7)
			local tally = {}
			for _ = 1, 20000 do
				local prize = WheelMath.roll(rng, TEST)
				tally[prize.key] = (tally[prize.key] or 0) + 1
			end
			expect(tally.Off).to.equal(nil)
			expect(tally.Zero).to.equal(nil)
			expect(math.abs(tally.A / 20000 - 0.6) < 0.02).to.equal(true)
			expect(math.abs(tally.C / 20000 - 0.1) < 0.02).to.equal(true)
		end)

		it("rolls nothing when nothing can be won", function()
			expect(WheelMath.roll(Random.new(1), { PRIZES = {} })).to.equal(nil)
			expect(#WheelMath.odds({ PRIZES = { { key = "X", kind = "currency", weight = 0 } } })).to.equal(0)
		end)

		it("puts the featured row in the middle, else the rarest", function()
			expect(WheelMath.top(TEST).key).to.equal("C")
			local plain = { PRIZES = { TEST.PRIZES[1], TEST.PRIZES[2] } }
			expect(WheelMath.top(plain).key).to.equal("B")
		end)

		it("names a rarity from the chance only", function()
			expect(WheelMath.rarity(0.5).name).to.equal("Legendary")
			expect(WheelMath.rarity(4).name).to.equal("Epic")
			expect(WheelMath.rarity(9.99).name).to.equal("Rare")
			expect(WheelMath.rarity(24).name).to.equal("Uncommon")
			expect(WheelMath.rarity(60).name).to.equal("Common")
		end)
	end)

	describe("the highlight's run", function()
		it("always makes the whole turns and ends on the target", function()
			for from = 1, 7 do
				for target = 1, 7 do
					local hops = WheelMath.hops(from, target, 7, 3)
					expect(hops >= 21).to.equal(true)
					expect(WheelMath.slotAfter(from, hops, 7)).to.equal(target)
				end
			end
		end)

		it("never stands still, even with no turns", function()
			expect(WheelMath.hops(3, 3, 5, 0)).to.equal(5)
			expect(WheelMath.hops(1, 1, 0, 3)).to.equal(0)
		end)

		it("eases out and stays inside 0..1", function()
			expect(WheelMath.ease(-1)).to.equal(0)
			expect(WheelMath.ease(2)).to.equal(1)
			expect(WheelMath.ease(0.5) > 0.5).to.equal(true)
		end)

		it("prints a chance with no needless decimals", function()
			expect(WheelMath.formatPercent(40)).to.equal("40%")
			expect(WheelMath.formatPercent(12.5)).to.equal("12.5%")
			expect(WheelMath.formatPercent(0.5)).to.equal("0.5%")
			expect(WheelMath.formatPercent(33.333)).to.equal("33.33%")
		end)
	end)
end
