--!nocheck
-- What a screen draws of a skin: ornaments go with the cells they lie on, never hide a wound, stay on a limb that comes off,
-- and hang on the engine's piece where they hung on the body.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Adorn = require(ReplicatedStorage.VoxelNet.Adorn)
	local Kit = require(ReplicatedStorage.VoxelCore.Kit)
	local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)

	local worn = Kit.get("Player", "Sample")
	local dress = worn.dress
	local NAMES = {}
	for i, o in dress.ornaments do NAMES[i] = o.spec.name end

	-- Which ornaments hang on a fighter of a screen.
	local function on(f)
		local list = {}
		for i, name in NAMES do if f.adorn and f.adorn.hung[i] then table.insert(list, name) end end
		return table.concat(list, " ")
	end
	local ALL = table.concat(NAMES, " ")
	local function without(...)
		local list = {}
		for _, name in NAMES do if not table.find({ ... }, name) then table.insert(list, name) end end
		return table.concat(list, " ")
	end
	local function named(parent)
		local list = {}
		for _, d in parent:GetDescendants() do if d.Name == "Ornament" then table.insert(list, d) end end
		return list
	end
	local function session(latency, skins)
		local S = Wire.session(#skins, {
			kit = Kit.get, pieces = true, place = function(i) return CFrame.new(0, 0, (i - 1) * 40) end,
			spawn = function(i, frame) return { kitName = "Player", skin = skins[i] or nil, frame = frame, weapon = "Longsword", looks = if skins[i] then { "SampleSword" } else nil } end,
		})
		S.join("me", latency)
		local c = S.clients.me
		for _ = 1, 8 do S.step() end
		c.world.yourId = 1 -- blows are your own: shown as soon as you hear of them
		return S, c
	end
	local function strike(S, f, cells, power)
		local hits = { map = {}, at = {}, order = {}, duplicates = 0 }
		for _, idx in cells do hits.map[idx] = Vector3.xAxis * 20; table.insert(hits.order, idx) end
		local report = S.arena.world:cut(f.character.structure, hits, power)
		S.arena.listener.damaged(f, report.cells, report.velocity, 1)
		return report
	end
	local function run(S, seconds) for _ = 1, math.round(seconds * 60) do S.step() end end
	-- A layer of a bone at a share of its height.
	local function layer(f, bone, share)
		local grid, list, low, high = f.character.structure.grid, {}, math.huge, 0
		local function each(visit)
			for _, idx in grid:occupied() do
				if buffer.readu8(grid.bone, idx) == f.character.rig.index[bone] then visit(idx, select(2, grid:coords(idx))) end
			end
		end
		each(function(_, y) low, high = math.min(low, y), math.max(high, y) end)
		local at = math.round(low + (high - low) * share)
		each(function(idx, y) if y == at then table.insert(list, idx) end end)
		return list
	end

	t.test("adorn: a body wears its skin on every screen, also on that of somebody who comes later and finds it wounded", function()
		local S, c = session(0.03, { false, "Sample" })
		local plain, f = c.world.fighters[S.fighters[1].id], c.world.fighters[S.fighters[2].id]
		expect.equal(on(plain), ""); expect.equal(on(f), ALL); expect.equal(f.kit.name, "Player"); expect.equal(f.kit.skin, "Sample")
		expect.equal(f.look, "SampleSword"); expect.equal(f.weapon:GetAttribute("Look"), "SampleSword"); expect.equal(plain.weapon:GetAttribute("Look"), nil)
		for _, part in named(f.view.model) do
			expect.equal(part.CanCollide, false); expect.equal(part.CanQuery, false); expect.equal(part.CanTouch, false); expect.equal(part.Massless, true)
		end
		strike(S, S.fighters[2], { dress.ornaments[1].on[1] }, 255)
		run(S, 0.3)
		expect.equal(on(f), without("Crest"))
		S.join("late", 0)
		expect.equal(on(S.clients.late.world.fighters[f.id]), without("Crest"), "whoever comes later sees the same")
		S.arena:remove(S.fighters[2]); run(S, 0.2)
		expect.equal(#named(c.view) <= Adorn.LOOSE, true); expect.equal(c.world.fighters[f.id], nil)
		S.destroy()
	end)

	t.test("adorn: an ornament goes when any one cell under it is cracked, cut open or gone, and only then", function()
		for what, power in { crack = 20, gone = 255, beside = 255 } do
			local skins = {}
			for i in NAMES do skins[i] = "Sample" end
			local S, c = session(0, skins) -- a body for each ornament
			for i, o in dress.ornaments do
				local victim = S.fighters[i]
				local grid = victim.character.structure.grid
				local target = o.on[1 + (i * 7) % #o.on]
				if what == "beside" then -- the neighbour of a host that is none itself: the host becomes a cut surface
					target = nil
					for _, idx in o.on do
						for _, off in grid.offsets do
							if grid:isOccupied(idx + off) and not dress.over[idx + off] then target = target or idx + off end
						end
					end
				end
				strike(S, victim, { target }, power)
			end
			S.step()
			for i, name in NAMES do expect.equal(on(c.world.fighters[S.fighters[i].id]), without(name), `{what}: {name}`) end
			S.destroy()
		end
		-- far from all of them nothing happens
		local S, c = session(0, { "Sample" })
		strike(S, S.fighters[1], layer(S.fighters[1], "LeftShin", 0.5), 20); S.step()
		expect.equal(on(c.world.fighters[S.fighters[1].id]), ALL)
		S.destroy()
	end)

	-- The seam between the trunk and the left arm: all of the arm comes off.
	local function shoulder(f)
		local grid, list = f.character.structure.grid, {}
		for _, idx in grid:occupied() do if (grid:coords(idx)) == 4 then table.insert(list, idx) end end
		return list
	end
	-- cut: bone and share of its height, or the cells; stay: what the body keeps, limb: what goes with the piece
	local CASES = {
		{ "LeftUpperArm", 0.5, stay = without("LeftBracer"), limb = "LeftBracer" }, -- under the pauldron, which stays on the stump
		{ "Shoulder", cells = shoulder, stay = without("LeftPauldron", "LeftBracer"), limb = "LeftPauldron LeftBracer" },
		{ "RightUpperArm", 0.5, stay = without("RightBoss"), limb = "RightBoss" },
		{ "RightUpperArm", 0.3, stay = without("RightBoss"), limb = "" }, -- the cut surface is under it, so it flies off
		{ "Neck", 0.5, dead = true },
		{ "Torso", 0.1, dead = true },
	}
	t.test("adorn: what lies on a limb goes with it, first on the drawing that stands in for it, then on the engine's piece in the same place", function()
		local notes = {}
		for _, case in CASES do
			local S, c = session(0.02, { "Sample" })
			local victim = S.fighters[1]
			local f = c.world.fighters[victim.id]
			strike(S, victim, if case.cells then case.cells(victim) else layer(victim, case[1], case[2]), 255)
			S.step(); S.step(); S.step()
			-- the piece as the client gets it, whole or not
			local parent = Instance.new("Folder")
			local hung, pieces = {}, 0
			for _, piece in S.folder:GetChildren() do
				if not piece:GetAttribute(Protocol.PIECE.parts) then continue end
				pieces += 1
				expect.equal(piece:GetAttribute(Protocol.PIECE.skin), "Sample")
				local structure
				for _, s in S.arena.world.structures do if s.view.model == piece then structure = s end end
				local _ = structure.view.owner -- the stand-in for the engine moves the boxes to where they are welded
				local holder = Instance.new("Folder"); holder.Parent = parent
				Adorn.piece(piece, dress, holder)
				local own = structure.grid
				for _, part in holder:GetChildren() do
					local i
					for k, o in dress.ornaments do if o.spec.color[1] == math.round(part.Color.R * 255) and (part.Size - Vector3.new(table.unpack(o.spec.size))).Magnitude < 1e-3 then i = k end end
					hung[i] = true
					local o = dress.ornaments[i]
					-- the place of its first cell in this piece, and what the ornament should be from there
					local x, y, z = dress.whole:coords(o.on[1])
					local idx = own:index(x - own.ox, y - own.oy, z - own.oz)
					expect.equal(own:isOccupied(idx), true); expect.equal(buffer.readu8(own.mark, idx), 0)
					local bone = structure.view.root.CFrame * structure.view:pose(o.bone)
					local want = bone * CFrame.new(own:center(idx) - dress.whole:center(o.on[1])) * o.offset
					expect.truthy((part.CFrame.Position - want.Position).Magnitude < 1e-3, `{o.spec.name} is {(part.CFrame.Position - want.Position).Magnitude} studs from its place`)
					expect.truthy(part.CFrame.LookVector:Dot(want.LookVector) > 0.9999 and part.CFrame.UpVector:Dot(want.UpVector) > 0.9999, `{o.spec.name} is turned`)
					local held = part:FindFirstChildOfClass("Weld")
					expect.equal(held.Part0, structure.view.root); expect.truthy(part.Massless and part.RootPriority < 0)
				end
			end
			-- none lies over a wound, and none is missing that could be there
			local want = {}
			for i, o in dress.ornaments do
				for _, s in S.arena.world.structures do
					local whole = true
					for _, cell in o.on do
						local x, y, z = dress.whole:coords(cell)
						local g = s.grid
						local at = Vector3.new(x - g.ox, y - g.oy, z - g.oz)
						whole = whole and g:inBounds(at.X, at.Y, at.Z) and g:isOccupied(g:index(at.X, at.Y, at.Z)) and buffer.readu8(g.mark, g:index(at.X, at.Y, at.Z)) == 0
					end
					if whole and s.view.model.Parent == S.folder then want[i] = true end
				end
				expect.equal(hung[i], want[i], `{case[1]}: {o.spec.name}`)
			end
			local limb = {}
			for i, name in NAMES do if hung[i] then table.insert(limb, name) end end
			if not case.dead then
				expect.equal(on(f), case.stay, `{case[1]}: on the body`)
				expect.equal(table.concat(limb, " "), case.limb, `{case[1]}: on the piece`)
				-- until the piece is here the drawing of it wears the same
				local drawn = 0
				for _, left in c.world.remains.left do for _, m in left.models do if left.kind == "Piece" then drawn += #named(m) end end end
				expect.equal(drawn, #limb, `{case[1]}: on the drawing in place of the piece`)
			end
			table.insert(notes, `{case[1]}: {pieces} pieces wear {if #limb > 0 then table.concat(limb, ", ") else "nothing"}`)
			parent:Destroy(); S.destroy()
		end
		return table.concat(notes, "; ")
	end)

	t.test("adorn: a piece that is struck again loses what lay there and keeps the rest; cut in two, each half has its own", function()
		local S = session(0, { "Sample" })
		local victim = S.fighters[1]
		strike(S, victim, layer(victim, "Neck", 0.5), 255); run(S, 3) -- it falls: a corpse
		local corpse
		for _, s in S.arena.world.structures do if not corpse or s.grid.count > corpse.grid.count then corpse = s end end
		expect.truthy(corpse.view.model.Parent == S.folder and corpse.grid.count > 1000, "the body lies there")
		local _ = corpse.view.owner
		local parent = Instance.new("Folder")
		local drawn = Adorn.piece(corpse.view.model, dress, parent)
		local before = #parent:GetChildren()
		expect.truthy(before >= 4, `{before} on the corpse`)
		local function cell(o) local x, y, z = dress.whole:coords(o.on[2]); local g = corpse.grid; return g:index(x - g.ox, y - g.oy, z - g.oz) end
		S.arena.world:cut(corpse, { map = { [cell(dress.ornaments[5])] = Vector3.xAxis }, at = {}, order = { cell(dress.ornaments[5]) }, duplicates = 0 }, 20)
		local kept = parent:GetChildren()[1]
		drawn.look()
		expect.equal(#parent:GetChildren(), before - 1, "the back plate is gone"); expect.equal(kept.Parent, parent, "nobody touched the others")
		drawn.look(); expect.equal(#parent:GetChildren(), before - 1)
		drawn.clear(); expect.equal(#parent:GetChildren(), 0)
		S.destroy()
		return `{before} on the corpse, {before - 1} after a crack`
	end)

	t.test("adorn: one that was struck off is held where it comes to rest, fades and is gone", function()
		local S, c = session(0, { "Sample" })
		local long = Adorn.SECONDS
		Adorn.SECONDS = 0.8
		strike(S, S.fighters[1], { dress.ornaments[1].on[1] }, 20)
		S.step()
		Adorn.SECONDS = long
		local part
		for _, d in c.view:GetChildren() do if d.Name == "Ornament" then part = d end end
		expect.equal(part.Anchored, false, "it flies")
		local ends, held, faded, longest = os.clock() + 10, false, false, 0
		part.AssemblyLinearVelocity = Vector3.zero
		while part.Parent and os.clock() < ends do
			local before = os.clock(); task.wait(0.05); longest = math.max(longest, os.clock() - before)
			if part.Parent then held = held or part.Anchored; faded = faded or part.LocalTransparencyModifier > 0.3 end
		end
		expect.equal(part.Parent, nil)
		-- On a busy computer one wait can be longer than all of the fading: then nobody can have seen it.
		if longest < 0.15 then expect.equal(held, true); expect.equal(faded, true) end
		S.destroy()
		return if longest < 0.15 then nil else string.format("a wait of %.2f s: only that it goes was looked at", longest)
	end)

	t.test("adorn: only so many lie about at once, each comes to rest and goes, and a server has none", function()
		local S, c = session(0, { "Sample", "Sample", "Sample" })
		for _, f in S.fighters do
			local cells = {}
			for _, o in dress.ornaments do table.insert(cells, o.on[1]) end
			strike(S, f, cells, 20)
		end
		S.step()
		local loose = 0
		for _, d in c.view:GetChildren() do if d.Name == "Ornament" then loose += 1; expect.equal(d.CanCollide, true); expect.equal(#d:GetChildren(), 0, "nothing holds it") end end
		expect.equal(loose, Adorn.LOOSE)
		expect.equal(#named(S.folder), 0)
		S.destroy()
	end)

	t.test("wire: a skin and a look go both ways, cost two bytes when there is none, and equipping tells the look", function()
		local grid = Kit.get("Player").build(1, 0.3, 100)
		local spawn = { type = "spawn", id = 1, rev = 0, kit = "Player", resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
			supports = {}, missing = {}, alive = true, weapon = "Longsword", hand = "RightArm", time = 10, startTime = 10, safe = false, elite = false,
			motion = { id = 1, pos = Vector3.zero, yaw = 0, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } }
		local plain = Protocol.encode(spawn)
		local back = Protocol.decode(plain)
		expect.equal(back.skin, nil); expect.equal(back.look, nil)
		spawn.skin, spawn.look = "Sample", "SampleSword"
		local bytes = Protocol.encode(spawn)
		back = Protocol.decode(bytes)
		expect.equal(back.skin, "Sample"); expect.equal(back.look, "SampleSword"); expect.equal(back.held, nil)
		local cut = buffer.create(buffer.len(bytes) - 1); buffer.copy(cut, 0, bytes, 0, buffer.len(cut))
		expect.equal(Protocol.decode(cut), nil, "a message that is cut short is none")
		local e = Protocol.decode(Protocol.encode({ type = "equipped", id = 1, stamp = 5, weapon = "Longsword", hand = "LeftArm", look = "SampleSword" }))
		expect.equal(e.look, "SampleSword"); expect.equal(e.hand, "LeftArm")
		-- a change of weapon in a running fight
		local S, c = session(0, { "Sample" })
		local f = S.fighters[1]
		f.loadout[2] = "Katana"; run(S, 1)
		expect.truthy(S.arena:request(f, { kind = "Equip", place = 2 })); S.step()
		local seen = c.world.fighters[f.id]
		expect.equal(seen.weapon:GetAttribute("WeaponId"), "Katana"); expect.equal(seen.weapon:GetAttribute("Look"), nil)
		run(S, 1); expect.truthy(S.arena:request(f, { kind = "Equip", place = 1 })); S.step()
		expect.equal(seen.weapon:GetAttribute("WeaponId"), "Longsword"); expect.equal(seen.weapon:GetAttribute("Look"), "SampleSword")
		S.destroy()
		return `{buffer.len(plain)} bytes plain, {buffer.len(bytes)} dressed`
	end)
end
