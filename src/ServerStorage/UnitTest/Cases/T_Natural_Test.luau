--!native
-- What the monsters strike with: every blow is announced, reaches from their feet to its end, harms only what it touches, is
-- rolled through, and ends when the limb it is made with is gone.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local ClashSweep = require(Core.ClashSweep)
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local Support = require(UnitTest.Support)
	local Gauge = require(UnitTest.Gauge)
	local expect = t.expect

	local DT = 1 / 60
	local kits = { Ravager = Kit.get("Ravager"), Colossus = Kit.get("Colossus"), Stalker = Kit.get("Stalker"), Player = Kit.get("Player") }
	-- Where a blow lands: nearest = the two bodies touch, for a claw where its head no longer is in the way. pitch: as it is aimed
	-- at a man. limb: without its side; a jaw there is only one of.
	local BLOWS = {
		{ kit = "Ravager", move = "Maul", limb = "Arm", pitch = -0.4, from = 3.6, to = 7.6, windup = 0.65 },
		{ kit = "Ravager", move = "Slam", limb = "Arm", pitch = 0, from = 3.6, to = 8, windup = 0.65 },
		{ kit = "Colossus", move = "Sweep", limb = "Arm", pitch = -0.6, from = 4.2, to = 8, windup = 0.65 },
		{ kit = "Colossus", move = "Strike", limb = "Arm", pitch = 0, from = 4.2, to = 8.4, windup = 0.65 },
		{ kit = "Colossus", move = "Crush", limb = "Arm", pitch = 0, from = 4.2, to = 8.4, windup = 0.65 },
		{ kit = "Colossus", move = "Stomp", limb = "Leg", pitch = 0, from = 4.2, to = 6.6, windup = 0.65 },
		{ kit = "Stalker", move = "Claw", limb = "Leg", pitch = 0, from = 4.8, to = 6.6, windup = 0.45 },
		{ kit = "Stalker", move = "Bite", limb = "Jaw", pitch = 0, from = 3.7, to = 6.6, windup = 0.45 },
	}
	local function limbOf(blow, side)
		return if blow.limb == "Jaw" then "Jaw" elseif blow.kit == "Stalker" then `Front{side}Leg` else side .. blow.limb
	end
	local function moveOf(blow)
		return Weapons.get(kits[blow.kit].natural[1]).moves[blow.move]
	end

	-- A monster in the middle looking along -Z and men at the given places, all on their legs.
	local function stage(kit, places)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, men = {}, lost = {}, thrown = {}, kinds = {} }
		s.monster = arena:spawn({ kit = kits[kit], frame = CFrame.new() })
		local all = { s.monster.character }
		for i, at in places do
			local f = arena:spawn({ kit = kits.Player, frame = CFrame.lookAt(at, Vector3.zero), weapon = "Longsword" })
			s.men[i], s.lost[f] = f, 0
			table.insert(all, f.character)
		end
		for _, c in all do Legs.new(c, { others = function() return all end }) end
		arena.listener = {
			damaged = function(f, cells) s.lost[f] = (s.lost[f] or 0) + #cells end,
			impact = function(e) s.kinds[e.kind] = (s.kinds[e.kind] or 0) + 1 end,
		}
		function s.run(seconds)
			for _ = 1, math.round(seconds / DT) do
				arena:step(DT)
				for _, f in s.men do
					local a = f.character.now.action
					if a and a.move == "Knockdown" then s.thrown[f] = true end
				end
			end
		end
		function s.done()
			arena:clear()
			folder:Destroy()
		end
		s.run(0.1)
		return s
	end

	t.test("monsters: every blow is announced, can be feinted at first, and is made with a limb the body has", function()
		local count = 0
		for _, name in { "Ravager", "Stalker", "Colossus" } do
			local kit = kits[name]
			for _, id in kit.natural do
				if id == "Kick" then continue end -- as everybody's
				local w = Weapons.get(id)
				for _, m in w.moves do
					expect.truthy(m.startup >= (if name == "Stalker" then 0.45 else 0.65), `{id} {m.id}: {m.startup}`)
					expect.truthy(m.throws or m.cancelUntil > 0.1, `{id} {m.id} can be feinted`) -- a throw begins with somebody in the hand
					for _, limb in m.limbs or w.limbs do
						expect.truthy(kit.limbs[limb], `{name} has no {limb} for {m.id}`)
					end
					count += 1
				end
			end
		end
		expect.equal(count, 13)
	end)

	t.test("monsters: the Ravager on one leg limps: its foot stands still or steps, and it strikes without a jump", function()
		local kit, rows = Kit.get("Ravager"), {}
		local function go(z) return function(g) g.wish = Vector3.new(0, 0, -z) end end
		for _, leg in { "LeftLeg", "RightLeg" } do
			for _, pace in { 0.5, 1 } do
				local g = Gauge.new(kit, { leg }, "Limp")
				g:run(0.8, { { 0, go(pace) } })
				local r = g:run(2, {})
				local way = 2 * g.state.vel.Magnitude
				expect.truthy(way > 2, "it goes")
				expect.truthy(r.skid < 0.08 * way, `without {leg} at {pace}: its foot slides {r.skid} of {way} studs`)
				expect.truthy(r.jump < 0.25, `without {leg} at {pace}: {r.jump} studs: {r.jumpAt}`)
				table.insert(rows, string.format("%.2f of %.1f", r.skid, way))
			end
			for _, id in { "Maul", "Slam", "Seize" } do
				local g = Gauge.new(kit, { leg }, "Limp")
				local r = g:run(2.6, { { 0, go(1) }, { 0.6, function() g:ask("Attack", id, 0) end } })
				expect.equal(g.refused, 0, id)
				expect.truthy(r.jump < g.body.grid.voxelSize, `{id} without {leg}: {r.jump} studs: {r.jumpAt}`)
			end
		end
		return "slid " .. table.concat(rows, ", ") .. " studs"
	end)

	for _, blow in BLOWS do
		t.test(`monsters: the {blow.kit}'s {blow.move} hits a man from its feet to its reach, and nobody beyond or behind`, function()
			local move, row = moveOf(blow), {}
			for i = 0, 3 do
				local distance = blow.from + (blow.to - blow.from) * i / 3
				-- One man in front; one behind its back; one two arms further than it can reach.
				local s = stage(blow.kit, { Vector3.new(0, 0, -distance), Vector3.new(0, 0, blow.from + 0.6), Vector3.new(0, 0, -blow.to - 6) })
				assert(s.arena:request(s.monster, { kind = "Attack", move = blow.move, pitch = blow.pitch }))
				s.run(move.startup - 2 * DT)
				expect.equal(s.lost[s.men[1]], 0, "nothing happens in the windup")
				s.run(move.active + move.recovery)
				local taken = s.lost[s.men[1]]
				table.insert(row, tostring(taken))
				expect.truthy(taken >= 30, `{taken} voxels at {distance} studs`)
				expect.equal(s.lost[s.men[2]], 0, `behind it, {distance}`)
				expect.equal(s.lost[s.men[3]], 0, `out of reach, {distance}`)
				expect.equal(s.lost[s.monster] or 0, 0, "itself")
				expect.truthy(move.startup >= blow.windup, "announced")
				s.done()
			end
			return string.format("voxels from %.1f to %.1f studs: %s", blow.from, blow.to, table.concat(row, "/"))
		end)
	end

	t.test("monsters: claw and bite cost a whole man an arm, a leg or a piece, but rarely his life", function()
		local rng, rows = Random.new(77), {}
		for _, blow in { BLOWS[7], BLOWS[8] } do
			local move = moveOf(blow)
			local hits, dead, limbs = 0, 0, 0
			for _ = 1, 24 do
				local s = stage(blow.kit, { CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0) * Vector3.new(0, 0, -rng:NextNumber(3.7, 6.6)) })
				local man = s.men[1]
				assert(s.arena:request(s.monster, { kind = "Attack", move = blow.move, pitch = rng:NextNumber(-0.3, 0.35) }))
				s.run(move.startup + move.active + move.recovery)
				if s.lost[man] > 0 then
					hits += 1
					if not man.status.alive then dead += 1 else
						for _, works in man.status.limbs do if not works then limbs += 1; break end end
					end
				end
				s.done()
			end
			expect.truthy(hits >= 18, `{blow.move} hits {hits} of 24`)
			expect.truthy(dead <= 3, `{blow.move} kills with {dead} of {hits}`)
			expect.truthy(limbs >= hits / 4, `{blow.move} takes a limb with {limbs} of {hits}`)
			table.insert(rows, `{blow.move}: {hits} hits, {limbs} limbs, {dead} dead`)
		end
		return table.concat(rows, "; ")
	end)

	t.test("monsters: a Ravager that has lost both arms still kicks", function()
		local s = stage("Ravager", { Vector3.new(0, 0, -4.4) })
		local body = s.monster.character
		for _, limb in { "RightArm", "LeftArm" } do
			Support.cutCells(s.arena.world, body.structure, Support.boneCells(body, body.rig.bones[body.kit.limbs[limb].lower].name))
		end
		s.run(2)
		expect.equal(s.monster.status.alive, true)
		expect.equal((s.arena:request(s.monster, { kind = "Attack", move = "Maul", pitch = 0 })), false, "no fists")
		local ok, why = s.arena:request(s.monster, { kind = "Attack", move = "Kick", weapon = "Kick", pitch = 0 })
		expect.truthy(ok, why)
		s.run(1)
		expect.truthy(s.lost[s.men[1]] > 0, "and it lands")
		s.done()
	end)

	t.test("monsters: whoever rolls as a blow arrives is not hit, nor thrown by the ground", function()
		local rows = {}
		for _, blow in BLOWS do
			local move, line = moveOf(blow), {}
			local safe = 0
			for step = -3, 2 do
				local wait = 0.05 * step
				local s = stage(blow.kit, { Vector3.new(0, 0, -(blow.from + blow.to) / 2) })
				local man = s.men[1]
				assert(s.arena:request(s.monster, { kind = "Attack", move = blow.move, pitch = blow.pitch }))
				s.run(move.startup + wait)
				if s.arena:request(man, { kind = "Roll", yaw = 0 }) then s.run(move.active - wait + 0.4) else s.run(0.8) end
				local hit = s.lost[man] > 0 or s.thrown[man]
				table.insert(line, if s.lost[man] > 0 then "x" elseif hit then "q" else ".")
				if not hit then safe += 1 end
				s.done()
			end
			expect.truthy(safe >= 2, `{blow.move}: {table.concat(line)}`)
			table.insert(rows, `{blow.move} {table.concat(line)}`)
		end
		return "roll 0.15 s before the blow to 0.1 s into it: " .. table.concat(rows, ", ")
	end)

	t.test("monsters: a blow dies with the limb it is made with, and the next one is made with the other", function()
		for _, blow in BLOWS do
			local move = moveOf(blow)
			local s = stage(blow.kit, { Vector3.new(0, 0, -(blow.from + blow.to) / 2) })
			local body, man = s.monster.character, s.men[1]
			assert(s.arena:request(s.monster, { kind = "Attack", move = blow.move, pitch = blow.pitch }))
			s.run(0.5 * move.startup)
			local limb = body.now.action.limb
			expect.equal(limb, limbOf(blow, "Right"))
			local l = body.kit.limbs[limb]
			Support.cutCells(s.arena.world, body.structure, Support.boneCells(body, body.rig.bones[l.lower].name))
			s.run(DT)
			expect.truthy(not s.monster.status.limbs[limb], "the limb is gone")
			local a = body.now.action
			expect.truthy(not a or a.kind ~= "Attack", `{blow.move} goes on without its limb`)
			s.run(move.startup + move.active + 0.3)
			expect.equal(s.lost[man], 0, `{blow.move}: the man is unhurt`)
			s.run(1.5)
			local ok, why = s.arena:request(s.monster, { kind = "Attack", move = blow.move, pitch = blow.pitch })
			if blow.limb == "Jaw" then
				expect.truthy(not ok, "nothing left to bite with")
			else
				expect.truthy(ok, `{blow.move}: {why}`)
				expect.equal(body.now.action.limb, limbOf(blow, "Left"))
			end
			s.done()
		end
	end)

	t.test("monsters: the ground throws who stands near a Slam or Crush, and leaves who stands off", function()
		for _, blow in { BLOWS[2], BLOWS[5] } do
			local move = moveOf(blow)
			local radius = move.quake.radius
			local s = stage(blow.kit, { Vector3.new(radius, 0, -6), Vector3.new(0, 0, -(6 + radius + 4)) })
			assert(s.arena:request(s.monster, { kind = "Attack", move = blow.move }))
			s.run(move.startup + move.active + 0.2)
			expect.truthy(s.thrown[s.men[1]], `{blow.move}: beside the fists`)
			expect.equal(s.lost[s.men[1]], 0, `{blow.move}: the ground breaks nobody`)
			expect.truthy(not s.thrown[s.men[2]], `{blow.move}: far away`)
			s.done()
		end
	end)

	t.test("monsters: a blade goes into the arm that strikes, a guard stops it, and a giant's is not stopped", function()
		local box = { { size = Vector3.new(1, 1, 1), offset = CFrame.new() } }
		local function part(id, kind, from, to, more)
			local p = { id = id, kind = kind, owner = id, boxes = box, from = 0, to = 1, pose = function(alpha) return CFrame.new(from:Lerp(to, alpha)) end }
			for k, v in more or {} do p[k] = v end
			return p
		end
		local L, R, M = Vector3.new(-3, 0, 0), Vector3.new(3, 0, 0), Vector3.zero
		local function met(a, b)
			local events = ClashSweep.resolve({ a, b })
			return if events[1] then events[1].kind else "nothing"
		end
		expect.equal(met(part(1, "Swing", L, R), part(2, "Swing", R, L)), "Clash", "two blades")
		expect.equal(met(part(1, "Swing", L, R, { flesh = true }), part(2, "Swing", R, L)), "nothing", "an arm and a blade")
		expect.equal(met(part(1, "Swing", L, R), part(2, "Swing", R, L, { flesh = true })), "nothing", "a blade and an arm")
		expect.equal(met(part(1, "Swing", L, R, { flesh = true }), part(2, "Guard", M, M)), "Blocked", "an arm and a guard")

		-- and in a fight: the guard finds its line by itself
		local rows = {}
		for _, case in { { BLOWS[1], true }, { BLOWS[3], false } } do
			local blow, stops = case[1], case[2]
			local move = moveOf(blow)
			local function lost(guards: boolean): number
				local s = stage(blow.kit, { Vector3.new(0, 0, -5.4) })
				local man = s.men[1]
				assert(s.arena:request(s.monster, { kind = "Attack", move = blow.move, pitch = blow.pitch }))
				s.run(0.2)
				if guards then
					assert(s.arena:request(man, { kind = "GuardUp" }))
				end
				s.run(move.startup + move.active)
				local n = s.lost[man]
				s.done()
				return n
			end
			local behind, open = lost(true), lost(false)
			if stops then
				expect.truthy(behind < open / 2, `{blow.move}: {behind} voxels through a guard, {open} without`)
			else
				expect.truthy(behind >= open * 0.8 and open >= 30, `{blow.move}: only {behind} of {open}, nothing holds it`)
			end
			table.insert(rows, `{blow.move} {behind} of {open}`)
		end
		return "voxels lost behind a guard: " .. table.concat(rows, ", ")
	end)

	t.test("monsters: their blows are continuous, whatever cuts them short, and stay out of the ground", function()
		local worst, where, deepest, whereDeep = 0, "", 0, ""
		for _, blow in BLOWS do
			local move, kit = moveOf(blow), kits[blow.kit]
			local voxel = Gauge.new(kit).body.grid.voxelSize
			local cases = {
				{ "alone", {}, move.startup + move.active + move.recovery + 0.4 },
				{ "hit in the windup", { { 0.1 + 0.7 * move.startup, function(g) g:suffer({ kind = "Hit", duration = 0.4, yaw = 1 }) end } }, move.startup + 0.8 },
				{ "stopped", { { 0.1 + move.startup + 0.5 * move.active, function(g) g:suffer({ kind = "Blocked", duration = 0.5 }) end } }, move.startup + move.active + 1 },
				{ "feinted", { { 0.1 + 0.2 * move.startup, function(g) g:ask("Feint") end } }, 1 },
			}
			for _, case in cases do
				for _, missing in { {}, { limbOf(blow, "Right") } } do
					if #missing > 0 and (blow.move == "Stomp" or blow.move == "Bite") then continue end -- it kneels, or has no other
					local g = Gauge.new(kit, missing)
					local script = { { 0.1, function() g:ask("Attack", blow.move, blow.pitch) end } }
					table.move(case[2], 1, #case[2], 2, script)
					local r = g:run(case[3], script)
					expect.equal(g.refused, 0, `{blow.move} {case[1]}: {g.why}`)
					local name = `{blow.move} {case[1]}{if #missing > 0 then " with the left" else ""}`
					expect.truthy(r.jump < voxel, `{name}: a step stands out by {r.jump}: {r.jumpAt}`)
					if r.jump / voxel > worst then worst, where = r.jump / voxel, `{name}: {r.jumpAt}` end
					for bone, low in r.low do
						if string.find(bone, "Hand") or string.find(bone, "Fingers") or string.find(bone, "Foot") or string.find(bone, "Paw") then
							expect.truthy(low > -1.5 * voxel, `{name}: {bone} is {-low} studs in the ground`)
							if -low / voxel > deepest then deepest, whereDeep = -low / voxel, `{name}: {bone}` end
						end
					end
				end
			end
		end
		return string.format("worst step %.2f voxels (%s), deepest %.2f voxels (%s)", worst, where, deepest, whereDeep)
	end)
end
