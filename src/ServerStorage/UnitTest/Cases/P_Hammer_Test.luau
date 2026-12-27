--!native
-- What the Hammer has for being slow: its blow goes to its end whatever is cut from whoever swings it, and what it asks of the
-- others in return is only that they get out of the way.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local Locomotion = require(Core.Locomotion)
	local Weapons = require(Core.Weapons)
	local HAMMER = Weapons.get("Hammer")
	local FLAT = Vector3.new(1, 0, 1)
	local expect = t.expect

	local function duel(gap)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false, hidden = Instance.new("Folder") })
		local a = arena:spawn({ kitName = "Player", weapon = "Hammer", loadout = { "Hammer" }, frame = CFrame.new(0, 0, gap) })
		local v = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword" }, frame = CFrame.Angles(0, math.pi, 0) })
		return arena, a, v, function() arena:clear(); folder:Destroy() end
	end

	-- Takes a whole limb off the body, as a blade would that went through it.
	local function sever(arena, f, name)
		local s, limb = f.character.structure, f.character.kit.limbs[name]
		local hits = { map = {}, order = {}, duplicates = 0 }
		for _, i in s.grid:occupied() do
			if buffer.readu8(s.grid.bone, i) == limb.upper then
				hits.map[i] = Vector3.zero
				table.insert(hits.order, i)
			end
		end
		arena.world:cut(s, hits, 255)
	end

	-- A blow from which a limb is cut 0.2 s before it is live.
	local function without(move, limb, gap)
		local arena, a, v, done = duel(gap or 3.2)
		for _, f in { a, v } do
			local at = f.character.now.frame
			f.character.drive = function() return at, 0 end
		end
		local dropped = 0
		a.character.onDrop = function() dropped += 1 end
		arena:step(1 / 60)
		assert(arena:request(a, { kind = "Attack", move = move, pitch = 0 }))
		local whole, cut, clock = v.character.structure.grid.count, false, 0
		local own = HAMMER.moves[move]
		local r = { ended = nil }
		while clock < own.startup + own.active + 0.3 do
			if not cut and clock >= own.startup - 0.2 then
				cut = true
				sever(arena, a, limb)
			end
			arena:step(1 / 60)
			clock += 1 / 60
			local x = a.machine.action
			if cut and not r.ended and not (x and x.kind == "Attack") then
				r.ended, r.why, r.open = clock, if x then x.move else nil, if x then x.duration else 0
			end
		end
		r.lost, r.holds, r.dropped = whole - v.character.structure.grid.count, a.character.now.weapon, dropped
		r.live = own.startup + own.active
		done()
		return r
	end

	t.test("hammer: its blow goes to its end without the other arm, and then the hammer falls", function()
		local rows = {}
		for _, move in { "Swing", "Smash" } do
			local r = without(move, "LeftArm")
			table.insert(rows, string.format("%s took %d, over after %.2f s", move, r.lost, r.ended or 0))
			expect.truthy(r.lost > 60, rows[#rows])
			-- to its end, or until it has spent itself in the body it struck
			expect.truthy(r.ended and r.ended > HAMMER.moves[move].startup + 0.05 and r.ended < r.live + 0.05, rows[#rows])
			expect.equal(r.holds, nil, `{move}: nobody holds a hammer with one hand`)
			expect.equal(r.dropped, 1, `{move}: it falls once`)
			expect.equal(r.why, "WeaponLost", move)
			expect.truthy(r.open >= 0.5, `{move}: open for {r.open} s`) -- it has stopped in the body, and is over sooner for that
			local missed = without(move, "LeftArm", 9)
			expect.truthy(missed.lost == 0 and missed.open >= HAMMER.moves[move].recovery - 0.05, `{move} at nothing: a lost arm frees nobody earlier, {missed.open} s`)
		end
		return table.concat(rows, "; ")
	end)

	t.test("hammer: without the hand that leads it, and without a leg, its blow is over at once", function()
		for _, move in { "Swing", "Smash" } do
			for _, limb in { "RightArm", "LeftLeg" } do
				local r = without(move, limb)
				expect.equal(r.lost, 0, `{move} without {limb}`)
				expect.truthy(r.ended and r.ended < HAMMER.moves[move].startup, `{move} without {limb}: ended after {r.ended}`)
				expect.equal(r.holds, if limb == "LeftLeg" then "Hammer" else nil, `{move} without {limb}`)
			end
		end
	end)

	-- Rolls away `react` seconds after the windup has begun, and runs on that way. The striker walks and turns after them as a
	-- human does, 0.2 s late. Returns the voxels it cost.
	local WAYS = { back = 0, left = math.pi / 2, right = -math.pi / 2 }
	local function rolled(move, way, react, gap)
		local arena, a, v, done = duel(gap)
		local both = function() return { a.character, v.character } end
		local la, lv = Legs.new(a.character, { others = both }), Legs.new(v.character, { others = both })
		local seen, clock, going = {}, 0, nil
		local function step()
			table.insert(seen, v.character.now.frame.Position)
			local d = (seen[math.max(1, #seen - 24)] - a.character.now.frame.Position) * FLAT
			la:steer(if d.Magnitude > 3.2 then d.Unit else Vector3.zero, math.atan2(-d.X, -d.Z))
			local e = (a.character.now.frame.Position - v.character.now.frame.Position) * FLAT
			lv:steer(going or Vector3.zero, math.atan2(-e.X, -e.Z))
			arena:step(1 / 120)
			clock += 1 / 120
		end
		for _ = 1, 8 do step() end
		local before, own = v.character.structure.grid.count, HAMMER.moves[move]
		assert(arena:request(a, { kind = "Attack", move = move, pitch = 0 }))
		clock = 0
		while clock < own.startup + own.active + 0.1 do
			if not going and clock >= react then
				local d = (v.character.now.frame.Position - a.character.now.frame.Position) * FLAT
				going = CFrame.Angles(0, WAYS[way], 0):VectorToWorldSpace(d.Unit)
				assert(arena:request(v, { kind = "Roll", yaw = Locomotion.bearing(Locomotion.yawOf(v.character.now.frame.LookVector, 0), going) }))
			end
			step()
		end
		local lost = before - v.character.structure.grid.count
		done()
		return lost
	end

	t.test("hammer: a roll in time saves, to the back and to either side", function()
		local rows = {}
		for _, move in { "Smash", "Swing" } do
			local n, whole = 0, 0
			for _, way in { "back", "left", "right" } do
				for _, gap in { 2.6, 3.6, 4.6 } do
					for _, react in if move == "Smash" then { 0.25, 0.33 } else { 0.3 } do
						n += 1
						whole += if rolled(move, way, react, gap) == 0 then 1 else 0
					end
				end
			end
			table.insert(rows, `{move}: {whole} of {n} whole`)
			expect.truthy(whole >= 0.8 * n, rows[#rows])
		end
		return table.concat(rows, "; ")
	end)
end
