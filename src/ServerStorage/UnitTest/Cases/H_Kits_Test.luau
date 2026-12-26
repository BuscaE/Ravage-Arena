--!native
-- Generated character modules against docs/asset-contract.md. Decodes the data itself, so a loader bug cannot hide
-- a bad module. No Parts, no physics.
return function(t)
	local Kits = game:GetService("ReplicatedStorage").VoxelCore.Kits
	local expect = t.expect

	local BONES = {
		{ "Pelvis", "" }, { "Torso", "Pelvis" }, { "Neck", "Torso" }, { "Head", "Neck" },
		{ "LeftUpperArm", "Torso" }, { "LeftForearm", "LeftUpperArm" }, { "LeftHand", "LeftForearm" },
		{ "RightUpperArm", "Torso" }, { "RightForearm", "RightUpperArm" }, { "RightHand", "RightForearm" },
		{ "LeftThigh", "Pelvis" }, { "LeftShin", "LeftThigh" }, { "LeftFoot", "LeftShin" },
		{ "RightThigh", "Pelvis" }, { "RightShin", "RightThigh" }, { "RightFoot", "RightShin" },
	}
	-- The monsters' skeletons as the contract lists them, written out again: a kit and the game's anatomy could both be wrong.
	local function with(list: { { string } }, more: { { string } }): { { string } }
		return table.move(more, 1, #more, #list + 1, table.clone(list))
	end
	local STALKER = {
		{ "Pelvis", "" }, { "Spine", "Pelvis" }, { "Chest", "Spine" }, { "Neck", "Chest" }, { "Head", "Neck" }, { "Jaw", "Head" },
		{ "Tail1", "Pelvis" }, { "Tail2", "Tail1" }, { "Tail3", "Tail2" },
	}
	for _, leg in { { "FrontLeft", "Chest" }, { "FrontRight", "Chest" }, { "BackLeft", "Pelvis" }, { "BackRight", "Pelvis" } } do
		STALKER = with(STALKER, { { leg[1] .. "Upper", leg[2] }, { leg[1] .. "Lower", leg[1] .. "Upper" }, { leg[1] .. "Paw", leg[1] .. "Lower" } })
	end
	local FISTS = { "LeftHand", "RightHand" }
	-- soles: what stands on the ground. limb, neck: the faces of flesh that must hold them on when all plates have fallen.
	local SKELETONS = {
		Fighter = { bones = BONES, voxel = 0.2, grips = FISTS, soles = { "LeftFoot", "RightFoot" }, limb = 6, neck = 6 },
		Ravager = {
			bones = with(BONES, { { "Jaw", "Head" }, { "LeftFingers", "LeftHand" }, { "RightFingers", "RightHand" } }),
			voxel = 0.4, grips = FISTS, soles = { "LeftFoot", "RightFoot" }, limb = 9, neck = 12,
		},
		Colossus = {
			bones = with(BONES, { { "Core", "Torso" } }), voxel = 0.5, grips = FISTS, soles = { "LeftFoot", "RightFoot" }, limb = 9, neck = 12,
		},
		Stalker = {
			bones = STALKER, voxel = 0.25, grips = { "FrontLeftPaw", "FrontRightPaw", "Jaw" },
			soles = { "FrontLeftPaw", "FrontRightPaw", "BackLeftPaw", "BackRightPaw" }, limb = 9, neck = 12,
		},
	}
	-- cells at most, height in studs with everything that stands up from the head
	local ROSTER: { { name: string, budget: number, low: number, high: number, anatomy: string? } } = {
		{ name = "Player", budget = 1600, low = 5.8, high = 6.2 },
		{ name = "Raider", budget = 1600, low = 6, high = 6.6 },
		{ name = "Brute", budget = 3200, low = 7, high = 7.8 },
		{ name = "Gladiator", budget = 1600, low = 5.5, high = 6 },
		{ name = "Assassin", budget = 1200, low = 5.3, high = 5.8 },
		{ name = "Sentinel", budget = 2000, low = 6, high = 6.3 },
		{ name = "Executioner", budget = 3200, low = 6.5, high = 7 },
		{ name = "Champion", budget = 2000, low = 6, high = 6.5 },
		{ name = "Ravager", budget = 2600, low = 10, high = 12, anatomy = "Ravager" },
		{ name = "Stalker", budget = 2600, low = 4, high = 5, anatomy = "Stalker" },
		{ name = "Colossus", budget = 3200, low = 14, high = 17, anatomy = "Colossus" },
	}
	local JOINT_REACH = 2.25 -- cells below a shoulder or hip pivot where the limb may still touch the trunk
	local TRUNK = { Pelvis = true, Torso = true, Core = true, Spine = true, Chest = true }
	local HEAD = { Neck = true, Head = true, Jaw = true }

	local function chain(bone: string): string
		if TRUNK[bone] then
			return "trunk"
		elseif HEAD[bone] then
			return "head"
		elseif string.find(bone, "Tail") then
			return "tail"
		end
		local side = string.match(bone, "^%a-Left") or string.match(bone, "^%a-Right") :: string
		return side .. if string.find(bone, "Arm") or string.find(bone, "arm") or string.find(bone, "Hand") or string.find(bone, "Fingers") then "Arm" else "Leg"
	end

	-- cells[i] = bone name, i = x + sx*(y + sy*z); only occupied cells are present.
	local function decode(data)
		local sx, sy, sz = data.size[1], data.size[2], data.size[3]
		local cells, paints, at = {}, {}, 0
		local rest = string.gsub(data.cells, "(%d+) (%d+) (%d+)", function(c, b, p)
			local count, bone, paint = tonumber(c) :: number, tonumber(b) :: number, tonumber(p) :: number
			assert((bone == 0) == (paint == 0) and bone <= #data.bones and paint <= #data.palette, "bad run")
			if bone > 0 then
				for i = at, at + count - 1 do
					cells[i], paints[i] = data.bones[bone][1], paint
				end
			end
			at += count
			return ""
		end)
		assert(string.match(rest, "^%s*$"), "stray text in cells")
		assert(at == sx * sy * sz, `{at} cells for a {sx}x{sy}x{sz} grid`)
		return cells, paints
	end

	local function neighbours(data, i: number): { number }
		local sx, sy, sz = data.size[1], data.size[2], data.size[3]
		local x, y, z = i % sx, i // sx % sy, i // (sx * sy)
		local out = {}
		if x > 0 then table.insert(out, i - 1) end
		if x < sx - 1 then table.insert(out, i + 1) end
		if y > 0 then table.insert(out, i - sx) end
		if y < sy - 1 then table.insert(out, i + sx) end
		if z > 0 then table.insert(out, i - sx * sy) end
		if z < sz - 1 then table.insert(out, i + sx * sy) end
		return out
	end

	for _, entry in ROSTER do
		local name, budget = entry.name, entry.budget
		local skeleton = SKELETONS[entry.anatomy or "Fighter"]
		local function load()
			local data = require(Kits:FindFirstChild(name))
			local cells, paints = decode(data)
			local pivot = {}
			for _, b in data.bones do
				pivot[b[1]] = Vector3.new(b[3], b[4], b[5])
			end
			return data, cells, paints, pivot
		end

		t.test(`kits: {name} has the runtime skeleton, a valid palette and fits its budget`, function()
			local data, cells = load()
			expect.equal(data.name, name)
			expect.equal(data.anatomy, entry.anatomy)
			expect.equal(data.voxel, skeleton.voxel)
			expect.equal(#data.bones, #skeleton.bones)
			for i, b in skeleton.bones do
				expect.equal(data.bones[i][1], b[1])
				expect.equal(data.bones[i][2], b[2])
				local p = Vector3.new(data.bones[i][3], data.bones[i][4], data.bones[i][5])
				expect.truthy(p.X >= 0 and p.Y >= 0 and p.Z >= 0 and p.X <= data.size[1] and p.Y <= data.size[2] and p.Z <= data.size[3], `{b[1]} pivot inside the grid`)
			end
			expect.truthy(#data.palette <= 100, "palette size")
			for _, p in data.palette do
				for k = 1, 3 do
					expect.truthy(p[k] >= 0 and p[k] <= 255, "colour range")
				end
				expect.truthy((Enum.Material :: any)[p[4]], `material {p[4]}`)
				expect.truthy(p[5] == nil or (p[5] % 1 == 0 and p[5] >= 1 and p[5] <= 255), `toughness {p[5]}`)
				expect.truthy(p[6] == nil or (p[5] and string.match(p[6], "^%w+$")), `plate {p[6]}`)
			end
			expect.truthy(data.palette[data.flesh], "flesh is a palette entry")
			local total, perBone = 0, {}
			for _, bone in cells do
				total += 1
				perBone[bone] = (perBone[bone] or 0) + 1
			end
			expect.truthy(total <= budget, `{total} cells, budget {budget}`)
			local tall = data.size[2] * data.voxel
			expect.truthy(tall >= entry.low and tall <= entry.high, `{tall} studs tall`)
			for _, b in skeleton.bones do
				expect.truthy(perBone[b[1]], `{b[1]} carries cells`)
			end
			-- left is -X in the game's space
			local at = {}
			for _, b in data.bones do
				at[b[1]] = b[3]
			end
			for bone, x in at do
				if string.find(bone, "Left") then
					expect.truthy(x < at[(string.gsub(bone, "Left", "Right"))], `{bone} on -X`)
				end
			end
		end)

		t.test(`kits: {name} is one body whose limbs meet the trunk only at their joints`, function()
			local data, cells, paints, pivot = load()
			local seed = next(cells) :: number
			local seen, stack, reached = { [seed] = true }, { seed }, 0
			while #stack > 0 do
				local i = table.remove(stack) :: number
				reached += 1
				for _, n in neighbours(data, i) do
					if cells[n] and not seen[n] then
						seen[n] = true
						table.insert(stack, n)
					end
				end
			end
			local total = 0
			for _ in cells do
				total += 1
			end
			expect.equal(reached, total, "one 6-connected component")

			local sections, root = {}, {}
			for _, b in skeleton.bones do
				local limb = chain(b[1])
				if limb ~= "trunk" then
					sections[limb] = 0
					root[limb] = root[limb] or b[1]
				end
			end
			local sx, sy = data.size[1], data.size[2]
			for i, bone in cells do
				local a = chain(bone)
				for _, n in neighbours(data, i) do
					local other = cells[n]
					local b = other and chain(other)
					if not b or a == b or b ~= "trunk" then
						-- limb against limb or head is never allowed; trunk pairs are judged from the limb's side
						expect.truthy(not b or a == b or a == "trunk", `{bone} touches {other}`)
						continue
					end
					if not data.palette[paints[i]][6] and not data.palette[paints[n]][6] then
						sections[a] += 1 -- plates hold nothing on
					end
					if a == "head" or a == "tail" then
						expect.equal(bone, root[a], `only the {root[a]} meets the trunk`)
					else
						local low = math.min(i // sx % sy, n // sx % sy) + 0.5
						expect.truthy(low >= pivot[root[a]].Y - JOINT_REACH - 0.01, `{bone} touches the trunk {pivot[root[a]].Y - low} cells below the joint`)
					end
				end
			end
			for limb, faces in sections do
				expect.truthy(faces >= if limb == "head" then skeleton.neck else skeleton.limb, `{limb} cross-section {faces}`)
			end
		end)

		-- A plate falls off as one piece and takes nothing with it.
		t.test(`kits: {name}: every plate is one patch on one bone with a whole body under it`, function()
			local data, cells, paints = load()
			local function pieces(keep: (number) -> boolean): number
				local seen, count = {}, 0
				for start in cells do
					if keep(start) and not seen[start] then
						count += 1
						seen[start] = true
						local stack = { start }
						while #stack > 0 do
							for _, n in neighbours(data, table.remove(stack) :: number) do
								if cells[n] and not seen[n] and keep(n) then
									seen[n] = true
									table.insert(stack, n)
								end
							end
						end
					end
				end
				return count
			end
			local bones = {}
			for i, bone in cells do
				local plate = data.palette[paints[i]][6]
				if plate then
					-- the shin plate reaches down over the instep, whose cells go with the foot
					bone = if bone == string.gsub(plate, "Shin$", "Foot") then plate else bone
					expect.equal(bones[plate] or bone, bone, `{plate} on two bones`)
					bones[plate] = bone
				end
			end
			for plate in bones do
				expect.equal(pieces(function(i) return data.palette[paints[i]][6] == plate end), 1, `{plate}: patches`)
				expect.equal(pieces(function(i) return data.palette[paints[i]][6] ~= plate end), 1, `body without {plate}`)
			end
		end)

		t.test(`kits: {name} has its grips in its fists and stands on the ground`, function()
			local data, cells = load()
			local sx, sy = data.size[1], data.size[2]
			for _, hand in skeleton.grips do
				local grip = data.grips[hand]
				local nearest = math.huge
				for i, bone in cells do
					if bone == hand then
						local c = Vector3.new(i % sx + 0.5, i // sx % sy + 0.5, i // (sx * sy) + 0.5)
						nearest = math.min(nearest, (c - Vector3.new(grip[1], grip[2], grip[3])).Magnitude)
					end
				end
				expect.truthy(nearest <= 1.5, `{hand} grip is {nearest} cells from the hand`)
			end
			local grounded = {}
			for i, bone in cells do
				if i // sx % sy == 0 then
					grounded[bone] = true
				end
			end
			for _, sole in skeleton.soles do
				expect.truthy(grounded[sole], `{sole} on the ground`)
				grounded[sole] = nil
			end
			expect.equal(next(grounded), nil, "nothing else on the ground")
		end)
	end

	t.test("kits: the brute is the big one, and every cut shows the same ember", function()
		local brute, raider, player = require(Kits.Brute), require(Kits.Raider), require(Kits.Player)
		expect.truthy(brute.size[1] > raider.size[1] and brute.size[1] > player.size[1], "wider")
		for _, entry in ROSTER do
			local kit = require(Kits:FindFirstChild(entry.name))
			local flesh = kit.palette[kit.flesh]
			expect.equal(`{flesh[1]} {flesh[2]} {flesh[3]} {flesh[4]}`, "255 92 36 Neon")
		end
	end)
end
