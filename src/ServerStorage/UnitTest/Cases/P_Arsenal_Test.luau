--!native
-- The opponents' weapons: stabs, moves bound to one limb, pairs of blades, weapons that are part of the body.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local SwingPose = require(Core.SwingPose)
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)
	local expect = t.expect

	local DT = 1 / 60
	local WHOLE = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }

	local function without(...): { [string]: boolean }
		local limbs = table.clone(WHOLE)
		for _, name in { ... } do limbs[name] = false end
		return limbs
	end

	local function stage()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		return arena, function()
			arena:clear()
			folder:Destroy()
		end
	end

	-- Voxels a move takes from a Player who stands `distance` ahead, both on their legs. nil: refused.
	local function takes(kit: string, weapon: string, move: string, distance: number, pitch: number): number
		local arena, done = stage()
		local a = arena:spawn({ kit = Kit.get(kit), frame = CFrame.new(), weapon = weapon })
		local v = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -distance), Vector3.zero) })
		Legs.new(a.character, { others = function() return { v.character } end })
		Legs.new(v.character, { others = function() return { a.character } end })
		for _ = 1, 5 do arena:step(DT) end
		local lost = 0
		arena.listener = { damaged = function(f, cells) if f == v then lost += #cells end end }
		assert(arena:request(a, { kind = "Attack", move = move, pitch = pitch }))
		repeat arena:step(DT) until not a.machine.action
		done()
		return lost
	end

	t.test("weapons: every one validates, and every guard knows a line against every move", function()
		local moves = {}
		for _, w in Weapons.all do
			Weapons.validate(w)
			for id in w.moves do moves[id] = w.id end
		end
		for _, w in Weapons.all do
			if w.guard and w.id ~= "Sword" and w.id ~= "Greatsword" then
				for id, from in moves do
					local kick = Weapons.get(from).moves[id].profile.unblockable
					expect.truthy(kick or w.guard.blocks[id], `{w.id} has no line against {from} {id}`)
				end
			end
		end
	end)

	t.test("weapons: whoever raises a guard at the last moment parries with every weapon, and a moment too early only blocks", function()
		local rows, weapons = {}, {}
		for id, w in Weapons.all do
			if w.guard and not w.strapped and w.id ~= "Sword" and w.id ~= "Greatsword" then table.insert(weapons, id) end
		end
		table.sort(weapons)
		-- What becomes of a Slash that meets a guard raised `at` seconds after it began (< 0: before), and when they meet.
		local function meet(id: string, at: number): (string?, number)
			local arena, done = stage()
			local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(), weapon = "Longsword" })
			local v = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -3.2), Vector3.zero), weapon = id })
			local kind, when, begun = nil :: string?, 0, 0
			arena.listener = { impact = function(e)
				if e.kind == "Parried" or e.kind == "Blocked" then kind, when = e.kind, arena.clock - begun end
			end }
			arena:step(DT)
			begun = arena.clock + math.max(-at, 0)
			while not kind and arena.clock - begun < 0.6 do
				local now = arena.clock - begun
				if v.machine.action == nil and now >= at - 1e-6 then assert(arena:request(v, { kind = "GuardUp" })) end
				if a.machine.action == nil and now >= -1e-6 then assert(arena:request(a, { kind = "Attack", move = "Slash", pitch = 0 })) end
				arena:step(DT / 2)
			end
			done()
			return kind, when
		end
		for _, id in weapons do
			local guard = Weapons.get(id).guard
			local early, touch = meet(id, -0.3)
			expect.equal(early, "Blocked", `{id}: a guard that has long stood`)
			local parry = meet(id, touch - guard.raise - Weapons.PARRY / 2)
			expect.equal(parry, "Parried", `{id}: a guard that has just come up`)
			table.insert(rows, `{id} {math.round((guard.parryWindow - guard.raise) * 1000)} ms`)
		end
		return table.concat(rows, ", ")
	end)

	for _, id in { "Gladius", "TwinBlades", "Spear", "Cleaver" } do
		t.test(`weapons: every move of the {id} hits in its range`, function()
			local rows = {}
			for name in Weapons.get(id).moves do
				local row, best = {}, 0
				for _, distance in { 2.4, 3.3, 4.2, 5.4, 6.6 } do
					local n = takes("Player", id, name, distance, -0.1)
					table.insert(row, tostring(n))
					best = math.max(best, n)
				end
				table.insert(rows, `{name} {table.concat(row, "/")}`)
				expect.truthy(best >= 10, `{id} {name}: {table.concat(row, "/")}`)
			end
			return "voxels at 2.4/3.3/4.2/5.4/6.6 studs: " .. table.concat(rows, ", ")
		end)
	end

	-- Whether one blow at the middle of the body kills a Player who stands there.
	local function dies(kit: string, weapon: string, move: string, distance: number, beside: number): boolean
		local arena, done = stage()
		local a = arena:spawn({ kit = Kit.get(kit), frame = CFrame.new(), weapon = weapon })
		local at = CFrame.new(beside, 0, 0) * CFrame.lookAt(Vector3.new(0, 0, -distance), Vector3.zero)
		local v = arena:spawn({ kit = Kit.get("Player"), frame = at })
		v.character.drive = function() return at, 0 end
		local legs = Legs.new(a.character, { others = function() return { v.character } end })
		legs:steer(Vector3.zero, 0)
		for _ = 1, 5 do arena:step(DT) end
		local shoulder = 0.78 * a.character.structure.grid.sy * a.character.structure.grid.voxelSize
		assert(arena:request(a, { kind = "Attack", move = move, pitch = math.atan2(3 - shoulder, distance) }))
		repeat arena:step(DT) until not a.machine.action or not v.status.alive
		local dead = not v.status.alive
		done()
		return dead
	end

	-- Voxels that each of two blows of a player takes from an opponent who stands there and does nothing.
	local function twice(kit: string, move: string, gap: number, side: number): { number }
		local arena, done = stage()
		local a = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword" }, frame = CFrame.new(0, 0, gap) })
		local v = arena:spawn({ kitName = kit, frame = CFrame.Angles(0, math.pi, 0) })
		local stand, look = v.character.now.frame, math.atan2(side, gap)
		v.character.drive = function() return stand, 0 end
		local legs = Legs.new(a.character, { others = function() return { v.character } end })
		local function step(n: number) for _ = 1, n do legs:steer(Vector3.zero, look); arena:step(DT) end end
		local grid, taken = v.character.structure.grid, {}
		step(6)
		while #taken < 2 and v.status.alive do
			for _ = 1, 240 do if a.machine.action or v.machine.action then step(1) end end
			a.character.now.frame = CFrame.new(0, 0, gap) * CFrame.Angles(0, look, 0); step(10)
			a.character.now.frame = CFrame.new(0, 0, gap) * CFrame.Angles(0, look, 0)
			local before = grid.count
			assert(arena:request(a, { kind = "Attack", move = move, pitch = 0 }))
			repeat step(1) until not a.machine.action or a.machine.action.kind ~= "Attack"
			step(1)
			table.insert(taken, before - grid.count)
		end
		done()
		return taken
	end
	t.test("longsword: whoever wears iron gets the heavy blow, a helmet holds the first Chop and the second one opens it", function()
		local told = {}
		for _, kit in { "Gladiator", "Sentinel", "Executioner" } do
			for _, at in { { 3.1, 0.2 }, { 4, 0.2 } } do
				local taken = twice(kit, "Chop", at[1], at[2])
				expect.truthy(taken[1] < 37, `{kit} at {at[1]}: the first one takes {taken[1]} voxels through a whole helmet`)
				expect.truthy(taken[2] and taken[2] >= 37, `{kit} at {at[1]}: the second one takes {taken[2]} voxels`)
				table.insert(told, `{kit} {table.concat(taken, " + ")}`)
			end
		end
		return table.concat(told, "; ")
	end)

	t.test("spear: the Sweep kills whoever stands where the Sentinel wants them, and nobody inside its head", function()
		for _, distance in { 5, 5.4 } do
			for _, beside in { -0.3, 0.3 } do
				expect.truthy(dies("Sentinel", "Spear", "Sweep", distance, beside), `from {distance} studs, {beside} beside the middle`)
			end
		end
		expect.truthy(not dies("Sentinel", "Spear", "Sweep", 3, 0), "somebody at its shaft lives")
	end)

	t.test("cleaver: Execute and Reap kill with one blow from 3.5 studs on, also a little beside; close to its wielder one lives", function()
		for _, move in { "Execute", "Reap" } do
			for _, distance in { 3.6, 4.4, 5.5 } do
				for _, beside in { -0.3, 0.3 } do
					expect.truthy(dies("Executioner", "Cleaver", move, distance, beside), `{move} from {distance} studs, {beside} beside the middle`)
				end
			end
			expect.truthy(not dies("Executioner", "Cleaver", move, 2.3, 0), `{move}: somebody at its chest is inside the blade`)
		end
	end)

	t.test("stab: the weapon lies still on the line of aim and the hand drives it forward", function()
		for _, kit in { "Player", "Humanoid" } do
			for _, pitch in { -0.4, 0, 0.3 } do
				local arena, done = stage()
				local a = arena:spawn({ kit = Kit.get(kit), frame = CFrame.new(), weapon = "Gladius" })
				assert(arena:request(a, { kind = "Attack", move = "Stab", pitch = pitch }))
				local move = Weapons.get("Gladius").moves.Stab
				local wanted = SwingPose.thrust(move, pitch, move.startup, move.startup, 1)
				local first, last
				repeat
					arena:step(DT)
					local at = a.character.now.actionT
					if at >= move.startup and at <= move.startup + move.active then
						local grip = a.character:gripAt(1)
						expect.near(grip.LookVector:Dot(wanted), 1, 0.002, `{kit} {pitch}: points at the aim`)
						first, last = first or grip.Position, grip.Position
					end
				until not a.machine.action
				local way = last - first
				expect.truthy(way.Magnitude > 0.8, `{kit} {pitch}: the hand travels {way.Magnitude}`)
				expect.truthy(way.Unit:Dot(wanted) > 0.93, `{kit} {pitch}: along the aim ({way.Unit:Dot(wanted)})`)
				done()
			end
		end
	end)

	t.test("limbs: a move bound to one arm uses it, also when the other holds the weapon, and dies with it", function()
		local function request(move, limbs, hand)
			local m = CombatState.new()
			local ok, why = CombatState.request(m, { kind = "Attack", move = move }, 0, { alive = true, limbs = limbs, weapon = "TwinBlades", hand = hand })
			return ok, why, m.action and m.action.limb
		end
		local _, _, limb = request("LeftCut", WHOLE, "RightArm")
		expect.equal(limb, "LeftArm")
		_, _, limb = request("Cross", without("RightArm"), "LeftArm")
		expect.equal(limb, "LeftArm", "a move for either hand")
		local ok, why = request("RightCut", without("RightArm"), "LeftArm")
		expect.truthy(not ok and why == "that arm is gone", why)
		expect.truthy(not Weapons.usable(Weapons.get("TwinBlades").moves.LeftCut, without("LeftArm")))

		-- the chain runs from hand to hand
		local m = CombatState.new()
		local caps = { alive = true, limbs = WHOLE, weapon = "TwinBlades", hand = "RightArm" }
		assert(CombatState.request(m, { kind = "Attack", move = "RightCut" }, 0, caps))
		local move = Weapons.get("TwinBlades").moves.RightCut
		assert(CombatState.request(m, { kind = "Attack", move = "LeftCut" }, move.startup + 0.02, caps))
		CombatState.update(m, move.startup + move.active + move.chainAt + 0.001, caps)
		expect.equal(m.action.move, "LeftCut"); expect.equal(m.action.limb, "LeftArm")
	end)

	t.test("limbs: whoever loses the arm of one blade fights on with the other; without arms both are gone", function()
		local arena, done = stage()
		local f = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.new(), weapon = "TwinBlades" })
		arena:step(DT)
		local dropped = 0
		arena.listener = { dropped = function() dropped += 1 end }
		local function cut(bone)
			local s = f.character.structure
			Support.cutCells(arena.world, s, Support.boneCells(f.character, bone))
			for _ = 1, 40 do arena:step(DT) end
		end
		expect.equal(f.character.now.hand, "RightArm")
		cut("RightUpperArm")
		expect.equal(f.status.limbs.RightArm, false)
		expect.equal(f.character.now.weapon, "TwinBlades"); expect.equal(f.character.now.hand, "LeftArm"); expect.equal(dropped, 0)
		expect.truthy(arena:request(f, { kind = "Attack", move = "LeftCut" }), "cuts with the other")
		for _ = 1, 60 do arena:step(DT) end
		cut("LeftUpperArm")
		expect.equal(f.character.now.weapon, nil); expect.equal(dropped, 1)
		done()
	end)

	t.test("light: whatever cuts or stabs within 0.3 s of a player's key, and nothing else", function()
		local list = {}
		for id, w in Weapons.all do
			for name, m in w.moves do
				local quick = w.slots ~= nil and not m.ultimate and m.profile.kind == "Cut" and m.startup < 0.3
				expect.equal(m.light == true, quick, `{id}/{name}, live after {m.startup} s`)
				if quick then table.insert(list, name) end
			end
		end
		table.sort(list)
		expect.truthy(table.find(list, "Stab") and table.find(list, "Dart"), "thrusts too")
		return table.concat(list, ", ")
	end)

	t.test("natural weapons: a shield strikes only while it is on its arm", function()
		expect.equal(table.concat(Weapons.natural(nil, {}), ","), "Kick")
		expect.equal(table.concat(Weapons.natural({ "Kick" }, { Shield = true }), ","), "Kick,Shield")
		expect.equal(table.concat(Weapons.natural({ "Kick" }, { Shield = false }), ","), "Kick")
		local function caps(on, limbs)
			return { alive = true, limbs = limbs or WHOLE, weapon = "Spear", hand = "RightArm", natural = Weapons.natural({ "Kick" }, { Shield = on }) }
		end
		expect.truthy(not CombatState.request(CombatState.new(), { kind = "Attack", move = "Bash" }, 0, caps(false)), "no shield")
		expect.truthy(not CombatState.request(CombatState.new(), { kind = "Attack", move = "Bash" }, 0, caps(true, without("LeftArm"))), "no arm")
		local m = CombatState.new()
		expect.truthy(CombatState.request(m, { kind = "Attack", move = "Bash" }, 0, caps(true)))
		expect.equal(m.action.weapon, "Shield"); expect.equal(m.action.limb, "LeftArm")
		CombatState.update(m, 0.1, caps(true))
		expect.equal(m.action.kind, "Attack")
		CombatState.update(m, 0.2, caps(false))
		expect.equal(m.action.kind, "Stagger", "it broke in the middle of the push")
	end)
end
