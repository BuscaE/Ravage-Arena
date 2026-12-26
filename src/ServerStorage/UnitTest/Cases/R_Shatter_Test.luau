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
	local Monsters = require(UnitTest.Monsters)
	local expect = t.expect

	local loaded = {}
	local function kitOf(name: string)
		loaded[name] = loaded[name] or if Monsters[name] then Kit.load(Monsters[name]()) else Kit.get(name)
		return loaded[name]
	end
	local AT = CFrame.new(1500, 0, 1500)
	local function lab(name: string, hidden: boolean)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local store = Instance.new("Folder"); store.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false, hidden = if hidden then store else nil })
		local c = Character.new(w, kitOf(name), AT, 1)
		return w, c, c.structure, function() w:clear(); folder:Destroy(); store:Destroy() end
	end

	t.test("shatter: every voxel is in one connected chunk, never more chunks than asked for, the same ones every time", function()
		local rows = {}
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
				if pieces == 12 then
					local least, most = math.huge, 0
					for _, c in found.components do least, most = math.min(least, c.count), math.max(most, c.count) end
					table.sort(found.components, function(a, b)
						return (grid:center(a.cells[1]) - grid:center(at)).Magnitude < (grid:center(b.cells[1]) - grid:center(at)).Magnitude
					end)
					local near, far = 0, 0
					for i = 1, 4 do near += found.components[i].count; far += found.components[13 - i].count end
					expect.truthy(near < far, `smaller near the blow: {near} against {far}`)
					table.insert(rows, `{name} {grid.count}: {near // 4} near the blow, {far // 4} far away, {least} to {most}`)
				end
			end
		end
		return table.concat(rows, "; ")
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
				local parts = 0
				for _, piece in w.structures do parts += piece.view.boxCount end
				expect.truthy(parts <= 400, `{parts} parts`)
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
