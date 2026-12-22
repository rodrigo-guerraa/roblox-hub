local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.LimitedOffersConfig)
local Rules = require(ReplicatedStorage.LimitedOfferRules)

return function()
	local function offer(changes)
		local made =
			{ key = "Test", title = "Test", opens = "join", seconds = 100, grace = 20, once = true, products = {} }
		for name, value in changes or {} do
			made[name] = value
		end
		return made
	end

	describe("LimitedOfferRules windows", function()
		it("opens a join offer for a new player and never for a returning one", function()
			local fresh = Rules.entry(offer(), nil, false)
			expect(Rules.left(offer(), fresh)).to.equal(100)
			local back = Rules.entry(offer(), nil, true)
			expect(Rules.isOpen(offer(), back, 20)).to.equal(false)
		end)

		it("knows a returning save", function()
			local fields = { "totalEarned", "items" }
			for _, save in { {}, { totalEarned = 0, items = {} }, { totalEarned = 0 / 0 }, "x" } do
				expect(Rules.returning(save, fields)).to.equal(false)
			end
			expect(Rules.returning({ totalEarned = 1 }, fields)).to.equal(true)
			expect(Rules.returning({ items = { Sword = true } }, fields)).to.equal(true)
		end)

		it("opens a milestone offer once ever", function()
			local milestone = offer({ opens = "milestone" })
			local entry = Rules.entry(milestone, nil, true)
			expect(Rules.isOpen(milestone, entry)).to.equal(false)
			expect(Rules.open(entry)).to.equal(true)
			expect(Rules.isOpen(milestone, entry)).to.equal(true)
			Rules.step(milestone, entry, 500)
			expect(Rules.open(entry)).to.equal(false)
			expect(Rules.isOpen(milestone, entry)).to.equal(false)
		end)

		it("ends on time played, with a grace for receipts only", function()
			local entry = Rules.entry(offer(), nil, false)
			Rules.step(offer(), entry, 100)
			expect(Rules.left(offer(), entry)).to.equal(0)
			expect(Rules.isOpen(offer(), entry)).to.equal(false)
			expect(Rules.isOpen(offer(), entry, 20)).to.equal(true)
			Rules.step(offer(), entry, 20)
			expect(Rules.isOpen(offer(), entry, 20)).to.equal(false)
			Rules.step(offer(), entry, 50)
			expect(entry.played).to.equal(120)
		end)

		it("does not count junk time, nor time before it opens", function()
			local entry = Rules.entry(offer(), nil, false)
			for _, elapsed in { 0, -5, 0 / 0 } do
				Rules.step(offer(), entry, elapsed)
			end
			expect(entry.played).to.equal(0)
			local waiting = Rules.entry(offer({ opens = "milestone" }), nil, false)
			Rules.step(offer(), waiting, 10)
			expect(waiting.played).to.equal(0)
		end)

		it("closes a once offer when bought and leaves a repeatable one open", function()
			local entry = Rules.entry(offer(), nil, false)
			entry.bought = true
			expect(Rules.isOpen(offer(), entry, 20)).to.equal(false)
			expect(Rules.isOpen(offer({ once = false }), entry)).to.equal(true)
		end)

		it("ends the window when a saved count is broken, and keeps a good one", function()
			for _, played in { "x", -1, 0 / 0 } do
				local entry = Rules.entry(offer(), { opened = true, played = played }, false)
				expect(Rules.isOpen(offer(), entry, 20)).to.equal(false)
			end
			local entry = Rules.entry(offer(), { opened = true, played = 40, shown = true }, true)
			expect(Rules.left(offer(), entry)).to.equal(60)
			expect(entry.shown).to.equal(true)
		end)
	end)

	describe("LimitedOfferRules packs", function()
		local pack = {
			key = "Pack",
			id = 0,
			price = 50,
			title = "Pack",
			items = { { kind = "currency", label = "", worth = 80 }, { kind = "spins", label = "", worth = 45 } },
		}

		it("adds up what a pack is worth in whole times its price", function()
			local total, times = Rules.value(pack)
			expect(total).to.equal(125)
			expect(times).to.equal(2)
		end)

		it("is a paid random item when any item is", function()
			expect(Rules.isRandom(pack, { spins = true }, {})).to.equal(true)
			expect(Rules.isRandom(pack, {}, { currency = true })).to.equal(true)
			expect(Rules.isRandom(pack, { other = true }, {})).to.equal(false)
		end)

		it("writes the time left", function()
			expect(Rules.clock(0)).to.equal("0:00")
			expect(Rules.clock(61.2)).to.equal("1:02")
			expect(Rules.clock(3600)).to.equal("1:00:00")
		end)
	end)

	describe("LimitedOffersConfig", function()
		it("has unique keys, real windows and something in every pack", function()
			local offers, products = {}, {}
			for _, entry in Config.OFFERS do
				expect(offers[entry.key]).to.equal(nil)
				offers[entry.key] = true
				expect(entry.opens == "join" or entry.opens == "milestone").to.equal(true)
				expect(entry.seconds > 0 and entry.grace >= 0).to.equal(true)
				expect(#entry.products >= 1 and #entry.products <= 3).to.equal(true)
				for _, product in entry.products do
					expect(products[product.key]).to.equal(nil)
					products[product.key] = true
					expect(product.price > 0).to.equal(true)
					expect(#product.items >= 1 and #product.items <= 5).to.equal(true)
				end
			end
		end)
	end)
end
