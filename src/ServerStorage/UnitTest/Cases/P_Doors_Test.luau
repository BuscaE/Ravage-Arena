--!strict
-- A leaf that slides into the wall is not seen again until it comes back: not beside its frame, not in the recess of the door next to it, not
-- behind a window. Looked for with rays, from eyes in the arena to points on every moving part, over the whole way and in the place where the
-- door really stands, because what is wrong half way is right again at the end.
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local VoxelNet = game:GetService("ReplicatedStorage").VoxelNet
	local GateMotion, HazardMotion = require(VoxelNet.GateMotion), require(VoxelNet.HazardMotion)
	local ArenaPiece, ArenaPlace, Configure = require(Lab.ArenaPiece), require(Lab.ArenaPlace), require(Lab.Arenas.Configure)
	local expect = t.expect

	local ARENAS = { "Colosseum", "Underground", "Nexus", "Wasteland" }
	local NEAR = 40 -- studs round a door in which things count that can hide something
	local SKIN = 0.02 -- a face that lies in the face of the wall flickers there, so it counts as seen
	local STEPS, GRID = 8, 2 -- pictures of the way, studs between two points
	local ACROSS, HIGH, BACK = { -36, -20, -10, 0, 10, 20, 36 }, { 3, 10, 16 }, { -4, -14, -34 }

	-- A box in the frame of a door, in plain numbers, because millions of rays are reckoned: middle, three axes, three half sizes.
	-- A cylinder is a box too, but one that lies wholly inside it.
	type Box = { number }
	local function boxed(p: any, cf: CFrame): Box
		local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
		local round = if p:IsA("Part") and p.Shape == Enum.PartType.Cylinder then math.sqrt(0.5) else 1
		return { x, y, z, a, d, g, b, e, h, c, f, i, p.Size.X / 2, p.Size.Y / 2 * round, p.Size.Z / 2 * round }
	end
	local function inside(boxes: { Box }, x: number, y: number, z: number): boolean
		for _, b in boxes do
			local dx, dy, dz = x - b[1], y - b[2], z - b[3]
			if math.abs(dx * b[4] + dy * b[5] + dz * b[6]) < b[13] - SKIN and math.abs(dx * b[7] + dy * b[8] + dz * b[9]) < b[14] - SKIN
				and math.abs(dx * b[10] + dy * b[11] + dz * b[12]) < b[15] - SKIN then
				return true
			end
		end
		return false
	end
	-- Whether the way from an eye along e meets the box before the share `far` of it.
	local function meets(b: Box, eye: { number }, ex: number, ey: number, ez: number, far: number): boolean
		local dx, dy, dz = eye[1] - b[1], eye[2] - b[2], eye[3] - b[3]
		local enter, leave = 0, far
		for k = 0, 2 do
			local i = 4 + 3 * k
			local o, d, h = dx * b[i] + dy * b[i + 1] + dz * b[i + 2], ex * b[i] + ey * b[i + 1] + ez * b[i + 2], b[13 + k]
			if math.abs(d) < 1e-9 then
				if math.abs(o) > h then return false end
				continue
			end
			local one, two = (-h - o) / d, (h - o) / d
			enter, leave = math.max(enter, math.min(one, two)), math.min(leave, math.max(one, two))
			if enter > leave then return false end
		end
		return true
	end

	local function moveOf(p: Instance): any
		local g = p.Parent :: Instance
		if g:IsA("Model") and (g:GetAttribute("by") or g:GetAttribute("turn")) then
			return { by = g:GetAttribute("by"), about = g:GetAttribute("about"), axis = g:GetAttribute("axis"), turn = g:GetAttribute("turn") }
		end
		return if g.Name == "Grille" then { by = Vector3.yAxis * GateMotion.LIFT, bars = true } else nil
	end

	type Built = { place: any, folder: Folder, still: { any }, definition: any }
	local function build(name: string, layout: number): Built
		local d = require((Lab.Arenas :: any)[name]) :: any
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local place = ArenaPlace.build(Configure.pick(d, 1, {}, { danger = 1, entrances = 4, largest = 3, layout = d.layouts[layout].name } :: any), CFrame.identity, folder, { light = false })
		local still = {}
		for _, p in folder:GetDescendants() do -- without any leaf, so that all doors may stand open at once
			if p:IsA("BasePart") and p.Transparency == 0 and p.Size.X > 0.05 and not p:IsA("WedgePart") and not moveOf(p) then table.insert(still, p) end
		end
		return { place = place, folder = folder, still = still, definition = d }
	end

	-- Parts of the door e that are seen where they should not be, one line for each; second: how many points were looked at.
	local function faults(built: Built, e: any, other: ((any) -> any)?): ({ string }, number)
		local back, boxes, eyes, out, looked = e.at:Inverse(), {}, {}, {}, 0
		for _, p in built.still do
			local cf, s = back * p.CFrame, p.Size / 2
			local r, u, l, at = cf.RightVector * s.X, cf.UpVector * s.Y, cf.LookVector * s.Z, cf.Position
			if math.max(
				math.abs(at.X) - math.abs(r.X) - math.abs(u.X) - math.abs(l.X), math.abs(at.Y) - math.abs(r.Y) - math.abs(u.Y) - math.abs(l.Y),
				math.abs(at.Z) - math.abs(r.Z) - math.abs(u.Z) - math.abs(l.Z)
			) < NEAR then
				table.insert(boxes, boxed(p, cf))
			end
		end
		for _, x in ACROSS do
			for _, y in HIGH do
				for _, z in BACK do
					if built.place:within(e.at * Vector3.new(x, 0, z)) and not inside(boxes, x, y, z) then table.insert(eyes, { x, y, z }) end
				end
			end
		end
		expect.truthy(#eyes >= 20, `{e.id}: {#eyes} eyes`)
		local before: { Box } = {} -- what hid the last point from an eye most likely hides the next one too
		local function seen(x: number, y: number, z: number, bars: boolean): { number }?
			if math.abs(x) <= e.width / 2 and y >= -0.02 and y <= e.height or bars and y > e.height + 3 then
				return nil -- it stands in the opening itself. And bars that are drawn up look out over their gate, that is meant
			end
			if inside(boxes, x, y, z) then return nil end
			for i, eye in eyes do
				local ex, ey, ez = x - eye[1], y - eye[2], z - eye[3]
				local face = -eye[3] / ez -- there the ray goes through the face of the wall
				if z > 0 and math.abs(eye[1] + ex * face) <= e.width / 2 and eye[2] + ey * face >= 0 and eye[2] + ey * face <= e.height then continue end
				local far, hidden = 1 - SKIN / math.sqrt(ex * ex + ey * ey + ez * ez), false
				if before[i] and meets(before[i], eye, ex, ey, ez, far) then continue end
				for _, b in boxes do
					if meets(b, eye, ex, ey, ez, far) then
						before[i], hidden = b, true
						break
					end
				end
				if not hidden then return eye end
			end
			return nil
		end
		for _, p in ArenaPiece.build(e.piece, CFrame.identity):GetDescendants() do
			local move = if p:IsA("BasePart") then moveOf(p) else nil
			if not move then continue end
			move = if other then other(move) else move
			local size = (p :: BasePart).Size
			local nx, ny, nz = math.ceil(size.X / GRID), math.ceil(size.Y / GRID), math.ceil(size.Z / GRID)
			for step = 0, STEPS do
				local cf, wrong, first = HazardMotion.moved(move, step / STEPS) * (p :: BasePart).CFrame, 0, ""
				for ix = 0, nx do
					for iy = 0, ny do
						for iz = 0, nz do
							local at = cf * Vector3.new(size.X * (ix / nx - 0.5), size.Y * (iy / ny - 0.5), size.Z * (iz / nz - 0.5))
							looked += 1
							local eye = seen(at.X, at.Y, at.Z, move.bars)
							if eye then
								wrong += 1
								first = if first == "" then string.format("%.1f %.1f %.1f from %d %d %d", at.X, at.Y, at.Z, eye[1], eye[2], eye[3]) else first
							end
						end
					end
				end
				if wrong > 0 then
					table.insert(out, `{e.id} {e.piece}.{p.Name}, {math.round(step / STEPS * 100)} % open: {wrong} points seen, one at {first}`)
				end
			end
		end
		return out, looked
	end

	for _, name in ARENAS do
		t.test(`doors: nothing of a leaf comes out of the walls of {name} while it opens`, function()
			local built = build(name, 1)
			local all, points = {}, 0
			for _, e in built.definition.entrances do
				local out, looked = faults(built, e)
				table.move(out, 1, #out, #all + 1, all)
				points += looked
			end
			built.folder:Destroy()
			expect.equal(#all, 0, table.concat(all, "; ", 1, math.min(#all, 4)))
			return `{#built.definition.entrances} doors, {points} points`
		end)
	end

	t.test("doors: as soon as bodies pass, nothing stands in the middle of the opening any more", function()
		local done, told = {}, {}
		for _, name in ARENAS do
			for _, e in (require((Lab.Arenas :: any)[name]) :: any).entrances do
				if done[e.piece] then continue end
				done[e.piece] = true
				local wide = if e.kind == "Gate" then 11 else 3.5 -- two side by side, or one alone
				local least = 0 -- how far something still reaches into the way
				for _, p in ArenaPiece.build(e.piece, CFrame.identity):GetDescendants() do
					local move = if p:IsA("BasePart") then moveOf(p) else nil
					if not move then continue end
					local bars = (p.Parent :: Instance).Name == "Grille"
					local share = if bars then GateMotion.height(true, GateMotion.PASS) / GateMotion.LIFT else GateMotion.leaf(true, GateMotion.PASS)
					local cf, s = HazardMotion.moved(move, share) * (p :: BasePart).CFrame, (p :: BasePart).Size / 2
					local x = math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z
					local y = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
					local across, along = wide / 2 - (math.abs(cf.Position.X) - x), math.min(cf.Position.Y + y, 7 - (cf.Position.Y - y))
					least = math.max(least, math.min(across, along))
				end
				expect.truthy(least <= 0.1, `{e.piece}: something stands {least} in the way after {GateMotion.PASS} s`)
				table.insert(told, e.piece)
			end
		end
		return table.concat(told, " ")
	end)

	t.test("doors: a leaf that goes into the recess of the next door is found", function()
		local built = build("Nexus", 1)
		local gate
		for _, e in built.definition.entrances do gate = if e.id == "South" then e else gate end
		local out = faults(built, gate, function() return { by = Vector3.new(12, 0, 0) } end)
		built.folder:Destroy()
		expect.truthy(#out > 0, "the search is blind")
		return `{#out} faults, as there should be`
	end)
end
