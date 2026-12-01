local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GamepassConfig = require(ReplicatedStorage.GamepassConfig)

return function()
	it("has unique keys, all indexed by ByKey", function()
		local seen = {}
		for _, def in ipairs(GamepassConfig.Passes) do
			expect(type(def.key)).to.equal("string")
			expect(seen[def.key]).to.equal(nil)
			seen[def.key] = true
			expect(GamepassConfig.ByKey[def.key]).to.equal(def)
		end
	end)

	it("never reuses a real pass id", function()
		local seen = {}
		for _, def in ipairs(GamepassConfig.Passes) do
			expect(type(def.id)).to.equal("number")
			if def.id ~= 0 then
				expect(seen[def.id]).to.equal(nil)
				seen[def.id] = true
			end
		end
	end)

	it("gives every pass a title, description and a price of at least 2 Robux", function()
		for _, def in ipairs(GamepassConfig.Passes) do
			expect(type(def.title)).to.equal("string")
			expect(type(def.description)).to.equal("string")
			expect(def.price >= 2).to.equal(true)
		end
	end)

	it("builds the Player attribute name from the key", function()
		expect(GamepassConfig.Attribute("VIP")).to.equal(GamepassConfig.ATTRIBUTE_PREFIX .. "VIP")
	end)

	it("only bundles keys that exist, never itself", function()
		for _, def in ipairs(GamepassConfig.Passes) do
			for _, key in ipairs(def.includes or {}) do
				expect(GamepassConfig.ByKey[key]).never.to.equal(nil)
				expect(key).never.to.equal(def.key)
			end
		end
	end)

	describe("Effective", function()
		local PASSES = {
			{ key = "A", id = 11 },
			{ key = "B", id = 12 },
			{ key = "PACK", id = 13, includes = { "A", "B" } },
		}

		it("gives what is owned and nothing else", function()
			local have = GamepassConfig.Effective({ A = true, B = false }, PASSES)
			expect(have.A).to.equal(true)
			expect(have.B).to.equal(nil)
			expect(have.PACK).to.equal(nil)
		end)

		it("counts a bundle as each pass it includes, once", function()
			local have = GamepassConfig.Effective({ PACK = true, A = true }, PASSES)
			expect(have.PACK).to.equal(true)
			expect(have.A).to.equal(true)
			expect(have.B).to.equal(true)
		end)

		it("never counts an unknown answer as owned", function()
			local have = GamepassConfig.Effective({ A = "yes", B = 1 }, PASSES)
			expect(next(have)).to.equal(nil)
		end)
	end)

	it("finds a pass by id, never by 0", function()
		expect(GamepassConfig.ById(0)).to.equal(nil)
		expect(GamepassConfig.ById("1")).to.equal(nil)
		for _, def in ipairs(GamepassConfig.Passes) do
			if def.id ~= 0 then
				expect(GamepassConfig.ById(def.id)).to.equal(def)
			end
		end
	end)
end
