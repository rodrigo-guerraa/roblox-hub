local ReplicatedStorage = game:GetService("ReplicatedStorage")
local OfferRules = require(ReplicatedStorage.OfferRules)
local OfferPromptsConfig = require(ReplicatedStorage.OfferPromptsConfig)

return function()
	local TEST = {
		LIMITS = { firstAfter = 180, gap = 300, perVisit = 3, combatSeconds = 8 },
		MOMENTS = {
			each = { every = 1, offers = {} },
			third = { every = 3, offers = {} },
			fast = { every = 1, burst = { count = 5, window = 90 }, offers = {} },
		},
	}
	local limits = TEST.LIMITS
	local function context(changes)
		local base = { hold = false, dead = false, sinceCombat = math.huge, policyKnown = true }
		for key, value in changes or {} do
			base[key] = value
		end
		return base
	end
	local function ready()
		return OfferRules.newState(0), limits.firstAfter + 1
	end
	local function why(state, now, ctx)
		return select(2, OfferRules.allowed(state, now, ctx, TEST))
	end

	describe("the shipped config", function()
		it("has sane limits and a candidate list on every moment", function()
			local shipped = OfferPromptsConfig.LIMITS
			expect(shipped.gap >= 60).to.equal(true)
			expect(shipped.perVisit >= 1).to.equal(true)
			expect(shipped.firstAfter >= 60).to.equal(true)
			for _, moment in OfferPromptsConfig.MOMENTS do
				expect(moment.every >= 1).to.equal(true)
				expect(type(moment.offers)).to.equal("table")
			end
		end)
	end)

	describe("moments", function()
		it("prompts only on every Nth happening, each moment counted apart", function()
			local state = OfferRules.newState(0)
			local turns = {}
			for index = 1, 6 do
				turns[index] = OfferRules.count(state, "third", TEST)
			end
			expect(table.concat({ tostring(turns[1]), tostring(turns[2]), tostring(turns[3]) }, ",")).to.equal(
				"false,false,true"
			)
			expect(turns[6]).to.equal(true)
			expect(OfferRules.count(state, "each", TEST)).to.equal(true)
			expect(state.counts.third).to.equal(6)
			expect(state.counts.each).to.equal(1)
		end)

		it("ignores an unknown moment", function()
			local state = OfferRules.newState(0)
			expect(OfferRules.count(state, "nonsense", TEST)).to.equal(false)
			expect(OfferRules.burst(state, "nonsense", 0, 1, TEST)).to.equal(false)
			expect(state.counts.nonsense).to.equal(nil)
		end)

		it("sees a burst only inside its window, then starts over", function()
			local state = OfferRules.newState(0)
			for index = 1, 4 do
				expect(OfferRules.burst(state, "fast", index, 1, TEST)).to.equal(false)
			end
			expect(OfferRules.burst(state, "fast", 5, 1, TEST)).to.equal(true)
			expect(#state.bursts.fast).to.equal(0)
			local slow = OfferRules.newState(0)
			for index = 1, 15 do
				expect(OfferRules.burst(slow, "fast", index * 90, 1, TEST)).to.equal(false)
			end
		end)

		it("counts several at once, ignores junk, and passes moments without a burst", function()
			local state = OfferRules.newState(0)
			expect(OfferRules.burst(state, "fast", 10, 5, TEST)).to.equal(true)
			expect(OfferRules.burst(state, "fast", 11, 0, TEST)).to.equal(false)
			expect(OfferRules.burst(state, "fast", 12, -4, TEST)).to.equal(false)
			expect(OfferRules.burst(state, "fast", 13, 1e9, TEST)).to.equal(true)
			expect(OfferRules.burst(state, "each", 14, 0, TEST)).to.equal(true)
		end)
	end)

	describe("limits", function()
		it("allows a prompt when nothing is in the way", function()
			local state, now = ready()
			expect(why(state, now, context())).to.equal("ok")
		end)

		it("holds back when held, dead, in a fight or before the policy answer", function()
			local state, now = ready()
			expect(why(state, now, context({ hold = true }))).to.equal("hold")
			expect(why(state, now, context({ dead = true }))).to.equal("dead")
			expect(why(state, now, context({ policyKnown = false }))).to.equal("policy")
			expect(why(state, now, context({ sinceCombat = limits.combatSeconds - 0.1 }))).to.equal("combat")
			expect(why(state, now, context({ sinceCombat = limits.combatSeconds }))).to.equal("ok")
		end)

		it("gives none in the first minutes of a visit", function()
			local state = OfferRules.newState(100)
			expect(why(state, 100 + limits.firstAfter - 1, context())).to.equal("early")
			expect(why(state, 100 + limits.firstAfter, context())).to.equal("ok")
		end)

		it("leaves a gap after a prompt, bought or closed, and stops after the visit's share", function()
			local state, now = ready()
			OfferRules.record(state, now)
			expect(why(state, now + limits.gap - 1, context())).to.equal("gap")
			for index = 1, limits.perVisit - 1 do
				local at = now + index * limits.gap
				expect(why(state, at, context())).to.equal("ok")
				OfferRules.record(state, at)
			end
			expect(why(state, now + 99 * limits.gap, context())).to.equal("visit")
			expect(state.shown).to.equal(limits.perVisit)
		end)
	end)
end
