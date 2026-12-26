--!native
-- A body on four legs: paws that stand do not slide, nothing sinks into the ground, no movement jumps, with four, three and two
-- legs; and a pose depends on nothing but its State.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Kit = require(Core.Kit)
	local Pose = require(Core.Pose)
	local Weapons = require(Core.Weapons)
	local Gauge = require(UnitTest.Gauge)
	local Monsters = require(UnitTest.Monsters)
	local expect = t.expect

	local kit = Kit.get("Stalker")
	local VOXEL = 0.25
	local STEADY = 0.5 -- seconds after a change of speed until the smoothed speed is the real one
	local GAITS = { [0] = "Normal", "Limp", "Crawl" }
	local LEGS = { "FrontRightLeg", "FrontLeftLeg", "BackRightLeg", "BackLeftLeg" }

	local function go(x, z, spin)
		return function(g) g.wish, g.spin = Vector3.new(x, 0, -z), spin or 0 end
	end
	-- What one or two lost legs can be, once for every pair of mirror images.
	local lost = {
		{}, { "FrontRightLeg" }, { "BackLeftLeg" },
		{ "FrontRightLeg", "FrontLeftLeg" }, { "BackRightLeg", "BackLeftLeg" }, { "FrontLeftLeg", "BackLeftLeg" }, { "FrontRightLeg", "BackLeftLeg" },
	}
	local function name(missing)
		return if #missing == 0 then "four legs" else "without " .. table.concat(missing, " and ")
	end

	local function sound(r, what, depth)
		expect.truthy(r.jump < VOXEL, `{what}: a step stands out by {r.jump} studs: {r.jumpAt}`)
		for bone, low in r.low do
			local most = if string.find(bone, "Paw") then 0.06 else depth or 0.15
			expect.truthy(low > -most, `{what}: {bone} is {-low} studs in the ground`)
		end
	end

	t.test("quadruped: goes, limps and crawls any way without a jump, and nothing sinks into the ground", function()
		local worst, where, count = 0, "", 0
		for _, missing in lost do
			for way, script in {
				ahead = { { 0.1, go(0, 1) }, { 1.6, go(0, 0) } }, slowly = { { 0.1, go(0, 0.3) }, { 1.6, go(0, 0) } }, ["at a run"] = { { 0.1, go(0, 2) }, { 1.6, go(0, 0) } },
				["all ways"] = { { 0.1, go(1, 0) }, { 0.6, go(0.7, 0.7) }, { 1.1, go(-1, 0) }, { 1.6, go(0, -1) }, { 2.1, go(0, 0, 3) } },
			} do
				local r = Gauge.new(kit, missing, GAITS[#missing]):run(2.4, script)
				sound(r, `{name(missing)}, {way}`)
				if r.jump > worst then worst, where = r.jump, `{name(missing)}, {way}: {r.jumpAt}` end
				count += 1
			end
		end
		return string.format("%d ways, worst step %.2f studs (%s)", count, worst, where)
	end)

	t.test("quadruped: a paw that stands stays where it is", function()
		local most, where = 0, ""
		for _, missing in lost do
			for way, wish in { ahead = go(0, 1), ["at a run"] = go(0, 2), slowly = go(0, 0.35), back = go(0, -0.6), aside = go(0.6, 0), ["in a circle"] = go(0, 0.6, 1.5), ["on the spot"] = go(0, 0, 2.5) } do
				local g = Gauge.new(kit, missing, GAITS[#missing])
				g:run(STEADY, { { 0, wish } })
				local r = g:run(1.5, {})
				local going = g.state.vel.Magnitude + math.abs(g.state.turn) * 1.7
				expect.truthy(going > 0.5, `{name(missing)}, {way}: it goes`)
				-- of the ground that goes by. The step in which a paw comes down or leaves is partly air: a hundredth of a stud in one.
				expect.truthy(r.slide < 0.05 * going + 1.2, `{name(missing)}, {way}: {r.slideAt} slides at {r.slide} of {going} studs/s`)
				local share = r.skid / (1.5 * going)
				expect.truthy(share < 0.03, `{name(missing)}, {way}: paws slide {r.skid} studs over {1.5 * going}`)
				if share > most then most, where = share, `{name(missing)}, {way}` end
			end
		end
		return string.format("at most %.1f %% of the way (%s)", most * 100, where)
	end)

	t.test("quadruped: strikes, wounds, falls and death run into one another without a jump", function()
		local worst, where = 0, ""
		local function check(what, length, script, missing)
			local g = Gauge.new(kit, missing, GAITS[#(missing or {})])
			local r = g:run(length, script)
			expect.equal(g.refused, 0, `{what}: {g.why}`)
			sound(r, what, 0.25)
			if r.jump > worst then worst, where = r.jump, `{what}: {r.jumpAt}` end
		end
		local function ask(id, pitch) return function(g) g:ask("Attack", id, pitch or 0) end end
		local function suffer(event) return function(g) g:suffer(table.clone(event)) end end
		for id, m in Weapons.get("StalkerClaws").moves do
			for _, pitch in { -0.6, 0, 0.5 } do
				check(`{id} at {pitch}`, 1.6, { { 0.1, ask(id, pitch) } })
			end
			check(`{id} running`, 1.8, { { 0, go(0, 1) }, { 0.5, ask(id) } })
			for _, share in { 0.4, 0.9, 1.3, 1.8 } do
				local at = 0.1 + (if share < 1 then share * m.startup else m.startup + (share - 1) * m.active)
				check(`{id} hit at {share}`, at + 0.8, { { 0.1, ask(id) }, { at, suffer({ kind = "Hit", duration = 0.45, yaw = 3 * share }) } })
				check(`{id} knocked down at {share}`, at + 1.6, { { 0.1, ask(id) }, { at, suffer({ kind = "Knockdown", yaw = 3 * share }) } })
				if share > 1 then
					check(`{id} stopped at {share}`, at + 0.8, { { 0.1, ask(id) }, { at, suffer({ kind = "Blocked", duration = 0.45 }) } })
					check(`{id} parried at {share}`, at + 1, { { 0.1, ask(id) }, { at, suffer({ kind = "Parried" }) } })
				end
			end
			check(`{id} feint`, 1, { { 0.1, ask(id) }, { 0.1 + math.min(0.2 * m.startup, 0.9 * m.cancelUntil), function(g) g:ask("Feint") end } })
			check(`{id} and bite`, 2.4, { { 0.1, ask(id) }, { 0.2 + m.startup + m.active, ask("Bite") } })
		end
		check("Claw with the left", 1.6, { { 0.1, ask("Claw") } }, { "FrontRightLeg" })
		check("Bite on two legs", 1.6, { { 0.1, ask("Bite") } }, { "FrontRightLeg", "BackRightLeg" })
		for _, yaw in { -2, 0.5 } do
			check(`dies {yaw}`, 1, { { 0.1, function(g) g:die(yaw) end } })
			check(`dies running {yaw}`, 1.4, { { 0, go(0, 1) }, { 0.6, function(g) g:die(yaw) end } })
			check(`dies striking {yaw}`, 1.4, { { 0.1, ask("Claw") }, { 0.6, function(g) g:die(yaw) end } })
		end
		check("a cut", 1.4, { { 0.1, function(g) g.state.flinch = { at = g.now, yaw = 1, power = 1 } end } })
		return string.format("worst step %.2f studs (%s)", worst, where)
	end)

	t.test("quadruped: a leg that is cut off is missed at once, but the body does not jump", function()
		for _, limb in LEGS do
			local g = Gauge.new(kit)
			local l = kit.limbs[limb]
			local r = g:run(1.4, { { 0, go(0, 0.5) }, { 0.6, function(self)
				self.caps.limbs[limb] = false
				self.state.missing = { [limb] = true }
				local kept = {}
				for _, p in self.state.supports do if p.bone ~= l.tail then table.insert(kept, p) end end
				self.state.supports = kept
				self.gone[l.upper], self.gone[l.lower], self.gone[l.tail] = true, true, true
				self.gait = "Limp"
			end } })
			expect.truthy(r.jump < VOXEL, `{limb}: {r.jump} studs: {r.jumpAt}`)
		end
	end)

	t.test("quadruped: a pose is a function of its State, its pelvis moves no further than `shift` says, and the stand-in fits too", function()
		local rng = Random.new(5)
		for _, body in { kit, Kit.load(Monsters.Stalker()) } do
			local b = Gauge.new(body).body
			local pelvis = b.rig.index.Pelvis
			local far = 0
			for i = 1, 200 do
				local s = Pose.rest(CFrame.identity, b.rig.supports)
				s.time, s.phase = rng:NextNumber(0, 20), rng:NextNumber(0, 7)
				s.vel, s.turn = Vector3.new(rng:NextNumber(-6, 6), 0, rng:NextNumber(-14, 6)), rng:NextNumber(-3, 3)
				local kind = i % 4
				if kind == 1 then
					s.action = { id = 1, kind = "Attack", weapon = "StalkerClaws", move = "Bite", limb = "Jaw", pitch = rng:NextNumber(-1, 1), startup = 0.5, duration = 1.17 }
				elseif kind == 2 then
					s.action = { id = 1, kind = "Stagger", weapon = "", move = "Knockdown", limb = "", pitch = 0, startup = 0, duration = 1.3, yaw = rng:NextNumber(-3, 3) }
				elseif kind == 3 then
					s.action = { id = 1, kind = "Death", weapon = "", limb = "", pitch = 0, startup = 0, duration = 0.8, yaw = rng:NextNumber(-3, 3) }
				end
				s.actionT = rng:NextNumber(0, 1.1)
				local locals, lift = body.animate(s)
				body.animate(Pose.rest(CFrame.identity, b.rig.supports)) -- somebody else in between
				local again, liftAgain = body.animate(table.clone(s))
				expect.equal(lift, liftAgain)
				for bone, at in locals do
					expect.truthy(at == again[bone], `{b.rig.bones[bone].name} differs the second time`)
					expect.truthy(at.Position == at.Position and at.XVector == at.XVector, "a number")
					if bone ~= pelvis then expect.truthy(at.Position.Magnitude < 1e-4, "only the pelvis is moved") end
				end
				far = math.max(far, locals[pelvis].Position.Magnitude)
			end
			expect.truthy(far <= body.shift, `the pelvis moves {far}, shift says {body.shift}`)
		end
	end)
end
