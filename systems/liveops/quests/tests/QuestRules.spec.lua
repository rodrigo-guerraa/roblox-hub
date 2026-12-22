local ReplicatedStorage = game:GetService("ReplicatedStorage")
local QuestRules = require(ReplicatedStorage.QuestRules)
local QuestConfig = require(ReplicatedStorage.QuestConfig)

return function()
	local TEST = {
		SLOTS = 3,
		HOUR = 3600,
		MAX_LEVEL = 100,
		RATE = { base = 10, perLevel = 1, least = 5 },
		QUICK = {
			{ id = "a", event = "A", text = "Do %d A", amount = { 2, 1, 10, 5 }, per = 1, minutes = 1 },
			{ id = "b", event = "B", text = "Do %d B", amount = { 1, 0, 1, 1 }, per = 1, minutes = 0 },
			{
				id = "t",
				event = "Alive",
				text = "Play %d minutes",
				amount = { 2, 0, 1, 2 },
				per = 60,
				clock = true,
				minutes = 1,
			},
			{
				id = "k",
				event = "Gather",
				kinds = {
					{ id = "Wood", one = "log", many = "logs" },
					{ id = "Stone", one = "stone", many = "stones" },
				},
				text = "Gather %d %s",
				amount = { 3, 0, 1, 3 },
				per = 1,
				minutes = 1,
			},
		},
		HOURLY = {
			{ id = "h1", event = "A", text = "Do %d A", amount = { 10, 0, 1, 10 }, per = 1, total = 10 },
			{ id = "h2", event = "B", text = "Do %d B", amount = { 10, 0, 1, 10 }, per = 1, total = 10 },
			{ id = "h3", event = "C", text = "Do %d C", amount = { 10, 0, 1, 10 }, per = 1, total = 10 },
			{ id = "h4", event = "D", text = "Do %d D", amount = { 10, 0, 1, 10 }, per = 1, total = 10 },
		},
	}
	local function none()
		return { level = 1, taken = {}, kinds = {} }
	end

	describe("the shipped config", function()
		it("has unique ids, enough hourly templates, and templates that build", function()
			local seen = {}
			for _, list in { QuestConfig.QUICK, QuestConfig.HOURLY } do
				for _, row in list do
					expect(seen[row.id]).to.equal(nil)
					seen[row.id] = true
					local kind = row.kinds and row.kinds[1].id or nil
					local quest = QuestRules.build(row.id, 1, kind)
					expect(quest).never.to.equal(nil)
					expect(quest.goal >= 1).to.equal(true)
					expect(quest.reward >= QuestConfig.RATE.least).to.equal(true)
				end
			end
			expect(#QuestConfig.HOURLY >= QuestConfig.SLOTS).to.equal(true)
			expect(#QuestConfig.QUICK > QuestConfig.SLOTS).to.equal(true)
		end)
	end)

	describe("building", function()
		it("grows the amount with level up to the cap, and pays by the rate", function()
			local low = QuestRules.build("a", 1, nil, TEST)
			expect(low.goal).to.equal(2)
			expect(low.text).to.equal("Do 2 A")
			expect(low.reward).to.equal(22)
			expect(QuestRules.build("a", 25, nil, TEST).goal).to.equal(4)
			expect(QuestRules.build("a", 9999, nil, TEST).goal).to.equal(5)
		end)

		it("never pays under the floor and counts a minute as 60 seconds", function()
			expect(QuestRules.build("b", 1, nil, TEST).reward).to.equal(5)
			local timed = QuestRules.build("t", 1, nil, TEST)
			expect(timed.goal).to.equal(120)
			expect(timed.clock).to.equal(true)
		end)

		it("names its kind, and refuses a kind it does not know", function()
			expect(QuestRules.build("k", 1, "Stone", TEST).text).to.equal("Gather 3 stones")
			expect(QuestRules.build("k", 1, "Gold", TEST)).to.equal(nil)
			expect(QuestRules.build("nope", 1, nil, TEST)).to.equal(nil)
		end)

		it("treats junk levels as level 1", function()
			expect(QuestRules.cleanLevel(0 / 0, TEST)).to.equal(1)
			expect(QuestRules.cleanLevel("9", TEST)).to.equal(1)
			expect(QuestRules.cleanLevel(-5, TEST)).to.equal(1)
			expect(QuestRules.cleanLevel(1e9, TEST)).to.equal(100)
		end)
	end)

	describe("progress", function()
		it("counts only its event and kind, and finishes once", function()
			local quest = QuestRules.build("k", 1, "Wood", TEST)
			expect(QuestRules.matches(quest, "Gather", "Stone", TEST)).to.equal(false)
			expect(QuestRules.matches(quest, "Other", "Wood", TEST)).to.equal(false)
			expect(QuestRules.matches(quest, "Gather", "Wood", TEST)).to.equal(true)
			expect(QuestRules.advance(quest, 2)).to.equal(false)
			expect(QuestRules.advance(quest, 5)).to.equal(true)
			expect(quest.have).to.equal(3)
			expect(QuestRules.advance(quest, 1)).to.equal(false)
			expect(QuestRules.matches(quest, "Gather", "Wood", TEST)).to.equal(false)
		end)

		it("ignores junk amounts", function()
			local quest = QuestRules.build("a", 1, nil, TEST)
			for _, amount in { 0, -3, 0 / 0, math.huge, "5" } do
				expect(QuestRules.advance(quest, amount)).to.equal(false)
			end
			expect(quest.have).to.equal(0)
		end)
	end)

	describe("dealing quick quests", function()
		it("never deals a template the player already holds", function()
			local context = none()
			context.taken = { a = true, b = true, t = true }
			for roll = 0, 0.99, 0.11 do
				expect(QuestRules.quick(context, roll, roll, TEST).id).to.equal("k")
			end
			context.taken.k = true
			expect(QuestRules.quick(context, 0.5, 0.5, TEST)).to.equal(nil)
		end)

		it("avoids the template it replaces while there is another choice", function()
			local context = none()
			context.taken = { a = true, b = true }
			context.avoid = "t"
			expect(QuestRules.quick(context, 0, 0, TEST).id).to.equal("k")
			context.taken.k = true
			expect(QuestRules.quick(context, 0, 0, TEST).id).to.equal("t")
		end)

		it("names a kind no other quest names", function()
			local context = none()
			context.taken = { a = true, b = true, t = true }
			context.kinds = { Wood = true }
			expect(QuestRules.quick(context, 0, 0, TEST).kind).to.equal("Stone")
		end)
	end)

	describe("hourly", function()
		it("gives every server the same set for an hour, different templates inside it", function()
			local first = QuestRules.hourlySet(493000, TEST)
			expect(#first).to.equal(3)
			expect(table.concat(QuestRules.hourlySet(493000, TEST), ",")).to.equal(table.concat(first, ","))
			expect(first[1] ~= first[2] and first[2] ~= first[3] and first[1] ~= first[3]).to.equal(true)
			local changed = false
			for hour = 493001, 493010 do
				changed = changed or table.concat(QuestRules.hourlySet(hour, TEST), ",") ~= table.concat(first, ",")
			end
			expect(changed).to.equal(true)
		end)

		it("works out the hour from Unix seconds", function()
			expect(QuestRules.hourOf(7199, TEST)).to.equal(1)
			expect(QuestRules.hourOf(7200, TEST)).to.equal(2)
			expect(QuestRules.hourOf(0 / 0, TEST)).to.equal(0)
		end)

		it("restores this hour's progress and payments, and starts fresh in another hour", function()
			local list = QuestRules.hourly(10, 7, TEST)
			QuestRules.advance(list[1], 4)
			QuestRules.advance(list[2], 99)
			local saved = QuestRules.pack(10, 7, list, TEST)
			local back, made = QuestRules.restore(saved, 10, 50, TEST)
			expect(made).to.equal(7)
			expect(back[1].have).to.equal(4)
			expect(back[2].done).to.equal(true)
			expect(back[3].have).to.equal(0)
			local fresh = QuestRules.restore(saved, 11, 50, TEST)
			for _, quest in fresh do
				expect(quest.have).to.equal(0)
				expect(quest.done).to.equal(false)
			end
		end)

		it("knows when every quest of a list is done", function()
			expect(QuestRules.allDone({})).to.equal(false)
			expect(QuestRules.allDone({ { done = true }, { done = false } })).to.equal(false)
			expect(QuestRules.allDone({ { done = true }, { done = true } })).to.equal(true)
		end)

		it("survives a broken save", function()
			for _, saved in
				{ nil, "x", { hour = 10 }, { hour = 10, level = 0 / 0 }, { hour = 10, level = 3, have = "x" } }
			do
				local list = QuestRules.restore(saved, 10, 3, TEST)
				expect(#list).to.equal(3)
			end
		end)
	end)
end
