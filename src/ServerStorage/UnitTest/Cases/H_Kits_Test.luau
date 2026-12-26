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
	-- cells at most, height in studs with everything that stands up from the head
	local ROSTER = {
		{ name = "Player", budget = 1600, low = 5.8, high = 6.2 },
		{ name = "Raider", budget = 1600, low = 6, high = 6.6 },
		{ name = "Brute", budget = 3200, low = 7, high = 7.8 },
		{ name = "Gladiator", budget = 1600, low = 5.5, high = 6 },
		{ name = "Assassin", budget = 1200, low = 5.3, high = 5.8 },
		{ name = "Sentinel", budget = 2000, low = 6, high = 6.3 },
		{ name = "Executioner", budget = 3200, low = 6.5, high = 7 },
		{ name = "Champion", budget = 2000, low = 6, high = 6.5 },
	}
	local JOINT_REACH = 0.45 -- studs below a shoulder or hip pivot where the limb may still touch the trunk

	local function chain(bone: string): string
		if bone == "Pelvis" or bone == "Torso" then
			return "trunk"
		elseif bone == "Neck" or bone == "Head" then
			return "head"
		end
		local side = if string.sub(bone, 1, 4) == "Left" then "Left" else "Right"
		return side .. if string.find(bone, "Thigh") or string.find(bone, "Shin") or string.find(bone, "Foot") then "Leg" else "Arm"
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
			expect.equal(data.voxel, 0.2)
			expect.equal(#data.bones, #BONES)
			for i, b in BONES do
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
			for _, b in BONES do
				expect.truthy(perBone[b[1]], `{b[1]} carries cells`)
			end
			-- left is -X in the game's space
			expect.truthy(data.bones[5][3] < data.bones[8][3] and data.bones[11][3] < data.bones[14][3], "left limbs on -X")
		end)

		t.test(`kits: {name} is one body whose limbs meet the trunk only at their joints`, function()
			local data, cells, _, pivot = load()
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

			local sections = { LeftArm = 0, RightArm = 0, LeftLeg = 0, RightLeg = 0, head = 0 }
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
					sections[a] += 1
					if a == "head" then
						expect.equal(bone, "Neck", "only the neck meets the trunk")
					else
						local side = if string.sub(a, 1, 4) == "Left" then "Left" else "Right"
						local joint = pivot[side .. if string.find(a, "Arm") then "UpperArm" else "Thigh"]
						local low = math.min(i // sx % sy, n // sx % sy) + 0.5
						expect.truthy(low >= joint.Y - JOINT_REACH / data.voxel - 0.01, `{bone} touches the trunk {joint.Y - low} cells below the joint`)
					end
				end
			end
			for limb, faces in sections do
				expect.truthy(faces >= 6, `{limb} cross-section {faces}`)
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
			for _, hand in { "LeftHand", "RightHand" } do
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
			local grounded = { LeftFoot = false, RightFoot = false }
			for i, bone in cells do
				if i // sx % sy == 0 and grounded[bone] ~= nil then
					grounded[bone] = true
				end
			end
			expect.truthy(grounded.LeftFoot and grounded.RightFoot, "both soles on the ground")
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
