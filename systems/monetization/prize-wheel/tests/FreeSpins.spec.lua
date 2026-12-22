local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FreeSpins = require(ReplicatedStorage.FreeSpins)
local PrizeWheelConfig = require(ReplicatedStorage.PrizeWheelConfig)

return function()
	local DAY, NEXT = "2026-01-01", "2026-01-02"
	local RULES = {
		playtime = { every = 60, perDay = 2, idle = 60, moved = 4 },
		quests = { spins = 1, perDay = 2 },
		streak = { day = 7, spins = 1, repeats = true },
		restrictedCurrency = 100,
	}

	local function playFor(state, seconds, today)
		local spins = 0
		for _ = 1, seconds do
			spins += FreeSpins.play(state, 1, today, RULES)
		end
		return spins
	end

	describe("FreeSpins", function()
		it("gives nothing with the shipped settings: every source is off until a game turns it on", function()
			local state = FreeSpins.clean(nil)
			state.played = PrizeWheelConfig.FREE_SPINS.playtime.every
			expect(FreeSpins.play(state, 1, DAY)).to.equal(0)
			expect(FreeSpins.playLeft(state, DAY)).to.equal(nil)
			expect(FreeSpins.quests(state, 5, DAY)).to.equal(0)
			for day = 0, 30 do
				expect(FreeSpins.streak(day)).to.equal(0)
			end
		end)

		it("turns a missing or broken save into nothing done", function()
			for _, saved in { "x", {}, { day = 4, played = -3, playGiven = 0 / 0, questHour = math.huge } } do
				local state = FreeSpins.clean(saved)
				expect(state.day).to.equal("")
				expect(state.played).to.equal(0)
				expect(state.playGiven).to.equal(0)
				expect(state.questHour).to.equal(0)
				expect(state.questGiven).to.equal(0)
			end
		end)

		it("pays one spin per `every` seconds of play", function()
			local state = FreeSpins.clean(nil)
			expect(playFor(state, 59, DAY)).to.equal(0)
			expect(FreeSpins.playLeft(state, DAY, RULES)).to.equal(1)
			expect(playFor(state, 1, DAY)).to.equal(1)
			expect(state.played).to.equal(0)
		end)

		it("stops at the day's cap and starts again the next UTC day", function()
			local state = FreeSpins.clean(nil)
			expect(playFor(state, 60 * 5, DAY)).to.equal(2)
			expect(FreeSpins.playLeft(state, DAY, RULES)).to.equal(nil)
			expect(state.played).to.equal(0)
			expect(FreeSpins.playLeft(state, NEXT, RULES)).to.equal(60)
			expect(playFor(state, 60, NEXT)).to.equal(1)
		end)

		it("keeps progress over a day change and refuses bad or huge steps", function()
			local state = FreeSpins.clean({ day = DAY, played = 10 })
			FreeSpins.play(state, 1, NEXT, RULES)
			expect(state.played).to.equal(11)
			expect(FreeSpins.play(state, 0 / 0, NEXT, RULES)).to.equal(0)
			expect(FreeSpins.play(state, -50, NEXT, RULES)).to.equal(0)
			expect(FreeSpins.play(state, 10 ^ 9, NEXT, RULES)).to.equal(0)
			expect(state.played).to.equal(11 + FreeSpins.MAX_STEP)
		end)

		it("pays a full set of hourly quests once per hour, up to the day's cap", function()
			local state = FreeSpins.clean(nil)
			expect(FreeSpins.quests(state, 100, DAY, RULES)).to.equal(1)
			expect(FreeSpins.quests(state, 100, DAY, RULES)).to.equal(0)
			expect(FreeSpins.quests(state, 101, DAY, RULES)).to.equal(1)
			expect(FreeSpins.quests(state, 102, DAY, RULES)).to.equal(0)
			expect(FreeSpins.quests(state, 103, NEXT, RULES)).to.equal(1)
		end)

		it("pays the streak's spin day and, when it repeats, every such day after", function()
			for day = 1, 6 do
				expect(FreeSpins.streak(day, RULES)).to.equal(0)
			end
			expect(FreeSpins.streak(7, RULES)).to.equal(1)
			expect(FreeSpins.streak(8, RULES)).to.equal(0)
			expect(FreeSpins.streak(14, RULES)).to.equal(1)
			local once = table.clone(RULES)
			once.streak = { day = 7, spins = 1, repeats = false }
			expect(FreeSpins.streak(14, once)).to.equal(0)
		end)
	end)
end
