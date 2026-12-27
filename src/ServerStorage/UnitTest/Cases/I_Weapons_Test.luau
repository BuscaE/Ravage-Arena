--!native
-- Longsword, Katana, Hammer: data, hit boxes inside the models, what tells them apart, and blunt impact. No physics.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local VoxelGrid = require(Core.VoxelGrid)
	local BladeSweep = require(Core.BladeSweep)
	local Connectivity = require(Core.Connectivity)
	local Weapons = require(Core.Weapons)
	local Impact = require(Core.Impact)
	local CombatState = require(Core.CombatState)
	local Config = require(Core.Config)
	local Locomotion = require(Core.Locomotion)
	local expect = t.expect

	local ARSENAL = { "Longsword", "Katana", "Hammer" }
	local LONGSWORD, KATANA, HAMMER = Weapons.get("Longsword"), Weapons.get("Katana"), Weapons.get("Hammer")
	local CELL = 0.2

	local function inside(part, point: Vector3): boolean
		local c = part.cf
		local frame = CFrame.new(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8], c[9], c[10], c[11], c[12])
		local p = frame:PointToObjectSpace(point)
		local x, y, z = part.size[1] / 2 + 0.005, part.size[2] / 2 + 0.005, part.size[3] / 2 + 0.005
		if math.abs(p.X) > x or math.abs(p.Y) > y or math.abs(p.Z) > z then
			return false
		end
		if part.shape == "Cylinder" then
			return p.Y ^ 2 + p.Z ^ 2 <= y * y
		elseif part.shape == "Wedge" then
			return p.Y / y <= p.Z / z + 0.03 -- the slope runs from the bottom front edge to the top back edge
		end
		return true
	end

	-- A solid post standing on the grid's corner, `side` cells square.
	local function post(side: number): VoxelGrid.VoxelGrid
		local g = VoxelGrid.new(side, 30, side, CELL)
		for z = 0, side - 1 do for y = 0, 29 do for x = 0, side - 1 do g:fill(x, y, z, 2, 100) end end end
		return g
	end

	-- The weapon pointing along -Z, moved edge first (+X) through the post at mid height.
	local function swipe(g, weapon, speed: number)
		local hits, stats = BladeSweep.newHits(), BladeSweep.newStats()
		local far = 0
		for _, box in weapon.boxes do far = math.min(far, box.offset.Position.Z - box.size.Z / 2) end
		local z = if weapon.id == "Hammer" then g.sz * CELL / 2 + 3 else g.sz * CELL + 0.3 - far - 1.6
		local from, to, dt = -2.5, g.sx * CELL + 2.5, 1 / 240
		local steps = math.ceil((to - from) / (speed * dt))
		for i = 0, steps - 1 do
			local a = CFrame.new(from + (to - from) * i / steps, 15 * CELL + 0.05, z)
			local b = CFrame.new(from + (to - from) * (i + 1) / steps, 15 * CELL + 0.05, z)
			for _, box in weapon.boxes do
				BladeSweep.sweep(g, box, a, b, (to - from) / speed / steps, hits, stats, false, nil, 10, i * dt)
			end
		end
		return hits
	end

	local function extent(g, cells)
		local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, idx in cells do
			local c = g:center(idx)
			low, high = low:Min(c), high:Max(c)
		end
		return high - low
	end

	t.test("arsenal: data validates; slots start openers; hands and grips differ", function()
		for _, id in ARSENAL do
			local w = Weapons.get(id)
			Weapons.validate(w)
			for _, slot in { "Primary", "Secondary", "Heavy" } do
				expect.truthy(table.find(w.openers, w.slots[slot]), `{id} {slot}`)
			end
		end
		expect.equal(LONGSWORD.hands, 1); expect.equal(KATANA.hands, 1); expect.equal(HAMMER.hands, 2)
		expect.truthy(KATANA.offhand and HAMMER.offhand > KATANA.offhand, "second-hand grips")
		for _, w in { LONGSWORD, KATANA, HAMMER } do
			for _, m in w.moves do
				local last = 0
				for i = 0, 20 do
					local p = Weapons.progress(m, i / 20)
					expect.truthy(p >= last, "ease is monotone")
					last = p
				end
				expect.near(Weapons.progress(m, 0), 0, 1e-9); expect.near(Weapons.progress(m, 1), 1, 1e-9)
			end
		end
	end)

	t.test("arsenal: the three fight differently in timing, guard, parry and clash", function()
		local ls, k, h = LONGSWORD.moves.Slash, KATANA.moves.Kesa, HAMMER.moves.Swing
		expect.truthy(k.startup < ls.startup and ls.startup < h.startup, "startup")
		expect.truthy(k.recovery < ls.recovery and ls.recovery < h.recovery, "recovery")
		-- how long a guard that stands can parry
		local function parries(w) return w.guard.parryWindow - w.guard.raise end
		expect.truthy(parries(KATANA) > parries(LONGSWORD) and parries(LONGSWORD) > parries(HAMMER) and parries(HAMMER) >= Weapons.PARRY)
		expect.truthy(KATANA.guard.parryStagger < LONGSWORD.guard.parryStagger, "the katana punishes a parry less")
		expect.truthy(h.profile.stagger > 0 and h.profile.shove > 10 * LONGSWORD.moves.Slash.profile.shove, "the hammer throws back")
		expect.truthy(Weapons.recoil(LONGSWORD, HAMMER) > LONGSWORD.clashRecoil, "a blade is knocked back longer")
		expect.truthy(Weapons.recoil(HAMMER, LONGSWORD) < HAMMER.clashRecoil, "the hammer less")
		expect.near(Weapons.recoil(Weapons.get("Sword"), Weapons.get("Greatsword")), Weapons.get("Sword").clashRecoil, 1e-9)
		expect.truthy(KATANA.moves.Crosscut.lunge > LONGSWORD.moves.Slash.lunge and LONGSWORD.moves.Slash.lunge > h.lunge, "lunge")
		-- the katana's three hit chain: falling diagonal, rising return, level finisher
		expect.equal(KATANA.moves.Kesa.next[1], "Rise"); expect.equal(KATANA.moves.Rise.next[1], "Crosscut")
		expect.equal(#KATANA.moves.Crosscut.next, 0)
		expect.truthy(KATANA.moves.Kesa.arc.roll > 0 and KATANA.moves.Rise.arc.roll > 0 and KATANA.moves.Crosscut.arc.roll == 0)
	end)

	t.test("arsenal: every move hits the head or torso of somebody straight ahead", function()
		local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
		local function cut(weapon, move, distance): number
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false, resolution = 1 })
			local a = arena:spawn({ frame = CFrame.new(), weapon = weapon })
			local v = arena:spawn({ frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0) })
			local regions = v.character.structure.grid.region
			local core = 0
			arena.listener = {
				damaged = function(_, cells)
					for _, idx in cells do
						local region = buffer.readu8(regions, idx)
						if region == VoxelGrid.Region.Head or region == VoxelGrid.Region.Torso then core += 1 end
					end
				end,
			}
			assert(arena:request(a, { kind = "Attack", move = move, pitch = 0 }))
			for _ = 1, 110 do arena:step(1 / 60) end
			arena:clear()
			folder:Destroy()
			return core
		end
		for _, id in ARSENAL do
			for move, what in Weapons.get(id).moves do
				if what.ultimate then continue end -- needs a full meter, see P_Ultimate_Test
				for _, distance in { 3, 4 } do -- the hammer: haft at 3, head at 4
					local core = cut(id, move, distance)
					expect.truthy(core > 0, `{id} {move} at {distance}: nothing`)
				end
			end
			task.wait()
		end
	end)

	t.test("arsenal: a hammer needs both arms, a katana one", function()
		local function caps(weapon, left)
			return { alive = true, limbs = { RightArm = true, LeftArm = left, RightLeg = true, LeftLeg = true }, weapon = weapon, hand = "RightArm" }
		end
		local function try(weapon, move, left)
			return (CombatState.request(CombatState.new(), { kind = "Attack", move = move }, 0, caps(weapon, left)))
		end
		expect.truthy(try("Hammer", "Swing", true)); expect.truthy(not try("Hammer", "Smash", false))
		expect.truthy(try("Katana", "Kesa", false)); expect.truthy(try("Longsword", "Chop", false))
	end)

	t.test("guard: a raised guard follows a small change of height, and one key stops a slightly low cut", function()
		local caps = { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }, weapon = "Longsword", hand = "RightArm" }
		local m = CombatState.new()
		local function guard(pitch, now)
			return (CombatState.request(m, { kind = "GuardUp", move = "Left", pitch = pitch }, now, caps))
		end
		expect.truthy(guard(0, 0))
		expect.truthy(not guard(-0.05, 0.05), "not before it has arrived")
		expect.truthy(not guard(-0.01, 0.3), "too small to matter")
		expect.truthy(guard(-0.05, 0.3))

		local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
		-- The arsenal on the bodies that carry it in the game. The tests' coarse body (Humanoid) is not among them: nobody in the
		-- game has it, its upper arm stands out further than anybody's, and a guard made for it would come too early for all others.
		for _, held in { { "Sword" }, { "Longsword", "Player" }, { "Longsword", "Raider" }, { "Longsword", "Brute" }, { "Longsword", "Champion" }, { "Gladius", "Gladiator" }, { "Katana", "Player" } } do
			local id, kit = held[1], held[2]
			for _, distance in { 2.5, 3, 3.5 } do
				for _, pitch in if kit then { -0.15, -0.05, 0.05 } else { -0.05 } do
					local folder = Instance.new("Folder")
					folder.Parent = workspace
					local arena = Arena.new(folder, { looseCubes = false, resolution = 1 })
					local a = arena:spawn({ frame = CFrame.new(), weapon = if kit then "Longsword" else id, kitName = if kit then "Player" else nil })
					local v = arena:spawn({ frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0), weapon = id, kitName = kit })
					local lost = 0
					arena.listener = { damaged = function(f, cells) if f == v then lost += #cells end end }
					assert(arena:request(v, { kind = "GuardUp" }))
					for _ = 1, 20 do arena:step(1 / 60) end
					assert(arena:request(a, { kind = "Attack", move = "Slash", pitch = pitch }))
					for _ = 1, 60 do arena:step(1 / 60) end
					arena:clear()
					folder:Destroy()
					expect.equal(lost, 0, `{id} {kit or ""} at {distance}, aimed {pitch}`)
				end
			end
			task.wait()
		end
	end)

	t.test("arsenal: every hit box lies inside the visible blade, head or haft", function()
		for _, id in { "Longsword", "Katana", "Hammer", "Gladius", "TwinBlades", "Spear", "Cleaver" } do
			local model = require(Core.WeaponModels[id])
			expect.equal(model.name, id)
			expect.truthy(#model.parts >= 12 and #model.parts <= 30, `{id}: {#model.parts} parts`)
			for n, box in Weapons.get(id).boxes do
				for i = 0, 4 do for j = 0, 2 do for k = 0, 24 do
					local local_ = Vector3.new(i / 4 - 0.5, j / 2 - 0.5, k / 24 - 0.5) * box.size * 0.998
					local point = box.offset * local_
					local covered = false
					for _, part in model.parts do
						if inside(part, point) then covered = true break end
					end
					expect.truthy(covered, `{id} box {n}: ({point.X}, {point.Y}, {point.Z}) is outside the model`)
					expect.truthy(point.Z < -0.6, `{id} box {n} reaches the handle`)
				end end end
			end
		end
	end)

	t.test("arsenal: what a guard holds a blow with is drawn, and is what it strikes with, except on a haft between two fists", function()
		for id, w in Weapons.all do
			local g = w.guard
			for line in if g then g.lines else {} do
				expect.equal(Weapons.boxes(w, line), g.boxes or w.boxes, `{id} {line}`)
			end
			for move, m in w.moves do
				expect.equal(Weapons.boxes(w, move), m.boxes or w.boxes, `{id} {move}`)
			end
			if not (g and g.boxes) then continue end
			expect.equal(w.hands, 2, id)
			for n, box in w.boxes do
				expect.equal(g.boxes[n], box, `{id}: what strikes also guards`)
			end
			local parts = require(Core.WeaponModels[id]).parts
			for n, box in g.boxes do
				for i = 0, 2 do for j = 0, 2 do for k = 0, 48 do
					local point = box.offset * (Vector3.new(i / 2 - 0.5, j / 2 - 0.5, k / 48 - 0.5) * box.size * 0.998)
					local covered = false
					for _, part in parts do
						if inside(part, point) then covered = true break end
					end
					expect.truthy(covered, `{id} guard box {n}: ({point.X}, {point.Y}, {point.Z}) is outside the model`)
				end end end
			end
		end
		for _, id in { "Longsword", "Katana" } do
			expect.equal(Weapons.get(id).guard.boxes, nil, id)
		end
	end)

	t.test("arsenal: blades slice a post in two with a thin cut; the hammer crushes and cracks without slicing", function()
		local function blade(weapon)
			local g = post(5)
			local hits = swipe(g, weapon, 50)
			local tall = extent(g, hits.order).Y
			for _, idx in hits.order do g:damage(idx, weapon.moves[weapon.openers[1]].profile.damage) end
			return g, #hits.order, tall
		end
		local sg, swordCells, swordTall = blade(LONGSWORD)
		local kg, katanaCells, katanaTall = blade(KATANA)
		expect.equal(#Connectivity.label(sg).components, 2); expect.equal(#Connectivity.label(kg).components, 2)
		expect.truthy(swordTall <= CELL + 1e-6 and katanaTall <= CELL + 1e-6, `cut height {swordTall}, {katanaTall}`)
		expect.truthy(katanaCells <= swordCells)

		local g = post(8)
		local hits = swipe(g, HAMMER, 50)
		local blows = Impact.strike(g, hits, HAMMER.moves.Swing.profile)
		local crushed, cracked, last = {}, {}, -1
		for _, blow in blows do
			expect.truthy(blow.idx > last, "sorted by idx, each cell once")
			last = blow.idx
			table.insert(if blow.damage >= 100 then crushed else cracked, blow.idx)
			expect.truthy(blow.damage >= 1 and blow.damage <= 100)
		end
		expect.truthy(#crushed >= 8, `crushed {#crushed}`)
		expect.truthy(#cracked > #crushed, `cracked {#cracked}, crushed {#crushed}`)
		expect.truthy(extent(g, crushed).Y >= 2 * CELL, "a crush zone, not a slice")
		for _, blow in blows do g:damage(blow.idx, blow.damage) end
		expect.equal(#Connectivity.label(g).components, 1, "one blow does not cut the post in two")
		expect.equal(g.count, 8 * 30 * 8 - #crushed, "cracked voxels stay")
		-- A second blow in the same place destroys what the first only weakened.
		local finished = 0
		for _, blow in Impact.strike(g, swipe(g, HAMMER, 50), HAMMER.moves.Swing.profile) do
			if blow.damage < 100 and g:damage(blow.idx, blow.damage) then finished += 1 end
		end
		expect.truthy(finished > 0, "cracked voxels give way")
	end)

	t.test("arsenal: on the player's 0.2 stud body blades only cut; the hammer crushes and cracks a share of it", function()
		local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
		local kit = require(Core.Kit).get("Player")
		local function hit(weapon, move, attacker)
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false })
			local a = arena:spawn({ kit = require(Core.Kit).get(attacker), frame = CFrame.new(), weapon = weapon })
			local v = arena:spawn({ kit = kit, frame = CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0) })
			local total, destroyed, cracked = v.character.structure.grid.count, 0, 0
			assert(arena:request(a, { kind = "Attack", move = move, pitch = 0 }))
			for _ = 1, 110 do
				for _, r in arena:step(1 / 60) do
					if r.structure == v.character.structure.id then
						destroyed += r.destroyed; cracked += r.cracked
					end
				end
			end
			arena:clear()
			folder:Destroy()
			return destroyed, cracked, destroyed / total
		end
		local notes = {}
		for _, id in ARSENAL do
			for _, move in Weapons.get(id).openers do
				for _, attacker in if id == "Hammer" then { "Player", "Brute" } else { "Player" } do
					local destroyed, cracked, share = hit(id, move, attacker)
					table.insert(notes, `{attacker} {move} {destroyed}/{cracked}`)
					expect.truthy(destroyed >= 30, `{attacker} {id} {move}: {destroyed} cells`)
					if id == "Hammer" then
						expect.truthy(cracked >= destroyed / 2, `{attacker} {move}: {cracked} cracked, {destroyed} crushed`)
						expect.truthy(share < 0.12, `{attacker} {move}: a blow is not the whole body, {destroyed} cells`)
					else
						expect.equal(cracked, 0, `{id} {move}: a blade cracks nothing`)
					end
				end
			end
			task.wait()
		end
		return "destroyed/cracked at 4 studs: " .. table.concat(notes, ", ")
	end)

	t.test("impact: energy bounds the blow; only the first contact counts; the same input gives the same result", function()
		local profile = HAMMER.moves.Smash.profile
		local function spent(blows)
			local n = 0
			for _, blow in blows do n += blow.damage / 100 end
			return n * CELL ^ 3
		end
		local g = post(8)
		local slow = Impact.strike(g, swipe(g, HAMMER, 25), profile)
		local fast = Impact.strike(g, swipe(g, HAMMER, 60), profile)
		for speed, blows in { [25] = slow, [60] = fast } do
			local energy = 0.5 * profile.mass * speed * speed
			local worth = math.min(energy / profile.impact.cost, profile.impact.limit or math.huge)
			expect.truthy(spent(blows) <= worth + 1e-6, `{speed}: {spent(blows)}`)
		end
		expect.truthy(spent(fast) > 1.5 * spent(slow), `{spent(slow)} -> {spent(fast)} cubic studs`)
		-- The order in which contacts were recorded does not matter.
		local hits = swipe(g, HAMMER, 60)
		local reversed = { map = hits.map, at = hits.at, order = {}, duplicates = 0 }
		for i = #hits.order, 1, -1 do table.insert(reversed.order, hits.order[i]) end
		local repeated = Impact.strike(g, reversed, profile)
		expect.equal(#repeated, #fast)
		for i, blow in fast do
			expect.equal(repeated[i].idx, blow.idx); expect.equal(repeated[i].damage, blow.damage)
		end
		-- The sweep went on through the post; nothing on the far side is touched.
		for _, blow in fast do
			local x = g:coords(blow.idx)
			expect.truthy(x * CELL < profile.impact.reach * 1.5 + CELL, `cell at x {x}`)
		end
		expect.equal(g.count, 8 * 30 * 8, "strike changes nothing")
	end)

	t.test("a guard does not pass through the body that holds it", function()
		local Clear = require(game:GetService("ServerStorage").VoxelLab.GuardClearance)
		local GRAZE, HAFT = 0.1, 0.3
		local bad, count = {}, 0
		local worst = { core = 0, behind = 0, offhand = 0 }
		for _, weapon in ARSENAL do
			local lines = {}
			for name in (Weapons.get(weapon).guard :: any).lines do table.insert(lines, name) end
			table.sort(lines)
			local hands = if Weapons.get(weapon).hands == 2 then { "RightArm" } else { "RightArm", "LeftArm" }
			for _, kit in { "Player", "Raider", "Brute" } do
				local probe = Clear.new(kit, weapon)
				for _, hand in hands do
					for _, line in lines do
						for _, pitch in { -0.6, -0.3, 0, 0.25, 0.5 } do
							-- the last third of the raise and the held guard; before that the body is still in its carry
							for _, raised in { 2 / 3, 1, 3 } do
								local d = probe.measure(line, pitch, hand, raised)
								local off = if raised >= 1 then d.offhand else 0
								count += 1
								worst.core, worst.behind = math.max(worst.core, d.core), math.max(worst.behind, d.behind)
								worst.offhand = math.max(worst.offhand, off)
								if d.core > GRAZE or d.behind > GRAZE or off > HAFT then
									table.insert(bad, string.format("%s %s %s %s %.2f t%.2f: %.2f/%.2f/%.2f",
										weapon, kit, hand, line, pitch, raised, d.core, d.behind, off))
								end
							end
						end
					end
				end
			end
		end
		expect.truthy(#bad == 0, `{#bad} of {count} poses (inside head or torso/behind the back/free hand off the haft): {table.concat(bad, "; ", 1, math.min(#bad, 12))}`)
		return string.format("%d poses, worst %.2f inside, %.2f behind, free hand %.2f", count, worst.core, worst.behind, worst.offhand)
	end)

	t.test("nor on the move: ahead and to both sides, with the blade level", function()
		local Clear = require(game:GetService("ServerStorage").VoxelLab.GuardClearance)
		local GRAZE, HAFT = 0.1, 0.3
		local bad, count, worst, off = {}, 0, 0, 0
		for _, weapon in ARSENAL do
			local held: any = { id = 1, kind = "Guard", weapon = weapon, move = "Left", limb = "RightArm", pitch = 0, startup = 0.1, duration = math.huge }
			local pace = Config.WalkSpeed * Locomotion.combat(held, 1)
			local lines = {}
			for name in (Weapons.get(weapon).guard :: any).lines do table.insert(lines, name) end
			table.sort(lines)
			for _, kit in { "Player", "Raider", "Brute" } do
				local probe = Clear.new(kit, weapon)
				for _, hand in if Weapons.get(weapon).hands == 2 then { "RightArm" } else { "RightArm", "LeftArm" } do
					for _, line in lines do
						for _, way in { Vector3.new(0, 0, -1), Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0) } do
							for beat = 0, 3 do
								probe.walk(way * pace, beat * math.pi / 2)
								local d = probe.measure(line, 0, hand, 3)
								count += 1
								worst, off = math.max(worst, d.core, d.behind), math.max(off, d.offhand)
								if d.core > GRAZE or d.behind > GRAZE or d.offhand > HAFT then
									table.insert(bad, string.format("%s %s %s %s (%d, %d) beat %d: %.2f/%.2f/%.2f",
										weapon, kit, hand, line, way.X, way.Z, beat, d.core, d.behind, d.offhand))
								end
							end
						end
					end
				end
			end
		end
		expect.truthy(#bad == 0, `{#bad} of {count} poses: {table.concat(bad, "; ", 1, math.min(#bad, 12))}`)
		return string.format("%d poses, worst %.2f inside, free hand %.2f", count, worst, off)
	end)
end
