--!strict
--!native
--!optimize 2
-- A body on four legs: turns a posture (a row of numbers, see NAMES) into bone rotations. Paws are placed by two-bone IK, the
-- rest by its angles. Works in rest space (studs from the grid's minimum corner), in which the ground is at 0.

local Rig = require(script.Parent.Parent.Rig)
local Skeleton = require(script.Parent.Skeleton)

export type Posture = { number }
export type Leg = {
	name: string, first: number, side: number, front: boolean,
	root: Vector3, -- shoulder or hip from the joint of the part it belongs to
	ankle: Vector3, -- at rest
	a: number, b: number, upper: number, lower: number, paw: number,
	restUpper: CFrame, restLower: CFrame,
	points: { Vector3 }, -- what of the paw touches the ground, from the ankle
	toe: number, heel: number, sole: number,
}
export type Body = {
	legs: { Leg }, leg: number, -- height of the shoulders above the ankles, the unit of all lengths in a posture
	middle: Vector3, -- what the trunk turns about
	pelvis: Vector3, spine: Vector3, chest: Vector3,
	bones: { pelvis: number, spine: number, chest: number, neck: number, head: number, jaw: number, tail: { number } },
	-- Corners of the trunk, from the joints of pelvis (1), spine (2) and chest (3), and of the thighs, which it rests on when it lies.
	hulls: { { part: number, corner: Vector3, thigh: boolean } },
	belly: number, -- height of its lowest point at rest, studs
	count: number,
}

local QuadrupedBody = {}

-- Lengths in leg lengths, angles in radians, + = to the left, up, right side up. Yaw .. Roll turn the whole trunk, Bend.. is
-- the chest against the pelvis. The head's angles are relative to the frame, so that the eyes stay on their target. Loose: 0 paws
-- are placed on the ground, 1 legs hang from the body, which lies or flies. X and
-- Yaw of a paw are outward; Pitch + stands on the ball; Hang is Loose for this leg alone.
QuadrupedBody.NAMES = {
	"X", "Y", "Z", "Yaw", "Pitch", "Roll", "BendYaw", "BendPitch", "HeadYaw", "HeadPitch", "HeadRoll", "Jaw", "TailYaw", "TailPitch", "Loose",
	"FrontRightX", "FrontRightY", "FrontRightZ", "FrontRightPitch", "FrontRightYaw", "FrontRightHang",
	"FrontLeftX", "FrontLeftY", "FrontLeftZ", "FrontLeftPitch", "FrontLeftYaw", "FrontLeftHang",
	"BackRightX", "BackRightY", "BackRightZ", "BackRightPitch", "BackRightYaw", "BackRightHang",
	"BackLeftX", "BackLeftY", "BackLeftZ", "BackLeftPitch", "BackLeftYaw", "BackLeftHang",
}
QuadrupedBody.LEGS = { "FrontRight", "FrontLeft", "BackRight", "BackLeft" }
QuadrupedBody.FIRST, QuadrupedBody.EACH = 16, 6 -- channel of the first leg, channels of each
local COUNT, FIRST, EACH = #QuadrupedBody.NAMES, QuadrupedBody.FIRST, QuadrupedBody.EACH
local SIDED = { 1, 4, 6, 7, 9, 11, 13 }
local ZERO, DOWN = Vector3.zero, Vector3.new(0, -1, 0)
local REACH = 0.985 -- of a leg's length: never quite straight, so that joints do not snap

function QuadrupedBody.new(): Posture
	return table.create(COUNT, 0)
end

function QuadrupedBody.mirror(p: Posture)
	for _, i in SIDED do
		p[i] = -p[i]
	end
	for _, c in { FIRST, FIRST + 2 * EACH } do
		for i = c, c + EACH - 1 do
			p[i], p[i + EACH] = p[i + EACH], p[i]
		end
	end
end

function QuadrupedBody.blend(a: Posture, b: Posture, k: number, out: Posture, first: number?, last: number?)
	for i = first or 1, last or COUNT do
		out[i] = a[i] + (b[i] - a[i]) * k
	end
end

local function segment(dir: Vector3): CFrame
	local y = -dir.Unit
	local x = y:Cross(Vector3.zAxis).Unit
	return CFrame.fromMatrix(ZERO, x, y, x:Cross(y)):Inverse()
end

-- v after the shortest turn that brings a onto b.
local function carry(v: Vector3, a: Vector3, b: Vector3): Vector3
	local axis = a:Cross(b)
	return v + axis:Cross(v) + axis:Cross(axis:Cross(v)) / math.max(1 + a:Dot(b), 1e-3)
end

function QuadrupedBody.build(spec: Skeleton.Spec): Body
	local rig, unit = spec.rig, spec.unit
	local index = rig.index
	local function pivot(name: string): Vector3
		return rig.bones[index[name]].pivot
	end
	local pelvis, spine, chest = pivot("Pelvis"), pivot("Spine"), pivot("Chest")
	local legs: { Leg } = {}
	for i, name in QuadrupedBody.LEGS do
		local l = spec.limbs[name .. "Leg"]
		local front = i <= 2
		local paw = l.tail :: number
		local root, mid, ankle = l.root * unit, l.mid * unit, rig.bones[paw].pivot
		local points, toe, heel, sole = {}, math.huge, -math.huge, 0
		for _, p in rig.supports do
			if p.bone == paw then
				local at = p.point - ankle
				table.insert(points, at)
				toe, heel, sole = math.min(toe, at.Z), math.max(heel, at.Z), -at.Y
			end
		end
		table.insert(legs, {
			name = name .. "Leg", first = FIRST + EACH * (i - 1), side = l.side, front = front,
			root = root - (if front then chest else pelvis), ankle = ankle, a = (mid - root).Magnitude, b = (ankle - mid).Magnitude,
			upper = l.upper, lower = l.lower, paw = paw, restUpper = segment(mid - root), restLower = segment(ankle - mid),
			points = points, toe = toe, heel = heel, sole = sole,
		})
	end
	local hulls, belly = {}, math.huge
	local joints = { pelvis, spine, chest }
	for _, of in {
		{ "Pelvis", 1 }, { "Spine", 2 }, { "Chest", 3 }, { "BackLeftUpper", 1 }, { "BackRightUpper", 1 }, { "FrontLeftUpper", 3 }, { "FrontRightUpper", 3 },
	} :: { { any } } do
		local name: string, part: number = of[1], of[2]
		local thigh = string.find(name, "Upper") ~= nil
		local e = spec.extents[name]
		if e then
			belly = if thigh then belly else math.min(belly, e.min.Y)
			for _, x in { e.min.X, e.max.X } do
				for _, y in { e.min.Y, e.max.Y } do
					for _, z in { e.min.Z, e.max.Z } do
						table.insert(hulls, { part = part, corner = Vector3.new(x, y, z) - joints[part], thigh = thigh })
					end
				end
			end
		end
	end
	local shoulder, hip = legs[1].root + chest, legs[3].root + pelvis
	local tail = {}
	for i = 1, 3 do
		table.insert(tail, index["Tail" .. i])
	end
	return {
		legs = legs, leg = shoulder.Y - legs[1].ankle.Y, middle = Vector3.new(spine.X, spine.Y, (shoulder.Z + hip.Z) / 2),
		pelvis = pelvis, spine = spine, chest = chest, hulls = hulls, belly = if belly < math.huge then belly else 0, count = #rig.bones,
		bones = { pelvis = index.Pelvis, spine = index.Spine, chest = index.Chest, neck = index.Neck, head = index.Head, jaw = index.Jaw, tail = tail },
	}
end

-- Where a paw's ankle is meant to be while it stands: it rolls over its ball or heel, which stays in place.
local function ankleOf(k: Body, g: Leg, p: Posture): Vector3
	local c = g.first
	local at = g.ankle + Vector3.new(p[c] * g.side, p[c + 1], p[c + 2]) * k.leg
	local tilt = -p[c + 3]
	if tilt ~= 0 then
		local z = if tilt < 0 then g.toe * 0.7 else g.heel
		local cos, sin = math.cos(tilt), math.sin(tilt)
		local yaw = -p[c + 4] * g.side
		local along = z + g.sole * sin - z * cos
		at += Vector3.new(math.sin(yaw) * along, -g.sole + g.sole * cos + z * sin, math.cos(yaw) * along)
	end
	return at
end

-- Bone rotations, how each limb holds its claws, and the height of the lowest paw in rest space (0 without one). tipped: the whole
-- body is turned like this together with the ground it stands on, which is then a wall.
function QuadrupedBody.pose(k: Body, p: Posture, missing: { [string]: boolean }, tipped: CFrame?): (Rig.Poses, { [string]: CFrame }, number)
	local out: Rig.Poses = table.create(k.count, CFrame.identity)
	local grips: { [string]: CFrame } = { Jaw = CFrame.identity }
	local b, loose = k.bones, p[15]
	local trunk = CFrame.fromEulerAnglesYXZ(p[5], p[4], p[6])
	local half = CFrame.fromEulerAnglesYXZ(p[8] / 2, p[7] / 2, 0)
	local pelvis, chest = trunk * half:Inverse(), trunk * half
	local spineAt = k.middle + Vector3.new(p[1], p[2], p[3]) * k.leg + trunk * (k.spine - k.middle)
	local pelvisAt = spineAt - pelvis * (k.spine - k.pelvis)
	local chestAt = spineAt + trunk * (k.chest - k.spine)
	-- the trunk lies on the ground, not in it
	local low = math.huge
	for _, h in k.hulls do
		local at = if h.part == 1 then pelvisAt + pelvis * h.corner elseif h.part == 2 then spineAt + trunk * h.corner else chestAt + chest * h.corner
		low = math.min(low, if h.thigh then at.Y + (1 - loose) ^ 4 * k.leg else at.Y)
	end
	if low < 0 then
		local up = Vector3.new(0, -low, 0)
		pelvisAt += up; chestAt += up
	end
	out[b.pelvis] = pelvis + (pelvisAt - k.pelvis)
	if tipped then
		out[b.pelvis] = CFrame.new(-k.pelvis) * tipped * CFrame.new(k.pelvis) * out[b.pelvis]
	end
	out[b.spine], out[b.chest] = half, half

	local look = CFrame.fromEulerAnglesYXZ(p[10], p[9], p[11])
	local head = chest:Inverse() * look:Lerp(chest * look, loose)
	local neck = CFrame.identity:Lerp(head, 0.5)
	out[b.neck], out[b.head] = neck, neck:Inverse() * head
	out[b.jaw] = CFrame.fromEulerAnglesYXZ(-p[12], 0, 0)
	for _, bone in b.tail do
		out[bone] = CFrame.fromEulerAnglesYXZ(-p[14] / 3, p[13] / 3, 0)
	end

	low = math.huge
	for _, g in k.legs do
		local c = g.first
		local part = if g.front then chest else pelvis
		local hip = (if g.front then chestAt else pelvisAt) + part * g.root
		local ankle = ankleOf(k, g, p)
		local flat = CFrame.fromEulerAnglesYXZ(-p[c + 3], -p[c + 4] * g.side, 0)
		local hang = 1 - (1 - loose) * (1 - p[c + 5])
		if hang > 0 then
			local rest = g.ankle - g.root - (if g.front then k.chest else k.pelvis)
			local hanging = hip + part * (rest + Vector3.new(p[c] * g.side, p[c + 1], p[c + 2]) * k.leg)
			ankle = ankle:Lerp(hanging, hang)
			flat = flat:Lerp(part * flat, hang)
			local under = 0
			for _, point in g.points do
				under = math.min(under, (flat * point).Y)
			end
			ankle = Vector3.new(ankle.X, math.max(ankle.Y, -under), ankle.Z)
		end
		local to = ankle - hip
		local dir = to.Unit
		local d = math.clamp(to.Magnitude, 0.3 * (g.a + g.b), REACH * (g.a + g.b))
		-- elbows point backwards, the knees of the hind legs forwards
		local knee = carry(part * Vector3.new(0, 0, if g.front then 1 else -1), part * DOWN, dir)
		knee = (knee - dir * knee:Dot(dir)).Unit
		local cosA = math.clamp((g.a * g.a + d * d - g.b * g.b) / (2 * g.a * d), -1, 1)
		local sinA = math.sqrt(1 - cosA * cosA)
		local cosB, sinB = (d - g.a * cosA) / g.b, g.a * sinA / g.b
		local hinge = if g.front then knee:Cross(dir) else dir:Cross(knee) -- stays on the same side for both
		local thighDown, shinDown = dir * cosA + knee * sinA, dir * cosB - knee * sinB
		local thigh = CFrame.fromMatrix(ZERO, hinge, -thighDown, hinge:Cross(-thighDown)) * g.restUpper
		local shin = CFrame.fromMatrix(ZERO, hinge, -shinDown, hinge:Cross(-shinDown)) * g.restLower
		out[g.upper] = part:Inverse() * thigh
		out[g.lower] = thigh:Inverse() * shin
		out[g.paw] = shin:Inverse() * flat
		if not missing[g.name] then
			local stands = hip + dir * d
			for _, point in g.points do
				local at = stands + flat * point
				low = math.min(low, if tipped then (tipped * at).Y else at.Y)
			end
		end
		grips[g.name] = CFrame.identity
	end
	return out, grips, if low == math.huge then 0 else low
end

return QuadrupedBody
