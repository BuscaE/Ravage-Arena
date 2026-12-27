--!nocheck
-- Nothing of a body blinks when it is cut: the client draws what came off until the engine's pieces are complete, and then
-- nothing twice.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Remains = require(ReplicatedStorage.VoxelNet.Remains)
	local Kit = require(ReplicatedStorage.VoxelCore.Kit)
	local Wire = require(ServerStorage.UnitTest.Wire)

	-- Voxels that the boxes of a model show.
	local function shown(model, size)
		local volume = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and string.sub(d.Name, 1, 2) == "V_" then volume += d.Size.X * d.Size.Y * d.Size.Z / size ^ 3 end
		end
		return math.round(volume)
	end
	-- Cuts through a bone at half its height, as a blade of fighter 1 would.
	local function cut(S, f, bone)
		local c = f.character
		local grid = c.structure.grid
		local cells, low, high = {}, math.huge, 0
		for _, idx in grid:occupied() do
			if buffer.readu8(grid.bone, idx) == c.rig.index[bone] then
				local _, y = grid:coords(idx)
				table.insert(cells, idx); low, high = math.min(low, y), math.max(high, y)
			end
		end
		local hits = { map = {}, at = {}, order = {}, duplicates = 0 }
		for _, idx in cells do
			local _, y = grid:coords(idx)
			if y == (low + high) // 2 then hits.map[idx] = Vector3.xAxis * 20; table.insert(hits.order, idx) end
		end
		local report = S.arena.world:cut(c.structure, hits, 255)
		expect.truthy(report.destroyed > 0, `there is something called {bone}`)
		S.arena.listener.damaged(f, report.cells, report.velocity, 1)
		return report
	end

	t.test("pieces: a limb, a weapon and a body cut in two stay in sight until the engine's pieces are here, and nothing is seen twice", function()
		local notes = {}
		for _, case in { { "LeftUpperArm", false }, { "RightUpperArm", false }, { "Torso", true } } do
			local bone, kills = case[1], case[2]
			local S = Wire.session(2, {
				kit = Kit.get, pieces = true, place = function(i) return CFrame.new(0, 0, (i - 1) * 40) end,
				spawn = function(_, frame) return { kitName = "Player", frame = frame, weapon = "Longsword" } end,
			})
			S.join("me", 0.05)
			local c = S.clients.me
			for _ = 1, 20 do S.step() end
			local victim = S.fighters[2]
			local grid = victim.character.structure.grid
			local size, whole = grid.voxelSize, grid.count
			local id = victim.id
			c.world.yourId = 1 -- the blow is your own: shown as soon as you hear of it
			local function drawn()
				local n = 0
				for _, model in c.view:GetChildren() do
					if model.Name == `Fighter_{id}` or model.Name == `Remains_{id}` then n += shown(model, size) end
				end
				return n
			end
			expect.equal(drawn(), whole, "all of it")
			local report = cut(S, victim, bone)
			local left = whole - report.destroyed
			-- the pieces of the engine come 0.2 s after the message, one after the other
			local LATE, arrived, pieces = 0.25, 0, nil
			local blade = false
			for i = 1, 60 do
				S.step()
				if not pieces then
					pieces = {}
					for _, p in S.folder:GetChildren() do if p:GetAttribute("Stamp") then table.insert(pieces, p) end end
				end
				local heard = drawn() ~= whole or arrived > 0
				local fragments, volume = {}, 0
				for _, p in pieces do
					if p:GetAttribute("Parts") then table.insert(fragments, p); volume += shown(p, size) end
				end
				local at = i / 60
				if at < LATE then
					if at > 0.08 then expect.equal(drawn(), left, `{bone}: {at} s after the cut, before any piece is here`) end
					for _, l in c.world.remains.left do
						if l.kind == "Weapon" then blade = l.of == id and l.models[1].Parent ~= nil end
					end
				elseif arrived < #pieces then
					arrived += 1
					local p = pieces[arrived]
					expect.equal(p:GetAttribute("Of"), id); expect.equal(p:GetAttribute("By"), 1)
					c.world.remains:arrived(p:GetAttribute("Of"), p:GetAttribute("Stamp"), if p:GetAttribute("Parts") then "Piece" else "Weapon", S.clock)
				elseif arrived == #pieces and at > LATE + (#pieces + 1) / 60 then
					expect.equal(drawn(), left - volume, `{bone}: what lies there is not drawn as well`)
					expect.equal(#c.world.remains.left, 0)
				end
				if heard then expect.truthy(drawn() + (if arrived > 0 then volume else 0) >= left, `{bone}: something is missing {at} s after the cut`) end
			end
			expect.equal(blade, bone ~= "LeftUpperArm", `{bone}: its weapon hangs in the air until the one that fell is here`)
			expect.equal(victim.status.alive, not kills, bone)
			expect.equal(c.world.fighters[id].alive, not kills)
			table.insert(notes, string.format("%s: %d of %d voxels destroyed, %d things came off", bone, report.destroyed, whole, #pieces))
			S.destroy()
		end
		return table.concat(notes, "; ")
	end)

	t.test("pieces: what the server builds over several steps is told and stamped with the cut, can be struck at once, and comes into the world whole", function()
		local Config = require(ReplicatedStorage.VoxelCore.Config)
		local S = Wire.session(2, {
			kit = Kit.get, pieces = true, spread = true, place = function(i) return CFrame.new(0, 0, (i - 1) * 40) end,
			spawn = function(_, frame) return { kitName = "Player", frame = frame, weapon = "Longsword" } end,
		})
		S.join("me", 0.05)
		for _ = 1, 20 do S.step() end
		local victim, world = S.fighters[2], S.arena.world
		S.clients.me.world.yourId = 1
		local grid = victim.character.structure.grid
		local size, whole, before = grid.voxelSize, grid.count, #world.structures
		local report = cut(S, victim, "Torso")
		expect.equal(victim.character.structure.status.alive, false, "judged at once")
		expect.truthy(#world.structures > before, "the piece is there")
		local jobs = #world.jobs
		expect.truthy(jobs >= 2, "the piece and the corpse wait for their parts")
		local waiting, seen, stamp, steps, had, most = {}, {}, nil, 0, {}, 0
		for _, job in world.jobs do table.insert(waiting, job.s) end
		local told = nil
		for i = 1, 30 do
			local boxes = 0
			for _, s in waiting do boxes -= s.view.boxCount end
			S.step()
			for _, s in waiting do boxes += s.view.boxCount end
			most = math.max(most, boxes)
			if boxes > 0 then steps = i end
			for _, s in waiting do
				local model = s.view.model
				stamp = stamp or model:GetAttribute("Stamp")
				expect.truthy(stamp, "stamped in the step of the cut"); expect.equal(model:GetAttribute("Stamp"), stamp); expect.equal(model:GetAttribute("Of"), victim.id)
				if model.Parent == S.folder then
					local parts = 0
					for _, d in model:GetChildren() do parts += if d:IsA("BasePart") then 1 else 0 end
					expect.equal(model:GetAttribute("Parts"), parts, "complete when it comes in"); expect.equal(shown(model, size), s.grid.count, "every voxel has its box")
					expect.equal(model.PrimaryPart.Anchored, false); seen[s] = true
				else
					expect.equal(model:GetAttribute("Parts"), nil, "not yet")
				end
			end
			for _, l in S.clients.me.world.remains.left do if l.kind == "Piece" then told = l.pieces end end
		end
		local volume = 0
		for _, s in waiting do expect.truthy(seen[s], "it never came"); volume += s.grid.count end
		expect.equal(volume, whole - report.destroyed); expect.equal(told, #waiting, "pieces that the message speaks of")
		expect.truthy(steps > 1 and steps <= 9 and most <= Config.BuildMost + 2, `{steps} steps, at most {most} parts in one`)
		S.destroy()
		return `{jobs} pieces of {volume} voxels in {steps} steps, at most {most} parts in one`
	end)

	t.test("pieces: a blow on a piece that still waits for its parts builds it first", function()
		local Arena = require(ServerStorage.VoxelLab.Arena)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false, hidden = Instance.new("Folder"), spread = true })
		local f = arena:spawn({ kitName = "Player", frame = CFrame.new(0, 0, 0) })
		for _ = 1, 3 do arena:step(1 / 60) end
		local S = { arena = { world = arena.world, listener = { damaged = function() end } } }
		cut(S, f, "Torso")
		local piece = arena.world.jobs[1].s
		expect.equal(piece.view.boxCount, 0); expect.truthy(piece.building)
		local cells = piece.grid:occupied()
		local hits = { map = {}, at = {}, order = {}, duplicates = 0 }
		for i = 1, 12 do hits.map[cells[i]] = Vector3.xAxis * 20; table.insert(hits.order, cells[i]) end
		local count = piece.grid.count
		arena.world:cut(piece, hits, 255)
		expect.equal(piece.building, nil); expect.truthy(piece.grid.count <= count - 12)
		if table.find(arena.world.structures, piece) then
			expect.equal(piece.view.model.Parent, folder); expect.equal(shown(piece.view.model, piece.grid.voxelSize), piece.grid.count)
		end
		arena:clear()
		expect.equal(#arena.world.jobs, 0, "nothing is built after the end")
		folder:Destroy()
	end)

	t.test("pieces: which cells went whole costs a bit each, and only when something came off", function()
		local kit = Kit.get("Player")
		local grid = kit.build(1, 0.3, 1)
		local before = Protocol.packOccupancy(grid)
		local copy = kit.build(1, 0.3, 1)
		local destroyed, whole = {}, {}
		for i, idx in grid:occupied() do
			if i % 7 == 0 then destroyed[idx] = true elseif i % 5 == 0 then table.insert(whole, idx) end
		end
		for idx in destroyed do grid:damage(idx, 255) end
		for _, idx in whole do grid:damage(idx, 255) end
		local fates = Protocol.packFates(grid, before, destroyed)
		local gone = Protocol.applyOccupancy(copy, Protocol.packOccupancy(grid))
		local found = Protocol.inPieces(gone, fates)
		expect.equal(#found, #whole)
		for i, idx in whole do expect.equal(found[i], idx) end
		expect.equal(buffer.len(fates), (#gone + 7) // 8)
		expect.equal(#Protocol.inPieces(gone, buffer.create(1)), 0, "of another body")
		local body = { type = "body", id = 1, stamp = 1, rev = 1, occupancy = before, cracks = buffer.create(0), supports = {}, destroyed = {}, velocity = Vector3.zero }
		local plain = buffer.len(Protocol.encode(body))
		body.pieces, body.fates = 2, fates
		return `{#gone} cells gone: {buffer.len(Protocol.encode(body)) - plain} bytes more on {plain}`
	end)

	t.test("pieces: one that was here before its message is counted, one that never comes is given up", function()
		local remains = Remains.new()
		local function model() local m = Instance.new("Model"); m.Parent = workspace; return m end
		remains:arrived(5, 100, "Piece", 10)
		local a, b = model(), model()
		remains:keep(5, 100, "Piece", 1, { a }, 10.02); remains:keep(5, 100, "Piece", 2, { b }, 10.02)
		remains:frame(10.02)
		expect.equal(a.Parent, nil); expect.equal(b.Parent, workspace)
		remains:arrived(6, 100, "Piece", 10.1); remains:arrived(5, 101, "Piece", 10.1); remains:arrived(5, 100, "Weapon", 10.1); remains:arrived(nil, 100, "Piece", 10.1)
		remains:frame(10.1); expect.equal(b.Parent, workspace, "none of these is its own")
		remains:frame(10.02 + Remains.MOST + 0.01); expect.equal(b.Parent, nil)
		remains:frame(20); expect.equal(#remains.landed, 0)
	end)
end
