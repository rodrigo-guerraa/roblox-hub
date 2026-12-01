local ReplicatedStorage = game:GetService("ReplicatedStorage")
local OnboardingChain = require(ReplicatedStorage.OnboardingChain)
local OnboardingConfig = require(ReplicatedStorage.OnboardingConfig)

return function()
	-- the rules are checked against fixed steps, so a game can change its own rows freely
	local TEST = {
		RETURNING_FIELDS = { "totalEarned", "items" },
		STEPS = {
			{ id = "move", text = "Move", events = { "Move" }, goal = 6, count = false, reward = 5, funnel = 2 },
			{ id = "get", text = "Get 3", events = { "Collect" }, goal = 3, count = true, reward = 10, funnel = 3 },
			{ id = "grow", text = "Level 5", attribute = "Level", goal = 5, count = true, reward = 20, funnel = 4 },
			{
				id = "hunt",
				text = "Catch a fish",
				events = { "Catch" },
				kinds = { "Fish" },
				goal = 1,
				count = false,
				reward = 15,
				funnel = 5,
			},
			{
				id = "open",
				text = "Open the shop",
				events = { "Opened" },
				kinds = { "Shop" },
				goal = 1,
				count = false,
				reward = 0,
				funnel = 6,
			},
		},
	}

	local function fresh()
		local state = OnboardingChain.new()
		OnboardingChain.arrive(state, {}, TEST)
		return state, {}
	end
	local function ids(list)
		local out = {}
		for _, step in list do
			table.insert(out, step.id)
		end
		return table.concat(out, ",")
	end
	local function track(state, have, event, kind, amount)
		OnboardingChain.track(state, have, event, kind, amount, TEST)
	end
	local function settle(state, have)
		return ids(OnboardingChain.settle(state, have, TEST))
	end

	describe("the shipped config", function()
		it("has unique ids, unique funnel numbers after the anchor, and something that counts", function()
			local seenIds, seenFunnel = {}, {}
			for _, step in OnboardingConfig.STEPS do
				expect(seenIds[step.id]).to.equal(nil)
				expect(seenFunnel[step.funnel]).to.equal(nil)
				seenIds[step.id] = true
				seenFunnel[step.funnel] = true
				expect(step.funnel > OnboardingConfig.FUNNEL_JOINED).to.equal(true)
				expect(step.goal >= 1).to.equal(true)
				expect(step.reward >= 0).to.equal(true)
				expect(step.events ~= nil or step.attribute ~= nil).to.equal(true)
				expect(#step.text <= 40).to.equal(true)
			end
		end)
	end)

	describe("arrival", function()
		it("treats a new save as a new player and starts at the first step", function()
			local state = OnboardingChain.new()
			expect(OnboardingChain.active(state)).to.equal(false)
			expect(OnboardingChain.arrive(state, { totalEarned = 0, items = {} }, TEST)).to.equal(true)
			expect(OnboardingChain.current(state, TEST).id).to.equal("move")
			expect(OnboardingChain.arrive(state, {}, TEST)).to.equal(false)
		end)

		it("finishes a returning player's save before it ever sees the chain", function()
			for _, data in { { totalEarned = 20 }, { items = { Sword = true } } } do
				local state = OnboardingChain.new()
				expect(OnboardingChain.arrive(state, data, TEST)).to.equal(false)
				expect(state.done).to.equal(true)
				expect(OnboardingChain.view(state, {}, TEST)).to.equal(nil)
			end
		end)

		it("keeps a new player mid-chain on a later visit, whatever they have by then", function()
			local state = OnboardingChain.clean({ step = 2, done = false, seen = true }, TEST)
			expect(OnboardingChain.arrive(state, { totalEarned = 900 }, TEST)).to.equal(false)
			expect(OnboardingChain.current(state, TEST).id).to.equal("grow")
		end)

		it("cleans a broken save", function()
			expect(OnboardingChain.clean(nil, TEST).step).to.equal(0)
			expect(OnboardingChain.clean("x", TEST).done).to.equal(false)
			expect(OnboardingChain.clean({ step = -4 }, TEST).step).to.equal(0)
			expect(OnboardingChain.clean({ step = 0 / 0 }, TEST).step).to.equal(0)
			expect(OnboardingChain.clean({ step = 1.9 }, TEST).step).to.equal(1)
			local over = OnboardingChain.clean({ step = 999 }, TEST)
			expect(over.step).to.equal(#TEST.STEPS)
			expect(over.done).to.equal(true)
		end)
	end)

	describe("progress", function()
		it("finishes one step at a time, in order", function()
			local state, have = fresh()
			track(state, have, "Move", nil, 3)
			expect(settle(state, have)).to.equal("")
			track(state, have, "Move", nil, 3)
			expect(settle(state, have)).to.equal("move")
			expect(settle(state, have)).to.equal("")
			expect(OnboardingChain.current(state, TEST).id).to.equal("get")
		end)

		it("skips ahead over steps done out of order, each finished once", function()
			local state, have = fresh()
			track(state, have, "Collect", nil, 5)
			OnboardingChain.setValue(state, have, "Level", 7, TEST)
			track(state, have, "Opened", "Shop")
			expect(settle(state, have)).to.equal("")
			track(state, have, "Move", nil, 50)
			expect(settle(state, have)).to.equal("move,get,grow")
			track(state, have, "Catch", "Fish")
			expect(settle(state, have)).to.equal("hunt,open")
			expect(state.done).to.equal(true)
			expect(settle(state, have)).to.equal("")
		end)

		it("counts only the listed kinds", function()
			local state, have = fresh()
			OnboardingChain.jump(state, 4, TEST)
			track(state, have, "Catch", "Boot")
			track(state, have, "Catch", nil)
			expect(settle(state, have)).to.equal("")
			track(state, have, "Catch", "Fish")
			expect(settle(state, have)).to.equal("hunt")
		end)

		it("ignores junk amounts and unknown events", function()
			local state, have = fresh()
			track(state, have, "Move", nil, 0 / 0)
			track(state, have, "Move", nil, -9)
			track(state, have, "Move", nil, math.huge)
			track(state, have, "Nonsense", nil, 99)
			expect(next(have)).to.equal(nil)
		end)

		it("follows an attribute both ways and caps it at the goal", function()
			local state, have = fresh()
			OnboardingChain.jump(state, 3, TEST)
			OnboardingChain.setValue(state, have, "Level", 4, TEST)
			expect(OnboardingChain.view(state, have, TEST).have).to.equal(4)
			OnboardingChain.setValue(state, have, "Level", 1, TEST)
			expect(OnboardingChain.view(state, have, TEST).have).to.equal(1)
			OnboardingChain.setValue(state, have, "Level", "9", TEST)
			expect(have.grow).to.equal(1)
			OnboardingChain.setValue(state, have, "Level", 80, TEST)
			expect(have.grow).to.equal(5)
			expect(settle(state, have)).to.equal("grow")
		end)

		it("is over for good after a skip, with nothing finished", function()
			local state, have = fresh()
			track(state, have, "Move", nil, 99)
			expect(OnboardingChain.skip(state)).to.equal(true)
			expect(settle(state, have)).to.equal("")
			expect(OnboardingChain.skip(state)).to.equal(false)
			expect(OnboardingChain.view(state, have, TEST)).to.equal(nil)
			expect(OnboardingChain.clean(state, TEST).done).to.equal(true)
		end)
	end)

	describe("helpers", function()
		it("describes the current step for the strip", function()
			local state, have = fresh()
			track(state, have, "Move", nil, 2)
			local view = OnboardingChain.view(state, have, TEST)
			expect(view.id).to.equal("move")
			expect(view.index).to.equal(1)
			expect(view.total).to.equal(#TEST.STEPS)
			expect(view.have).to.equal(2)
			expect(view.goal).to.equal(6)
		end)

		it("lists the attributes and windows the steps watch, and sums the rewards", function()
			expect(table.concat(OnboardingChain.attributes(TEST), ",")).to.equal("Level")
			expect(OnboardingChain.watchesWindow("Shop", TEST)).to.equal(true)
			expect(OnboardingChain.watchesWindow("Fish", TEST)).to.equal(false)
			expect(OnboardingChain.watchesWindow(42, TEST)).to.equal(false)
			expect(OnboardingChain.totalReward(TEST)).to.equal(50)
		end)
	end)
end
