-- The life of a danger of the arena, and what follows from it by formula: states and their times, fairness whatever the data
-- say, where parts are, how the sign fills. Nothing here knows a body.
return function(t)
	local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Config = require(game:GetService("ReplicatedStorage").VoxelCore.Config)
	local Trap = require(Lab.Hazards.Trap)
	local expect = t.expect
	local DT = 1 / 60

	local function kind(more)
		local k = {
			name = "Test", when = "Round", idle = 2, deadly = 1, set = { wide = 3 },
			times = { Warning = 1.5, Activation = 0.25, Active = 1, Deactivation = 0.5, Cooldown = 0.75 },
		}
		for key, value in more or {} do k[key] = value end
		return k
	end
	local function site(more)
		local s = { id = "a", kind = "Test", at = CFrame.identity, size = Vector3.new(6, 3, 6) }
		for key, value in more or {} do s[key] = value end
		return s
	end

	t.test("trap: every state in its order and as long as its data say, round after round", function()
		local trap = Trap.new(site(), kind(), CFrame.identity, 100)
		local now, log = 100, {}
		while now < 100 + Trap.CALM + 2 * trap:period() + 0.1 do
			for _, state in trap:step(now, true) do table.insert(log, { state, trap.since }) end
			now += DT
		end
		local want, at = {}, 100 + Trap.CALM
		for _ = 1, 2 do
			for _, state in HazardMotion.ORDER do
				table.insert(want, { state, at }); at += trap.times[state]
			end
			table.insert(want, { "Idle", at }); at += trap.idle
		end
		for i, w in want do
			expect.equal(log[i][1], w[1], `number {i}`); expect.near(log[i][2], w[2], 0.1, `{w[1]}, number {i}`)
		end
		expect.near(trap:period(), 6, 1e-9)
	end)

	t.test("trap: a long step leaves no state out", function()
		local trap = Trap.new(site(), kind(), CFrame.identity, 0)
		trap:step(Trap.CALM, true)
		expect.equal(trap.state, "Warning")
		expect.equal(table.concat(trap:step(Trap.CALM + 3.9, true), " "), "Activation Active Deactivation Cooldown")
		expect.equal(table.concat(trap:step(Trap.CALM + 30, true), " "), "Idle")
		expect.equal(trap.round, 1)
	end)

	t.test("trap: a place overrides the numbers of its kind, but not what is fair", function()
		local own = Trap.new(site({ set = { Active = 3, idle = 9, wide = 5 } }), kind(), CFrame.identity, 0)
		expect.equal(own.times.Active, 3); expect.equal(own.idle, 9); expect.equal(own.set.wide, 5); expect.equal(own.times.Warning, 1.5)
		local again = Trap.new(site(), kind(), CFrame.identity, 0)
		expect.equal(again.times.Active, 1, "the kind itself is as it was"); expect.equal(again.set.wide, 3)
		local hasty = Trap.new(site({ set = { Warning = 0.1 } }), kind(), CFrame.identity, 0)
		expect.truthy(hasty.times.Warning >= Trap.LEAST, `{hasty.times.Warning}`)
		for _, wide in { 4, 12, 30 } do -- out of the middle, at a walk, with a moment to notice
			local size = Vector3.new(wide, 3, wide + 10)
			local trap = Trap.new(site({ size = size, set = { Warning = 0 } }), kind(), CFrame.identity, 0)
			local from = HazardMotion.harms("Test", trap.times)
			expect.truthy((from - Trap.NOTICE) * Config.WalkSpeed >= wide / 2, `{wide} studs in {from} s`)
		end
	end)

	t.test("trap: neighbours take turns, and none begins right after the traps were woken", function()
		local first
		for _, turn in { 0, 0.5 } do
			local trap = Trap.new(site({ turn = turn }), kind(), CFrame.identity, 0)
			local now = 0
			while #trap:step(now, true) == 0 do now += DT end
			expect.truthy(now >= Trap.CALM - 1e-6)
			if first then expect.near(now - first, trap:period() / 2, 0.05) else first = now end
		end
	end)

	t.test("trap: asleep no round begins, and one that runs ends as always", function()
		local trap = Trap.new(site(), kind(), CFrame.identity, 0)
		trap:step(Trap.CALM, true)
		trap:sleep()
		local seen, now = {}, Trap.CALM
		while now < 60 do for _, s in trap:step(now, true) do table.insert(seen, s) end; now += DT end
		expect.equal(table.concat(seen, " "), "Activation Active Deactivation Cooldown Idle")
		trap:wake(now)
		expect.equal(#trap:step(now + Trap.CALM - 0.1, true), 0)
		expect.equal(trap:step(now + Trap.CALM, true)[1], "Warning")
	end)

	t.test("trap: one that waits for somebody begins when they step on it, not before and not again at once", function()
		local trap = Trap.new(site(), kind({ when = "Near" }), CFrame.identity, 0)
		expect.equal(#trap:step(50, false), 0)
		expect.equal(trap:step(50.1, true)[1], "Warning")
		trap:step(50.1 + trap:period() - trap.idle, true)
		expect.equal(trap.state, "Idle")
		expect.equal(#trap:step(50.1 + trap:period() - 0.1, true), 0, "it rests first")
		expect.equal(trap:step(50.2 + trap:period(), true)[1], "Warning")
	end)

	t.test("trap: the edge of an area and the way out", function()
		local area = { at = CFrame.new(10, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), size = Vector3.new(4, 2, 10) } -- long along x
		local gap, way = Trap.gap(area, Vector3.new(10, 0, 1))
		expect.near(gap, -1, 1e-4); expect.near(way.Z, 1, 1e-4)
		gap, way = Trap.gap(area, Vector3.new(18, 1, 0))
		expect.near(gap, 3, 1e-4); expect.near(way.X, 1, 1e-4)
		gap = Trap.gap(area, Vector3.new(18, 0, 6))
		expect.near(gap, 5, 1e-4)
		local other = { at = CFrame.new(16.5, 0, 0), size = Vector3.new(2, 1, 2) }
		expect.equal(Trap.overlap(area, other), false)
		other.at = CFrame.new(15.5, 0, 0)
		expect.equal(Trap.overlap(area, other), true); expect.equal(Trap.overlap(other, area), true)
	end)

	t.test("motion: parts go without a jump, and are out exactly while it harms", function()
		for _, name in { "Spikes", "FallingPillar", "FallingStone", "HurledStone", "RingGate", "SpikePit", "Press", "HighPress", "Crusher", "Bulkhead", "Ruin", "CrumblingGround", "Sweep", "Test" } do
			local times = { Warning = 1.2, Activation = 0.6, Active = 1, Deactivation = 0.7, Cooldown = 0.5 }
			local last, now = 0, 0
			while now < 4 do
				local share = HazardMotion.share(name, times, now)
				expect.truthy(share >= -0.01 and share <= 1.0001, `{name} {share} at {now}`)
				expect.truthy(math.abs(share - last) < 0.075, `{name} jumps from {last} to {share} at {now}`)
				last, now = share, now + 0.01
			end
			local from, to = HazardMotion.harms(name, times)
			expect.truthy(from >= times.Warning and from < to); expect.near(HazardMotion.share(name, times, to - 0.01), 1, 1e-3)
		end
	end)

	t.test("motion: the sign fills until it strikes and is dark when it is over; the knocks come faster and faster", function()
		local times = { Warning = 1.4, Activation = 0.15, Active = 1, Deactivation = 0.5, Cooldown = 1 }
		local last, knocks, at = 0, 0, {}
		for i = 0, 139 do
			local fill, glow = HazardMotion.sign("Spikes", times, i / 100)
			expect.truthy(fill >= last and fill < 1 and glow > 0.3, `{fill} {glow}`); last = fill
			local n = HazardMotion.ticks("Spikes", times, i / 100)
			if n > knocks then knocks = n; table.insert(at, i) end
		end
		expect.equal(#at, 6)
		for i = 3, #at do expect.truthy(at[i] - at[i - 1] <= at[i - 1] - at[i - 2], table.concat(at, " ")) end
		expect.equal((HazardMotion.sign("Spikes", times, 1.41)), 1)
		expect.equal((HazardMotion.sign("Spikes", times, 3.2)), 0); expect.equal((HazardMotion.sign("Spikes", times, -1)), 0)
	end)

	t.test("motion: the plates of a sign cover all of its ground when it strikes, and never overlap", function()
		local size = Vector3.new(6, 3, 10)
		for _, wide in { 0.3, 1.5, 3 } do
			local plates, area = HazardMotion.rim(size, wide), 0
			for i, p in plates do
				area += p.size.X * p.size.Z
				local q = p.at.Position
				expect.truthy(math.abs(q.X) + p.size.X / 2 <= 3.03 and math.abs(q.Z) + p.size.Z / 2 <= 5.03, `{wide}, plate {i}`)
			end
			expect.near(area, 60 - (6 - 2 * wide) * (10 - 2 * wide), 0.5, tostring(wide))
		end
	end)

	t.test("motion: a group slides or turns about its edge", function()
		expect.equal(HazardMotion.moved({ by = Vector3.new(0, 4, 0) }, 0.5).Position, Vector3.new(0, 2, 0))
		local top = HazardMotion.moved({ about = Vector3.new(0, 0, -2), axis = -Vector3.xAxis, turn = 90 }, 1) * Vector3.new(0, 10, 0)
		expect.near(top.Z, -12, 1e-3); expect.near(top.Y, 2, 1e-3)
	end)

	t.test("motion: a field of spikes is the same for feet and for eyes", function()
		local size = Vector3.new(8, 2.6, 5)
		local feet = HazardMotion.spikes(size)
		for _, foot in feet do
			expect.truthy(math.abs(foot.X) + 0.4 <= 4 and math.abs(foot.Z) + 0.4 <= 2.5, tostring(foot))
			expect.equal(HazardMotion.spiked(size, 1, foot + Vector3.new(0, 1, 0)), true)
			expect.equal(HazardMotion.spiked(size, 0.2, foot + Vector3.new(0, 1, 0)), false, "not that high yet")
			expect.equal(HazardMotion.spiked(size, 1, foot + Vector3.new(HazardMotion.SPIKE.gap / 2, 1, 0)), false, "between two")
		end
		expect.equal(#feet, 4 * 3)
		return `{#feet} spikes`
	end)
end
