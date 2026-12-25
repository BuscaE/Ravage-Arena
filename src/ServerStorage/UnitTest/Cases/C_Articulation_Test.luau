-- Articulated character: pose consistency, moving-target sweeps, cuts and physics while moving. Server, in Play.
return function(t)
	local RunService = game:GetService("RunService")
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local VoxelGrid = require(Core.VoxelGrid)
	local Connectivity = require(Core.Connectivity)
	local Attack = require(Core.Attack)
	local World = require(Lab.World)
	local Rig = require(Core.Rig)
	local Humanoid = require(Core.Humanoid)
	local Character = require(Lab.Character)
	local expect = t.expect
	local ORIGIN = CFrame.new(400, 0, -400)
	local R, B = VoxelGrid.Region, Humanoid.Bone
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)
	local DT = 1 / 60

	local function kitWith(animate)
		return setmetatable({ animate = animate }, { __index = Humanoid })
	end
	local REST = kitWith(function() return {} end)

	local function case(name, fn)
		t.test(name, function()
			local folder = Instance.new("Folder"); folder.Name = "ArticulationTest"; folder.Parent = workspace
			local ok, r = pcall(fn, World.new(folder), folder)
			folder:Destroy()
			if not ok then error(r, 0) end
			return r
		end)
	end
	local function spawn(w, kit, frame, armed, res) return Character.new(w, kit or Humanoid, frame or ORIGIN, res or 1, if armed then "Sword" else nil) end
	local function advance(w, chars, n, dt)
		for _ = 1, n do Character.updateAll(w, chars, dt or DT); w:endStep() end
	end
	local function live(w, chars, seconds, each) -- real frames, real physics
		local at = 0
		while at < seconds do
			local dt = RunService.Heartbeat:Wait()
			at += dt
			local reports = Character.updateAll(w, chars, dt)
			if each then each(dt, reports) end
			w:endStep()
		end
	end
	local slab, check, lowest, cutCells = Support.slab, Support.check, Support.lowest, Support.cutCells
	local function meanPosition(s, cells)
		local p = Vector3.zero
		for _, c in cells do p += World.cellPosition(s, s.grid:index(c[1], c[2], c[3])) end
		return p / #cells
	end
	local function hold(grip, owner)
		local a = Attack.new(1, Attack.SWINGS.Waist, CFrame.identity)
		a.gripAt = function() return grip end
		a.owner = owner
		return a
	end
	-- Runs an attack against moving characters without committing. each(segments, step) sees every step.
	local function strike(w, chars, attack, dt, each)
		while true do
			for _, c in chars do c:step(dt) end
			local segments, done = attack:advance(dt)
			w:sweep(attack, segments)
			if each then each(segments) end
			w:endStep()
			if done then return w.contacts[attack] or {} end
		end
	end
	local function idSet(s, hits)
		local ids = {}
		for _, idx in hits and hits.order or {} do table.insert(ids, s.grid:voxelId(idx)) end
		table.sort(ids)
		return table.concat(ids, ","), #ids
	end

	-- Independent reference: static box-box overlap in WORLD space at many instants.
	local function overlap(a, ha, b, hb)
		local d = b.Position - a.Position
		local A, C = { a.XVector, a.YVector, a.ZVector }, { b.XVector, b.YVector, b.ZVector }
		local axes = { A[1], A[2], A[3], C[1], C[2], C[3] }
		for i = 1, 3 do for j = 1, 3 do table.insert(axes, A[i]:Cross(C[j])) end end
		for _, n in axes do
			if n.Magnitude > 1e-4 then
				local r = ha.X * math.abs(A[1]:Dot(n)) + ha.Y * math.abs(A[2]:Dot(n)) + ha.Z * math.abs(A[3]:Dot(n))
					+ hb.X * math.abs(C[1]:Dot(n)) + hb.Y * math.abs(C[2]:Dot(n)) + hb.Z * math.abs(C[3]:Dot(n))
				if math.abs(d:Dot(n)) >= r then return false end
			end
		end
		return true
	end
	local function reference(target, gripAt, segments, strict, loose)
		local s = target.structure
		local cell = Vector3.one * s.grid.voxelSize / 2
		local pad = Vector3.one * s.grid.voxelSize * 0.1
		local half = Attack.BLADE.size / 2
		local near = half.Magnitude + cell.Magnitude + 0.1
		local cells = {}
		for _, idx in s.grid:occupied() do table.insert(cells, { idx = idx, bone = buffer.readu8(s.grid.bone, idx), center = s.grid:center(idx) }) end
		for _, seg in segments do
			for k = 0, 23 do
				local alpha = seg.alpha0 + (seg.alpha1 - seg.alpha0) * k / 23
				local corner, poses = s.sample(alpha)
				local blade = gripAt(alpha) * Attack.BLADE.offset
				local frames, at = {}, blade.Position
				for bone, pose in poses do frames[bone] = corner * pose end
				for _, cell_ in cells do
					local idx, frame = cell_.idx, frames[cell_.bone]
					if not (strict[idx] and loose[idx]) and (frame * cell_.center - at).Magnitude < near then
						local m = frame * CFrame.new(cell_.center)
						if overlap(blade, half - pad * 0.3, m, cell) then strict[idx] = true end
						if overlap(blade, half + pad, m, cell) then loose[idx] = true end
					end
				end
			end
		end
	end
	local function compare(hits, strict, loose)
		local n, missed, invented = 0, 0, 0
		for idx in strict do n += 1; if not hits.map[idx] then missed += 1 end end
		for idx in hits.map do if not loose[idx] then invented += 1 end end
		expect.equal(missed, 0, "voxels the reference overlaps but the sweep missed")
		expect.equal(invented, 0, "voxels the sweep hit but the reference never overlaps")
		return n
	end

	---------------------------------------------------------------- articulation
	case("a frame of no length leaves the body as it is", function(w)
		local c = spawn(w, nil, nil, true)
		c.speed = 6
		advance(w, { c }, 5)
		local before = c.now
		advance(w, { c }, 1, 0)
		expect.equal(c.now, before)
		expect.equal(require(Core.Pose).advance(before, Humanoid, before.frame, 0), before, "nor does the clock of a client")
		advance(w, { c }, 5)
		local after = c.now
		expect.truthy(after.vel.Magnitude < 100 and after.turn == after.turn and after.walk > 0, "and it walks on")
	end)

	case("articulation: rest pose reproduces the static mannequin exactly", function(w)
		local c = spawn(w, REST)
		check(w, 342)
		local g = c.structure.grid
		for _, idx in g:occupied() do
			local static = ORIGIN * CFrame.new(-1.65, 0, -0.45) * g:center(idx)
			expect.truthy((World.cellPosition(c.structure, idx) - static).Magnitude < 1e-3, "same position")
		end
		return `{c.structure.view.boxCount} parts, {#c.structure.bones} bones, 342 voxels`
	end)
	case("articulation: idle pose stands on the ground and changes no voxel", function(w)
		local c = spawn(w, nil, nil, true)
		for _ = 1, 20 do advance(w, { c }, 5); check(w, 342); expect.near(lowest(c.structure), 0, 0.02, "lowest point") end
		expect.equal(c.structure.grid.revision, 0, "revision")
	end)
	case("articulation: arm and elbow move only arm voxels; still one component", function(w)
		local bend = 0
		local c = spawn(w, kitWith(function() return { [B.LeftUpperArm] = CFrame.Angles(bend, 0, 0), [B.LeftForearm] = CFrame.Angles(bend, 0, 0) } end))
		local s = c.structure
		local function at(x, y, z) return World.cellPosition(s, s.grid:index(x, y, z)) end
		local torso, hand = at(5, 10, 1), at(0, 6, 1)
		bend = 1.2
		advance(w, { c }, 2); check(w, 342)
		expect.near((at(5, 10, 1) - torso).Magnitude, 0, 1e-3, "torso")
		expect.truthy((at(0, 6, 1) - hand).Magnitude > 1.5, "hand moved")
		-- upper arm 3 cells, forearm 2.5 cells below pivots at y 12 and 9: position worked out by hand
		local want = Vector3.new(0, 12 - 3 * math.cos(1.2) - 2.5 * math.cos(2.4), 1.5 - 3 * math.sin(1.2) - 2.5 * math.sin(2.4)) * 0.3
		local got = at(0, 6, 1) - ORIGIN.Position + Vector3.new(0, 0, 0.45)
		expect.near(got.Y, want.Y, 0.002, "hand height"); expect.near(got.Z, want.Z, 0.002, "hand depth")
	end)
	case("articulation: leg and knee bend; body is lowered onto its feet", function(w)
		local c = spawn(w, kitWith(function() return { [B.LeftThigh] = CFrame.Angles(0.9, 0, 0), [B.LeftShin] = CFrame.Angles(-0.9, 0, 0), [B.RightThigh] = CFrame.Angles(0.9, 0, 0), [B.RightShin] = CFrame.Angles(-0.9, 0, 0) } end))
		advance(w, { c }, 1); check(w, 342)
		local s = c.structure
		expect.near(lowest(s), 0, 0.01, "feet on ground")
		local hip = World.cellPosition(s, s.grid:index(5, 6, 1)).Y
		-- crouch with level feet: only the 0.9-stud thighs tilt, so the body sinks by 0.9 * (1 - cos 0.9)
		expect.near(hip, 6.5 * 0.3 - 0.9 * (1 - math.cos(0.9)), 0.002, "pelvis height")
	end)
	case("articulation: walking covers the commanded distance, feet stay on the ground, Parts follow voxels", function(w)
		local c = spawn(w); c.speed = 8
		local low, high = math.huge, -math.huge
		for i = 1, 120 do
			advance(w, { c }, 1)
			local y = lowest(c.structure); low = math.min(low, y); high = math.max(high, y)
			if i % 10 == 0 then check(w, 342) end
		end
		expect.near((c.now.frame.Position - ORIGIN.Position).Magnitude, 16, 0.01, "distance")
		expect.near(low, 0, 0.02, "deepest"); expect.near(high, 0, 0.02, "highest")
		return string.format("16 studs in 2 s; lowest point %.3f..%.3f studs", low, high)
	end)
	case("articulation: turning on the spot and while walking", function(w)
		local c = spawn(w); c.turn = math.pi
		advance(w, { c }, 30); check(w, 342)
		expect.near(c.now.frame.LookVector:Dot(ORIGIN.LookVector), 0, 1e-3, "quarter turn")
		expect.near((c.now.frame.Position - ORIGIN.Position).Magnitude, 0, 1e-3, "no drift")
		c.speed = 8; advance(w, { c }, 60); check(w, 342)
	end)
	case("articulation: 20,000 updates do not drift, damage or leak", function(w, folder)
		local c = spawn(w, nil, nil, true); c.speed, c.turn = 6, 1.3
		advance(w, { c }, 1)
		local instances = #folder:GetDescendants()
		for _ = 1, 40 do advance(w, { c }, 500); task.wait() end
		check(w, 342)
		expect.equal(#folder:GetDescendants(), instances, "instances")
		expect.equal(c.structure.grid.revision, 0, "revision")
		-- same state solved from scratch by a fresh character
		local fresh = spawn(w)
		local corner, poses = fresh:solve(c.now)
		local g, worst = c.structure.grid, 0
		for _, idx in g:occupied() do
			worst = math.max(worst, (corner * poses[buffer.readu8(g.bone, idx)] * g:center(idx) - World.cellPosition(c.structure, idx)).Magnitude)
		end
		expect.near(worst, 0, 1e-3, "drift")
	end)

	---------------------------------------------------------------- collision
	-- A level blade across the body at y 2.55 touches exactly voxel row 8: 5x3 torso + 2 arms of 2x3 = 27.
	local ACROSS = ORIGIN * CFrame.new(-1.9, 2.55, 0) * CFrame.Angles(0, -math.pi / 2, 0)
	local function rowEight(s, hits)
		expect.equal(#hits.order, 27, "contacts")
		for _, idx in hits.order do local _, y = s.grid:coords(idx); expect.equal(y, 8, "row") end
	end
	case("collision: static sword, static character", function(w)
		local c = spawn(w, REST)
		local hits = strike(w, { c }, hold(ACROSS), DT)[c.structure]
		-- blade edge is 0.4 studs deep and centred on z: it overlaps only the middle layers it reaches
		local strict, loose = {}, {}
		reference(c, function() return ACROSS end, { { alpha0 = 0, alpha1 = 1 } }, strict, loose)
		return `{compare(hits, strict, loose)} voxels, equal to the reference`
	end)
	for _, speed in { 14, 60, 200, 1000 } do
		case(`collision: static sword, character moving at {speed} studs/s is cut on the exact row`, function(w)
			local lead = speed * (Attack.STARTUP + Attack.ACTIVE / 2)
			local c = spawn(w, REST, ORIGIN * CFrame.new(0, 0, lead)); c.speed = speed
			local hits = strike(w, { c }, hold(ACROSS), DT)[c.structure]
			expect.truthy(hits, "not tunnelled"); rowEight(c.structure, hits)
			return string.format("moves %.1f body depths per frame; substep cap reached: %s", speed * DT / 0.9, tostring(w.sweepStats.capped))
		end)
	end
	case("collision: sword and character moving toward each other, both fast", function(w)
		local speed, bladeSpeed = 150, 300
		local mid = Attack.STARTUP + Attack.ACTIVE / 2
		local c = spawn(w, REST, ORIGIN * CFrame.new(0, 0, speed * mid)); c.speed = speed
		local a = hold(ACROSS)
		local clock = 0
		a.gripAt = function(alpha) return CFrame.new(0, 0, bladeSpeed * (clock + alpha * DT - mid)) * ACROSS end
		local hits
		repeat
			c:step(DT)
			local segments, done = a:advance(DT)
			w:sweep(a, segments); w:endStep()
			clock += DT
			if done then hits = w.contacts[a][c.structure] end
		until done
		rowEight(c.structure, hits)
		return "closing speed 450 studs/s"
	end)
	case("collision: sword moving WITH the character touches nothing it is not already touching", function(w)
		local c = spawn(w, REST); c.speed = 100
		local a = hold(ACROSS)
		a.gripAt = function(alpha) return c:stateAt(alpha).frame * CFrame.new(-1.9, 2.55, -1.2) * CFrame.Angles(0, -math.pi / 2, 0) end
		expect.equal(next(strike(w, { c }, a, DT)), nil, "contacts")
		-- positive control: the same moving pair, blade held inside the body
		local d = spawn(w, REST, ORIGIN * CFrame.new(20, 0, 0)); d.speed = 100
		local b = hold(ACROSS)
		b.gripAt = function(alpha) return d:stateAt(alpha).frame * CFrame.new(-1.9, 2.55, 0) * CFrame.Angles(0, -math.pi / 2, 0) end
		rowEight(d.structure, strike(w, { d }, b, DT)[d.structure])
	end)
	case("collision: tests the current pose, not the rest pose", function(w)
		local raised = kitWith(function() return { [B.RightUpperArm] = CFrame.Angles(math.pi / 2, 0, 0) } end)
		local c = spawn(w, raised)
		-- blade pointing along +X, passing only through the space beside the hip where the hand is at rest
		local rest = ORIGIN * CFrame.new(1.05, 2.0, 0) * CFrame.Angles(0, -math.pi / 2, 0)
		expect.equal(next(strike(w, { c }, hold(rest), DT)), nil, "rest position is empty")
		local lifted = ORIGIN * CFrame.new(1.05, 3.6, -1.6) * CFrame.Angles(0, -math.pi / 2, 0)
		local hits = strike(w, { c }, hold(lifted), DT)[c.structure]
		expect.truthy(hits, "raised arm is hit")
		for _, idx in hits.order do expect.equal(buffer.readu8(c.structure.grid.bone, idx), B.RightForearm, "bone") end
		return `{#hits.order} forearm voxels`
	end)
	case("collision: edge contact is a miss, 0.01 voxel overlap is a hit, on a moving body", function(w)
		local c = spawn(w, REST, ORIGIN * CFrame.new(0, 0, 4.5)); c.speed = 14
		local y = 5.4 + 0.05 -- blade bottom exactly on top of the head
		local function at(h) return hold(ORIGIN * CFrame.new(-1.9, h, 0) * CFrame.Angles(0, -math.pi / 2, 0)) end
		expect.equal(next(strike(w, { c }, at(y), DT)), nil, "flush")
		local d = spawn(w, REST, ORIGIN * CFrame.new(0, 0, 4.5)); d.speed = 14
		local hits = strike(w, { d }, at(y - 0.003), DT)[d.structure]
		expect.equal(#hits.order, 15, "top face of the head")
	end)
	case("collision: a miss changes nothing", function(w)
		local c = spawn(w); c.speed = 8
		local a = hold(ORIGIN * CFrame.new(0, 9, 0))
		strike(w, { c }, a, DT)
		expect.equal(#w:commit(a), 0, "reports"); expect.equal(c.structure.grid.revision, 0, "revision"); check(w, 342)
		-- positive control: the same body is hit by a blade that reaches it
		c.speed = 0
		local b = hold(c.now.frame * CFrame.new(-1.9, 2.55, 0) * CFrame.Angles(0, -math.pi / 2, 0))
		strike(w, { c }, b, DT)
		expect.truthy(w:commit(b)[1].destroyed > 0, "control cuts")
	end)
	case("collision: a voxel is processed once per attack, however many samples touch it", function(w)
		local c = spawn(w, REST)
		local a = hold(ACROSS) -- rests inside the body for all 36 ticks
		local hits = strike(w, { c }, a, DT)[c.structure]
		local seen = {}
		for _, idx in hits.order do expect.truthy(not seen[idx], "unique"); seen[idx] = true end
		local n = #hits.order
		local r = w:commit(a)[1]
		expect.equal(r.destroyed + r.stale, n, "each contact applied once"); expect.equal(r.stale, 0, "stale")
		expect.equal(#w:commit(a), 0, "second commit is empty")
	end)
	-- One test per swing so that shards can balance. Target heading, speed and turn rate are written out, so every
	-- engine runs the same poses; each swing must give at least 9 reference voxels (more than 60 over the seven).
	for i, case_ in {
		{ "Waist", -3.00, 4.20, -1.70 }, { "Neck", 1.20, 10.15, -1.34 }, { "Vertical", -1.92, 11.76, -2.07 },
		{ "Diagonal", 2.53, 4.75, 1.35 }, { "Arm", 3.00, 5.00, 0.00 }, { "Legs", -2.16, 9.20, 2.65 }, { "Waist", 1.29, 9.99, 0.39 },
	} do
		local name, yaw, speed, turn = case_[1], case_[2], case_[3], case_[4]
		case(`collision: matches the independent reference for a walking, turning target, scripted swing {i} ({name})`, function(w)
			local c = spawn(w, nil, ORIGIN * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, 2.5))
			c.speed, c.turn = speed, turn
			local a = Attack.new(1, Attack.SWINGS[name], ORIGIN * CFrame.new(0, 0, 2.4))
			local strict, loose = {}, {}
			local tick = 0
			local hits = strike(w, { c }, a, DT, function(segments)
				local n = #segments
				if n == 0 then return end
				local first, span = segments[1].alpha0, segments[n].alpha1 - segments[1].alpha0
				local base = tick
				reference(c, function(alpha) return a:pose((base + (alpha - first) / span * n) / 36) end, segments, strict, loose)
				tick += n
				task.wait()
			end)[c.structure] or { map = {}, order = {} }
			local total = compare(hits, strict, loose)
			expect.truthy(total >= 9, `enough contacts to mean something ({total})`)
			return `{total} reference voxels, 0 missed, 0 invented`
		end)
	end
	for _, swing in { "Slash", "Chop" } do
		case(`collision: character-held sword ({swing}) versus a walking target matches the reference`, function(w)
			local total = 0
			for _, side in { -1, 1 } do
				w:clear()
				local attacker = spawn(w, nil, ORIGIN, true)
				local c = spawn(w, nil, ORIGIN * CFrame.new(-side * 2.6, 0, -3.2) * CFrame.Angles(0, -side * math.pi / 2, 0)); c.speed = 8
				expect.truthy(attacker:startAttack(swing), "started")
				local a = attacker.attack
				local strict, loose = {}, {}
				local hits = strike(w, { attacker, c }, a, DT, function(segments)
					reference(c, function(alpha) return attacker:gripAt(alpha) end, segments, strict, loose); task.wait()
				end)
				expect.equal(hits[attacker.structure], nil, "does not hit itself")
				total += compare(hits[c.structure] or { map = {} }, strict, loose)
			end
			expect.truthy(total >= 10, `target was hit ({total})`)
			return `{total} reference voxels, 0 missed, 0 invented`
		end)
	end
	case("collision: moving-target result is the same at 30, 60 and 144 fps", function(w)
		local results = {}
		for _, fps in { 30, 60, 144 } do
			w:clear()
			local attacker = spawn(w, nil, ORIGIN, true)
			local c = spawn(w, nil, ORIGIN * CFrame.new(-2.6, 0, -3.2) * CFrame.Angles(0, -math.pi / 2, 0)); c.speed = 8
			c.now = table.clone(c.now); c.now.walk = 1 -- already at full stride
			attacker:startAttack("Slash")
			local ids, n = idSet(c.structure, strike(w, { attacker, c }, attacker.attack, 1 / fps)[c.structure])
			table.insert(results, { ids, n })
		end
		expect.truthy(results[1][2] > 0, "hit")
		expect.equal(results[2][1], results[1][1], "60 vs 30"); expect.equal(results[3][1], results[1][1], "144 vs 30")
		return `{results[1][2]} identical voxels`
	end)

	---------------------------------------------------------------- destruction and structure while moving
	case("destruction: one voxel, then several, on a walking body", function(w)
		local c = spawn(w); c.speed = 8
		advance(w, { c }, 20)
		local r = cutCells(w, c.structure, { { 5, 10, 0 } })
		expect.equal(r.destroyed, 1); expect.equal(r.components, 1); check(w, 342)
		advance(w, { c }, 7)
		r = cutCells(w, c.structure, slab(3, 9, 0, 5, 10, 0))
		expect.equal(r.destroyed + r.stale, 5, "already destroyed cell is not contacted again"); expect.equal(r.components, 1)
		advance(w, { c }, 20); check(w, 342)
		expect.equal(c.structure.grid.count, 342 - 6); expect.truthy(c.active and c.structure.standing, "still walking")
	end)
	case("structure: articulation alone never changes connectivity", function(w)
		local c = spawn(w, nil, nil, true); c.speed, c.turn = 10, 2
		local function signature() local x = Connectivity.label(c.structure.grid); return `{#x.components}:{x.components[1].count}` end
		for _ = 1, 30 do advance(w, { c }, 4); c:startAttack("Slash"); expect.equal(signature(), "1:342") end
	end)
	case("structure: shallow damage at the elbow keeps the forearm attached and animated", function(w)
		local c = spawn(w); c.speed = 8
		advance(w, { c }, 20)
		local r = cutCells(w, c.structure, slab(9, 8, 0, 10, 9, 0)) -- front layer on both sides of the joint
		expect.equal(r.destroyed, 4); expect.equal(r.components, 1); expect.equal(r.snapped, 0)
		local s = c.structure
		local before = World.cellPosition(s, s.grid:index(9, 6, 1)) - c.now.frame.Position
		advance(w, { c }, 8)
		expect.truthy(((World.cellPosition(s, s.grid:index(9, 6, 1)) - c.now.frame.Position) - before).Magnitude > 0.1, "forearm still swings")
		local i = World.integrity(s)
		expect.near(i[R.RightArm], 44 / 48, 1e-6, "partial damage is partial"); check(w, 342)
	end)
	case("structure: the cut decides where an arm separates, not the joint", function(w)
		local out = {}
		for _, row in { 7, 8, 9, 10 } do
			w:clear()
			local c = spawn(w); c.speed = 8
			advance(w, { c }, 17)
			local r = cutCells(w, c.structure, slab(9, row, 0, 10, row, 2))
			expect.equal(r.components, 2); expect.equal(#w.structures, 2)
			local frag = w.structures[2]
			expect.equal(frag.grid.count, (row - 6) * 6, `voxels below row {row}`); check(w, 342)
			table.insert(out, `row {row}: {frag.grid.count} voxels on {#frag.bones} bone(s)`)
		end
		return table.concat(out, ", ")
	end)
	case("structure: irregular torso cut while walking drops the body", function(w)
		local c = spawn(w, nil, nil, true); c.speed = 8
		advance(w, { c }, 25)
		local cells = {}
		for x = 3, 7 do for z = 0, 2 do for k = 7, 8 do table.insert(cells, { x, k + (x + z) % 3, z }) end end end
		local r = cutCells(w, c.structure, cells)
		expect.truthy(r.components >= 2, "separated"); expect.equal(c.structure.standing, false, "standing")
		check(w, 342)
		advance(w, { c }, 1)
		expect.equal(c.active, false, "character released"); expect.equal(c:startAttack("Slash"), false, "cannot attack")
		return `{r.components} components`
	end)
	case("structure: one cut, several groups, while walking", function(w)
		local c = spawn(w); c.speed = 8
		advance(w, { c }, 25)
		local cells = slab(0, 9, 0, 1, 9, 2)
		for _, list in { slab(9, 8, 0, 10, 8, 2), slab(3, 3, 0, 4, 3, 2) } do for _, x in list do table.insert(cells, x) end end
		local r = cutCells(w, c.structure, cells)
		expect.equal(r.components, 4); expect.equal(#w.structures, 4); expect.truthy(c.structure.standing, "one leg remains"); check(w, 342)
		local i = World.integrity(c.structure)
		expect.truthy(i[R.LeftLeg] > 0 and i[R.LeftLeg] < 0.5, "stump only"); expect.equal(i[R.RightLeg], 1); expect.equal(i[R.Torso], 1)
		-- one leg left: the body hops. Its lowest point follows the hop, lands, and never goes under the ground.
		local least, most = math.huge, -math.huge
		for _ = 1, 40 do
			advance(w, { c }, 1)
			local y = lowest(c.structure)
			local _, lift = Humanoid.animate(c.now)
			expect.near(y, lift or 0, 0.02, "remaining foot carries the body")
			least, most = math.min(least, y), math.max(most, y)
		end
		expect.truthy(least > -0.02 and least < 0.05, `lands on the ground ({least})`)
		expect.truthy(most > 0.1, `leaves the ground: it hops ({most})`)
		cutCells(w, c.structure, slab(4, 13, 0, 6, 13, 2))
		expect.equal(World.integrity(c.structure)[R.Head], 0, "severed head does not count, though its voxels still exist")
		expect.equal(c.structure.standing, false, "no head, no life"); check(w, 342)
	end)
	case("structure: losing the sword hand mid swing ends the attack and keeps the cuts already made", function(w)
		local attacker = spawn(w, nil, ORIGIN, true)
		local c = spawn(w, REST, ORIGIN * CFrame.new(0, 0, -3.2))
		attacker:startAttack("Slash")
		local attack = attacker.attack
		-- interrupt at the first step in which the blade has touched the target
		local touched
		while not touched do
			expect.truthy(attacker.attack, "the swing reaches the target before it ends")
			advance(w, { attacker, c }, 1)
			touched = w.contacts[attack] and w.contacts[attack][c.structure]
		end
		local made = {}
		for _, idx in touched.order do made[c.structure.grid:voxelId(idx)] = true end
		local before = Support.gridIds(c.structure.grid)
		cutCells(w, attacker.structure, slab(9, 9, 0, 10, 9, 2))
		advance(w, { attacker, c }, 60)
		expect.equal(attacker.attack, nil); expect.equal(attacker:startAttack("Chop"), false, "no hand, no sword")
		Support.sameIds(Support.minus(before, Support.liveIds(w, c.structure.source)), made, "what was cut before the hand was lost, and nothing after")
		expect.truthy(attacker.active, "arm loss is not death"); check(w, 684)
	end)
	case("structure: a bent fragment keeps its pose and can be cut again", function(w)
		local c = spawn(w); c.speed = 8
		advance(w, { c }, 25)
		cutCells(w, c.structure, slab(8, 11, 0, 8, 12, 2)) -- through the shoulder: whole arm, elbow bent
		local frag = w.structures[2]
		expect.equal(frag.grid.count, 42); expect.equal(#frag.bones, 2)
		local target = World.cellPosition(frag, frag.grid:occupied()[1])
		local a = hold(CFrame.new(target) * CFrame.new(-1.9, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0))
		a.owner = c.structure
		local hits = strike(w, {}, a, DT)[frag]
		expect.truthy(hits and #hits.order > 0, "fragment hit in its frozen pose")
		local r = w:commit(a)[1]
		expect.truthy(r.destroyed > 0); check(w, 342, 0.02)
		return `{r.destroyed} more voxels, {r.components} pieces`
	end)

	---------------------------------------------------------------- physics
	case("physics: severed forearm inherits walking and arm-swing motion", function(w)
		local c = spawn(w); c.speed = 8
		live(w, { c }, 0.6)
		local s = c.structure
		local low = slab(9, 6, 0, 10, 7, 2)
		local p0 = meanPosition(s, low); local tip0 = World.cellPosition(s, s.grid:index(10, 6, 0))
		local dt = RunService.Heartbeat:Wait()
		Character.updateAll(w, { c }, dt)
		local v = (meanPosition(s, low) - p0) / dt; local tip = World.cellPosition(s, s.grid:index(10, 6, 0)); local tipV = (tip - tip0) / dt
		cutCells(w, s, slab(9, 8, 0, 10, 8, 2))
		local root = w.structures[2].view.root
		expect.near((root.AssemblyLinearVelocity - v).Magnitude, 0, 0.05, "centre velocity")
		expect.near((root:GetVelocityAtPosition(tip) - tipV).Magnitude, 0, 0.35, "hand tip velocity")
		return string.format("walking 8; forearm centre %.2f, tip %.2f studs/s, spin %.2f rad/s", v.Magnitude, tipV.Magnitude, root.AssemblyAngularVelocity.Magnitude)
	end)
	case("physics: detached piece falls, travels, lands and settles while the body walks on", function(w)
		local c = spawn(w); c.speed = 8
		live(w, { c }, 0.6)
		cutCells(w, c.structure, slab(9, 9, 0, 10, 9, 2), Vector3.new(20, 0, 0))
		w:endStep()
		local frag = w.structures[2]; local root = frag.view.root
		local start, peak, deepest = root.AssemblyCenterOfMass, 0, 0
		local bodyStart = c.now.frame.Position
		live(w, { c }, 3, function() peak = math.max(peak, root.AssemblyLinearVelocity.Magnitude); deepest = math.min(deepest, lowest(frag)) end)
		local moved = root.AssemblyCenterOfMass - start
		expect.truthy(moved.Y < -1.2, `fell ({moved.Y})`); expect.truthy(lowest(frag) > -0.1, "rests on the floor"); expect.truthy(deepest > -1, "did not pass through")
		expect.truthy(root.AssemblyLinearVelocity.Magnitude < 0.2, "settled"); expect.truthy(peak < 90, `no explosion (peak {peak})`)
		local forward = moved:Dot(ORIGIN.LookVector)
		expect.truthy(forward > 0.5, `kept moving forward ({forward})`)
		local walked = (c.now.frame.Position - bodyStart).Magnitude
		expect.truthy(walked > 20 and walked - forward > 10, "left behind: nothing holds it to the body"); check(w, 342, 0.02)
		return string.format("fell %.1f, carried %.1f forward, body walked %.1f, peak speed %.0f, impact sink %.2f", -moved.Y, forward, walked, peak, -deepest)
	end)
	case("physics: body cut in half at walking speed keeps its momentum, then settles", function(w)
		local c = spawn(w); c.speed = 10
		live(w, { c }, 0.6)
		cutCells(w, c.structure, slab(0, 8, 0, 10, 8, 2))
		w:endStep()
		local root = c.structure.view.root
		local v0 = root.AssemblyLinearVelocity:Dot(ORIGIN.LookVector)
		expect.near(v0, 10, 1.5, "forward speed at separation")
		local peak, start = 0, {}
		for _, s in w.structures do start[s] = s.view.root.AssemblyCenterOfMass end
		live(w, { c }, 4, function() for s in start do peak = math.max(peak, s.view.root.AssemblyLinearVelocity.Magnitude) end end)
		local out = {}
		for s, p in start do
			expect.truthy(lowest(s) > -0.1, "rests on the floor"); expect.truthy(s.view.root.AssemblyLinearVelocity.Magnitude < 0.3, "settled")
			table.insert(out, string.format("%dvox %.1f", s.grid.count, (s.view.root.AssemblyCenterOfMass - p):Dot(ORIGIN.LookVector)))
		end
		expect.truthy(peak < 90, `no explosion (peak {peak})`); check(w, 342, 0.02)
		return string.format("forward speed %.1f, peak %.0f; forward travel: %s", v0, peak, table.concat(out, ", "))
	end)
	case("end to end - character attacks on a walking target separate voxels from it", function(w)
		for _, swing in { "Slash", "Chop" } do
			w:clear()
			local attacker = spawn(w, nil, ORIGIN, true)
			local c = spawn(w, nil, ORIGIN * CFrame.new(-2.6, 0, -3) * CFrame.Angles(0, -math.pi / 2, 0)); c.speed = 8
			attacker:startAttack(swing)
			local detached = 0
			for _ = 1, 60 do
				for _, r in Character.updateAll(w, { attacker, c }, DT) do detached += r.detached end
				w:endStep()
			end
			expect.truthy(detached >= 1, `{swing} separates something ({detached})`)
			check(w, 684)
		end
	end)
	case("physics: end to end - walking target, character attack, real cut, real separation", function(w)
		local out = {}
		for _, swing in { "Slash", "Chop" } do
			w:clear()
			local attacker = spawn(w, nil, ORIGIN, true)
			local c = spawn(w, nil, ORIGIN * CFrame.new(-2.6, 0, -3) * CFrame.Angles(0, -math.pi / 2, 0)); c.speed = 8
			attacker:startAttack(swing)
			local report, peak = nil, 0
			live(w, { attacker, c }, 3.5, function(_, reports)
				report = report or reports[1]
				for _, s in w.structures do if not s.view.root.Anchored then peak = math.max(peak, s.view.root.AssemblyLinearVelocity.Magnitude) end end
			end)
			expect.truthy(report and report.destroyed > 0, swing .. " hit"); expect.truthy(peak < 150, `no explosion (peak {peak})`)
			expect.truthy(report.detached >= 1, swing .. " separates something")
			check(w, 684, 0.02)
			for _, s in w.structures do if s.isFragment then expect.truthy(lowest(s) > -0.1, "rests on or above the floor") end end
			table.insert(out, `{swing}: {report.destroyed} destroyed, {report.components} components, peak {math.round(peak)}`)
		end
		return table.concat(out, "; ")
	end)
	case("physics: 30 random attacks on moving characters keep every invariant", function(w)
		local rng, cuts, detached, peak = Random.new(5), 0, 0, 0
		for round = 1, 10 do
			w:clear()
			local attacker = spawn(w, nil, ORIGIN, true)
			local c = spawn(w, nil, ORIGIN * CFrame.new(rng:NextNumber(-1.5, 1.5), 0, rng:NextNumber(-3.6, -2.6)) * CFrame.Angles(0, rng:NextNumber(-3, 3), 0))
			for _ = 1, 3 do
				c.speed, c.turn = rng:NextNumber(0, 5), rng:NextNumber(-4, 4)
				attacker:startAttack(if rng:NextNumber() < 0.5 then "Slash" else "Chop")
				live(w, { attacker, c }, 0.8, function(_, reports)
					for _, r in reports do cuts += 1; detached += r.detached end
					for _, s in w.structures do if not s.view.root.Anchored then peak = math.max(peak, s.view.root.AssemblyLinearVelocity.Magnitude) end end
				end)
				check(w, 684, 0.03)
			end
		end
		expect.truthy(cuts >= 10, `enough cuts ({cuts})`); expect.truthy(detached >= 1, "something separated"); expect.truthy(peak < 150, `no explosion (peak {peak})`)
		return string.format("%d cuts, %d pieces detached, peak speed %.0f", cuts, detached, peak)
	end)

	---------------------------------------------------------------- not only humanoids
	case("creature: four legs and a tail use the same systems with their own data", function(w)
		local BOXES = { -- x0,y0,z0, x1,y1,z1 (exclusive), region, bone
			{ 0, 3, 3, 5, 6, 12, 1, 1 }, { 1, 5, 0, 4, 8, 3, 2, 2 }, { 0, 0, 3, 1, 3, 5, 3, 3 }, { 4, 0, 3, 5, 3, 5, 4, 4 },
			{ 0, 0, 10, 1, 3, 12, 5, 5 }, { 4, 0, 10, 5, 3, 12, 6, 6 }, { 2, 4, 12, 3, 6, 15, 7, 7 }, { 2, 4, 15, 3, 6, 19, 7, 8 },
		}
		local kit = { STRIDE = 2, CORE_REGION = 1 }
		function kit.build(_, size, durability)
			local g = VoxelGrid.new(5, 8, 19, size)
			for _, b in BOXES do for z = b[3], b[6] - 1 do for y = b[2], b[5] - 1 do for x = b[1], b[4] - 1 do g:fill(x, y, z, b[7], durability, b[8]) end end end end
			local function bone(name, parent, x, y, z) return { name = name, parent = parent, pivot = Vector3.new(x, y, z) * size } end
			local rig = Rig.new({ bone("Body", 0, 2.5, 4, 7), bone("Head", 1, 2.5, 6, 3), bone("FL", 1, 0.5, 3, 4), bone("FR", 1, 4.5, 3, 4), bone("BL", 1, 0.5, 3, 11), bone("BR", 1, 4.5, 3, 11), bone("Tail1", 1, 2.5, 5, 12), bone("Tail2", 7, 2.5, 5, 15) },
				{ { bone = 3, point = Vector3.new(0.5, 0, 4) * size }, { bone = 4, point = Vector3.new(4.5, 0, 4) * size }, { bone = 5, point = Vector3.new(0.5, 0, 11) * size }, { bone = 6, point = Vector3.new(4.5, 0, 11) * size } })
			return g, rig
		end
		function kit.animate(s)
			local a = 0.4 * s.walk * math.sin(s.phase)
			local wag = CFrame.Angles(0, 0.5 * math.sin(s.phase), 0)
			return { [3] = CFrame.Angles(a, 0, 0), [4] = CFrame.Angles(-a, 0, 0), [5] = CFrame.Angles(-a, 0, 0), [6] = CFrame.Angles(a, 0, 0), [7] = wag, [8] = wag }
		end
		local c = spawn(w, kit); c.speed = 5
		local n = c.structure.grid.count
		advance(w, { c }, 40); check(w, n)
		local r = cutCells(w, c.structure, slab(2, 4, 13, 2, 5, 13))
		expect.equal(r.components, 2); expect.equal(w.structures[2].grid.count, 10, "tail beyond the cut, across a joint")
		expect.near(World.integrity(c.structure)[7], 2 / 14, 1e-6, "tail integrity")
		expect.equal(c.structure.standing, true); advance(w, { c }, 20); check(w, n, 0.02)
		cutCells(w, c.structure, slab(0, 1, 3, 4, 1, 11))
		expect.equal(c.structure.standing, false, "falls without legs"); check(w, n, 0.02)
		return `{n} voxels, 8 bones, 7 regions`
	end)

	-- World.sweep skips a body without solving its pose when the weapon is out of this reach, so it must never be too short.
	case("sweep: no posture takes a voxel beyond the body's reach, and the place is where the pose stands", function(w)
		local Weapons = require(Core.Weapons)
		local rng, most, reach, tried = Random.new(3), 0, 0, 0
		local c = spawn(w, Humanoid, CFrame.new(5, 2, -7) * CFrame.Angles(0, 0.7, 0), true)
		local s, flat = c.structure, Vector3.new(1, 0, 1)
		reach = s.reach
		local cells = s.grid:occupied()
		local function try(change)
			local state = table.clone(c.now)
			state.phase, state.walk, state.time = rng:NextNumber(0, 6.3), rng:NextInteger(0, 1), rng:NextNumber(0, 9)
			change(state)
			local corner, poses = c:solve(state)
			local base = state.frame.Position
			for _, idx in cells do
				local at = corner * poses[buffer.readu8(s.grid.bone, idx)] * s.grid:center(idx)
				most = math.max(most, ((at - base) * flat).Magnitude)
			end
			tried += 1
		end
		for _, missing in { {}, { LeftLeg = true }, { RightLeg = true }, { LeftArm = true } } do
			for _ = 1, 6 do try(function(state) state.missing = missing end) end
			for _, weapon in { "Sword", "Greatsword", "Kick" } do
				for _, move in Weapons.all[weapon].moves do
					for _, pitch in { move.arc.pitchMin, 0, move.arc.pitchMax } do
						for k = 0, 6 do
							local total = move.startup + move.active + move.recovery
							try(function(state)
								state.missing, state.actionT = missing, total * k / 6
								state.action = { id = 1, kind = "Attack", weapon = weapon, move = move.id, limb = if weapon == "Kick" then "RightLeg" else "RightArm", pitch = pitch, startup = move.startup, duration = total }
							end)
						end
					end
				end
			end
			for _, line in { "Left", "Right", "High" } do for _, pitch in { -0.6, 0, 0.6 } do
				try(function(state)
					state.missing, state.actionT = missing, 1
					state.action = { id = 1, kind = "Guard", weapon = "Sword", move = line, limb = "RightArm", pitch = pitch, startup = 0.12, duration = math.huge }
				end)
			end end
		end
		local half = s.grid.voxelSize * math.sqrt(3) / 2
		expect.truthy(most + half <= reach, `a voxel at {most} + {half}, reach {reach}`)
		expect.truthy(most > reach * 0.5, `the bound is of the right size: {most} of {reach}`)
		-- The cheap position is the pose's own, at any instant and rewound.
		c.speed, c.turn = 9, 2
		advance(w, { c }, 20)
		for _, at in { { 0 }, { 0.3 }, { 1 }, { 0.5, 0.05 }, { 1, 0.12 }, { 0.2, 0.15 } } do
			local corner = s.sample(at[1], at[2])
			local off = (corner * c.center:Inverse()).Position - s.place(at[1], at[2])
			expect.near((off * flat).Magnitude, 0, 1e-4, `place at {at[1]} rewound {at[2]}`)
		end
		return string.format("%d postures, farthest voxel centre %.2f of %.2f studs", tried, most, reach)
	end)
end
