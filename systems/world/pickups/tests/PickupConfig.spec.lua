local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PickupConfig = require(ReplicatedStorage.PickupConfig)

return function()
	describe("PickupConfig.KINDS", function()
		it("has ordered kinds with unique ids", function()
			expect(#PickupConfig.KINDS >= 1).to.equal(true)
			for index, kind in PickupConfig.KINDS do
				expect(PickupConfig.ById[kind.id]).to.equal(index)
				expect(kind.size > 0).to.equal(true)
				expect(kind.value > 0).to.equal(true)
			end
		end)
	end)

	describe("PickupConfig.whole", function()
		it("grants whole points and carries the fraction, losing nothing", function()
			local points, carry = PickupConfig.whole(0, 0.5)
			expect(points).to.equal(0)
			expect(carry).to.equal(0.5)
			points, carry = PickupConfig.whole(carry, 0.5)
			expect(points).to.equal(1)
			expect(carry).to.equal(0)
			local granted, left = 0, 0
			for _ = 1, 1000 do
				points, left = PickupConfig.whole(left, 0.3)
				granted += points
			end
			expect(math.abs(granted + left - 300) < 1e-3).to.equal(true)
			points, carry = PickupConfig.whole(0 / 0, -4)
			expect(points).to.equal(0)
			expect(carry).to.equal(0)
		end)
	end)

	describe("PickupConfig pickup and magnet", function()
		it("clamps pickupRadius between least and most", function()
			local pickup = PickupConfig.PICKUP
			expect(PickupConfig.pickupRadius(0)).to.equal(pickup.least)
			expect(PickupConfig.pickupRadius(nil)).to.equal(pickup.least)
			expect(PickupConfig.pickupRadius(0 / 0)).to.equal(pickup.least)
			expect(PickupConfig.pickupRadius(1000)).to.equal(pickup.most)
			expect(PickupConfig.pickupRadius(12) > PickupConfig.pickupRadius(4)).to.equal(true)
		end)

		it("sweeps a moving segment without tunneling", function()
			expect(PickupConfig.inSegment(0, 10, 0, 25, 10, 0, 12, 11, 2, 4)).to.equal(true)
			expect(PickupConfig.inSegment(0, 10, 0, 25, 10, 0, 12, 11, 5, 4)).to.equal(false)
			expect(PickupConfig.inSegment(0, 10, 0, 25, 22, 0, 12.5, 16, 0, 4)).to.equal(true)
			expect(PickupConfig.inSegment(0, 10, 0, 25, 22, 0, 2, 22, 0, 4)).to.equal(false)
			expect(PickupConfig.inSegment(0, 10, 0, 10, 10, 0, 5, 10, 0, 0 / 0)).to.equal(false)
		end)

		it("extends magnetRadius past pickupRadius and leans smoothly", function()
			local pickup = PickupConfig.pickupRadius(4)
			local magnet = PickupConfig.magnetRadius(4)
			expect(magnet > pickup).to.equal(true)
			expect(PickupConfig.magnetLean(magnet, pickup, magnet)).to.equal(0)
			expect(PickupConfig.magnetLean(pickup, pickup, magnet)).to.equal(1)
			local mid = PickupConfig.magnetLean((pickup + magnet) / 2, pickup, magnet)
			expect(mid > 0 and mid < PickupConfig.MAGNET.lean).to.equal(true)
			expect(PickupConfig.magnetLean(0 / 0, pickup, magnet)).to.equal(0)
		end)
	end)

	describe("PickupConfig.allow", function()
		it("enforces the token bucket burst and refill rate", function()
			local limit = PickupConfig.LIMIT
			local taken, left = PickupConfig.allow(limit.burst, 0, 7)
			expect(taken).to.equal(7)
			expect(left).to.equal(limit.burst - 7)
			taken = PickupConfig.allow(0, 0, 5)
			expect(taken).to.equal(0)
			taken = PickupConfig.allow(0, 1, 5)
			expect(taken).to.equal(math.min(limit.perSecond, 5))
			taken, left = PickupConfig.allow(limit.burst, 999, 500)
			expect(taken).to.equal(limit.burst)
			expect(left).to.equal(0)
		end)
	end)

	describe("PickupConfig.idleEvery", function()
		local idle = PickupConfig.IDLE

		it("moves a near item in view, or just beside the camera, every frame", function()
			expect(PickupConfig.idleEvery(0, 0, -20, 20)).to.equal(1)
			expect(PickupConfig.idleEvery(idle.near, 0, 0, 0)).to.equal(1)
			expect(PickupConfig.idleEvery(10, 0, idle.behind, -idle.behind)).to.equal(1)
		end)

		it("moves a far one, or one behind the camera, every few frames", function()
			expect(PickupConfig.idleEvery(0, 0, -(idle.near + 1), idle.near + 1)).to.equal(idle.every)
			expect(PickupConfig.idleEvery(0, 0, idle.behind + 1, -(idle.behind + 1))).to.equal(idle.every)
		end)
	end)

	describe("PickupConfig.pack", function()
		it("round-trips items to an eighth of a stud and rejects bad buffers", function()
			local list = {
				{ id = 1, x = -612.37, y = 4.6, z = 398.02, kind = 1 },
				{ id = 65535, x = 700, y = 94.99, z = -700, kind = 4 },
			}
			local back = PickupConfig.unpack(PickupConfig.pack(list))
			expect(#back).to.equal(2)
			for index, item in list do
				expect(back[index].id).to.equal(item.id)
				expect(back[index].kind).to.equal(item.kind)
				expect(math.abs(back[index].x - item.x) <= 0.0626).to.equal(true)
				expect(math.abs(back[index].y - item.y) <= 0.0626).to.equal(true)
				expect(math.abs(back[index].z - item.z) <= 0.0626).to.equal(true)
			end
			local ids = PickupConfig.unpackIds(PickupConfig.packIds({ 5, 9, 65535 }))
			expect(#ids).to.equal(3)
			expect(ids[3]).to.equal(65535)
			expect(#PickupConfig.unpack("junk")).to.equal(0)
			expect(#PickupConfig.unpack(buffer.create(10))).to.equal(0)
			expect(#PickupConfig.unpackIds(nil)).to.equal(0)
			expect(#PickupConfig.unpackIds(buffer.create(3))).to.equal(0)
		end)
	end)
end
