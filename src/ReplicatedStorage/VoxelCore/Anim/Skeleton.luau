--!strict
--!native
--!optimize 2
-- Turns a posture into bone rotations for one biped: feet and hands are placed by two-bone IK, the rest by its angles.
-- Works in rest space (studs from the grid's minimum corner, axes of the body), so nothing here knows the world.

local Posture = require(script.Parent.Posture)
local Rig = require(script.Parent.Parent.Rig)
local Pose = require(script.Parent.Parent.Pose)
local Outline = require(script.Parent.Outline)

-- The box around the flesh of a bone at rest, studs.
export type Extent = { min: Vector3, max: Vector3 }
type Balls = { Outline.Ball }
-- gaits: how a body goes on so many working legs (BodyPlan.Anatomy.gaits); nil for the ordinary biped.
export type Spec = {
	name: string?, rig: Rig.Rig, limbs: { [string]: Pose.Limb }, unit: number, extents: { [string]: Extent }, gaits: { [number]: string }?,
	outline: { [string]: Balls }, -- of the body with its plates, in rest space
	shield: string?, -- the limb that has one
}
export type Arm = {
	name: string, side: number, first: number, -- first channel
	shoulder: Vector3, -- from the torso's joint
	a: number, b: number, length: number, -- upper arm, elbow to grip, both
	upper: number, lower: number, hand: number,
	restUpper: CFrame, restLower: CFrame, -- inverse frames of the resting segments
	hold: CFrame, unhold: CFrame, -- the fist's frame in the forearm's rest space
	grip: Vector3, -- from the joint of the hand to what it holds
	corners: { Vector3 }, -- of the flesh of the hand, from its grip
	under: number, -- how high the grip is when the hand rests on the ground, bent back by BACK, studs
}
export type Leg = {
	name: string, side: number, first: number,
	hip: Vector3, -- from the pelvis' joint
	ankle: Vector3, -- at rest
	a: number, b: number, upper: number, lower: number, foot: number,
	restUpper: CFrame, restLower: CFrame,
	sole: number, toe: number, ball: number, heel: number, -- height of the ankle, z of the foot's ends and of the ball
	points: { Vector3 }, -- what of the foot touches the ground, from the ankle
	tilt: number, rise: number, -- how much of a man's step it makes: of the roll of the foot, of the lift. 1 for all men
}
-- An ellipsoid in place of a part of the body: its middle from that part's joint, half its size.
export type Skeleton = {
	kind: string?, -- a body with clips of its own: the first part of their names
	limps: boolean?, -- with one leg it does not hop: it goes on as before, and where the other leg would step its fists carry it
	shield: string?, -- the arm with a shield on the outer side of its forearm: that turns as a whole, not only the hand
	pelvis: Vector3, torso: Vector3, -- torso: from the pelvis' joint
	leg: number, arm: number, -- hip height, shoulder to grip
	arms: { Arm }, legs: { Leg },
	bones: { pelvis: number, torso: number, neck: number, head: number },
	count: number,
	chest: Vector3, -- middle between the shoulders at rest
	head: Vector3, -- joint of the head from the torso's
	thick: number, -- half of an upper arm
	outline: { pelvis: Balls, torso: Balls, head: Balls, arms: { Balls }, forearms: { Balls } }, -- from the joint of each
}
-- What the weapon hand holds: studs from the grip to its far end, how far that end extends to the edge's side, to the
-- back and across, and how far behind the grip the other hand takes hold.
export type Held = { reach: number, edge: number, back: number, across: number, behind: number?, heavy: boolean? }
-- Joints of the trunk for one posture.
export type Trunk = { pelvisAt: Vector3, pelvis: CFrame, torsoAt: Vector3, torso: CFrame }

local ZERO = Vector3.zero
local REACH = 0.985 -- of a limb's length: never quite straight, so that joints do not snap
local GENTLE = 0.82 -- of an arm's length: where a hand that is led by the other one begins to fall short
local BACK = Vector3.new(0, 0, 1)
local SINK = 0.16 -- leg lengths the pelvis is let down at most for a foot to reach the ground
local GIVE = 0.08 -- studs over the ground at which the hand of a monster begins to give way to it
local FLOOR = 0.1 -- studs above the ground a weapon stays
-- A foot longer than LONG leg lengths rolls over its toes instead of its ball, and only so far that its ankle rises by ROLLED.
local LONG, ROLLED = 0.42, 0.17
local BENT = 0.8 -- leg lengths from hip to ankle; a shorter leg cannot lift its foot as high
-- The elbow hangs down when the hand is in front. The one direction in which it is undefined, opposite to this, is behind
-- the back, where no hand goes.
local ARM_REST = Vector3.new(0.45, -0.25, -0.85).Unit
local ARM_POLE = (Vector3.new(0, -1, 0) - ARM_REST * Vector3.new(0, -1, 0):Dot(ARM_REST)).Unit

local Skeleton = { BACK = 0 } -- radians the hands of a body that goes on them are bent back

local function segment(dir: Vector3): CFrame
	local y = -dir.Unit
	local x = y:Cross(BACK).Unit
	return CFrame.fromMatrix(ZERO, x, y, x:Cross(y)):Inverse()
end

local function cornersOf(spec: Spec, side: string, tip: Vector3): { Vector3 }
	local corners = {}
	for _, part in { "Hand", "Fingers" } do
		local e = spec.extents[side .. part]
		if e then
			for _, x in { e.min.X, e.max.X } do
				for _, y in { e.min.Y, e.max.Y } do
					for _, z in { e.min.Z, e.max.Z } do
						table.insert(corners, Vector3.new(x, y, z) - tip)
					end
				end
			end
		end
	end
	return corners
end

-- How far a hand that is turned like this reaches below its grip.
local function depth(corners: { Vector3 }, turn: CFrame): number
	local low = 0
	for _, corner in corners do
		low = math.min(low, turn:VectorToWorldSpace(corner).Y)
	end
	return -low
end

function Skeleton.new(spec: Spec): Skeleton
	local rig, unit = spec.rig, spec.unit
	local index = rig.index
	local function pivot(name: string): Vector3
		return rig.bones[index[name]].pivot
	end
	local pelvis, torso = pivot("Pelvis"), pivot("Torso")
	local arms: { Arm }, legs: { Leg } = {}, {}
	for _, side in { "Right", "Left" } do
		local l = spec.limbs[side .. "Arm"]
		local root, mid, tip = l.root * unit, l.mid * unit, l.tip * unit
		local restLower = segment(tip - mid)
		local corners = cornersOf(spec, side, tip)
		local hold = restLower:Inverse() * CFrame.fromMatrix(ZERO, Vector3.zAxis, Vector3.xAxis, Vector3.yAxis)
		table.insert(arms, {
			name = side .. "Arm", side = l.side, first = if side == "Right" then Posture.RightArm else Posture.LeftArm,
			shoulder = root - torso, a = (mid - root).Magnitude, b = (tip - mid).Magnitude, length = (mid - root).Magnitude + (tip - mid).Magnitude,
			upper = l.upper, lower = l.lower, hand = l.tail :: number,
			restUpper = segment(mid - root), restLower = restLower, hold = hold, unhold = hold:Inverse(),
			grip = tip - rig.bones[l.tail :: number].pivot, corners = corners, under = depth(corners, CFrame.Angles(Skeleton.BACK, 0, 0)),
		})
		local g = spec.limbs[side .. "Leg"]
		local foot = g.tail :: number
		local hip, knee, ankle = g.root * unit, g.mid * unit, rig.bones[foot].pivot
		local toe, heel, sole = math.huge, -math.huge, 0
		local points = {}
		for _, p in rig.supports do
			if p.bone == foot then
				toe, heel, sole = math.min(toe, p.point.Z - ankle.Z), math.max(heel, p.point.Z - ankle.Z), ankle.Y - p.point.Y
				table.insert(points, p.point - ankle)
			end
		end
		local leg = hip.Y
		local a, b = (knee - hip).Magnitude, (ankle - knee).Magnitude
		local ball = toe * (if -toe > LONG * leg then 0.9 else 0.6)
		table.insert(legs, {
			name = side .. "Leg", side = g.side, first = if side == "Right" then Posture.RightLeg else Posture.LeftLeg,
			hip = hip - pelvis, ankle = ankle, a = a, b = b,
			upper = g.upper, lower = g.lower, foot = foot, restUpper = segment(knee - hip), restLower = segment(ankle - knee),
			sole = sole, toe = toe, ball = ball, heel = heel, points = points,
			tilt = if -toe > LONG * leg then ROLLED * leg / -ball else 1, rise = math.min(1, (a + b) / (BENT * leg)),
		})
	end
	local function outline(bone: string): Balls
		local balls: Balls = {}
		for i, ball in spec.outline[bone] or {} do
			balls[i] = { at = ball.at - pivot(bone), radius = ball.radius }
		end
		return balls
	end
	local upper = spec.extents.RightUpperArm
	return {
		shield = spec.shield,
		pelvis = pelvis, torso = torso - pelvis, leg = legs[1].hip.Y + pelvis.Y, arm = arms[1].length,
		arms = arms, legs = legs, count = #rig.bones,
		bones = { pelvis = index.Pelvis, torso = index.Torso, neck = index.Neck, head = index.Head },
		chest = torso + (arms[1].shoulder + arms[2].shoulder) / 2, head = pivot("Head") - torso,
		outline = {
			pelvis = outline("Pelvis"), torso = outline("Torso"), head = outline("Head"),
			arms = { outline("RightUpperArm"), outline("LeftUpperArm") }, forearms = { outline("RightForearm"), outline("LeftForearm") },
		},
		thick = 0.575 * (upper.max.Z - upper.min.Z),
	}
end

-- How far the ankle moves when the foot rolls over its ball or its heel, which stays in place.
local function roll(g: Leg, p: Posture.Posture): Vector3
	local tilt, yaw = -p[g.first + 3], -p[g.first + 4] * g.side
	if tilt == 0 then
		return ZERO
	end
	local z = if tilt < 0 then g.ball else g.heel
	local cos, sin = math.cos(tilt), math.sin(tilt)
	-- pivot minus the turned pivot, in the foot's vertical plane
	local up, along = -g.sole - (-g.sole * cos - z * sin), z - (-g.sole * sin + z * cos)
	return Vector3.new(math.sin(yaw) * along, up, math.cos(yaw) * along)
end

local function ankleOf(k: Skeleton, g: Leg, p: Posture.Posture): Vector3
	local c = g.first
	return g.ankle + Vector3.new(p[c] * g.side, p[c + 1], p[c + 2]) * k.leg + roll(g, p)
end
Skeleton.ankle = ankleOf

-- Puts a foot so that its ankle is at a point of rest space.
function Skeleton.step(k: Skeleton, p: Posture.Posture, g: Leg, ankle: Vector3)
	local at = (ankle - roll(g, p) - g.ankle) / k.leg
	local c = g.first
	p[c], p[c + 1], p[c + 2] = at.X * g.side, at.Y, at.Z
end

-- Pelvis and torso. The pelvis is let down as far as the standing feet need to stay where they are.
function Skeleton.trunk(k: Skeleton, p: Posture.Posture): Trunk
	local pelvis = CFrame.fromEulerAnglesYXZ(p[5], p[4], p[6])
	local at = k.pelvis + Vector3.new(p[1], p[2], p[3]) * k.leg
	local drop = 0
	for _, g in k.legs do
		local planted = 1 - p[g.first + 1] * 6
		if planted > 0 then
			local d = ankleOf(k, g, p) - (at + pelvis * g.hip)
			local most = (g.a + g.b) * REACH
			local flat = d.X * d.X + d.Z * d.Z
			local need = -d.Y - math.sqrt(math.max(0, most * most - flat))
			local soft = 0.03 * k.leg -- rounds the corner between "reaches" and "does not"
			if need > -soft then
				drop = math.max(drop, planted * (if need > soft then need else (need + soft) ^ 2 / (4 * soft)))
			end
		end
	end
	-- a foot that is out of reach even so is dragged along
	local most = SINK * k.leg
	at -= Vector3.new(0, if drop > 0 then drop / (1 + (drop / most) ^ 4) ^ 0.25 else 0, 0)
	return {
		pelvisAt = at, pelvis = pelvis,
		torsoAt = at + pelvis * k.torso, torso = pelvis * CFrame.fromEulerAnglesYXZ(p[8], p[7], p[9]),
	}
end

-- The elbow or knee's side, perpendicular to `dir`: `pole` carried from `rest` to `dir` the shortest way.
local function carry(pole: Vector3, rest: Vector3, dir: Vector3): Vector3
	return pole - (rest + dir) * (dir:Dot(pole) / math.max(1e-3, 1 + rest:Dot(dir)))
end

-- Shoulder, hand, and the axes of upper arm and forearm (X is the hinge, shared).
-- hand: where it is to be instead of where the posture puts it; soft: 0..1, how gently the arm then runs into its stretch.
local function armOf(arm: Arm, p: Posture.Posture, trunk: Trunk, hand: Vector3?, soft: number?): (Vector3, Vector3, Vector3, Vector3, Vector3, Vector3, Vector3)
	local c, side = arm.first, arm.side
	local shoulder = trunk.torsoAt + trunk.torso * arm.shoulder
	local to = if hand then trunk.torso:VectorToObjectSpace(hand - shoulder) else Vector3.new(p[c] * side, p[c + 1], p[c + 2]) * arm.length
	local d = to.Magnitude
	local dir = if d > 1e-4 then to / d else Vector3.new(0, -1, 0)
	local far = d
	d = math.clamp(d, 0.25 * arm.length, REACH * arm.length)
	if soft and far > GENTLE * arm.length then
		-- an elbow that comes out of a full stretch would snap
		local room = (REACH - GENTLE) * arm.length
		d += (REACH * arm.length - room * math.exp((GENTLE * arm.length - far) / room) - d) * soft
	end
	local flip = Vector3.new(side, 1, 1)
	local pole = carry(ARM_POLE * flip, ARM_REST * flip, dir).Unit
	local swivel = p[c + 3] * side
	pole = pole * math.cos(swivel) - dir:Cross(pole) * math.sin(swivel)
	dir, pole = trunk.torso * dir, trunk.torso * pole
	local a, b = arm.a, arm.b
	local cosA = math.clamp((a * a + d * d - b * b) / (2 * a * d), -1, 1)
	local sinA = math.sqrt(1 - cosA * cosA)
	local cosB, sinB = (d - a * cosA) / b, a * sinA / b
	local upper, lower = dir * cosA + pole * sinA, dir * cosB - pole * sinB
	return shoulder, shoulder + dir * d, pole:Cross(dir), upper, pole * cosA - dir * sinA, lower, pole * cosB + dir * sinB
end

-- Rotation of the fist against the forearm as twist about the forearm and the two bends of the wrist.
local function wrist(turn: CFrame): (number, number, number)
	local axis, angle = turn:ToAxisAngle()
	local s = math.sin(angle / 2)
	local x, y, z, w = axis.X * s, axis.Y * s, axis.Z * s, math.cos(angle / 2)
	if w < 0 then
		x, y, z, w = -x, -y, -z, -w
	end
	local twist = 2 * math.atan2(z, w)
	local c, n = math.cos(twist / 2), math.sin(twist / 2)
	x, y = c * x + n * y, c * y - n * x
	local size = math.sqrt(x * x + y * y)
	if size < 1e-6 then
		return twist, 0, 0
	end
	local bend = 2 * math.atan2(size, math.sqrt(z * z + w * w)) / size
	return twist, x * bend, y * bend
end

local function fist(twist: number, x: number, y: number): CFrame
	local size = math.sqrt(x * x + y * y)
	local bend = if size > 1e-6 then CFrame.fromAxisAngle(Vector3.new(x / size, y / size, 0), size) else CFrame.identity
	return CFrame.fromEulerAnglesYXZ(0, 0, twist) * bend
end

-- Turns the fist of an arm so that what it holds points at `target` (rest space) with its edge along `edge`, as far as
-- weight says. The hand stays where it is. near: the fist turns there the shorter way.
function Skeleton.point(arm: Arm, p: Posture.Posture, trunk: Trunk, weight: number, aim: (hand: Vector3) -> CFrame)
	local _, hand, hinge, _, _, lower, side = armOf(arm, p, trunk)
	local forearm = CFrame.fromMatrix(ZERO, side, hinge, -lower)
	local twist, x, y = wrist(forearm:Inverse() * aim(hand))
	local c = arm.first
	p[c + 4] += ((twist * arm.side - p[c + 4] + math.pi) % (2 * math.pi) - math.pi) * weight -- the short way round
	p[c + 5] += (x * arm.side - p[c + 5]) * weight
	p[c + 6] += (y - p[c + 6]) * weight
end

-- Puts a hand at a point of rest space.
function Skeleton.place(arm: Arm, p: Posture.Posture, trunk: Trunk, hand: Vector3)
	local to = trunk.torso:VectorToObjectSpace(hand - trunk.torsoAt - trunk.torso * arm.shoulder) / arm.length
	local c = arm.first
	p[c], p[c + 1], p[c + 2] = to.X * arm.side, to.Y, to.Z
end

-- Turns the outer side of the forearm to look at `way` (rest space): the elbow goes up until the forearm lies across it, and
-- the forearm rolls the rest. The hand stays where it is. weight: how far.
function Skeleton.face(arm: Arm, p: Posture.Posture, trunk: Trunk, way: Vector3, weight: number)
	local c = arm.first
	local shoulder, hand, hinge, _, _, lower, side = armOf(arm, p, trunk)
	local line = (hand - shoulder).Unit
	local pole = line:Cross(hinge)
	-- the forearm is line * along - pole * across
	local along, across = lower:Dot(line), -lower:Dot(pole)
	local x, y = pole:Dot(way), -line:Cross(pole):Dot(way)
	local most = math.sqrt(x * x + y * y)
	if most > 1e-3 and across > 1e-3 then
		local to, off = math.atan2(y, x), math.acos(math.clamp(along * line:Dot(way) / (across * most), -1, 1))
		local best, turn = -math.huge, 0
		for _, angle in { to + off, to - off } do
			local up = (pole * math.cos(angle) - line:Cross(pole) * math.sin(angle)).Y
			if up > best then
				best, turn = up, angle
			end
		end
		p[c + 3] += ((turn * arm.side + math.pi) % (2 * math.pi) - math.pi) * weight
		_, _, hinge, _, _, lower, side = armOf(arm, p, trunk)
	end
	local to = way * arm.side
	local roll = math.atan2(-to:Dot(side), to:Dot(hinge)) * arm.side
	p[c + 4] += ((roll - p[c + 4] + math.pi) % (2 * math.pi) - math.pi) * weight
	p[c + 5] *= 1 - weight
	p[c + 6] *= 1 - weight
end

-- Where a hand is in rest space.
function Skeleton.hand(arm: Arm, p: Posture.Posture, trunk: Trunk): Vector3
	local _, hand = armOf(arm, p, trunk)
	return hand
end

-- How an arm holds its weapon, as Skeleton.point takes it.
function Skeleton.holding(arm: Arm, p: Posture.Posture, trunk: Trunk): CFrame
	local _, _, hinge, _, _, lower, side = armOf(arm, p, trunk)
	local c = arm.first
	return CFrame.fromMatrix(ZERO, side, hinge, -lower) * fist(p[c + 4] * arm.side, p[c + 5] * arm.side, p[c + 6])
end

-- The turn a whole body has made with these numbers.
function Skeleton.turned(p: Posture.Posture): CFrame
	local x, z = p[Posture.OverX], p[Posture.OverZ]
	local angle = math.sqrt(x * x + z * z)
	local turn = CFrame.Angles(0, p[Posture.Spin], 0)
	return if angle < 1e-4 then turn else CFrame.fromAxisAngle(Vector3.new(x / angle, 0, z / angle), angle) * turn
end

-- What an arm holds need not lie on the axis its wrist twists about: how far the grip is from where Skeleton.hand has it.
function Skeleton.beside(arm: Arm, p: Posture.Posture, trunk: Trunk): Vector3
	local _, _, hinge, _, _, lower, side = armOf(arm, p, trunk)
	local forearm = CFrame.fromMatrix(ZERO, hinge, -lower, side) * arm.restLower
	local turned = arm.hold * CFrame.fromEulerAnglesYXZ(0, 0, p[arm.first + 4] * arm.side) * arm.unhold
	return forearm * (turned * arm.grip - arm.grip)
end

-- Puts a hand on something: turned like this from how it hangs at rest, what it holds at a point of rest space. For bodies of
-- a kind of their own, whose hands turn with their fists.
function Skeleton.plant(arm: Arm, p: Posture.Posture, trunk: Trunk, at: Vector3, turn: CFrame)
	Skeleton.place(arm, p, trunk, at)
	local fist = turn * arm.hold
	Skeleton.point(arm, p, trunk, 1, function()
		return fist
	end)
end

-- Writes down where the free hand is while it holds the handle of what `main` holds, for when it no longer does.
function Skeleton.letGo(k: Skeleton, p: Posture.Posture, main: string, behind: number)
	local trunk = Skeleton.trunk(k, p)
	local arm, other = k.arms[if main == "LeftArm" then 2 else 1], k.arms[if main == "LeftArm" then 1 else 2]
	local _, hand, hinge, _, _, lower, side = armOf(arm, p, trunk)
	local c = arm.first
	local at = CFrame.fromMatrix(ZERO, side, hinge, -lower) * fist(p[c + 4] * arm.side, p[c + 5] * arm.side, p[c + 6])
	local o = other.first
	local own = trunk.torsoAt + trunk.torso * (other.shoulder + Vector3.new(p[o] * other.side, p[o + 1], p[o + 2]) * other.length)
	local _, reached = armOf(other, p, trunk, own:Lerp(hand + at.ZVector * behind, p[38]), p[38])
	Skeleton.place(other, p, trunk, reached)
	p[38] = 0
end

-- The turn that lifts a weapon held at `hand` off the ground, if it is in it. over: radians the body is turned; then
-- it begins earlier, and any side of the weapon may come down while it is lifted.
local function lifted(held: Held, hand: Vector3, at: CFrame, side: number, over: number): CFrame?
	local dir, edge = -at.ZVector, at.XVector.Y
	local tumbling, turning = math.min(1, over / 0.5), math.min(1, over / 0.08)
	local soft = 0.06 + 0.19 * tumbling * tumbling * (3 - 2 * tumbling)
	local below = math.max(-edge * held.edge, edge * held.back) + math.abs(at.YVector.Y) * held.across
	below += (math.max(held.edge, held.back) - below) * turning * turning * (3 - 2 * turning)
	local low = math.min(0.95, (FLOOR + below - hand.Y) / held.reach)
	if dir.Y >= low + soft then
		return nil
	end
	local up = if dir.Y > low - soft then low + (dir.Y - low + soft) ^ 2 / (4 * soft) else low
	-- pointing straight down it gives way forwards, a light one also outwards; a heavy one keeps its bearing
	local bias = math.min(1, 3 * (low + soft - dir.Y))
	local flat = Vector3.new(dir.X + (if held.heavy then 0 else 0.06 * bias * side), 0, dir.Z - 0.12 * bias)
	local to = flat.Unit * math.sqrt(1 - up * up) + Vector3.new(0, up, 0)
	local axis = dir:Cross(to)
	local sin = axis.Magnitude
	return if sin > 1e-5 then CFrame.fromAxisAngle(axis / sin, math.atan2(sin, dir:Dot(to))) else nil
end

-- Where a body goes that is turned over its middle: from rest space, as posed, to rest space. It rests on its lowest part.
-- standing: the ankles and turns of its feet.
local function tumble(k: Skeleton, p: Posture.Posture, trunk: Trunk, head: CFrame, standing: { CFrame }, knees: { Vector3 }): CFrame?
	local x, z, spin = p[Posture.OverX], p[Posture.OverZ], p[Posture.Spin]
	local angle = math.sqrt(x * x + z * z)
	if angle < 1e-4 and math.abs(spin) < 1e-4 then
		return nil
	end
	local turn = Skeleton.turned(p)
	local middle = trunk.pelvisAt:Lerp(trunk.torsoAt + trunk.torso * k.arms[1].shoulder:Lerp(k.arms[2].shoulder, 0.5), 0.45)
	local sum = 0
	local soft = 0.05 -- studs: one part takes over from the other gently
	local up = turn:VectorToObjectSpace(Vector3.yAxis)
	local function rest(balls: Balls, joint: Vector3, own: CFrame)
		local across, low = own:VectorToObjectSpace(up), (middle - joint):Dot(up)
		for _, ball in balls do
			sum += math.exp((low + ball.radius - ball.at:Dot(across)) / soft)
		end
	end
	local function touch(at: Vector3, radius: number)
		sum += math.exp((radius - (at - middle):Dot(up)) / soft)
	end
	rest(k.outline.pelvis, trunk.pelvisAt, trunk.pelvis)
	rest(k.outline.torso, trunk.torsoAt, trunk.torso)
	rest(k.outline.head, trunk.torsoAt + trunk.torso * k.head, head)
	for i, arm in k.arms do
		local shoulder, hand, hinge, upper, upperSide, lower, lowerSide = armOf(arm, p, trunk)
		rest(k.outline.arms[i], shoulder, CFrame.fromMatrix(ZERO, hinge, -upper, upperSide) * arm.restUpper)
		rest(k.outline.forearms[i], shoulder + upper * arm.a, CFrame.fromMatrix(ZERO, hinge, -lower, lowerSide) * arm.restLower)
		touch(hand, k.thick)
	end
	for i, g in k.legs do
		touch(knees[i], k.thick)
		for _, point in g.points do
			touch(standing[i] * point, 0)
		end
	end
	local height = soft * math.log(sum)
	local share = math.min(1, angle / 0.3)
	share *= share * (3 - 2 * share)
	return CFrame.new(middle.X, middle.Y + (height - middle.Y) * share, middle.Z) * turn * CFrame.new(-middle)
end

-- Bone rotations against their parents, how each limb holds something, and the height of the lowest standing foot.
-- main: the hand with the weapon.
function Skeleton.pose(k: Skeleton, p: Posture.Posture, main: string?, weapon: Held?, missing: { [string]: boolean }, giant: Held?, clear: number?): (Rig.Poses, { [string]: CFrame }, number)
	local out: Rig.Poses = table.create(k.count, CFrame.identity)
	local grips: { [string]: CFrame } = {}
	local trunk = Skeleton.trunk(k, p)
	local b = k.bones
	out[b.pelvis] = trunk.pelvis + (trunk.pelvisAt - k.pelvis)
	local fromPelvis, fromTorso = trunk.pelvis:Inverse(), trunk.torso:Inverse()
	out[b.torso] = fromPelvis * trunk.torso
	local head = fromTorso * CFrame.fromEulerAnglesYXZ(p[11], p[10], p[12])
	local neck = CFrame.identity:Lerp(head, 0.45)
	out[b.neck], out[b.head] = neck, neck:Inverse() * head

	local low = math.huge
	local standing: { CFrame }, knees: { Vector3 } = {}, {}
	for i, g in k.legs do
		local c = g.first
		local ankle = ankleOf(k, g, p)
		local hip = trunk.pelvisAt + trunk.pelvis * g.hip
		local to = ankle - hip
		local d = to.Magnitude
		local dir = to / d
		d = math.clamp(d, 0.3 * (g.a + g.b), REACH * (g.a + g.b))
		local yaw = -p[c + 4] * g.side
		-- the knee points between where the foot and where the hips point, carried along when the leg is lifted
		local look = trunk.pelvis.LookVector
		local front = (Vector3.new(-math.sin(yaw), 0, -math.cos(yaw)) + Vector3.new(look.X, 0, look.Z).Unit).Unit
		local knee = carry(front, Vector3.new(0, -1, 0), dir).Unit
		local cosA = math.clamp((g.a * g.a + d * d - g.b * g.b) / (2 * g.a * d), -1, 1)
		local sinA = math.sqrt(1 - cosA * cosA)
		local cosB, sinB = (d - g.a * cosA) / g.b, g.a * sinA / g.b
		local hinge = dir:Cross(knee)
		local thigh = CFrame.fromMatrix(ZERO, hinge, -(dir * cosA + knee * sinA), dir * sinA - knee * cosA) * g.restUpper
		local shin = CFrame.fromMatrix(ZERO, hinge, knee * sinB - dir * cosB, -knee * cosB - dir * sinB) * g.restLower
		out[g.upper] = fromPelvis * thigh
		out[g.lower] = thigh:Inverse() * shin
		local flat = CFrame.fromEulerAnglesYXZ(-p[c + 3], yaw, 0)
		out[g.foot] = shin:Inverse() * flat
		standing[i], knees[i] = flat + (hip + dir * d), hip + (dir * cosA + knee * sinA) * g.a
		if not missing[g.name] then
			local cos, sin = math.cos(p[c + 3]), math.sin(p[c + 3])
			low = math.min(low, hip.Y + dir.Y * d - g.sole * cos + math.min(g.toe * sin, g.heel * sin))
		end
		grips[g.name] = CFrame.identity
	end

	local over = tumble(k, p, trunk, trunk.torso * neck * out[b.head], standing, knees)
	if over then
		out[b.pelvis] = over.Rotation * trunk.pelvis + (over * trunk.pelvisAt - k.pelvis)
		low = math.huge
		for i, g in k.legs do
			if not missing[g.name] then
				for _, point in g.points do
					low = math.min(low, (over * (standing[i] * point)).Y)
				end
			end
		end
	end

	local held: Vector3? = nil
	for turn = 1, 2 do -- the weapon hand first: the other one may have to follow it
		local arm = k.arms[if (main == "LeftArm") == (turn == 1) then 2 else 1]
		local c = arm.first
		local target: Vector3? = nil
		if held and p[38] > 0 then
			local own = trunk.torsoAt + trunk.torso * (arm.shoulder + Vector3.new(p[c] * arm.side, p[c + 1], p[c + 2]) * arm.length)
			target = own:Lerp(held, p[38])
		end
		local _, hand, hinge, upper, upperSide, lower, lowerSide = armOf(arm, p, trunk, target, target and p[38])
		local bone = CFrame.fromMatrix(ZERO, hinge, -upper, upperSide) * arm.restUpper
		local forearm = CFrame.fromMatrix(ZERO, hinge, -lower, lowerSide) * arm.restLower
		local twist = CFrame.fromEulerAnglesYXZ(0, 0, p[c + 4] * arm.side)
		local bend = fist(0, p[c + 5] * arm.side, p[c + 6])
		local turned = arm.hold * twist * arm.unhold
		if k.kind and not weapon then
			-- The fist itself is the weapon: the whole hand turns, about its wrist, and the arm gives way so that the point it
			-- strikes with stays where it was.
			local whole = forearm * arm.hold * twist * bend * arm.unhold
			-- the ground stops it
			local sunk = depth(arm.corners, whole) - hand.Y
			if sunk > -GIVE then
				hand += Vector3.new(0, if sunk > GIVE then sunk else (sunk + GIVE) ^ 2 / (4 * GIVE), 0)
			end
			local wristAt = hand - whole:VectorToWorldSpace(arm.grip)
			for _round = 1, 3 do
				_, _, hinge, upper, upperSide, lower, lowerSide = armOf(arm, p, trunk, wristAt + forearm:VectorToWorldSpace(arm.grip))
				forearm = CFrame.fromMatrix(ZERO, hinge, -lower, lowerSide) * arm.restLower
			end
			bone = CFrame.fromMatrix(ZERO, hinge, -upper, upperSide) * arm.restUpper
			turned, bend = forearm:Inverse() * whole, CFrame.identity
		end
		if k.shield == arm.name and not held then
			forearm, turned = forearm * turned, CFrame.identity
		end
		out[arm.upper] = fromTorso * bone
		out[arm.lower] = bone:Inverse() * forearm
		out[arm.hand] = turned
		if turn == 1 and main and weapon then
			local fore = forearm * arm.hold * twist
			local at = fore * bend
			local lift = if over then lifted(weapon, over * hand, over.Rotation * at, arm.side, math.sqrt(p[Posture.OverX] ^ 2 + p[Posture.OverZ] ^ 2) + math.abs(p[Posture.Spin]))
				else lifted(weapon, hand, at, arm.side, 0)
			if lift then
				at = if over then over.Rotation:Inverse() * lift * over.Rotation * at else lift * at
			end
			local clears = if giant and (clear or 0) > 0
				then lifted(giant, if over then over * hand else hand, if over then over.Rotation * at else at, arm.side, 0) else nil
			if clears then
				clears = CFrame.identity:Lerp(clears, clear :: number)
				at = if over then over.Rotation:Inverse() * clears * over.Rotation * at else clears * at
			end
			if lift or clears then
				bend = fore:Inverse() * at
			end
			if weapon.behind and not missing.LeftArm and not missing.RightArm then
				held = hand + at.ZVector * weapon.behind
			end
		end
		grips[arm.name] = arm.hold * bend
	end
	return out, grips, if low == math.huge then 0 else low
end

return Skeleton
