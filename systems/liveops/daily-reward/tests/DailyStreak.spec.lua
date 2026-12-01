local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DailyStreak = require(ReplicatedStorage.DailyStreak)
local DailyRewardConfig = require(ReplicatedStorage.DailyRewardConfig)

return function()
	local REWARDS = { 10, 20, 30 }

	describe("the shipped config", function()
		it("pays something every day and never less on a later day", function()
			local rewards = DailyRewardConfig.REWARDS
			expect(#rewards >= 1).to.equal(true)
			for index, amount in rewards do
				expect(amount > 0).to.equal(true)
				if index > 1 then
					expect(amount >= rewards[index - 1]).to.equal(true)
				end
			end
		end)
	end)

	describe("next", function()
		it("starts at day one for a new or broken save", function()
			for _, saved in { {}, { date = 5, streak = "x" }, "nope", { date = "2026-11-10", streak = 0 / 0 } } do
				local ready, day, amount = DailyStreak.next(saved, "2026-11-15", "2026-11-14", REWARDS)
				expect(ready).to.equal(true)
				expect(day).to.equal(1)
				expect(amount).to.equal(10)
			end
			expect((DailyStreak.next(nil, "2026-11-15", "2026-11-14", REWARDS))).to.equal(true)
		end)

		it("cannot be claimed twice on the same day", function()
			local ready, day =
				DailyStreak.next({ date = "2026-11-15", streak = 3 }, "2026-11-15", "2026-11-14", REWARDS)
			expect(ready).to.equal(false)
			expect(day).to.equal(3)
		end)

		it("grows on the next day and resets after a missed one", function()
			local ready, day, amount =
				DailyStreak.next({ date = "2026-11-14", streak = 2 }, "2026-11-15", "2026-11-14", REWARDS)
			expect(ready).to.equal(true)
			expect(day).to.equal(3)
			expect(amount).to.equal(30)
			ready, day, amount =
				DailyStreak.next({ date = "2026-11-12", streak = 2 }, "2026-11-15", "2026-11-14", REWARDS)
			expect(ready).to.equal(true)
			expect(day).to.equal(1)
			expect(amount).to.equal(10)
		end)

		it("stays at the last amount on a long streak", function()
			local _, day, amount =
				DailyStreak.next({ date = "2026-11-14", streak = 40 }, "2026-11-15", "2026-11-14", REWARDS)
			expect(day).to.equal(41)
			expect(amount).to.equal(30)
		end)
	end)

	describe("dates", function()
		it("gives UTC today and yesterday, across a month and a year", function()
			local today, yesterday = DailyStreak.dates(1767225600) -- 2026-01-01 00:00 UTC
			expect(today).to.equal("2026-01-01")
			expect(yesterday).to.equal("2025-12-31")
		end)

		it("counts down to the next UTC midnight", function()
			expect(DailyStreak.untilNext(1767225600)).to.equal(86400)
			expect(DailyStreak.untilNext(1767225600 + 86399)).to.equal(1)
		end)
	end)
end
