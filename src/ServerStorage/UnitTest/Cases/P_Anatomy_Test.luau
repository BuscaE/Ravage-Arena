--!native
-- Bodies that are not human: what they consist of, what they can still do after a cut, and when they die.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Kit = require(Core.Kit)
	local Pose = require(Core.Pose)
	local VoxelGrid = require(Core.VoxelGrid)
	local Connectivity = require(Core.Connectivity)
	local World = require(game:GetService("ServerStorage").VoxelLab.World)
	local Character = require(game:GetService("ServerStorage").VoxelLab.Character)
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Legs = require(game:GetService("ServerStorage").VoxelLab.Legs)
	local Support = require(UnitTest.Support)
	local Monsters = require(UnitTest.Monsters)
	local expect = t.expect

	local kits = {}
	local function kitOf(name: string)
		kits[name] = kits[name] or Kit.get(name)
		return kits[name]
	end
	local function lab(name: string)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false })
		local c = Character.new(w, kitOf(name), CFrame.new(1500, 0, 1500), 1)
		return { w = w, c = c, s = c.structure, voxels = c.structure.grid.count, close = function() w:clear(); folder:Destroy() end }
	end
	-- Cuts through a bone at a fraction of its height: one layer of cells, plates included.
	local function through(b, bone: string, at: number)
		local cells = Support.boneCells(b.c, bone)
		local low, high = math.huge, -math.huge
		for _, c in cells do low, high = math.min(low, c[2]), math.max(high, c[2]) end
		local y, layer = math.floor(low + at * (high + 1 - low)), {}
		for _, c in cells do if c[2] == y then table.insert(layer, c) end end
		local r = Support.cutCells(b.w, b.s, layer)
		Support.check(b.w, b.voxels)
		return r
	end
	local function state(b): string
		local s = b.s.status
		return if s.alive then `{s.locomotion} arms {s.arms} legs {s.legs}` else `dead:{s.cause}`
	end

	for name, limbs in { Ravager = 4, Stalker = 5, Colossus = 4 } do
		t.test(`anatomy: the {name} loads, stands on the ground, and every limb of it holds and strikes somewhere`, function()
			local b = lab(name)
			local kit, grid = kitOf(name), b.s.grid
			expect.equal(kit.anatomy, name); expect.equal(#Connectivity.label(grid).components, 1, "one body")
			expect.equal(b.s.status.alive, true); expect.equal(b.s.status.locomotion, "Normal")
			local n = 0
			for limb, l in kit.limbs do
				n += 1
				expect.equal(b.s.status.limbs[limb], true, limb)
				expect.truthy(b.c:gripAt(1, limb).Position.Magnitude > 1000, limb)
				expect.truthy(l.upper < l.lower and (not l.tail or l.lower < l.tail), `{limb}: bones down the chain`)
			end
			expect.equal(n, limbs)
			expect.near(Support.lowest(b.s), 0, grid.voxelSize, "soles") -- the stance tilts the rear foot, as it does the Player's
			expect.truthy(kit.radius > 1 and kit.eye > 2 and #kit.natural >= 1)
			local tall = grid.sy * grid.voxelSize
			b.close()
			return `{grid.count} cells of {grid.voxelSize}, {tall} studs tall, eyes at {kit.eye}`
		end)
	end

	t.test("anatomy: the Stalker limps on three legs, crawls on two and dies with the third", function()
		local b = lab("Stalker")
		through(b, "FrontLeftUpper", 0.5); expect.equal(state(b), "Limp arms 0 legs 3")
		through(b, "BackRightUpper", 0.5); expect.equal(state(b), "Crawl arms 0 legs 2")
		expect.truthy(b.s.standing, "still posed")
		through(b, "BackLeftUpper", 0.5); expect.equal(state(b), "dead:LegsLost")
		b.close()
	end)

	t.test("anatomy: the Stalker lives without jaw or tail, not without its head or cut in two", function()
		local b = lab("Stalker")
		Support.cutCells(b.w, b.s, Support.boneCells(b.c, "Jaw"))
		expect.equal(b.s.status.limbs.Jaw, false)
		Support.cutCells(b.w, b.s, Support.boneCells(b.c, "Tail1"))
		expect.equal(b.s.status.limbs.Tail, false); expect.equal(state(b), "Normal arms 0 legs 4")
		Support.cutCells(b.w, b.s, Support.boneCells(b.c, "Neck"))
		expect.equal(state(b), "dead:HeadLost")
		b.close()
		b = lab("Stalker")
		local layer = {}
		for _, c in Support.boneCells(b.c, "Spine") do if c[3] == b.s.grid.sz // 2 then table.insert(layer, c) end end
		Support.cutCells(b.w, b.s, layer)
		expect.equal(state(b), "dead:TorsoSplit")
		b.close()
	end)

	t.test("anatomy: the Ravager goes on over its knuckles with one leg and dies with none", function()
		local b = lab("Ravager")
		through(b, "LeftUpperArm", 0.3); expect.equal(state(b), "Normal arms 1 legs 2")
		through(b, "LeftThigh", 0.5); expect.equal(state(b), "Limp arms 1 legs 1")
		through(b, "RightThigh", 0.5); expect.equal(state(b), "dead:LegsLost")
		b.close()
	end)

	t.test("anatomy: the Colossus falls to its knees without a leg, lives without both and without its head, dies with its core", function()
		local b = lab("Colossus")
		expect.equal(b.s.status.plates.Chest, true)
		through(b, "LeftShin", 0.5); expect.equal(state(b), "Kneel arms 2 legs 1")
		through(b, "RightThigh", 0.5); expect.equal(state(b), "Kneel arms 2 legs 0")
		expect.truthy(b.s.standing, "it stays up")
		b.c:step(1 / 60)
		expect.truthy(#b.c.now.supports > 0, "it rests on something")
		through(b, "Neck", 0); expect.equal(state(b), "Kneel arms 2 legs 0"); expect.equal(b.s.status.limbs.Head, false)
		-- The chest plate goes first, then the core lies open.
		local plate = {}
		for _, idx in b.s.grid:occupied() do
			if b.s.grid:plateAt(idx) == "Chest" then table.insert(plate, { b.s.grid:coords(idx) }) end
		end
		local r = Support.cutCells(b.w, b.s, table.move(plate, 1, math.ceil(#plate * 0.65), 1, {}))
		expect.equal(b.s.status.plates.Chest, false); expect.equal(state(b), "Kneel arms 2 legs 0")
		local broke = false
		for _, m in r.marks do broke = broke or (m.kind == "ArmorBreak" and m.plate == "Chest") end
		expect.truthy(broke, "the plate is reported")
		local core = Support.boneCells(b.c, "Core")
		Support.cutCells(b.w, b.s, table.move(core, 1, #core // 3, 1, {}))
		expect.equal(b.s.status.alive, true, "a third of the core")
		Support.cutCells(b.w, b.s, table.move(core, #core // 3 + 1, #core * 2 // 3, 1, {}))
		expect.equal(state(b), "dead:CoreLost")
		Support.check(b.w, b.voxels)
		b.close()
	end)

	-- A Player with real moves and legs who goes at the left leg of a standing Colossus, from the front corner to the side, as near
	-- as the two bodies let each other. Blows until it kneels.
	local function fell(weapon: string, move: string, seed: number): number
		local rng = Random.new(seed)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = require(game:GetService("ServerStorage").VoxelLab.Arena).new(folder, { looseCubes = false })
		local v = arena:spawn({ kit = kitOf("Colossus"), frame = CFrame.new() })
		local shin, around = Vector3.new(-2, 0, 0), rng:NextNumber(0, 1)
		local from = Vector3.new(-math.cos(around), 0, -math.sin(around)) * rng:NextNumber(4.2, 5)
		local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(from, shin), weapon = weapon })
		local legs = Legs.new(a.character, { others = function() return { v.character } end })
		local function run(steps: number)
			for _ = 1, steps do
				local to = (shin - a.character.now.frame.Position) * Vector3.new(1, 0, 1)
				legs:steer(if to.Magnitude > 2.4 then to.Unit else Vector3.zero, math.atan2(-to.X, -to.Z))
				arena:step(1 / 60)
			end
		end
		run(10)
		local blows = 0
		while v.status.legs == 2 and blows < 12 do
			blows += 1
			arena:request(a, { kind = "Attack", move = move, pitch = rng:NextNumber(-0.75, -0.45) })
			run(100)
		end
		expect.equal(v.status.alive, true); expect.equal(v.status.locomotion, "Kneel")
		arena:clear(); folder:Destroy()
		return blows
	end
	t.test("anatomy: a sword needs several blows for the leg of a Colossus, a hammer fewer", function()
		local sword, hammer, slashes, swings = {}, {}, 0, 0
		for seed = 1, 6 do
			sword[seed], hammer[seed] = fell("Longsword", "Slash", seed), fell("Hammer", "Swing", seed)
			slashes += sword[seed] / 6; swings += hammer[seed] / 6
		end
		local row = `sword {table.concat(sword, " ")}, hammer {table.concat(hammer, " ")}`
		-- The median says how the leg feels, the worst that no fight drags on. Not every single one: whoever strikes twice beside
		-- the old wound starts anew, and how often that happens hangs on how it stands and breathes.
		table.sort(sword); table.sort(hammer)
		expect.truthy(sword[1] >= 3 and sword[4] <= 8 and sword[6] <= 12, row)
		expect.truthy(hammer[1] >= 2 and hammer[4] <= 4 and hammer[6] <= 5, row)
		expect.truthy(slashes >= 4.5 and slashes <= 7 and swings >= 2.2 and swings <= 3.6 and swings < slashes, row)
		return row
	end)

	-- It kneels, and somebody stands before it and strikes down on the place where the core shines through its chest.
	local function finish(weapon: string, move: string, side: number): (number, string?)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local Lab = game:GetService("ServerStorage").VoxelLab
		local arena = require(Lab.Arena).new(folder, { looseCubes = false })
		local Harm = require(Lab.Harm)
		local v = arena:spawn({ kit = kitOf("Colossus"), frame = CFrame.new() })
		local grid = v.character.structure.grid
		local core
		for i, b in v.character.rig.bones do if b.name == "Core" then core = i end end
		local function heart(): Vector3
			local corner, poses = v.character:solve(v.character.now)
			local sum, n = Vector3.zero, 0
			for _, idx in grid:occupied() do
				if buffer.readu8(grid.bone, idx) == core then sum += corner * (poses[core] * grid:center(idx)); n += 1 end
			end
			return sum / n
		end
		arena:step(1 / 60)
		local SAW = { id = "Saw", kind = "Cut", damage = 255, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 }
		arena:harm(v, { what = "Test", profile = SAW, inside = Harm.box(CFrame.new(-1.8, 2.2, -2), Vector3.new(4, 0.9, 5)) })
		for _ = 1, 100 do arena:step(1 / 60) end
		expect.equal(v.status.locomotion, "Kneel")
		local a = arena:spawn({ kit = Kit.get("Player"), frame = CFrame.lookAt(Vector3.new(side, 0, -6.5), Vector3.zero), weapon = weapon })
		local legs = Legs.new(a.character, { others = function() return { v.character } end })
		local blows, at = 0, heart()
		while v.status.alive and blows < 15 do
			blows += 1
			for i = 1, 100 do
				local to = (at - a.character.now.frame.Position) * Vector3.new(1, 0, 1)
				legs:steer(if to.Magnitude > 2.6 then to.Unit else Vector3.zero, math.atan2(-to.X, -to.Z))
				if i == 1 then
					arena:request(a, { kind = "Attack", move = move, pitch = math.atan2(at.Y - 3.9, math.max(to.Magnitude, 1)) })
				end
				arena:step(1 / 60)
			end
		end
		arena:clear(); folder:Destroy()
		return blows, v.status.cause
	end
	t.test("anatomy: on its knees the Colossus dies by its core, in some blows from above and not in one", function()
		local row = {}
		for _, case in { { "Hammer", "Smash", 0 }, { "Hammer", "Smash", 2 }, { "Longsword", "Chop", -1 } } :: { { any } } do
			local blows, cause = finish(case[1], case[2], case[3])
			table.insert(row, `{case[2]} {blows}`)
			expect.truthy(blows >= 3 and blows <= 8, `{case[2]}: {blows}`); expect.equal(cause, "CoreLost")
		end
		return table.concat(row, ", ")
	end)

	t.test("anatomy: kit data that does not fit its anatomy is refused with a reason", function()
		local data = Monsters.Stalker()
		data.anatomy = "Biped"
		local ok, why = pcall(Kit.load, data)
		expect.equal(ok, false); expect.truthy(string.find(tostring(why), "has no bone"), tostring(why))
		data.anatomy = "Dragon"
		ok, why = pcall(Kit.load, data)
		expect.equal(ok, false); expect.truthy(string.find(tostring(why), "no anatomy Dragon"), tostring(why))
	end)
end
