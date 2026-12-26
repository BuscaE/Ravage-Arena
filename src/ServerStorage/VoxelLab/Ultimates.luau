--!strict
-- What a full meter buys, as far as it is more than a swing: a wave that leaves the blade and flies, and a weapon that
-- grows. The arena decides when; here is how each moves and whom it meets. A dash needs nothing from here: it is a swing
-- whose blade goes with the body (Character.act).

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Attack = require(Core.Attack)
local Weapons = require(Core.Weapons)

-- Replaced when it changes, never mutated. since: on the arena's clock; t: how far it already was when this was written.
export type Growth = { weapon: string, move: string, since: number, t: number }
export type Wave = { attack: Attack.Attack, what: Weapons.Wave }

local Ultimates = {}

local CRATER, CRATER_SHARE = 1.7, 0.2 -- studs around the place of a giant blow that are destroyed, or this share of a tall body
Ultimates.MOST = 900 -- and never more voxels than this: the blow has to cost the same whatever it meets

function Ultimates.grow(weapon: string, move: string, clock: number): Growth
	return { weapon = weapon, move = move, since = clock, t = 0 }
end

local function growing(g: Growth): Weapons.Grow
	return Weapons.get(g.weapon).moves[g.move].ultimate :: Weapons.Grow
end

-- 0..1, and whether it is over.
function Ultimates.grown(g: Growth, clock: number): (number, boolean)
	local what, t = growing(g), clock - g.since
	return Weapons.grown(what, t), t >= what.rise + what.time + what.sink
end

-- The same weapon shrinking from the size it has now; itself if it does so already.
function Ultimates.shrink(g: Growth, clock: number): Growth
	local what, t = growing(g), clock - g.since
	if t >= what.rise + what.time then
		return g
	end
	local at = what.rise + what.time + what.sink * (1 - Weapons.grown(what, t))
	return { weapon = g.weapon, move = g.move, since = clock - at, t = at }
end

-- The boxes of a grown weapon: the head (the first) grows evenly, the rest becomes `shaft` times as thick and reaches from where
-- it always began to the head, so that nobody stands safe between the hand and the giant part.
function Ultimates.scaled(boxes: { Weapons.Box }, scale: number, shaft: number): { Weapons.Box }
	local out = {}
	for i, box in boxes do
		local size, at = box.size, box.offset.Position
		if i == 1 then
			out[i] = { size = size * scale, offset = box.offset.Rotation + at * scale }
		else
			local near, far = -at.Z - size.Z / 2, (-at.Z + size.Z / 2) * scale
			out[i] = {
				size = Vector3.new(size.X * shaft, size.Y * shaft, far - near),
				offset = CFrame.new(at.X * shaft, at.Y * shaft, -(near + far) / 2),
			}
		end
	end
	return out
end

-- Where weapon and body are nearest, if they touch. The body is an upright capsule: exact enough for something larger than
-- it is, and the same cost however many voxels it has.
function Ultimates.meets(boxes: { Weapons.Box }, grip: CFrame, foot: Vector3, height: number, radius: number): Vector3?
	local best: Vector3?, nearest = nil :: Vector3?, radius
	local span = math.max(0, height - 2 * radius)
	local points = math.max(1, math.ceil(span / radius))
	for _, box in boxes do
		local frame, half = grip * box.offset, box.size / 2
		for i = 0, points do
			local p = foot + Vector3.yAxis * (radius + span * i / points)
			local at = frame:PointToObjectSpace(p)
			local d = (at - at:Max(-half):Min(half)).Magnitude
			if d < nearest or (d == nearest and not best) then
				best, nearest = p, d
			end
		end
	end
	return best
end

-- The ball that a giant blow destroys: around where it met the body, but always inside it, so that it never takes the feet
-- of a human alone.
function Ultimates.crater(point: Vector3, foot: Vector3, height: number): (Vector3, number)
	local radius = math.max(CRATER, CRATER_SHARE * height)
	local y = if height > 2 * radius then math.clamp(point.Y - foot.Y, radius, height - radius) else height / 2
	return Vector3.new(point.X, foot.Y + y, point.Z), radius
end

-- from: where the wave begins and looks. starts: seconds into the coming step at which it leaves the blade.
function Ultimates.launch(by: Attack.Attack, what: Weapons.Wave, from: CFrame, starts: number): Wave
	local a = Attack.new(by.id + 0.5, Attack.SWINGS.Waist, from) -- a batch keeps the order of ids; no action has this one
	a.startup, a.active, a.recovery = starts, what.range / what.speed, 0
	a.boxes = { { size = what.size, offset = CFrame.identity } }
	a.gripAt = function(alpha: number): CFrame
		return from * CFrame.new(0, 0, -what.speed * math.max(0, a.stepStart + alpha * a.stepDt - starts))
	end
	a.profile, a.owner, a.weapon, a.ultimate = by.profile, by.owner, by.weapon, what
	a.rewind, a.spares, a.most = by.rewind, true, what.targets
	return { attack = a, what = what }
end

-- One step of its flight, and where something solid ended it. solid: where a path first meets anything solid.
function Ultimates.fly(wave: Wave, dt: number, solid: (from: Vector3, to: Vector3) -> Vector3?): ({ Attack.Segment }, boolean, Vector3?)
	local a = wave.attack
	local segments, done = a:advance(dt)
	if #segments == 0 then
		return segments, done, nil
	end
	-- It leaves the blade in the attacker's view of the others and is in everybody's present soon after.
	a.rewind = if a.rewind then math.max(0, a.rewind - dt) else nil
	local first, last = segments[1], segments[#segments]
	local from, to = first.from.Position, last.to.Position
	local front = first.from.LookVector * (wave.what.size.Z / 2)
	local wall = solid(from, to + front)
	if not wall then
		return segments, done, nil
	end
	local way = (to - from).Magnitude
	local share = if way > 0 then math.clamp((wall - front - from).Magnitude / way, 0, 1) else 0
	if (wall - from).Magnitude <= front.Magnitude then
		share = 0
	end
	return a:stop(first.alpha0 + (last.alpha1 - first.alpha0) * share, segments), true, wall
end

return Ultimates
