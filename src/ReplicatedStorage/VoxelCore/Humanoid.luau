--!strict
-- Humanoid kit: the Mannequin's voxels plus a skeleton and a procedural animation. Everything specific to human
-- anatomy lives here; Character, Rig and World only see the kit interface (build / animate / grip).
-- Faces -Z, right is +X. A positive X rotation swings a hanging limb forward.

local Config = require(script.Parent.Config)
local VoxelGrid = require(script.Parent.VoxelGrid)
local Mannequin = require(script.Parent.Mannequin)
local Rig = require(script.Parent.Rig)
local Pose = require(script.Parent.Pose)
local Weapons = require(script.Parent.Weapons)
local SwingPose = require(script.Parent.SwingPose)

export type State = Pose.State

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
Humanoid.body = require(script.Parent.HumanoidBody)
-- The sword is held by these cells (resolution 1). Too few left = the weapon is dropped.
Humanoid.HAND = { bone = B.RightForearm, min = Vector3.new(9, 6, 0), max = Vector3.new(11, 8, 3) }

function Humanoid.build(resolution: number, baseVoxelSize: number, durability: number): (VoxelGrid.VoxelGrid, Rig.Rig)
	local grid = Mannequin.build(resolution, baseVoxelSize, durability)
	local bones = {}
	for i, b in BONES do
		bones[i] = { name = b[1], parent = B[b[2]] or 0, pivot = b[3] * baseVoxelSize }
	end
	local supports = {}
	for _, f in { { B.LeftShin, 3 }, { B.RightShin, 6 } } do -- the corners of each sole: a hopping leg leans sideways
		for _, x in { f[2], f[2] + 2 } do
			for _, z in { 0, 3 } do
				table.insert(supports, { bone = f[1], point = Vector3.new(x, 0, z) * baseVoxelSize })
			end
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

-- Shoulder/hip, elbow/knee and grip of each limb, cells at resolution 1.
local function limb(kind: "Arm" | "Leg", upper: number, lower: number, rootX: number, rootY: number, midX: number, tipY: number, midY: number, side: number): Pose.Limb
	return {
		kind = kind, upper = upper, lower = lower, side = side,
		root = Vector3.new(rootX, rootY, 1.5), mid = Vector3.new(midX, midY, 1.5), tip = Vector3.new(midX, tipY, 1.5),
	}
end
Humanoid.limbs = {
	RightArm = limb("Arm", B.RightUpperArm, B.RightForearm, 8.5, 12, 10, 6.5, 9, 1),
	LeftArm = limb("Arm", B.LeftUpperArm, B.LeftForearm, 2.5, 12, 1, 6.5, 9, -1),
	RightLeg = limb("Leg", B.RightThigh, B.RightShin, 7, 6, 7, 0.5, 3, 1),
	LeftLeg = limb("Leg", B.LeftThigh, B.LeftShin, 4, 6, 4, 0.5, 3, -1),
} :: { [string]: Pose.Limb }

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function X(a: number): CFrame return CFrame.Angles(a, 0, 0) end
local function Y(a: number): CFrame return CFrame.Angles(0, a, 0) end
local function Z(a: number): CFrame return CFrame.Angles(0, 0, a) end

-- A whole body pose: bone rotations, and how each limb would hold something.
type Posture = { bones: { [number]: CFrame }, grip: { [string]: CFrame } }

-- A limb's pose as four numbers: how far it points sideways and up, how it is rolled about itself, and its bend.
-- Blending numbers cannot flip to "the other way round" the way blending two nearly opposite rotations does, which a
-- windup from a backhand into an overhead chop would.
local function rest(l: Pose.Limb, bend: number): CFrame
	local v0 = (l.mid - l.root) + X(bend) * (l.tip - l.mid)
	return SwingPose.frame(v0, Vector3.zAxis:Cross(v0))
end

local function measure(l: Pose.Limb, upper: CFrame, lower: CFrame): (number, number, number, number)
	local bend = math.atan2(lower.UpVector.Z, lower.UpVector.Y)
	local f = upper * rest(l, bend)
	local d, edge = f.LookVector, f.XVector
	local yaw, pitch = math.asin(math.clamp(d.X, -1, 1)), math.atan2(d.Y, -d.Z)
	local up = Vector3.new(0, math.cos(pitch), math.sin(pitch))
	-- measured from 0 to a full turn: the break (edge straight up) is where no pose holds the edge
	return yaw, pitch, math.atan2(edge:Dot(d:Cross(up)), edge:Dot(up)) % (2 * math.pi), bend
end

local function compose(l: Pose.Limb, yaw: number, pitch: number, roll: number, bend: number): CFrame
	local d = Vector3.new(math.sin(yaw), math.cos(yaw) * math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
	local up = Vector3.new(0, math.cos(pitch), math.sin(pitch))
	return SwingPose.frame(d, up * math.cos(roll) + d:Cross(up) * math.sin(roll)) * rest(l, bend):Inverse()
end

local function blend(a: Posture, b: Posture, k: number): Posture
	if k <= 0 then
		return a
	elseif k >= 1 then
		return b
	end
	local bones, grip = {}, {}
	for i = 1, #BONES do
		bones[i] = a.bones[i]:Lerp(b.bones[i], k)
	end
	for name, l in Humanoid.limbs do
		if a.bones[l.upper] == b.bones[l.upper] and a.bones[l.lower] == b.bones[l.lower] and a.grip[name] == b.grip[name] then
			grip[name] = a.grip[name]
			continue
		end
		local ay, ap, ar, ab = measure(l, a.bones[l.upper], a.bones[l.lower])
		local by, bp, br, bb = measure(l, b.bones[l.upper], b.bones[l.lower])
		local bend = ab + (bb - ab) * k
		bones[l.upper] = compose(l, ay + (by - ay) * k, ap + (bp - ap) * k, ar + (br - ar) * k, bend)
		bones[l.lower] = X(bend)
		-- the wrist is blended relative to "straight along the limb"
		local wa = (X(-ab) * rest(l, ab)):Inverse() * a.grip[name]
		local wb = (X(-bb) * rest(l, bb)):Inverse() * b.grip[name]
		grip[name] = X(-bend) * rest(l, bend) * wa:Lerp(wb, k)
	end
	return { bones = bones, grip = grip }
end

-- A blade carried ready continues the forearm, tilted forward at the wrist.
local CARRY = X(0.35 - math.pi / 2)
local LEG_GRIP = SwingPose.frame(-Vector3.yAxis, Vector3.xAxis)

-- Standing, walking or hopping. Second result: height of a hop above the ground, studs.
local function locomotion(s: State): (Posture, number)
	local w, sin, cos = s.walk, math.sin(s.phase), math.cos(s.phase)
	local breathe = 0.03 * math.sin(s.time * 1.8)
	local twist, lean = -0.1 * w * sin, -0.08 * w
	local bones: { [number]: CFrame } = {
		[B.Pelvis] = Y(0.08 * w * sin),
		[B.Torso] = Y(twist) * X(lean + breathe * 0.3),
		[B.Neck] = X(-lean * 0.5),
		[B.Head] = Y(-twist * 0.7) * X(-lean * 0.5),
	}
	for name, l in Humanoid.limbs do
		if l.kind ~= "Arm" then
			continue
		end
		local swing = l.side * w * sin
		if s.weapon and s.hand == name then
			bones[l.upper] = X(-0.15 + 0.15 * swing + breathe)
			bones[l.lower] = X(1.7)
		else
			bones[l.upper] = X(0.5 * swing + l.side * breathe)
			bones[l.lower] = X(0.12 + 0.4 * w)
		end
	end
	local hop = 0
	local oneLeg = s.missing.LeftLeg or s.missing.RightLeg
	if oneLeg then
		-- One leg: it moves under the middle of the body, crouches on landing and throws the body up.
		hop = 0.35 * w * sin * sin
		local crouch = w * cos * cos
		for name, l in Humanoid.limbs do
			if l.kind == "Leg" then
				if s.missing[name] then
					bones[l.upper] = X(0.35 * w * cos)
					bones[l.lower] = X(-0.3)
				else
					bones[l.upper] = Z(-0.27 * l.side) * X(0.35 * crouch)
					bones[l.lower] = X(-0.7 * crouch)
				end
			end
		end
	else
		-- A leg swings forward while its knee bends, then stays straight while it carries the body.
		bones[B.LeftThigh] = X(0.55 * w * sin)
		bones[B.LeftShin] = X(-0.95 * w * math.max(0, cos))
		bones[B.RightThigh] = X(-0.55 * w * sin)
		bones[B.RightShin] = X(-0.95 * w * math.max(0, -cos))
	end
	return { bones = bones, grip = { RightArm = CARRY, LeftArm = CARRY, RightLeg = LEG_GRIP, LeftLeg = LEG_GRIP } }, hop
end

-- Where a joint under the torso is when the torso turns by `torso` and the pelvis is at rest.
local TORSO_PIVOT = BONES[B.Torso][3] :: Vector3
local function turned(torso: CFrame, point: Vector3): Vector3
	return TORSO_PIVOT + torso * (point - TORSO_PIVOT)
end

-- The body at progress u through the active window of a move.
local function strike(base: Posture, action: Pose.Action, u: number): Posture
	local w = Weapons.get(action.weapon)
	local move = w.moves[action.move :: string]
	local l = Humanoid.limbs[action.limb]
	local bones, grip = table.clone(base.bones), table.clone(base.grip)
	local d, t = SwingPose.direction(move.arc, action.pitch, u, l.side)
	local bend = w.bend
	if move.thrust then
		local along: number
		d, t, along = SwingPose.thrust(move, action.pitch, 0, u * move.active, l.side)
		bend = SwingPose.bendFor(l.root, l.mid, l.tip, along / Config.BaseVoxelSize)
	end
	local parent = CFrame.identity
	bones[B.Pelvis] = CFrame.identity
	if l.kind == "Arm" then
		local yaw = move.arc.twist * (u - 0.5) * math.sign(move.arc.from - move.arc.to) * l.side
		parent = Y(yaw)
		bones[B.Torso], bones[B.Neck], bones[B.Head] = parent, CFrame.identity, Y(-0.7 * yaw)
	else
		parent = CFrame.identity
		bones[B.Torso] = X(0.15)
		bones[B.Neck] = X(-0.1)
	end
	local upper, lower, hold = SwingPose.solve(l.root, l.mid, l.tip, bend, parent, d, t)
	bones[l.upper], bones[l.lower] = upper, lower
	grip[action.limb] = hold
	if w.hands == 2 then
		-- the free hand reaches for the hilt
		local other = Humanoid.limbs[if action.limb == "RightArm" then "LeftArm" else "RightArm"]
		local length = ((l.mid - l.root) + lower * (l.tip - l.mid)).Magnitude
		local hilt = turned(parent, l.root) + d * length
		bones[other.upper], bones[other.lower] = SwingPose.point(other.root, other.mid, other.tip, w.bend, parent, (hilt - turned(parent, other.root)).Unit)
	end
	return { bones = bones, grip = grip }
end

local function aim(yaw: number, pitch: number): Vector3
	return Vector3.new(math.cos(pitch) * math.sin(yaw), math.sin(pitch), -math.cos(pitch) * math.cos(yaw))
end

local function guarding(base: Posture, action: Pose.Action): Posture
	local w = Weapons.get(action.weapon)
	local l = Humanoid.limbs[action.limb]
	local bones, grip = table.clone(base.bones), table.clone(base.grip)
	local parent = base.bones[B.Pelvis] * base.bones[B.Torso]
	local line = action.move or (w.guard :: Weapons.Guard).default
	local handYaw, handPitch, bladeYaw, bladePitch, bend = Weapons.guardPose(w, line, action.pitch, l.side)
	-- The arm is held with the same roll as when carrying, so that raising the guard does not twirl the blade.
	local d = aim(handYaw, handPitch)
	local elevation = math.atan2(d.Y, -d.Z)
	local upper, lower = SwingPose.solve(l.root, l.mid, l.tip, bend, parent.Rotation, parent * d, parent * d:Cross(Vector3.new(0, math.cos(elevation), math.sin(elevation))))
	bones[l.upper], bones[l.lower] = upper, lower
	local blade = SwingPose.frame(aim(bladeYaw, bladePitch), -Vector3.zAxis)
	grip[action.limb] = (parent * upper * lower).Rotation:Inverse() * blade
	return { bones = bones, grip = grip }
end

local function posture(base: Posture, action: Pose.Action, t: number): Posture
	local from = action.from
	local start = if from then posture(base, from, action.fromT or 0) else base
	if action.kind == "Attack" then
		local active = Weapons.get(action.weapon).moves[action.move :: string].active
		local rest = action.stopAt or action.startup + active -- recovery starts here
		local te = math.min(t, action.stopAt or math.huge)
		local p = if te < action.startup
			then blend(start, strike(base, action, 0), smooth(te / action.startup))
			else strike(base, action, math.min(1, (te - action.startup) / active))
		if t > rest then
			p = blend(p, base, smooth((t - rest) / (action.duration - rest)))
		end
		return p
	elseif action.kind == "Guard" then
		local g = Weapons.get(action.weapon).guard :: Weapons.Guard
		local released = action.releasedAt
		local p = blend(start, guarding(base, action), smooth(math.min(t, released or math.huge) / g.raise))
		if released and t > released then
			p = blend(p, base, smooth((t - released) / g.lower))
		end
		return p
	end
	if action.move == "Feint" then
		return blend(start, base, smooth(t / action.duration))
	elseif action.kind == "Roll" then
		-- curled up small; a block figure does not turn over
		local bones = table.clone(base.bones)
		bones[B.Torso] = X(-0.9)
		bones[B.LeftThigh], bones[B.RightThigh] = X(1.5), X(1.5)
		bones[B.LeftShin], bones[B.RightShin] = X(-1.9), X(-1.9)
		local curled = { bones = bones, grip = base.grip }
		if t < 0.1 then
			return blend(start, curled, smooth(t / 0.1))
		end
		return blend(curled, base, smooth((t - 0.35) / (action.duration - 0.35)))
	end
	-- A flinch: thrown back, then recovering.
	local bones = table.clone(base.bones)
	bones[B.Torso] = base.bones[B.Torso] * X(0.3)
	bones[B.Head] = base.bones[B.Head] * X(0.2)
	bones[B.LeftUpperArm] = base.bones[B.LeftUpperArm] * X(-0.3)
	bones[B.RightUpperArm] = base.bones[B.RightUpperArm] * X(-0.3)
	local recoil = { bones = bones, grip = base.grip }
	local peak = 0.3 * action.duration
	if t < peak then
		return blend(start, recoil, smooth(t / peak))
	end
	return blend(recoil, base, smooth((t - peak) / (action.duration - peak)))
end

-- Height of the lowest ground contact relative to the pelvis' rest space.
local function lowest(bones: { [number]: CFrame }, supports: { Rig.Support }): number
	local low = math.huge
	local size = Config.BaseVoxelSize
	for _, support in supports do
		local point = support.point
		local bone = support.bone
		while bone > 0 do
			local pivot = (BONES[bone][3] :: Vector3) * size
			point = pivot + bones[bone] * (point - pivot)
			bone = B[BONES[bone][2] :: string] or 0
		end
		low = math.min(low, point.Y)
	end
	return if low == math.huge then 0 else low
end

local function full(s: State): (Posture, number)
	local base, hop = locomotion(s)
	local action = s.action
	if not action then
		return base, hop
	end
	local p = posture(base, action, s.actionT)
	-- Pose.solve drops the body onto its lowest support. When the only leg is the one kicking, that would sink the body.
	if s.missing.LeftLeg or s.missing.RightLeg then
		hop += lowest(p.bones, s.supports) - lowest(base.bones, s.supports)
	end
	return p, hop
end

function Humanoid.animate(s: State): (Rig.Poses, number, { [string]: CFrame })
	local p, lift = full(s)
	return p.bones, lift, p.grip
end

-- Grip frame in the rest space of the lower bone of `limb`: -Z runs along the weapon.
function Humanoid.grip(s: State, name: string, baseVoxelSize: number): CFrame
	local p = full(s)
	return CFrame.new(Humanoid.limbs[name].tip * baseVoxelSize) * p.grip[name]
end

return Humanoid
