--!native
-- Seizing and throwing: whom the hand gets, where the body is while it is held and after, and every way in which it comes free.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local Locomotion = require(Core.Locomotion)
	local Weapons = require(Core.Weapons)
	local Arena = require(Lab.Arena)
	local Harm = require(Lab.Harm)
	local Legs = require(Lab.Legs)
	local expect = t.expect
	local DT = 1 / 60
	local FLAT = Vector3.new(1, 0, 1)

	-- The Ravager in the middle, looking along -Z, and a man `far` studs before it who looks back at it.
	local function stage(far: number?, more)
		more = more or {}
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		arena.walls = { folder } -- what is no wall
		local part: Part? = nil
		if more.wall then
			local p = Instance.new("Part")
			p.Size, p.CFrame, p.Anchored, p.Parent = Vector3.new(40, 20, 2), CFrame.new(0, 10, more.wall - 1), true, workspace
			part = p
			if t.here then table.insert(t.here.walls, { CFrame = p.CFrame, Size = p.Size }) end
		end
		local s = { arena = arena, impacts = {}, told = {}, lost = 0, evaded = 0 }
		s.beast = arena:spawn({ kit = Kit.get(more.beast or "Ravager"), frame = CFrame.new(), side = more.side })
		s.man = arena:spawn({
			kit = Kit.get(more.kit or "Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -(far or 5.5)), Vector3.zero),
			weapon = if more.kit then nil else "Longsword", side = more.side, safe = more.safe,
		})
		local all = { s.beast.character, s.man.character }
		s.legs = {}
		for i, c in all do
			s.legs[i] = Legs.new(c, { exclude = arena.walls, others = function() return all end })
		end
		arena.listener = {
			damaged = function(f, cells) if f == s.man then s.lost += #cells end end,
			impact = function(e) table.insert(s.impacts, e) end,
			held = function(f, by) table.insert(s.told, { f = f, by = by }) end,
		}
		function s.run(seconds: number, each: ((number) -> boolean?)?): number?
			for i = 1, math.round(seconds / DT) do
				arena:step(DT)
				if each and each(i) then return i end
			end
			return nil
		end
		function s.seize()
			expect.truthy(arena:request(s.beast, { kind = "Attack", move = "Seize", pitch = 0 }), "it reaches out")
		end
		function s.caught()
			s.seize()
			expect.truthy(s.run(1.2, function() return s.man.heldBy ~= nil end), "it has got the man")
		end
		function s.count(kind: string)
			local n = 0
			for _, e in s.impacts do if e.kind == kind then n += 1 end end
			return n
		end
		function s.done()
			arena:clear(); folder:Destroy()
			if part then part:Destroy() end
			if t.here then table.clear(t.here.walls) end
		end
		s.run(0.1)
		return s
	end
	local function feet(f): Vector3
		return f.character.now.frame.Position + Vector3.yAxis * f.character.now.air
	end

	t.test("grab: the path of a thrown body is one arc, and from a wall it falls straight down", function()
		local throw = Locomotion.THROW
		local a = { id = 1, kind = "Stagger", move = "Thrown", weapon = "", limb = "", pitch = 0, startup = 0, duration = throw.time, yaw = 0 }
		expect.near(Locomotion.lifted(a, 0), throw.height, 1e-6); expect.near(Locomotion.lifted(a, throw.time - 1e-6), 0, 1e-3)
		expect.near((Locomotion.carried(a, throw.time)), throw.distance, 1e-6)
		local stopped = table.clone(a)
		stopped.stopAt = 0.3
		stopped.duration = 0.3 + Locomotion.fall(Locomotion.lifted(a, 0.3))
		expect.near((Locomotion.carried(stopped, 1)), throw.distance * 0.3 / throw.time, 1e-6)
		local before = Locomotion.lifted(stopped, 0)
		for i = 1, 200 do
			local at = i * stopped.duration / 200
			local now = Locomotion.lifted(stopped, at - 1e-7)
			expect.truthy(math.abs(now - before) < 0.3, "no jump in it")
			before = now
		end
		expect.near(before, 0, 1e-3)
		expect.truthy(Locomotion.airborne(a)); expect.truthy(not Locomotion.airborne({ kind = "Stagger", move = "Knockdown" } :: any))
	end)

	t.test("grab: gets a man behind his guard, lifts him, and throws him where it looks", function()
		local s = stage()
		expect.truthy(s.arena:request(s.man, { kind = "GuardUp" }))
		s.caught()
		expect.equal(s.beast.machine.action.move, "Throw"); expect.equal(s.beast.grip.on, s.man)
		s.run(DT)
		local held = s.man.character.now.held
		expect.equal(held.by, s.beast.id); expect.equal(held.limb, "RightArm")
		local top, farthest, was, walk = 0, 0, feet(s.man), 0
		local flew = s.run(3, function()
			local at = feet(s.man)
			local c = s.man.character
			if c.now.held then
				top = math.max(top, at.Y)
				walk = math.max(walk, c.now.walk)
				farthest = math.max(farthest, (at - was).Magnitude)
			end
			was = at
			return not c.now.held
		end)
		expect.truthy(flew, "it lets go"); expect.truthy(top > 5, `lifted {top} studs`); expect.truthy(walk < 0.35, "he does not walk in the air")
		expect.truthy(farthest < 2.2, `{farthest} studs in one step`)
		expect.equal(s.man.machine.action.move, "Thrown")
		local from, jump = feet(s.man), 0
		was = from
		local landed = s.run(1, function()
			jump = math.max(jump, (feet(s.man) - was).Magnitude)
			was = feet(s.man)
			return s.man.machine.action ~= nil and s.man.machine.action.move == "Knockdown"
		end)
		expect.truthy(landed, "and he lies there"); expect.truthy(jump < 2, `{jump} studs in one step`)
		local way = (feet(s.man) - from) * FLAT
		expect.truthy(math.abs(way.Magnitude - Locomotion.THROW.distance) < 1.5, `{way.Magnitude} studs`)
		expect.truthy(way.Unit:Dot(-Vector3.zAxis) > 0.97, "straight ahead of it")
		expect.near(s.man.character.now.air, 0, 1e-3)
		s.run(1.6)
		expect.equal(s.man.machine.action, nil, "on his feet again"); expect.truthy(s.man.status.alive); expect.equal(s.lost, 0, "a hand does not cut")
		expect.equal(s.count("Grab"), 1); expect.equal(s.impacts[1].on, s.man.id); expect.equal(s.impacts[1].by, s.beast.id)
		expect.equal(#s.told, 2); expect.equal(s.told[1].by, s.beast); expect.equal(s.told[2].by, nil)
		s.done()
		return `up to {top} studs, {way.Magnitude} studs far`
	end)

	t.test("grab: while he is held his own legs, his lead and his delay count for nothing, and he can only strike", function()
		local s = stage()
		s.caught()
		s.man.rtt, s.man.character.late = 0.2, 0.3
		for _, kind in { "GuardUp", "Roll" } do
			expect.truthy(not s.arena:request(s.man, { kind = kind, yaw = 0 }), kind)
		end
		s.run(0.4, function()
			s.legs[2].wish = Vector3.xAxis
			local c = s.man.character
			if s.man.heldBy then
				expect.equal(c.lead, nil)
				expect.near((c:soon(Vector3.new(0, 0, 20), 3) - c.now.frame.Position).Magnitude, 0, 1e-6)
				expect.near((c:stateAt(1).frame.Position - c.carried.frame.Position).Magnitude, 0, 1e-4, "where the hand has him")
			end
			return nil
		end)
		expect.truthy(s.man.heldBy); expect.truthy(s.arena:request(s.man, { kind = "Attack", move = "Slash", pitch = 0 }))
		s.done()
	end)

	t.test("grab: a roll gets away from it, a friend and somebody safe are not touched, and what is heavy stays where it is", function()
		local s
		for _, yaw in { 0, math.pi / 2, math.pi } do -- away from it, aside, and past it
			s = stage()
			s.seize()
			s.run(1.4, function(i)
				if i == 42 then expect.truthy(s.arena:request(s.man, { kind = "Roll", yaw = yaw, facing = math.pi })) end
				return nil
			end)
			expect.equal(#s.told, 0, `roll to {yaw}`); expect.equal(s.count("Grab"), 0)
			s.done()
		end
		for name, more in { friend = { side = "Hunters" }, safe = { safe = true }, heavy = { kit = "Ravager" } } do
			s = stage(if name == "heavy" then 7 else nil, more)
			s.seize()
			s.run(1.6)
			expect.equal(#s.told, 0, name); expect.equal(s.beast.grip, nil, name)
			s.done()
		end
	end)

	t.test("grab: an arm cut open lets go of him, he lands on his feet and is left alone for a while", function()
		local s = stage()
		s.caught()
		expect.truthy(s.run(1, function() return feet(s.man).Y > 2.5 end))
		local g = s.beast.grip
		local BITE = { id = "Bite", kind = "Cut", damage = 200, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 }
		local hand = s.beast.character:gripAt(1, "RightArm").Position
		local shoulder = s.beast.character.now.frame.Position + Vector3.new(1.5, 6, 0)
		local took = s.arena:harm(s.beast, { what = "Test", profile = BITE, inside = Harm.ball(hand:Lerp(shoulder, 0.3), 1.2), most = 6 })
		expect.truthy(took > 0, "a scratch")
		s.run(0.05)
		expect.truthy(s.man.heldBy, "is not enough")
		local harm = g.harm
		expect.truthy(harm > 0); s.run(0.1); expect.equal(g.harm, harm, "and counts once")
		s.arena:harm(s.beast, { what = "Test", profile = BITE, inside = Harm.ball(hand:Lerp(shoulder, 0.3), 2.2) })
		s.run(0.05)
		expect.equal(s.man.heldBy, nil); expect.equal(s.beast.grip, nil)
		expect.equal(s.beast.machine.action.kind, "Stagger"); expect.equal(s.man.machine.action.move, "Dropped")
		expect.truthy(s.run(1, function() return s.man.character.now.air == 0 end), "he lands")
		s.run(0.05)
		expect.truthy(not (s.man.machine.action and s.man.machine.action.kind == "Stagger"), "on his feet")
		expect.truthy(s.man.loose > s.arena.clock + 1.5, "and cannot be seized at once")
		s.done()
	end)

	t.test("grab: a blow that staggers it, its death, and leaving the arena open the hand as well", function()
		for _, how in { "stagger", "death", "holder leaves", "held leaves" } do
			local s = stage()
			s.caught()
			s.run(0.45)
			expect.truthy(s.man.heldBy, how)
			if how == "stagger" then
				CombatState.interrupt(s.beast.machine, { kind = "Hit", duration = 0.6 }, s.arena.clock)
			elseif how == "death" then
				local head = s.beast.character.now.frame.Position + Vector3.new(0, 5, -2)
				local BITE = { id = "Bite", kind = "Cut", damage = 900, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 }
				s.arena:harm(s.beast, { what = "Test", profile = BITE, inside = Harm.box(CFrame.new(head), Vector3.new(6, 6, 7)) })
			elseif how == "holder leaves" then
				s.arena:remove(s.beast)
			else
				s.arena:remove(s.man)
			end
			s.run(0.05)
			expect.equal(s.beast.grip, nil, how); expect.equal(s.man.heldBy, nil, how)
			expect.equal(s.man.character.carried, nil, how); expect.equal(s.man.character.held, nil, how)
			s.run(1)
			if how ~= "held leaves" then
				expect.near(s.man.character.now.air, 0, 1e-3, how); expect.equal(s.man.machine.action, nil, how)
				expect.equal(s.man.character.now.held, nil, how)
			end
			expect.equal(#s.told, 2, how)
			s.done()
		end
	end)

	t.test("grab: a wall ends the flight, and nobody is put into one", function()
		local s = stage(5.5, { wall = -16 })
		s.caught()
		local deepest, highest = 0, 0
		s.run(3, function()
			deepest = math.min(deepest, s.man.character.now.frame.Position.Z)
			local a = s.man.machine.action
			if a and a.move == "Thrown" and a.stopAt then highest = math.max(highest, s.man.character.now.air) end
			return nil
		end)
		expect.truthy(highest > 0.5, "stopped in the air"); expect.truthy(deepest > -16 + 0.6, `{deepest}`)
		expect.near(s.man.character.now.air, 0, 1e-3); expect.truthy(s.man.status.alive)
		s.done()
		-- The wall behind him is closer than the hand wants to carry him.
		s = stage(5.5, { wall = -7.2 })
		s.seize()
		deepest = 0
		s.run(3.5, function() deepest = math.min(deepest, s.man.character.now.frame.Position.Z); return nil end)
		expect.truthy(deepest > -7.2 + 0.4, `{deepest}`)
		s.done()
	end)

	t.test("grab: whoever dies in the hand falls out of it", function()
		local s = stage()
		s.caught()
		expect.truthy(s.run(1.2, function() return feet(s.man).Y > 3 end))
		local at = s.man.character.now.frame.Position + Vector3.yAxis * (feet(s.man).Y + 4.4)
		local BITE = { id = "Bite", kind = "Cut", damage = 900, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 }
		s.arena:harm(s.man, { what = "Test", profile = BITE, inside = Harm.box(CFrame.new(at), Vector3.new(4, 0.8, 4)) })
		s.run(0.05)
		expect.equal(s.man.status.alive, false); expect.equal(s.beast.grip, nil); expect.equal(s.man.heldBy, nil)
		expect.equal(s.man.character.active, false, "nobody stands dead in the air")
		s.run(1)
		s.done()
	end)
end
