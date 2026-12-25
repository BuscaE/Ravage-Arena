--!strict
-- Humanoid kit: the Mannequin's voxels plus a skeleton and a procedural animation. Everything specific to human
-- anatomy lives here; Character, Rig and World only see the kit interface (build / animate / grip).
-- Faces -Z, right is +X. A positive X rotation swings a hanging limb forward.

local VoxelGrid = require(script.Parent.VoxelGrid)
local Mannequin = require(script.Parent.Mannequin)
local Rig = require(script.Parent.Rig)
local Attack = require(script.Parent.Attack)

-- Everything the pose depends on. All fields interpolate linearly, so a pose exists for every instant of a step.
export type State = {
	frame: CFrame, -- ground position and facing
	time: number, phase: number, -- idle clock, gait phase (radians)
	walk: number, -- 0 idle .. 1 full stride
	attackT: number, -- seconds into the attack; Attack total duration = not attacking
	swing: string, armed: boolean,
}

-- name, parent, pivot in cells at resolution 1
local BONES = {
	{ "Pelvis", "", Vector3.new(5.5, 6, 1.5) },
	{ "Torso", "Pelvis", Vector3.new(5.5, 8, 1.5) },
	{ "Neck", "Torso", Vector3.new(5.5, 13, 1.5) },
	{ "Head", "Neck", Vector3.new(5.5, 14, 1.5) },
	{ "LeftUpperArm", "Torso", Vector3.new(2.5, 12, 1.5) },
	{ "LeftForearm", "LeftUpperArm", Vector3.new(1, 9, 1.5) },
	{ "RightUpperArm", "Torso", Vector3.new(8.5, 12, 1.5) },
	{ "RightForearm", "RightUpperArm", Vector3.new(10, 9, 1.5) },
	{ "LeftThigh", "Pelvis", Vector3.new(4, 6, 1.5) },
	{ "LeftShin", "LeftThigh", Vector3.new(4, 3, 1.5) },
	{ "RightThigh", "Pelvis", Vector3.new(7, 6, 1.5) },
	{ "RightShin", "RightThigh", Vector3.new(7, 3, 1.5) },
} :: { { any } }
local B: { [string]: number } = {}
for i, b in BONES do
	B[b[1]] = i
end

-- Which bone moves which voxels: min inclusive, max exclusive, cells at resolution 1. This is animation data only.
local INFLUENCE = {
	{ 3, 6, 8, 8, B.Pelvis }, { 3, 8, 8, 13, B.Torso }, { 4, 13, 7, 14, B.Neck }, { 3, 14, 8, 18, B.Head },
	{ 0, 9, 3, 13, B.LeftUpperArm }, { 0, 6, 2, 9, B.LeftForearm },
	{ 8, 9, 11, 13, B.RightUpperArm }, { 9, 6, 11, 9, B.RightForearm },
	{ 3, 3, 5, 6, B.LeftThigh }, { 3, 0, 5, 3, B.LeftShin },
	{ 6, 3, 8, 6, B.RightThigh }, { 6, 0, 8, 3, B.RightShin },
}

local Humanoid = {}
Humanoid.Bone = B
Humanoid.STRIDE = 4 * 1.8 * math.sin(0.55) -- studs per gait cycle: four times leg length x sin(swing), so feet do not skate
Humanoid.CORE_REGION = VoxelGrid.Region.Torso
-- The sword is held by these cells (resolution 1). Too few left = the weapon is dropped.
Humanoid.HAND = { bone = B.RightForearm, min = Vector3.new(9, 6, 0), max = Vector3.new(11, 8, 3) }

function Humanoid.build(resolution: number, baseVoxelSize: number, durability: number): (VoxelGrid.VoxelGrid, Rig.Rig)
	local grid = Mannequin.build(resolution, baseVoxelSize, durability)
	local bones = {}
	for i, b in BONES do
		bones[i] = { name = b[1], parent = B[b[2]] or 0, pivot = b[3] * baseVoxelSize }
	end
	local supports = {}
	for _, f in { { B.LeftShin, 4 }, { B.RightShin, 7 } } do
		for _, z in { 0, 3 } do
			table.insert(supports, { bone = f[1], point = Vector3.new(f[2], 0, z) * baseVoxelSize })
		end
	end
	local rig = Rig.new(bones, supports)
	Rig.bind(rig, grid, function(x, y, _z)
		local cx, cy = x // resolution, y // resolution
		for _, box in INFLUENCE do
			if cx >= box[1] and cy >= box[2] and cx < box[3] and cy < box[4] then
				return box[5]
			end
		end
		return 0
	end)
	return grid, rig
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function X(a: number): CFrame return CFrame.Angles(a, 0, 0) end
local function Y(a: number): CFrame return CFrame.Angles(0, a, 0) end

-- Attack pose weight and progress. Weight is 0 at both ends, so attacks blend out of and back into locomotion.
local function attackBlend(t: number): (number, number)
	local active, recovery = Attack.STARTUP, Attack.STARTUP + Attack.ACTIVE
	if t < active then
		return smooth(t / Attack.STARTUP), 0
	elseif t < recovery then
		return 1, (t - active) / Attack.ACTIVE
	end
	return 1 - smooth((t - recovery) / Attack.RECOVERY), 1
end

function Humanoid.animate(s: State): Rig.Poses
	local w, sin, cos = s.walk, math.sin(s.phase), math.cos(s.phase)
	local breathe = 0.03 * math.sin(s.time * 1.8)
	local rightArm = X(if s.armed then -0.15 + 0.15 * w * sin + breathe else 0.5 * w * sin + breathe)
	local rightElbow = X(if s.armed then 1.7 else 0.12 + 0.4 * w)
	local twist, lean = -0.1 * w * sin, -0.08 * w

	local k, u = attackBlend(s.attackT)
	if k > 0 then
		if s.swing == "Chop" then
			rightArm = rightArm:Lerp(Y(0.2) * X(2.8 - 2.3 * u), k)
			lean += k * (0.1 - 0.35 * u)
		else
			rightArm = rightArm:Lerp(Y(-1.1 + 2.3 * u) * X(1.25), k)
			twist += k * (-0.45 + 0.9 * u)
		end
		rightElbow = rightElbow:Lerp(X(0.15), k)
	end

	return {
		[B.Pelvis] = Y(0.08 * w * sin),
		[B.Torso] = Y(twist) * X(lean + breathe * 0.3),
		[B.Neck] = X(-lean * 0.5),
		[B.Head] = Y(-twist * 0.7) * X(-lean * 0.5),
		[B.LeftUpperArm] = X(-0.5 * w * sin - breathe),
		[B.LeftForearm] = X(0.12 + 0.4 * w),
		[B.RightUpperArm] = rightArm,
		[B.RightForearm] = rightElbow,
		-- A leg swings forward while its knee bends, then stays straight while it carries the body.
		[B.LeftThigh] = X(0.55 * w * sin),
		[B.LeftShin] = X(-0.95 * w * math.max(0, cos)),
		[B.RightThigh] = X(-0.55 * w * sin),
		[B.RightShin] = X(-0.95 * w * math.max(0, -cos)),
	}
end

-- Grip frame in the rest space of HAND.bone: the blade continues the forearm, tilted forward at the wrist.
-- A chop rolls it a quarter turn so the edge, not the flat, leads.
function Humanoid.grip(s: State, baseVoxelSize: number): CFrame
	local k = attackBlend(s.attackT)
	local roll = if s.swing == "Chop" then k * math.pi / 2 else 0
	return CFrame.new(Vector3.new(10, 6.5, 1.5) * baseVoxelSize) * X(0.35 - math.pi / 2) * CFrame.Angles(0, 0, roll)
end

return Humanoid
