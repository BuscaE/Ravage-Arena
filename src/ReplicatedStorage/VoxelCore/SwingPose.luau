--!strict
-- Where a swing points, and the limb rotations that put it there. Pure: no rig, no grid, no Instances.
-- Frame: -Z forward, +Y up, +X right. Arcs are written for a right limb and mirrored for a left one.

local Weapons = require(script.Parent.Weapons)

local SwingPose = {}

local function raw(arc: Weapons.Arc, pitch: number, th: number): Vector3
	local c, s = math.cos(arc.roll) ^ 2, math.sin(arc.roll) ^ 2
	local elevation, tilt = pitch * c, pitch * s
	local v = Vector3.new(math.cos(elevation) * math.sin(th), math.sin(elevation), -math.cos(elevation) * math.cos(th))
	return CFrame.Angles(tilt, 0, 0) * (CFrame.Angles(0, 0, arc.roll) * v)
end

-- Unit direction from the shoulder or hip at progress u (0..1), and the unit direction of travel there.
-- A level arc (roll 0) keeps a constant elevation, so at horizontal distance D the path is D * tan(pitch) above the
-- shoulder across the whole swing. A vertical arc is centred on the pitch.
function SwingPose.direction(arc: Weapons.Arc, pitch: number, u: number, side: number): (Vector3, Vector3)
	pitch = math.clamp(pitch, arc.pitchMin, arc.pitchMax)
	local th = arc.from + (arc.to - arc.from) * u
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

-- Upper and lower rotations that only point the limb at `dir` (the other hand reaching for a two-handed grip).
function SwingPose.point(root: Vector3, mid: Vector3, tip: Vector3, bend: number, parent: CFrame, dir: Vector3): (CFrame, CFrame)
	local upper, lower = SwingPose.solve(root, mid, tip, bend, parent, dir, Vector3.zAxis:Cross(dir))
	return upper, lower
end

return SwingPose
