--!native
-- A body that bursts: a bounded number of rigid chunks, nothing lost, speeds within limits, one message for the clients.
return function(t)
	local RS = game:GetService("ReplicatedStorage")
	local Core = RS.VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Kit = require(Core.Kit)
	local Config = require(Core.Config)
	local Connectivity = require(Core.Connectivity)
	local Shatter = require(Core.Shatter)
	local World = require(Lab.World)
	local Character = require(Lab.Character)
	local Support = require(UnitTest.Support)
	local expect = t.expect

	local KITS = { "Player", "Assassin", "Raider", "Gladiator", "Sentinel", "Champion", "Executioner", "Brute", "Ravager", "Stalker", "Colossus" }
	local kitOf = Kit.get
	local AT = CFrame.new(1500, 0, 1500)
	local function lab(name: string, hidden: boolean)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local store = Instance.new("Folder"); store.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false, hidden = if hidden then store else nil })
		local c = Character.new(w, kitOf(name), AT, 1)
		return w, c, c.structure, function() w:clear(); folder:Destroy(); store:Destroy() end
	end

	t.test("shatter: every voxel is in one connected chunk, never more chunks than asked for, the same ones every time", function()
		for _, name in { "Player", "Brute", "Stalker", "Colossus" } do
			local grid = kitOf(name).build(1, 0.3, 100)
			local all = grid:occupied()
			for _, pieces in { 1, 2, 12, 24 } do
				local at = all[#all * 7 // 10]
				local found, again = Shatter.chunks(grid, at, pieces), Shatter.chunks(grid, at, pieces)
				expect.equal(#found.components, pieces)
				local total = 0
				for i, c in found.components do
					expect.equal(#c.cells, c.count); expect.equal(c.count, again.components[i].count, "same chunk")
					total += c.count
					-- a grid of its own shows whether it hangs together
					local copy = kitOf(name).build(1, 0.3, 100)
					local alone = copy:extract(c.cells)
					expect.equal(#Connectivity.label(alone).components, 1, "one piece")
				end
				expect.equal(total, grid.count)
			end
		end
	end)

	t.test("shatter: chunks near the blow are smaller than those far from it, wherever it lands on whichever body", function()
		local rows = {}
		for _, name in KITS do
			local grid = kitOf(name).build(1, 0.3, 100)
			local all = grid:occupied()
			local near, far = 0, 0
			for i = 1, 10 do -- of a single blow it may be untrue: the chunk around a hand holds no more than the hand
				local at = all[#all * i // 10]
				local list = {}
				for _, c in Shatter.chunks(grid, at, 12).components do
					local middle = Vector3.zero
					for _, idx in c.cells do middle += grid:center(idx) end
					table.insert(list, { count = c.count, away = (middle / c.count - grid:center(at)).Magnitude })
				end
				table.sort(list, function(a, b) return a.away < b.away end)
				for k = 1, 4 do near += list[k].count; far += list[13 - k].count end
			end
			expect.truthy(near < far, `{name}: {near} near, {far} far`)
			table.insert(rows, `{name} {near // 40}:{far // 40}`)
		end
		return table.concat(rows, ", ")
	end)

	local function burst(w, c, share: number, velocity: Vector3?)
		local s = c.structure
		local all = s.grid:occupied()
		local r = w:shatter(s, World.cellPosition(s, all[math.max(1, math.floor(#all * share))]), velocity or Vector3.new(0, 0, 300))
		return r
	end
	local function partsOf(structures)
		local parts, instances = 0, 0
		for _, piece in structures do
			parts += piece.view.boxCount
			instances += #piece.view.model:GetDescendants()
		end
		return parts, instances
	end

	t.test("shatter: whatever body bursts, wherever it is struck, its chunks have no more parts than the budget and lose nothing", function()
		local rows = {}
		for _, name in KITS do
			local most, engine = 0, 0
			for _, share in { 0.15, 0.4, 0.65, 0.9 } do
				local w, c, s, close = lab(name, true)
				c:step(1 / 60)
				local voxels = s.grid.count
				local r = burst(w, c, share)
				local parts, instances = partsOf(w.structures)
				expect.truthy(parts <= Config.ShatterParts, `{name} struck at {share}: {parts} parts`)
				expect.equal(#w.structures, Config.ShatterPieces); expect.equal(r.destroyed, 0, name)
				Support.check(w, voxels, 0.03)
				most, engine = math.max(most, parts), math.max(engine, instances)
				close()
			end
			table.insert(rows, `{name} {most} ({engine})`)
		end
		return "parts (instances) at most: " .. table.concat(rows, ", ")
	end)

	t.test("shatter: bodies that burst in a row share a budget; the later ones break off more, in pieces that still hold together", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local store = Instance.new("Folder"); store.Parent = workspace
		local w = World.new(folder, "Greedy", { hidden = store })
		local rows, sum, voxels = {}, 0, 0
		for i, name in { "Brute", "Colossus", "Raider", "Ravager", "Stalker" } do
			local c = Character.new(w, kitOf(name), AT * CFrame.new(20 * i, 0, 0), 1)
			c:step(1 / 60)
			local size = c.structure.grid.count
			voxels += size
			for _, b in w.bursts do b.at = os.clock() end
			local before = {}
			for _, other in w.structures do before[other] = true end
			before[c.structure] = nil
			local loose = #w.looseCubes:GetChildren()
			local r = burst(w, c, 0.6)
			local fresh = {}
			for _, other in w.structures do if not before[other] then table.insert(fresh, other) end end
			local parts = partsOf(fresh)
			local allowed = math.min(Config.ShatterParts, math.floor((Config.ShatterPartsTogether - sum) * Config.ShatterShare))
			expect.truthy(parts <= allowed, `{name}: {parts} of {allowed}`)
			expect.equal(w.bursts[#w.bursts].parts, parts, "as many as were counted")
			expect.equal(r.destroyed, #r.cells)
			if r.destroyed > 0 then expect.truthy(#w.looseCubes:GetChildren() > loose or loose >= Config.MaxLooseCubes - Config.MaxLooseCubesPerCut, "seen as loose cubes") end
			expect.truthy(#fresh >= 5, "still chunks")
			sum += parts
			Support.check(w, voxels, 0.03)
			table.insert(rows, `{name} {parts} in {#fresh}, {100 * r.destroyed // size} % lost`)
		end
		expect.truthy(sum <= Config.ShatterPartsTogether, `{sum}`)
		-- and later on there is room again
		for _, b in w.bursts do b.at -= Config.ShatterWindow + 1 end
		local c = Character.new(w, kitOf("Raider"), AT * CFrame.new(0, 0, 30), 1)
		c:step(1 / 60)
		expect.equal(burst(w, c, 0.5).destroyed, 0)
		w:clear(); folder:Destroy(); store:Destroy()
		return table.concat(rows, "; ")
	end)

	t.test("shatter: the parts into which a blow has cut a body share its budget by the chunks they make", function()
		local w, c, s, close = lab("Executioner", true)
		c:step(1 / 60)
		local voxels = s.grid.count
		w:shatter(s, World.cellPosition(s, s.grid:occupied()[1500]), Vector3.zero, 3)
		for _, b in w.bursts do b.at -= Config.ShatterWindow + 1 end
		local halves, rows = table.clone(w.structures), {}
		for _, half in halves do
			local pieces = math.max(2, math.round(Config.ShatterPieces * half.grid.count / voxels))
			w:shatter(half, half.view.root.CFrame.Position, Vector3.new(0, 0, 60), pieces)
			table.insert(rows, `{pieces}`)
		end
		local parts = partsOf(w.structures)
		expect.truthy(parts <= Config.ShatterParts * 1.1, `{parts} parts`) -- each of them is rounded up
		Support.check(w, voxels, 0.03)
		close()
		return `{parts} parts in {table.concat(rows, " + ")} chunks`
	end)

	t.test("shatter: a body that was cut up and cracked before is kept within the budget too", function()
		local rng = Random.new(3)
		local w, c, s, close = lab("Brute", true)
		c:step(1 / 60)
		local voxels = s.grid.count
		for _, idx in s.grid:occupied() do
			if rng:NextNumber() < 0.15 then s.grid:damage(idx, 40) end
		end
		local r = burst(w, c, 0.7)
		local parts = partsOf(w.structures)
		expect.truthy(parts <= Config.ShatterParts, `{parts}`)
		Support.check(w, voxels, 0.03)
		close()
		return `{parts} parts, {r.destroyed} of {voxels} cells lost`
	end)

	t.test("shatter: a tiny body breaks into no more chunks than it has blocks, a body in two parts stays within the number", function()
		local grid = require(Core.VoxelGrid).new(5, 1, 1, 1)
		for x = 0, 4 do grid:fill(x, 0, 0, 1, 100) end
		local found = Shatter.chunks(grid, grid:index(0, 0, 0), 12)
		expect.equal(#found.components, 2); expect.equal(found.components[1].count + found.components[2].count, 5)
		grid:damage(grid:index(2, 0, 0), 255)
		expect.equal(#Shatter.chunks(grid, grid:index(0, 0, 0), 1).components, 1)
		expect.equal(Shatter.chunks(grid, grid:index(0, 0, 0), 1).components[1].count, 4)
	end)

	for _, name in { "Player", "Brute", "Colossus" } do
		for _, hidden in { true, false } do
			t.test(`shatter: a {if hidden then "hidden" else "drawn"} {name} bursts into twelve chunks, dead, whole in number and slow enough`, function()
				local w, c, s, close = lab(name, hidden)
				c.speed = 4
				c:step(1 / 60)
				local voxels, revision = s.grid.count, s.grid.revision
				local chest = Support.boneCells(c, "Torso")
				local middle = World.cellPosition(s, s.grid:index(table.unpack(chest[#chest // 2])))
				local r = w:shatter(s, middle, Vector3.new(0, 0, 300))
				expect.equal(#w.structures, 12); expect.equal(r.components, 12); expect.equal(r.detached, 11)
				expect.equal(s.grid.revision, revision + 1, "one change of the body")
				expect.equal(s.status.alive, false); expect.equal(s.status.locomotion, "Dead"); expect.truthy(s.status.cause)
				expect.equal(s.standing, false); c:step(1 / 60); expect.equal(c.active, false, "nobody poses it any more")
				Support.check(w, voxels, 0.03)
				local parts = partsOf(w.structures)
				expect.truthy(parts <= Config.ShatterParts, `{parts} parts`)
				local fastest, forward = 0, 0
				for _, piece in w.structures do
					local root = piece.view.root
					expect.equal(root.Anchored, false)
					fastest = math.max(fastest, root.AssemblyLinearVelocity.Magnitude)
					expect.truthy(root.AssemblyAngularVelocity.Magnitude < 20, "spin")
					forward += if root.AssemblyLinearVelocity.Z > 0 then 1 else 0
				end
				expect.truthy(forward >= 9, `{forward} of 12 fly along the blow`)
				expect.truthy(fastest > 10 and fastest <= Config.ShatterSpeed + 12, `{fastest} studs/s`)
				close()
				return string.format("%d parts, fastest %.0f studs/s", parts, fastest)
			end)
		end
	end

	t.test("shatter: a corpse, and a piece of one, burst again within the budget of fragments", function()
		local w, c, s, close = lab("Raider", true)
		local voxels = s.grid.count
		w:shatter(s, AT.Position + Vector3.yAxis * 3, Vector3.new(30, 0, 0), 3)
		expect.equal(#w.structures, 3)
		for _ = 1, 4 do
			local big = w.structures[1]
			for _, other in w.structures do if other.grid.count > big.grid.count then big = other end end
			w:shatter(big, big.view.root.CFrame.Position, Vector3.new(0, 0, -30), 12)
			Support.check(w, voxels, 0.03)
			local fragments = 0
			for _, other in w.structures do fragments += if other.isFragment then 1 else 0 end
			expect.truthy(fragments <= Config.MaxFragments, `{fragments}`)
		end
		w:shatter(s, AT.Position, Vector3.zero, 1000)
		Support.check(w, voxels, 0.03)
		close()
	end)

	t.test("shatter: a blade that is inside the body when it bursts still cuts what it had touched, in the chunks", function()
		local Attack = require(Core.Attack)
		local Weapons = require(Core.Weapons)
		local w, c, s, close = lab("Raider", true)
		local voxels = s.grid.count
		local spec = Weapons.get("Longsword")
		local a = Attack.new(1, { roll = 0, height = 3.6, startAngle = 1.1, endAngle = -1.1 }, AT * CFrame.new(0, 0, 2.6))
		a.boxes, a.profile = spec.boxes, spec.moves.Slash.profile
		local touched = 0
		repeat
			local segments, done = a:advance(1 / 60)
			w:sweep(a, segments)
			local hits = (w.contacts[a] or {})[s]
			touched = if hits then #hits.order else 0
		until touched >= 10 or done
		expect.truthy(touched >= 10, "the blade is in the body")
		w:shatter(s, AT.Position + Vector3.yAxis * 3.6, Vector3.new(0, 0, -40))
		local followed = 0
		for _, hits in w.contacts[a] do followed += #hits.order end
		expect.equal(followed, touched, "no contact lost")
		local destroyed = 0
		for _, r in w:commit(a) do destroyed += r.destroyed; expect.equal(r.stale, 0) end
		expect.equal(destroyed, touched)
		Support.check(w, voxels, 0.03)
		close()
		return `{touched} contacts`
	end)

	t.test("shatter: a body that is gone already stays gone, and nothing comes back", function()
		local w, _, s, close = lab("Player", true)
		w:remove(s)
		local r = w:shatter(s, AT.Position, Vector3.new(0, 0, 40))
		expect.equal(#w.structures, 0); expect.equal(r.components, 0); expect.equal(r.detached, 0)
		close()
		-- destroyed to the last voxel by the same blow that bursts it
		w, _, s, close = lab("Player", true)
		local hits = { map = {}, at = {}, order = s.grid:occupied(), duplicates = 0 }
		for _, idx in hits.order do hits.map[idx] = Vector3.new(0, 0, 40) end
		w:cut(s, hits, 255)
		expect.equal(s.grid.count, 0)
		w:shatter(s, AT.Position, Vector3.new(0, 0, 40))
		expect.equal(#w.structures, 0)
		close()
	end)

	t.test("shatter: the clients get one message about the body and one about its death", function()
		local Arena = require(Lab.Arena)
		local Replicator = require(Lab.Net.Replicator)
		local Protocol = require(RS.VoxelNet.Protocol)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local v = arena:spawn({ kit = Kit.get("Brute"), frame = AT, weapon = "Hammer" })
		local log = {}
		local replicator = Replicator.new({
			send = function(_, payload) table.insert(log, { type = Protocol.decode(payload).type, bytes = buffer.len(payload) }) end,
			sendMotion = function() end,
		}, function() return arena.clock end)
		replicator:spawned(v); replicator:ready("client")
		arena:step(1 / 60); replicator:flush()
		table.clear(log)
		arena.world:shatter(v.character.structure, AT.Position + Vector3.yAxis * 4, Vector3.new(0, 0, 40))
		for _ = 1, 3 do arena:step(1 / 60); replicator:flush() end
		local counts, bytes = {}, 0
		for _, m in log do counts[m.type] = (counts[m.type] or 0) + 1; bytes += m.bytes end
		expect.equal(counts.body, 1); expect.equal(counts.status, 1)
		arena:clear(); folder:Destroy()
		return `{#log} messages, {bytes} bytes`
	end)
end
