--!native
-- What the arena tells about blows: the right kind, at the moment it happens, once per swing, body and kind.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local ClashSweep = require(Core.ClashSweep)
	local VoxelGrid = require(Core.VoxelGrid)
	local Arena = require(Lab.Arena)
	local expect = t.expect

	local DT = 1 / 60
	local KINDS = { "Flesh", "Heavy", "Crush", "Armor", "ArmorBreak", "Shield", "Blocked", "Parried", "Clash", "Wall", "Sever", "Evaded", "Quake", "Grab", "Ultimate", "Stuck" }

	-- A Brute whose metal is iron, whatever its own data says at the moment.
	local iron = table.clone(require(Core.Kits.Brute))
	iron.palette = table.clone(iron.palette)
	for i, p in iron.palette do
		if p[4] == "Metal" then iron.palette[i] = { p[1], p[2], p[3], p[4], 200 } end
	end
	local IRON = Kit.load(iron)

	-- places: { kit, weapon, distance ahead }; the first fighter stands at the origin and looks at the others.
	local function stage(places)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, fighters = {}, events = {}, damaged = {} }
		for i, p in places do
			local at = Vector3.new(p[4] or 0, 0, -(p[3] or 0))
			s.fighters[i] = arena:spawn({ kit = if p[1] == "Brute" then IRON else Kit.get(p[1]), kitName = p[1], frame = if i == 1 then CFrame.new() else CFrame.lookAt(at, Vector3.zero), weapon = p[2] })
		end
		arena.listener = {
			impact = function(e) table.insert(s.events, { at = arena.clock, e = e }) end,
			damaged = function(f) table.insert(s.damaged, { at = arena.clock, f = f }) end,
		}
		function s.run(seconds)
			for _ = 1, math.round(seconds / DT) do arena:step(DT) end
		end
		function s.of(kind, on)
			local list = {}
			for _, x in s.events do
				if x.e.kind == kind and (not on or x.e.on == on.id) then table.insert(list, x) end
			end
			return list
		end
		function s.done()
			local seen = {}
			for _, x in s.events do
				local e = x.e
				expect.truthy(table.find(KINDS, e.kind), e.kind)
				expect.truthy(e.power > 0 and e.power <= 1, `{e.kind} power {e.power}`)
				expect.truthy(math.abs(e.direction.Magnitude - 1) < 1e-3 or e.direction == Vector3.zero, `{e.kind} direction`)
				expect.truthy(e.point == e.point and e.point.Magnitude < 50, `{e.kind} point`)
				local key = `{e.by}/{e.swing}/{e.on}/{e.kind}`
				expect.truthy(not seen[key], `{key} twice`)
				seen[key] = true
			end
			arena:clear()
			folder:Destroy()
		end
		return s
	end

	t.test("impact: a cut is told when the blade touches, before the body changes, with who, whom and in which swing", function()
		for _, weapon in { "Longsword", "Katana" } do
			local s = stage({ { "Player", weapon }, { "Player", nil, 3.3 } })
			local a, v = s.fighters[1], s.fighters[2]
			s.run(0.1)
			local move = Weapons.get(weapon).slots.Primary
			assert(s.arena:request(a, { kind = "Attack", move = move, pitch = -0.1 }))
			local id = a.machine.action.id
			s.run(1)
			local first, cut = s.events[1], s.damaged[1]
			expect.equal(first.e.kind, "Flesh"); expect.equal(#s.of("Flesh"), 1)
			expect.equal(first.e.by, a.id); expect.equal(first.e.on, v.id); expect.equal(first.e.swing, id); expect.equal(first.e.weapon, weapon)
			expect.truthy(first.at < cut.at, `{weapon}: touch {first.at}, cut {cut.at}`)
			expect.truthy(((first.e.point - v.character.now.frame.Position) * Vector3.new(1, 0, 1)).Magnitude < 2.5, `{weapon}: at {first.e.point}, body at {v.character.now.frame.Position}`)
			-- a right-handed first cut travels to the attacker's left
			expect.truthy(first.e.direction.X < -0.3, `{first.e.direction}`)
			s.done()
		end
	end)

	t.test("impact: what comes off is told with the cut; two bodies are told each for itself", function()
		local s = stage({ { "Player", "Longsword" }, { "Player", nil, 2.6, 1.3 }, { "Player", nil, 2.6, -1.3 } })
		s.run(0.1)
		assert(s.arena:request(s.fighters[1], { kind = "Attack", move = "Slash", pitch = 0.1 }))
		s.run(1)
		for i = 2, 3 do expect.equal(#s.of("Flesh", s.fighters[i]), 1, `body {i}`) end
		local severed = s.of("Sever")
		expect.truthy(#severed >= 1, "nothing came off")
		local count = #s.events
		-- a second swing is told again
		assert(s.arena:request(s.fighters[1], { kind = "Attack", move = "Backslash", pitch = 0.1 }))
		s.run(1)
		expect.truthy(#s.events > count, "the next swing")
		s.done()
	end)

	t.test("impact: a hammer crushes, a kick too, iron rings", function()
		local s = stage({ { "Player", "Hammer" }, { "Player", nil, 4 } })
		s.run(0.1)
		assert(s.arena:request(s.fighters[1], { kind = "Attack", move = "Smash", pitch = 0 }))
		s.run(1.4)
		expect.equal(#s.of("Crush"), 1); expect.equal(#s.of("Flesh"), 0); expect.equal(#s.of("Wall"), 0)
		expect.truthy(s.of("Crush")[1].e.power > 0.5, "with force")
		s.done()
		s = stage({ { "Player", "Longsword" }, { "Player", nil, 2.6 } })
		s.run(0.1)
		assert(s.arena:request(s.fighters[1], { kind = "Attack", move = "Kick", pitch = 0 }))
		s.run(1)
		expect.equal(#s.of("Crush"), 1); expect.equal(s.of("Crush")[1].e.weapon, "Kick")
		s.done()
		s = stage({ { "Player", "Longsword" }, { "Brute", nil, 3.4 } })
		s.run(0.1)
		assert(s.arena:request(s.fighters[1], { kind = "Attack", move = "Slash", pitch = 0.15 }))
		s.run(1)
		expect.equal(#s.of("Armor"), 1, "what its body wears"); expect.equal(#s.of("Wall"), 0)
		s.done()
	end)

	t.test("impact: guard, parry and clash are told once, where the weapons meet", function()
		for kind, wait in { Blocked = 0.6, Parried = 0.18 } do
			local s = stage({ { "Player", "Longsword" }, { "Player", "Longsword", 3 } })
			local a, v = s.fighters[1], s.fighters[2]
			s.run(0.1)
			if kind == "Blocked" then
				assert(s.arena:request(v, { kind = "GuardUp", move = "Left", pitch = 0 }))
				s.run(wait)
				assert(s.arena:request(a, { kind = "Attack", move = "Slash", pitch = 0 }))
			else
				assert(s.arena:request(a, { kind = "Attack", move = "Slash", pitch = 0 }))
				s.run(wait)
				assert(s.arena:request(v, { kind = "GuardUp", move = "Left", pitch = 0 }))
			end
			s.run(1)
			local told = s.of(kind)
			expect.equal(#told, 1, kind); expect.equal(#s.of("Flesh"), 0)
			expect.equal(told[1].e.by, a.id); expect.equal(told[1].e.on, v.id)
			local between = told[1].e.point -- a sweep from the right is met there, somewhere around the defender
			expect.truthy(between.X > -1 and between.X < 3 and between.Z < -0.5 and between.Z > -4 and between.Y > 1 and between.Y < 6, `{kind} at {between}`)
			s.done()
		end
		local s = stage({ { "Player", "Longsword" }, { "Player", "Longsword", 4.2 } })
		s.run(0.1)
		assert(s.arena:request(s.fighters[1], { kind = "Attack", move = "Slash", pitch = 0 }))
		s.run(0.05)
		assert(s.arena:request(s.fighters[2], { kind = "Attack", move = "Backslash", pitch = 0 }))
		s.run(1)
		expect.equal(#s.of("Clash"), 1); expect.equal(#s.events, 1, "both blades stop there")
		s.done()
	end)

	t.test("impact: a haft stops a blow between the fists that hold it, and that costs them nothing", function()
		local ARMS = { [VoxelGrid.Region.RightArm] = true, [VoxelGrid.Region.LeftArm] = true }
		-- what a Chop from above does to somebody with a hammer: how it was met, how far behind the front fist, cells of the arms and others
		local function chop(kit, distance, aside, line)
			local s = stage({ { "Player", "Longsword", 0 }, { kit, "Hammer", distance, aside } })
			local a, v = s.fighters[1], s.fighters[2]
			v.character.now.frame = CFrame.new(v.character.now.frame.Position) * CFrame.Angles(0, math.pi, 0)
			local arms, others, back = 0, 0, nil
			s.arena.listener.damaged = function(f, cells)
				for _, idx in if f == v then cells else {} do
					if ARMS[buffer.readu8(v.character.structure.grid.region, idx)] then arms += 1 else others += 1 end
				end
			end
			local impact = s.arena.listener.impact
			s.arena.listener.impact = function(e)
				impact(e)
				if e.kind == "Blocked" then
					back = v.character:gripAt(1, "RightArm"):PointToObjectSpace(e.point).Z
				end
			end
			s.run(0.1)
			assert(s.arena:request(v, { kind = "GuardUp", move = line, pitch = 0 }))
			s.run(0.5)
			assert(s.arena:request(a, { kind = "Attack", move = "Chop", pitch = 0 }))
			s.run(1)
			local blocked = #s.of("Blocked") > 0
			s.done()
			return blocked, back, arms, others
		end
		local between = 0
		for _, kit in { "Player", "Raider" } do
			for _, distance in { 2.8, 3.4, 4 } do
				for _, aside in { -0.3, 0, 0.3 } do
					local blocked, back, arms, others = chop(kit, distance, aside, "High")
					if blocked and back > 0.3 and back < 1.3 then
						between += 1
						expect.equal(arms + others, 0, `{kit} at {distance}, {aside} aside, {back} studs behind the front fist: {arms} cells of the arms, {others} others`)
					end
				end
			end
		end
		expect.truthy(between >= 9, `between the fists: {between}`)
		-- an arm that is not behind the haft is as good as any other target
		local hurt = 0
		for _, line in { "Left", "Right" } do
			local blocked, _, arms = chop("Player", 3.4, 0.8, line)
			if not blocked then hurt += arms end
		end
		expect.truthy(hurt > 0, "a guard on another line shelters nothing")
		return `{between} blows stopped between the fists`
	end)

	t.test("impact: the point where two blades cross", function()
		local blade = { { size = Vector3.new(0.4, 0.1, 4), offset = CFrame.new(0, 0, -2) } }
		local p = ClashSweep.point(blade, CFrame.new(0, 3, 0), blade, CFrame.new(-1, 3.2, -1) * CFrame.Angles(0, -math.pi / 2, 0))
		expect.near((p - Vector3.new(0, 3.1, -1)).Magnitude, 0, 1e-3)
		-- side by side there is no crossing, but still a point between them
		p = ClashSweep.point(blade, CFrame.new(0, 3, 0), blade, CFrame.new(1, 3, 0))
		expect.near(p.X, 0.5, 1e-3); expect.near(p.Y, 3, 1e-3)
	end)

	t.test("impact: the slower blow of the hammer is the stronger one, close up and at arm's length", function()
		local rows = {}
		for _, kit in { "Player", "Brute" } do
			for _, distance in { 2.8, 3.4, 4.2 } do
				local crushed = {}
				for _, move in { "Swing", "Smash" } do
					local s = stage({ { "Player", "Hammer" }, { kit, nil, distance } })
					local n = 0
					s.arena.listener.damaged = function(f, cells) n += if f == s.fighters[2] then #cells else 0 end
					assert(s.arena:request(s.fighters[1], { kind = "Attack", move = move, pitch = 0 }))
					s.run(1.1)
					crushed[move] = n
					s.done()
				end
				table.insert(rows, `{kit} at {distance}: {crushed.Swing} and {crushed.Smash}`)
				expect.truthy(crushed.Swing > 0 and crushed.Smash >= crushed.Swing, rows[#rows])
			end
		end
		return table.concat(rows, "; ")
	end)
end
