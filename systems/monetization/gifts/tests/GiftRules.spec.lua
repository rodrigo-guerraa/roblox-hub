return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local GiftConfig = require(ReplicatedStorage.GiftConfig)
	local GiftRules = require(ReplicatedStorage.GiftRules)

	it("has unique keys and never lists a random kind", function()
		local seen = {}
		for _, item in GiftConfig.ITEMS do
			expect(seen[item.key]).to.equal(nil)
			seen[item.key] = true
			expect(GiftConfig.RANDOM_KINDS[item.kind]).to.equal(nil)
			expect(GiftRules.find(item.key)).to.equal(item)
		end
	end)

	it("finds nothing for junk keys", function()
		for _, junk in { 5, true, {}, "nope", "" } do
			expect(GiftRules.find(junk)).to.equal(nil)
		end
		expect(GiftRules.find(nil)).to.equal(nil)
	end)

	it("sells only created products without a random roll", function()
		expect(GiftRules.sellable({ id = 0, kind = "currency" })).to.equal(false)
		expect(GiftRules.sellable({ id = 5, kind = "spins" })).to.equal(false)
		expect(GiftRules.sellable({ id = 5, kind = "currency" })).to.equal(true)
		expect(GiftRules.sellable(nil)).to.equal(false)
	end)

	it("repairs its own saved fields and leaves the rest", function()
		local save = GiftRules.clean({ giftsIn = "junk", giftsOut = { 1 }, currency = 3 })
		expect(#save.giftsIn).to.equal(0)
		expect(#save.giftsOut).to.equal(1)
		expect(type(save.giftPending)).to.equal("table")
		expect(save.currency).to.equal(3)
	end)

	it("holds a paid prompt's place only for a while", function()
		expect(GiftRules.paidLately({ paid = 100 }, 101)).to.equal(true)
		expect(GiftRules.paidLately({ paid = 100 }, 100 + GiftConfig.PAID_SECONDS)).to.equal(false)
		expect(GiftRules.paidLately({}, 101)).to.equal(false)
		expect(GiftRules.paidLately(nil, 101)).to.equal(false)
	end)

	it("records an arrival under an id of its own", function()
		expect(GiftRules.arrivalId("abc")).never.to.equal("abc")
		expect(GiftRules.arrivalId("abc")).to.equal(GiftRules.arrivalId("abc"))
	end)
end
