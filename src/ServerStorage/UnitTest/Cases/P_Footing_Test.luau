--!native
-- What a parry is worth, and what it takes to be thrown to the ground.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local Arena = require(Lab.Arena)
	local expect = t.expect

	local DT = 1 / 60
	local LONGSWORD = Weapons.get("Longsword")
	local function caps(limbs)
		return { alive = true, limbs = limbs or { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = "Longsword", hand = "RightArm" }
	end

	-- fighters: { kit, weapon, x, z }; the first stands at the origin and looks along -Z, the others look at it.
	local function stage(places)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, f = {}, impacts = {}, lost = {} }
		for i, p in places do
			local at = Vector3.new(p[3] or 0, 0, p[4] or 0)
			local kit = Kit.get(p[1])
			if p[5] then
				kit = table.clone(kit)
				kit.weight = p[5]
			end
			s.f[i] = arena:spawn({ kit = kit, kitName = p[1], frame = if i == 1 then CFrame.new() else CFrame.lookAt(at, Vector3.zero), weapon = p[2] })
		end
		arena.listener = {
			impact = function(e) s.impacts[e.kind] = (s.impacts[e.kind] or 0) + 1 end,
			damaged = function(f, cells) s.lost[f] = (s.lost[f] or 0) + #cells end,
		}
		function s.run(seconds)
			for _ = 1, math.round(seconds / DT) do arena:step(DT) end
		end
		function s.done()
			arena:clear()
			folder:Destroy()
		end
		s.run(0.1)
		return s
	end

	---------------------------------------------------------------- riposte
	t.test("riposte: the next attack within its time winds up in half, once", function()
		local slash = LONGSWORD.moves.Slash
		local function windup(prepare)
			local m = CombatState.new()
			CombatState.update(m, 0, caps())
			prepare(m)
			assert(CombatState.request(m, { kind = "Attack", move = "Slash" }, 1, caps()))
			return m.action.startup, m
		end
		local quick, m = windup(function(m) CombatState.parried(m, 0.5) end)
		expect.near(quick, slash.startup / 2, 1e-9)
		CombatState.update(m, 5, caps())
		assert(CombatState.request(m, { kind = "Attack", move = "Slash" }, 5, caps()))
		expect.near(m.action.startup, slash.startup, 1e-9, "once")
		expect.near((windup(function(m) CombatState.parried(m, 1 - CombatState.RIPOSTE - 0.01) end)), slash.startup, 1e-9, "too late")
		expect.near((windup(function(m)
			CombatState.parried(m, 0.6)
			CombatState.interrupt(m, { kind = "Hit", duration = 0.2 }, 0.7)
		end)), slash.startup, 1e-9, "lost by being struck")
	end)

	-- A slash against a guard raised `ahead` seconds before the blade arrives.
	local function defended(ahead: number)
		local s = stage({ { "Player", "Longsword" }, { "Player", "Longsword", 0, -3 } })
		local a, v = s.f[1], s.f[2]
		local arrives = LONGSWORD.moves.Slash.startup + 0.07
		local function guard() assert(s.arena:request(v, { kind = "GuardUp", move = "Left", pitch = 0 })) end
		if ahead > arrives then
			guard()
			s.run(ahead - arrives)
		end
		assert(s.arena:request(a, { kind = "Attack", move = "Slash", pitch = 0 }))
		if ahead <= arrives then
			s.run(arrives - ahead)
			guard()
		end
		for _ = 1, 60 do
			if s.impacts.Parried or s.impacts.Blocked then break end
			s.run(DT)
		end
		return s, a, v
	end

	t.test("riposte: after a parry the heavy blow lands before the other recovers; a block gives nothing", function()
		local s, a, v = defended(0.15)
		expect.equal(s.impacts.Parried, 1); expect.equal(s.lost[v], nil)
		expect.equal(a.machine.action.kind, "Stagger"); expect.equal(a.machine.action.move, "Parried")
		s.run(0.2) -- until the player has seen it
		assert(s.arena:request(v, { kind = "Attack", move = "Chop", pitch = 0 }))
		expect.near(v.machine.action.startup, LONGSWORD.moves.Chop.startup / 2, 1e-9)
		local open = false
		for _ = 1, 30 do
			local before = a.machine.action
			s.run(DT)
			if s.lost[a] then
				open = before ~= nil and before.move == "Parried"
				break
			end
		end
		local said = {}
		for kind, n in s.impacts do table.insert(said, `{kind} {n}`) end
		local d = (v.character.now.frame.Position - a.character.now.frame.Position).Magnitude
		expect.truthy(s.lost[a] and open, `it lands while the attacker is still open ({table.concat(said, ", ")}, lost {s.lost[a]}, {d} studs apart)`)
		s.done()

		s, a, v = defended(0.6)
		expect.equal(s.impacts.Blocked, 1); expect.equal(s.impacts.Parried, nil)
		s.run(0.1)
		assert(s.arena:request(v, { kind = "Attack", move = "Chop", pitch = 0 }))
		expect.near(v.machine.action.startup, LONGSWORD.moves.Chop.startup, 1e-9, "a block")
		s.done()
	end)

	---------------------------------------------------------------- knockdown
	t.test("knockdown: down for its time whatever else happens, then safe from the next for a moment", function()
		local m = CombatState.new()
		CombatState.update(m, 0, caps())
		CombatState.interrupt(m, { kind = "Knockdown", yaw = 0.5 }, 0)
		expect.equal(m.action.move, "Knockdown"); expect.near(m.action.yaw, 0.5, 1e-9)
		for _, kind in { "Attack", "GuardUp", "Roll" } do
			expect.truthy(not CombatState.request(m, { kind = kind, move = if kind == "Attack" then "Slash" else nil }, 0.5, caps()), kind)
		end
		CombatState.interrupt(m, { kind = "Hit", duration = 0.4 }, 0.6)
		expect.equal(m.action.move, "Knockdown", "a blow does not bring it to its feet")
		local oneArm = caps({ RightArm = true, LeftArm = false, RightLeg = true, LeftLeg = true })
		CombatState.update(m, 0.8, oneArm)
		expect.equal(m.action.move, "Knockdown", "nor does a lost arm")
		CombatState.update(m, CombatState.KNOCKDOWN - 0.01, oneArm); expect.truthy(m.action, "still down")
		CombatState.update(m, CombatState.KNOCKDOWN + 0.01, oneArm); expect.equal(m.action, nil)
		CombatState.interrupt(m, { kind = "Knockdown" }, CombatState.KNOCKDOWN + 0.3)
		expect.equal(m.action.move, nil, "only staggers"); expect.truthy(m.action.duration < 0.6)
		CombatState.update(m, 5, oneArm)
		CombatState.interrupt(m, { kind = "Knockdown" }, 5)
		expect.equal(m.action.move, "Knockdown", "and later down again")
	end)

	t.test("quake: a blow that comes down shakes everybody near it but those who roll, and does not throw a giant", function()
		local smash = Weapons.get("Hammer").moves.Smash
		smash.quake = { radius = 5, stagger = 0.5, shove = 8, knockdown = true }
		local ok, why = pcall(function()
			-- it comes down about 4 studs ahead: next to it, in a roll next to it, far away, a giant next to it
			local s = stage({ { "Player", "Hammer" }, { "Player", nil, 4, -4 }, { "Player", nil, -4, -4 }, { "Player", nil, 0, -16 }, { "Player", nil, 0, -8, 10 } })
			assert(s.arena:request(s.f[1], { kind = "Attack", move = "Smash", pitch = -0.4 }))
			s.run(smash.startup + smash.active - 0.15)
			assert(s.arena:request(s.f[3], { kind = "Roll", yaw = 0 }))
			s.run(0.25)
			local function what(i)
				local action = s.f[i].machine.action
				return action and (action.move or action.kind)
			end
			expect.equal(s.impacts.Quake, 1)
			expect.equal(what(2), "Knockdown"); expect.equal(what(3), "Roll"); expect.equal(what(4), nil); expect.equal(what(5), nil)
			expect.equal(next(s.lost), nil, "it takes no voxel")
			s.done()
		end)
		smash.quake = nil
		assert(ok, why)
	end)

	t.test("quake: whoever has answered it with a roll, early or late, keeps their footing; whoever walked or rolled long ago does not", function()
		for _, blow in {
			{ kit = "Ravager", weapon = "RavagerFists", move = "Slam", x = -6.6, z = -5.5 }, { kit = "Colossus", weapon = "ColossusFists", move = "Crush", x = -8.5, z = -7 },
			{ kit = "Colossus", weapon = "ColossusFists", move = "Stomp", x = 6, z = -4 }, { kit = "Player", weapon = "Hammer", move = "Titan", x = 5, z = -4 },
		} do
			local move = Weapons.get(blow.weapon).moves[blow.move]
			-- how long before it lands they answer; the roll takes 0.55 s of it
			for name, before in { early = math.min(0.85, move.startup), late = 0.3, walks = -1, ["long ago"] = 1.1 } do
				local s = stage({ { blow.kit, if blow.kit == "Player" then "Hammer" else nil }, { "Player", nil, blow.x, blow.z } }) -- beside the blow
				s.f[1].vitals.meters.Hammer = 1
				local man, thrown = s.f[2], false
				local lands, asked = 1.2 + move.startup + move.active, false
				for i = 1, 180 do
					if i == math.round(1.2 / DT) then assert(s.arena:request(s.f[1], { kind = "Attack", move = blow.move, pitch = 0 })) end
					if before > 0 and not asked and i * DT >= lands - before then
						asked = true
						assert(s.arena:request(man, { kind = "Roll", yaw = 0 }))
					end
					if before < 0 and i * DT > 1.4 and not thrown then -- away from it, but not far enough
						local at = man.character.now.frame
						man.character.drive = function(dt) return at * CFrame.new(0, 0, 0.4 * dt), 0 end
					end
					s.arena:step(DT)
					local a = man.machine.action
					thrown = thrown or (a ~= nil and a.kind == "Stagger")
				end
				expect.equal(s.impacts.Quake, 1, blow.move); expect.equal(s.lost[man], nil, `{blow.move}, {name}: only the ground`)
				expect.equal(not thrown, name == "early" or name == "late", `{blow.move}: {name}`)
				s.done()
			end
		end
	end)

	t.test("poise: a heavy body staggers for less long, a giant not at all", function()
		local out = {}
		for i, weight in { 1, 3, 10 } do
			local s = stage({ { "Player", "Longsword" }, { "Player", nil, 0, -2.6, weight } })
			assert(s.arena:request(s.f[1], { kind = "Attack", move = "Kick", pitch = 0 }))
			local longest = 0
			for _ = 1, 60 do
				s.run(DT)
				local action = s.f[2].machine.action
				if action and action.kind == "Stagger" and not action.move then longest = math.max(longest, action.duration) end
			end
			expect.truthy(s.impacts.Crush, "it hits")
			out[i] = longest
			s.done()
		end
		expect.near(out[1], Weapons.get("Kick").moves.Kick.profile.stagger, 1e-6)
		expect.near(out[2], out[1] / 3, 1e-6); expect.equal(out[3], 0)
	end)
end
