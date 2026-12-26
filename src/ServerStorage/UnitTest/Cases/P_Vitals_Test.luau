-- Stamina and ultimate meters: rules only, no bodies.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Vitals = require(Core.Vitals)
	local Weapons = require(Core.Weapons)
	local expect = t.expect

	-- A weapon with an ultimate, whatever the real ones look like at the moment.
	local function armed(test: () -> ())
		local w = Weapons.get("Longsword")
		local ultimate, charge = w.ultimate, w.charge
		w.ultimate, w.charge = "Slash", 0.25
		local ok, why = pcall(test)
		w.ultimate, w.charge = ultimate, charge
		assert(ok, why)
	end

	t.test("stamina: three rolls from full, never below zero, and what cannot be paid costs nothing", function()
		local v = Vitals.new()
		for i = 1, 3 do expect.truthy(Vitals.spend(v, Vitals.ROLL), `roll {i}`) end
		expect.near(v.stamina, Vitals.MAX - 3 * Vitals.ROLL, 1e-9)
		expect.truthy(not Vitals.spend(v, Vitals.ROLL), "the fourth")
		expect.near(v.stamina, Vitals.MAX - 3 * Vitals.ROLL, 1e-9)
		Vitals.step(v, 0.1)
		local rest = v.rest
		expect.truthy(not Vitals.spend(v, Vitals.ROLL)); expect.equal(v.rest, rest, "being refused does not delay it")
		expect.truthy(Vitals.spend(v, 0)); expect.equal(v.rest, rest, "nor does what is free")
	end)

	t.test("stamina: comes back after the delay, up to its most, at any step length", function()
		local function after(seconds, dt)
			local v = Vitals.new()
			for _ = 1, 3 do Vitals.spend(v, Vitals.ROLL) end
			local left = seconds
			while left > 1e-9 do
				local step = math.min(dt, left)
				Vitals.step(v, step)
				left -= step
			end
			return v.stamina
		end
		expect.near(after(Vitals.DELAY, 1 / 60), 10, 1e-6, "not before the delay is over")
		for _, dt in { 1 / 240, 1 / 60, 1 / 13, 0.5, 2 } do
			expect.near(after(2, dt), 10 + (2 - Vitals.DELAY) * Vitals.REGEN, 1e-6, `dt {dt}`)
			expect.equal(after(30, dt), Vitals.MAX)
		end
	end)

	t.test("meter: only real damage of its own weapon fills it, it stays full, and using it empties it", function()
		armed(function()
			local v = Vitals.new()
			for _, nothing in { 0, -1, 0 / 0 } do expect.truthy(not Vitals.earn(v, "Longsword", nothing)) end
			expect.truthy(not Vitals.unleash(v, "Longsword"), "empty")
			expect.truthy(Vitals.earn(v, "Longsword", 1)); expect.near(v.meters.Longsword, 0.25, 1e-9)
			expect.truthy(not Vitals.earn(v, "Kick", 5), "a kick has none"); expect.truthy(not Vitals.earn(v, "nothing", 5))
			Vitals.earn(v, "Longsword", 2.99)
			expect.truthy(not Vitals.unleash(v, "Longsword"), "almost is not full"); expect.near(v.meters.Longsword, 0.9975, 1e-9)
			Vitals.earn(v, "Longsword", 50)
			expect.equal(v.meters.Longsword, 1)
			expect.truthy(not Vitals.earn(v, "Longsword", 1), "full")
			Vitals.step(v, 1000)
			expect.truthy(Vitals.full(v, "Longsword"), "waits as long as it takes")
			expect.truthy(Vitals.unleash(v, "Longsword")); expect.equal(v.meters.Longsword, 0)
			expect.truthy(not Vitals.unleash(v, "Longsword"), "once")
		end)
	end)
end
