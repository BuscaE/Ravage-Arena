-- Stand-ins for the three monsters, built from boxes to the bone lists, sizes and plates of docs/asset-contract.md. For tests,
-- measurements and work on behaviour before the real models exist: Kit.load(Monsters.Ravager()). Not a case itself.
local Monsters = {}

-- Boxes { bone, x0, y0, z0, x1, y1, z1, paint? } in cells, upper bounds exclusive; later ones replace earlier ones.
local function build(name: string, voxel: number, size: { number }, bones, grips, palette, boxes)
	local index = {}
	for i, b in bones do index[b[1]] = i end
	local sx, sy, sz = size[1], size[2], size[3]
	local cells = table.create(sx * sy * sz, "0 0")
	for _, b in boxes do
		local value = `{assert(index[b[1]], b[1])} {b[8] or 1}`
		for z = b[4], b[7] - 1 do for y = b[3], b[6] - 1 do for x = b[2], b[5] - 1 do
			assert(x >= 0 and y >= 0 and z >= 0 and x < sx and y < sy and z < sz, `{b[1]} leaves the grid`)
			cells[x + sx * (y + sy * z) + 1] = value
		end end end
	end
	local runs, last, n = {}, nil, 0
	for i = 1, #cells + 1 do
		if cells[i] ~= last then
			if last then table.insert(runs, `{n} {last}`) end
			last, n = cells[i], 0
		end
		n += 1
	end
	return {
		name = name, anatomy = name, voxel = voxel, size = size, bones = bones, grips = grips, palette = palette, flesh = 2,
		cells = table.concat(runs, " "),
	}
end

local function mirrored(boxes, sx: number)
	local out = {}
	for _, b in boxes do
		table.insert(out, b)
		if string.find(b[1], "Left") then
			table.insert(out, { (string.gsub(b[1], "Left", "Right")), sx - b[5], b[3], b[4], sx - b[2], b[6], b[7], if b[8] then b[8] + (b.right or 0) else nil })
		end
	end
	return out
end

local FLESH = { { 96, 78, 70, "SmoothPlastic" }, { 255, 92, 36, "Neon" } }

function Monsters.Ravager()
	local sx = 23
	return build("Ravager", 0.4, { sx, 28, 12 }, {
		{ "Pelvis", "", 11.5, 10, 6 }, { "Torso", "Pelvis", 11.5, 12, 6 }, { "Neck", "Torso", 11.5, 22, 5 }, { "Head", "Neck", 11.5, 23, 5 },
		{ "LeftUpperArm", "Torso", 3, 21, 5 }, { "LeftForearm", "LeftUpperArm", 3, 14, 5 }, { "LeftHand", "LeftForearm", 3, 8, 5 },
		{ "RightUpperArm", "Torso", 20, 21, 5 }, { "RightForearm", "RightUpperArm", 20, 14, 5 }, { "RightHand", "RightForearm", 20, 8, 5 },
		{ "LeftThigh", "Pelvis", 9, 9, 6 }, { "LeftShin", "LeftThigh", 9, 5, 6 }, { "LeftFoot", "LeftShin", 9, 2, 6 },
		{ "RightThigh", "Pelvis", 14, 9, 6 }, { "RightShin", "RightThigh", 14, 5, 6 }, { "RightFoot", "RightShin", 14, 2, 6 },
		{ "Jaw", "Head", 11.5, 24, 4 }, { "LeftFingers", "LeftHand", 3, 5, 5 }, { "RightFingers", "RightHand", 20, 5, 5 },
	}, { LeftHand = { 3, 5.5, 5 }, RightHand = { 20, 5.5, 5 } }, FLESH, mirrored({
		{ "Pelvis", 7, 9, 3, 16, 12, 9 }, { "Torso", 6, 12, 2, 17, 22, 9 }, { "Neck", 9, 22, 2, 14, 23, 7 },
		{ "Head", 9, 23, 0, 14, 28, 6 }, { "Jaw", 9, 23, 0, 14, 24, 3 },
		{ "LeftUpperArm", 1, 14, 3, 5, 22, 7 }, { "LeftUpperArm", 5, 19, 3, 6, 22, 7 }, { "LeftForearm", 1, 8, 3, 5, 14, 7 },
		{ "LeftHand", 1, 5, 3, 5, 8, 7 }, { "LeftFingers", 1, 3, 3, 5, 5, 7 },
		{ "LeftThigh", 7, 5, 4, 11, 9, 8 }, { "LeftShin", 7, 2, 4, 11, 5, 8 }, { "LeftFoot", 7, 0, 2, 11, 2, 8 },
	}, sx))
end

function Monsters.Colossus()
	local sx = 26
	local palette = table.clone(FLESH)
	-- left and right plates look alike and are two paints
	for _, plate in { "Chest", "Back", "LeftShoulder", "RightShoulder", "LeftThigh", "RightThigh", "LeftShin", "RightShin" } do
		table.insert(palette, { 88, 92, 104, "Slate", 255, plate })
	end
	return build("Colossus", 0.5, { sx, 32, 11 }, {
		{ "Pelvis", "", 13, 12, 6 }, { "Torso", "Pelvis", 13, 14, 6 }, { "Neck", "Torso", 13, 26, 5 }, { "Head", "Neck", 13, 27, 5 },
		{ "LeftUpperArm", "Torso", 3, 25, 5 }, { "LeftForearm", "LeftUpperArm", 3, 18, 5 }, { "LeftHand", "LeftForearm", 3, 11, 5 },
		{ "RightUpperArm", "Torso", 23, 25, 5 }, { "RightForearm", "RightUpperArm", 23, 18, 5 }, { "RightHand", "RightForearm", 23, 11, 5 },
		{ "LeftThigh", "Pelvis", 9, 11, 6 }, { "LeftShin", "LeftThigh", 9, 6, 6 }, { "LeftFoot", "LeftShin", 9, 3, 6 },
		{ "RightThigh", "Pelvis", 17, 11, 6 }, { "RightShin", "RightThigh", 17, 6, 6 }, { "RightFoot", "RightShin", 17, 3, 6 },
		{ "Core", "Torso", 13, 20.5, 3.5 },
	}, { LeftHand = { 3, 9.5, 5 }, RightHand = { 23, 9.5, 5 } }, palette, mirrored({
		{ "Pelvis", 7, 11, 3, 19, 14, 9 }, { "Torso", 6, 14, 2, 20, 26, 9 }, { "Core", 11, 19, 2, 15, 22, 5, 2 },
		{ "Neck", 11, 26, 3, 15, 27, 7 }, { "Head", 10, 27, 2, 16, 32, 8 },
		{ "LeftUpperArm", 1, 18, 3, 5, 26, 7 }, { "LeftUpperArm", 5, 23, 3, 6, 26, 7 }, { "LeftForearm", 1, 11, 3, 5, 18, 7 }, { "LeftHand", 1, 8, 3, 5, 11, 7 },
		{ "LeftThigh", 7, 6, 3, 11, 11, 8 }, { "LeftShin", 7, 3, 3, 11, 6, 8 }, { "LeftFoot", 7, 0, 1, 11, 2, 9 }, { "LeftFoot", 7, 2, 3, 11, 3, 8 },
		{ "Torso", 8, 16, 1, 18, 25, 2, 3 }, { "Torso", 8, 16, 9, 18, 25, 10, 4 },
		{ "LeftUpperArm", 0, 21, 3, 1, 26, 7, 5, right = 1 }, { "LeftUpperArm", 1, 26, 3, 5, 27, 7, 5, right = 1 },
		{ "LeftUpperArm", 0, 26, 3, 1, 27, 7, 5, right = 1 },
		-- around the front and both sides without a gap at knee or ankle; the back of the leg lies open
		{ "LeftFoot", 6, 2, 2, 12, 3, 3, 9, right = 1 }, { "LeftFoot", 6, 2, 3, 7, 3, 7, 9, right = 1 }, { "LeftFoot", 11, 2, 3, 12, 3, 7, 9, right = 1 },
		{ "LeftThigh", 6, 6, 2, 12, 11, 3, 7, right = 1 }, { "LeftThigh", 6, 6, 3, 7, 11, 7, 7, right = 1 }, { "LeftThigh", 11, 6, 3, 12, 11, 7, 7, right = 1 },
		{ "LeftShin", 6, 3, 2, 12, 6, 3, 9, right = 1 }, { "LeftShin", 6, 3, 3, 7, 6, 7, 9, right = 1 }, { "LeftShin", 11, 3, 3, 12, 6, 7, 9, right = 1 },
	}, sx))
end

function Monsters.Stalker()
	local sx = 11
	local bones = {
		{ "Pelvis", "", 5.5, 13, 21 }, { "Spine", "Pelvis", 5.5, 13, 18 }, { "Chest", "Spine", 5.5, 13, 14 },
		{ "Neck", "Chest", 5.5, 14, 8 }, { "Head", "Neck", 5.5, 15, 6 }, { "Jaw", "Head", 5.5, 13, 4 },
		{ "Tail1", "Pelvis", 5.5, 15, 23 }, { "Tail2", "Tail1", 5.5, 15, 27 }, { "Tail3", "Tail2", 5.5, 15, 31 },
	}
	for _, leg in { { "FrontLeft", "Chest", 2.5, 11 }, { "FrontRight", "Chest", 8.5, 11 }, { "BackLeft", "Pelvis", 2.5, 21 }, { "BackRight", "Pelvis", 8.5, 21 } } do
		table.insert(bones, { leg[1] .. "Upper", leg[2], leg[3], 10, leg[4] })
		table.insert(bones, { leg[1] .. "Lower", leg[1] .. "Upper", leg[3], 6, leg[4] })
		table.insert(bones, { leg[1] .. "Paw", leg[1] .. "Lower", leg[3], 2, leg[4] })
	end
	return build("Stalker", 0.25, { sx, 18, 34 }, bones,
		{ FrontLeftPaw = { 2.5, 0.5, 8 }, FrontRightPaw = { 8.5, 0.5, 8 }, Jaw = { 5.5, 13, 0.5 } }, FLESH, mirrored({
		{ "Chest", 1, 10, 8, 10, 17, 14 }, { "Spine", 1, 10, 14, 10, 17, 18 }, { "Pelvis", 1, 10, 18, 10, 17, 23 },
		{ "Neck", 3, 12, 6, 8, 17, 8 }, { "Head", 3, 13, 0, 8, 18, 6 }, { "Jaw", 3, 12, 0, 8, 13, 4 },
		{ "Tail1", 4, 14, 23, 7, 16, 27 }, { "Tail2", 4, 14, 27, 7, 16, 31 }, { "Tail3", 4, 14, 31, 7, 16, 34 },
		{ "FrontLeftUpper", 1, 6, 9, 4, 10, 13 }, { "FrontLeftLower", 1, 2, 9, 4, 6, 13 }, { "FrontLeftPaw", 1, 0, 8, 4, 2, 13 },
		{ "BackLeftUpper", 1, 6, 19, 4, 10, 23 }, { "BackLeftLower", 1, 2, 19, 4, 6, 23 }, { "BackLeftPaw", 1, 0, 18, 4, 2, 23 },
	}, sx))
end

return Monsters
