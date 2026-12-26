--!strict
-- What harms a body without a hand behind it: the dangers of an arena. A solid thing that moves is an attack like any other,
-- only its path is a formula; fire, steam and an explosion have a shape instead and take what is in it at one moment. The
-- arena commits both like blows (Arena.strike, Arena.harm). Pure.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Attack = require(Core.Attack)
local Weapons = require(Core.Weapons)

-- Whether a point (world) is in it, as a rank: the lowest ones are taken first. nil: outside.
export type Inside = (at: Vector3) -> number?
export type Solid = {
	what: string, -- the kind of danger; told where a blow has its weapon
	profile: Weapons.DamageProfile,
	boxes: { Weapons.Box },
	at: (t: number) -> CFrame, -- where it is so many seconds after it began
	time: number, -- seconds in which it harms
	-- Not part of the path: who set it off (a body of the arena), and who is told whom it met, and how many voxels that cost.
	by: any?, met: ((body: any, voxels: number) -> ())?,
}
export type Shape = {
	what: string, profile: Weapons.DamageProfile,
	inside: Inside,
	bounds: { at: CFrame, size: Vector3 }?, -- a box around all of it: limbs outside are not looked at
	most: number?, -- voxels at most
	skin: boolean?, -- only those that lie open: what eats its way in from outside
	velocity: Vector3?, -- studs/s, of what comes loose
	by: any?,
}

local Harm = {}

-- From the middle outwards, each.
function Harm.box(at: CFrame, size: Vector3): Inside
	local half = size / 2
	return function(p: Vector3): number?
		local q = at:PointToObjectSpace(p):Abs()
		return if q.X <= half.X and q.Y <= half.Y and q.Z <= half.Z then (q / half).Magnitude else nil
	end
end

function Harm.ball(at: Vector3, radius: number): Inside
	return function(p: Vector3): number?
		local d = (p - at).Magnitude
		return if d <= radius then d else nil
	end
end

-- Upright; at: the middle of its lower face.
function Harm.disc(at: Vector3, radius: number, height: number): Inside
	return function(p: Vector3): number?
		local q = p - at
		local d = math.sqrt(q.X * q.X + q.Z * q.Z)
		return if d <= radius and q.Y >= 0 and q.Y <= height then d else nil
	end
end

-- The attack that sweeps a solid thing. It begins with the step in which the arena first advances it.
function Harm.launch(id: number, spec: Solid): Attack.Attack
	assert(spec.time > 0 and #spec.boxes > 0, "a danger needs a time and a shape")
	local a = Attack.new(id, Attack.SWINGS.Waist, CFrame.identity)
	a.startup, a.active, a.recovery = 0, spec.time, 0
	a.boxes, a.profile, a.danger = spec.boxes, spec.profile, spec.what
	a.spares = true -- spikes under a corpse would cut it up again and again
	a.gripAt = function(alpha: number): CFrame
		return spec.at(math.clamp(a.stepStart + alpha * a.stepDt, 0, spec.time))
	end
	return a
end

-- Where a danger pushes whoever it has harmed: away from its middle, or along what it does to the loose voxels; a push that has
-- no direction on the ground goes against their back.
function Harm.away(attack: Attack.Attack, stands: CFrame, velocity: Vector3): Vector3
	local gripAt = attack.gripAt
	local middle = Vector3.zero
	for _, box in if gripAt then attack.boxes else {} do
		middle += box.offset.Position / #attack.boxes
	end
	local way = (if gripAt then stands.Position - gripAt(1) * middle else velocity) * Vector3.new(1, 0, 1)
	return if way.Magnitude > 0.1 then way.Unit else -stands.LookVector
end

-- One that takes a shape at one moment.
function Harm.touch(id: number, what: string, profile: Weapons.DamageProfile): Attack.Attack
	local a = Attack.new(id, Attack.SWINGS.Waist, CFrame.identity)
	a.profile, a.danger = profile, what
	return a
end

return Harm
