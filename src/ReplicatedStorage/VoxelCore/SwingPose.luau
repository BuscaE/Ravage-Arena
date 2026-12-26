--!strict
-- Where a swing points, when, and the limb rotations that put it there. Pure: no rig, no grid, no Instances.
-- Frame: -Z forward, +Y up, +X right. Arcs are written for a right limb and mirrored for a left one.

local Weapons = require(script.Parent.Weapons)

local SwingPose = {}

local function raw(arc: Weapons.Arc, pitch: number, th: number): Vector3
	local c, s = math.cos(arc.roll) ^ 2, math.sin(arc.roll) ^ 2
	local elevation, tilt = pitch * c, pitch * s
	local v = Vector3.new(math.cos(elevation) * math.sin(th), math.sin(elevation), -math.cos(elevation) * math.cos(th))
	return CFrame.Angles(tilt, 0, 0) * (CFrame.Angles(0, 0, arc.roll) * v)
end

-- Unit direction from the shoulder or hip at an angle in the arc's plane, and the unit direction of travel there.
-- A level arc (roll 0) keeps a constant elevation, so at horizontal distance D the path is D * tan(pitch) above the
-- shoulder across the whole swing. A vertical arc is centred on the pitch.
function SwingPose.at(arc: Weapons.Arc, pitch: number, th: number, side: number): (Vector3, Vector3)
	pitch = math.clamp(pitch, arc.pitchMin, arc.pitchMax)
	local d = raw(arc, pitch, th)
	local t = (raw(arc, pitch, th + 1e-3) - raw(arc, pitch, th - 1e-3)) * math.sign(arc.to - arc.from)
	t = (t - d * t:Dot(d)).Unit
	-- A vertical arc starts from a shoulder or hip beside the body; turned inward it crosses the midline in reach.
	local inward = CFrame.Angles(0, arc.inward, 0)
	d, t = inward * d, inward * t
	if side < 0 then
		return Vector3.new(-d.X, d.Y, d.Z), Vector3.new(-t.X, t.Y, t.Z)
	end
	return d, t
end

-- The same at progress u (0..1) through the active window.
function SwingPose.direction(arc: Weapons.Arc, pitch: number, u: number, side: number): (Vector3, Vector3)
	return SwingPose.at(arc, pitch, arc.from + (arc.to - arc.from) * u, side)
end

-- Angle in the arc's plane at action time t: drawn back during the windup, along the arc in the active window, carried
-- on past its end in the recovery. The blade's speed is continuous throughout: it reaches arc.from with the speed the
-- active window begins with, and what is left of its speed at arc.to runs out over the follow-through.
function SwingPose.angle(move: Weapons.Move, startup: number, t: number): number
	local arc, ease = move.arc, move.ease or 1
	local way, span = math.sign(arc.to - arc.from), math.abs(arc.to - arc.from)
	local after = t - startup
	if after <= 0 then
		local back = move.windup or 0
		local run = 0.55 * startup
		local s = 1 + after / run
		if s <= 0 or back == 0 then
			return arc.from - way * back
		end
		local speed = (if ease > 1 then 0.3 else 1) * span / move.active
		return arc.from - way * back * (1 - s ^ math.max(1.2, speed * run / back))
	elseif after <= move.active then
		return arc.from + way * span * Weapons.progress(move, after / move.active)
	end
	local on = move.follow or 0
	if on == 0 then
		return arc.to
	end
	local speed = (0.3 + 0.7 * ease) * span / move.active
	return arc.to + way * on * (1 - math.exp(-speed * (after - move.active) / on))
end

-- A stab at action time t: where the weapon points, which way its edge lies, and how far along that line the grip is
-- from the shoulder (studs): drawn back until the active window, driven out in it, pulled back afterwards.
function SwingPose.thrust(move: Weapons.Move, pitch: number, startup: number, t: number, side: number): (Vector3, Vector3, number)
	local dir, edge = SwingPose.at(move.arc, pitch, 0, side)
	local way = move.thrust :: Weapons.Thrust
	local after = t - startup
	local out = Weapons.progress(move, after / move.active)
	if after > move.active then
		local s = math.min(1, (after - move.active) / (0.6 * move.recovery))
		out = 1 - s * s * (3 - 2 * s)
	end
	return dir, edge, way.from + (way.to - way.from) * out
end

-- Orientation whose -Z is `dir` and whose X (the cutting edge) is as close to `edge` as that allows.
function SwingPose.frame(dir: Vector3, edge: Vector3): CFrame
	local z = -dir.Unit
	local x = edge - z * edge:Dot(z)
	if x.Magnitude < 1e-6 then
		x = Vector3.xAxis - z * z.X
		if x.Magnitude < 1e-6 then
			x = Vector3.yAxis
		end
	end
	x = x.Unit
	return CFrame.fromMatrix(Vector3.zero, x, z:Cross(x), z)
end

-- A two-bone limb held at a fixed bend. `root`, `mid`, `tip` are rest positions; `parent` is the posed rotation of
-- the bone that carries the limb. Returns the rotations of the upper and lower bone and the grip orientation in the
-- lower bone's rest space, such that the grip lies on the ray root + k * dir and -Z of the grip is exactly dir.
function SwingPose.solve(root: Vector3, mid: Vector3, tip: Vector3, bend: number, parent: CFrame, dir: Vector3, edge: Vector3): (CFrame, CFrame, CFrame)
	local lower = CFrame.Angles(bend, 0, 0)
	local v0 = (mid - root) + lower * (tip - mid)
	local rest = SwingPose.frame(v0, Vector3.zAxis:Cross(v0))
	local upper = parent.Rotation:Inverse() * SwingPose.frame(dir, edge) * rest:Inverse()
	return upper, lower, lower:Inverse() * rest
end

-- The bend at which the tip of such a limb is `distance` from its root, or as near to that as it can get.
function SwingPose.bendFor(root: Vector3, mid: Vector3, tip: Vector3, distance: number): number
	local u, v = mid - root, tip - mid
	local cos = u.Y * v.Y + u.Z * v.Z -- |u + X(bend) * v|^2, written out; the limb hangs, so the sine part is small
	local sin = u.Z * v.Y - u.Y * v.Z
	local want = (distance * distance - u:Dot(u) - v:Dot(v) - 2 * u.X * v.X) / 2
	local size = math.sqrt(cos * cos + sin * sin)
	return math.atan2(sin, cos) + math.acos(math.clamp(want / size, -1, 1))
end

-- Upper and lower rotations that only point the limb at `dir` (the other hand reaching for a two-handed grip).
function SwingPose.point(root: Vector3, mid: Vector3, tip: Vector3, bend: number, parent: CFrame, dir: Vector3): (CFrame, CFrame)
	local upper, lower = SwingPose.solve(root, mid, tip, bend, parent, dir, Vector3.zAxis:Cross(dir))
	return upper, lower
end

return SwingPose
