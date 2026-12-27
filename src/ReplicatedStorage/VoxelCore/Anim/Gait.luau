--!strict
--!native
--!optimize 2
-- What a body does by itself: standing, walking and running in any direction, hopping on one leg. A foot on the ground
-- moves against the body exactly as the ground does, so it stays where it was put; the clips add how high it is lifted,
-- how it rolls, and what the rest of the body does.

local Posture = require(script.Parent.Posture)
local Clip = require(script.Parent.Clip)
local Library = require(script.Parent.Library)
local Skeleton = require(script.Parent.Skeleton)
local Pose = require(script.Parent.Parent.Pose)

type State = Pose.State

-- How one moves at a speed, everything in leg lengths, seconds and gait cycles.
export type Pace = {
	speed: number, -- of the feet over the ground, turning included
	ahead: number, aside: number, -- direction of travel: 1 forward, 1 to the right
	cadence: number, -- cycles per second
	stance: number, -- share of a cycle a foot stands
	run: number, -- 0 walk .. 1 run
	moving: number, -- 0 standing .. 1 on the way
}

local TAU = 2 * math.pi
local TURN_STEP = 0.3 -- leg lengths from the middle of the body at which turning moves the feet
local LEG = 2.8 -- studs; longer legs step slower
-- One leg, see Locomotion: seconds of the landing, studs the body reports to sink before it takes off, gravity of a hop.
local LAND, SINK, GRAVITY = 0.1, 0.2, 55
local TAKE_OFF = 4 -- studs/s upwards at which a sunk body is not standing up but leaving the ground

local Gait = {}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- The clips of a body's own kind say at what speed (leg lengths per second) they belong, how many cycles they make there
-- and how long a foot stands; every man has the numbers below.
local function own(k: Skeleton.Skeleton, speed: number, aside: number): (number, number, number)
	local slow, fast = Library.get(`{k.kind}_Walk`).info, Library.get(`{k.kind}_Run`).info
	local run = smooth((speed - slow.Speed) / (fast.Speed - slow.Speed))
	local cadence = if speed < slow.Speed then slow.Cadence * (0.55 + 0.45 * speed / slow.Speed)
		else slow.Cadence + (fast.Cadence - slow.Cadence) * (speed - slow.Speed) / (fast.Speed - slow.Speed)
	return run, cadence * (1 + 0.3 * aside * aside), slow.Stance + (fast.Stance - slow.Stance) * run
end

function Gait.pace(k: Skeleton.Skeleton, vel: Vector3, turn: number): Pace
	local leg = k.leg
	local along = math.sqrt(vel.X * vel.X + vel.Z * vel.Z) / leg
	local speed = along + TURN_STEP * math.abs(turn)
	local ahead, aside = 0, 0
	if along > 1e-3 then
		local share = math.min(1, along / 0.4) / (along * leg)
		ahead, aside = -vel.Z * share, vel.X * share
	end
	local run = smooth((speed - 1.9) / 1.7)
	local cadence, stance = (0.85 + 0.16 * speed) * (1 + 0.45 * aside * aside) * math.sqrt(LEG / leg), 0.62 - 0.24 * run
	if k.kind then
		run, cadence, stance = own(k, speed, aside)
	end
	return {
		speed = speed, ahead = ahead, aside = aside, run = run, cadence = cadence, stance = stance,
		moving = smooth(if k.kind then (speed - 0.04) / 0.5 else (speed - 0.1) / 0.7),
	}
end

-- Radians the gait advances in dt.
function Gait.advance(k: Skeleton.Skeleton, vel: Vector3, turn: number, dt: number): number
	return TAU * Gait.pace(k, vel, turn).cadence * dt
end

-- Position of a foot along the way of its step, -0.5 (behind) .. 0.5: straight back while it stands, forward in between.
-- The speed at which it touches down is that of the ground.
local function stride(at: number, stance: number): number
	if at < stance then
		return 0.5 - at / stance
	end
	local p = (at - stance) / (1 - stance)
	local slope = -(1 - stance) / stance
	return (3 - 2 * p) * p * p - 0.5 + slope * p * (1 + p * (2 * p - 3))
end

Gait.stride = stride

-- How high a heavy limb is between two steps, 0..1: up at once, down onto the ground without braking.
local function arch(u: number): number
	return math.sin(math.pi * u) ^ 0.75
end

local walk, run = Posture.new(), Posture.new()
local landed, off = Posture.new(), Posture.new()

-- Stretches a clip's cycle so that its feet stand as long as the pace says.
local function warp(clip: Clip.Clip, at: number, stance: number): number
	local own = clip.info.Stance
	return if at < stance then at / stance * own else own + (at - stance) / (1 - stance) * (1 - own)
end

-- The clip of the weapon, or the one for empty hands: how one stands then depends on the arms that are left. A body of a
-- kind of its own has its own.
local function clipOf(k: Skeleton.Skeleton, s: State, name: string, mirror: boolean, tuned: boolean?): Clip.Clip
	if k.kind then
		return Library.get(`{k.kind}_{name}`)
	end
	if s.weapon then
		local full = `{s.weapon}_{name}`
		return (if tuned then Library.tuned(full, mirror) else nil) or Library.get(full, mirror)
	end
	local right, left = s.missing.RightArm, s.missing.LeftArm
	return Library.get((if right and left then "Armless_" elseif right or left then "OneArm_" else "Unarmed_") .. name, mirror)
end

-- How much a body is carried off the fight, and by which share of a cycle the left foot is ahead of the right one.
local function carriedOf(pace: Pace): number
	return pace.run * smooth(pace.ahead * 1.4 - 0.3)
end
local function apartOf(k: Skeleton.Skeleton, pace: Pace): number
	local apart = 0.5 - 0.22 * pace.aside
	if k.kind then
		apart += (Library.get(`{k.kind}_Run`).info.Feet - 0.5) * carriedOf(pace) -- it leaps off both feet
	end
	return apart
end

-- Two legs. Returns how much of the posture is locomotion.
local function steps(k: Skeleton.Skeleton, s: State, vel: Vector3, mirror: boolean, pace: Pace, p: Posture.Posture, tuned: boolean?): number
	local moving = pace.moving
	if moving <= 0 then
		return 0
	end
	local at = (s.phase / TAU) % 1
	local body = if mirror then at + 0.5 else at
	Clip.sample(clipOf(k, s, "Walk", mirror, tuned), body, walk)
	Clip.sample(clipOf(k, s, "Run", mirror, tuned), body, run)
	Posture.blend(walk, run, pace.run, walk, 1, 12)
	-- the weapon is only carried off the fight when running ahead, and only then the other hand may let go of it
	local carried = carriedOf(pace)
	Posture.blend(walk, run, carried, walk, 13, 26)
	Posture.blend(walk, run, carried, walk, 37, 38)
	Posture.blend(p, walk, moving, p, 1, 26)
	Posture.blend(p, walk, moving, p, 37, 38)

	-- Diagonals are walked with turned hips, straight sideways steps with the hips in front.
	local hips = -1.24 * pace.ahead * pace.aside * moving
	p[4] += hips
	p[7] -= 0.85 * hips

	local walking, running = Library.get("Move_Walk"), Library.get("Move_Run")
	if tuned then
		walking, running = Library.tuned("Move_Walk") or walking, Library.tuned("Move_Run") or running
	end
	local lift = if k.kind then moving else math.min(1, pace.speed / 1.2)
	local apart, raise = apartOf(k, pace), 0
	if k.kind then
		local slow, fast = Library.get(`{k.kind}_Walk`).info.Step, Library.get(`{k.kind}_Run`).info.Step
		raise = slow + (fast - slow) * pace.run
	end
	local time = pace.stance / pace.cadence -- seconds a foot stands
	for _, g in k.legs do
		local c = g.first
		local own = (at + (if g.side > 0 then 0 else apart)) % 1
		local z = stride(own, pace.stance)
		-- both feet take the right one's channels
		Clip.sample(walking, warp(walking, own, pace.stance), walk, 27, 31)
		Clip.sample(running, warp(running, own, pace.stance), run, 27, 31)
		Posture.blend(walk, run, pace.run, walk, 27, 31)
		if k.kind and own > pace.stance then
			walk[28] = raise * arch((own - pace.stance) / (1 - pace.stance))
		end
		-- where the foot is halfway through its step, and how fast the body passes over that point
		local x0 = p[c] + (walk[27] + 0.05 * math.abs(pace.aside) - p[c]) * moving
		local z0 = p[c + 2] * (1 - moving)
		local hx, hz = g.ankle.X - k.pelvis.X + x0 * g.side * k.leg, g.ankle.Z - k.pelvis.Z + z0 * k.leg
		local vx, vz = vel.X + s.turn * hz, vel.Z - s.turn * hx
		p[c] = x0 + vx * time * z / k.leg * g.side
		p[c + 1] = p[c + 1] * (1 - moving) + walk[28] * lift * g.rise
		p[c + 2] = z0 + vz * time * z / k.leg
		p[c + 3] = p[c + 3] * (1 - moving) + walk[30] * lift * g.tilt * pace.ahead
		p[c + 4] += (walk[31] - p[c + 4]) * moving - (hips + s.turn * time * z) * g.side
	end
	return moving
end

-- The hands of a body that goes on its knuckles: one on the ground stays where it was put, like a foot; in between it is
-- carried forwards. Their places, beats and heights are in the clips' info, in leg lengths and cycles. p: with all that moves
-- the trunk in it.
function Gait.knuckles(k: Skeleton.Skeleton, s: State, vel: Vector3, pace: Pace, p: Posture.Posture)
	if not k.kind then
		return
	end
	local home, slow, fast = Library.get(`{k.kind}_Idle`).info, Library.get(`{k.kind}_Walk`).info, Library.get(`{k.kind}_Run`).info
	if not home.HandZ then
		return
	end
	p[38] = 1 -- both hands are on the ground, see Moves
	local trunk = Skeleton.trunk(k, p)
	local function by(name: string): number
		return slow[name] + (fast[name] - slow[name]) * pace.run
	end
	local at, stance, first, apart, high = (s.phase / TAU) % 1, by("Hands"), by("Lead"), by("Pair"), by("Lift")
	local time = stance / pace.cadence
	for _, arm in k.arms do
		if s.missing[arm.name] then
			continue
		end
		local own = (at - first - (if arm.side > 0 then 0 else apart)) % 1
		local z, up = stride(own, stance), 0
		if own > stance then
			local u = (own - stance) / (1 - stance)
			up = arch(u) * pace.moving
		end
		local hx = home.HandX * arm.side * k.leg
		local hz = (home.HandZ + (by("Ahead") - home.HandZ) * pace.moving) * k.leg
		local vx, vz = vel.X + s.turn * hz, vel.Z - s.turn * hx
		local hand = Vector3.new(k.pelvis.X + hx + vx * time * z, arm.under + up * high * k.leg, k.pelvis.Z + hz + vz * time * z)
		-- in the air the fist hangs back from the wrist
		Skeleton.plant(arm, p, trunk, hand, CFrame.Angles(0, -home.HandYaw * arm.side - s.turn * time * z, 0) * CFrame.Angles(Skeleton.BACK - 0.6 * up, 0, 0))
	end
end

local beats: { [string]: number } = {}
-- Where in the cycle (0..1) each limb that carries the body comes down on the ground. The table is used again.
function Gait.beats(k: Skeleton.Skeleton, s: State): { [string]: number }
	table.clear(beats)
	local right, left = s.missing.RightLeg, s.missing.LeftLeg
	if (right or left) and not k.limps then
		return beats -- it hops or drags itself
	end
	local pace = Gait.pace(k, s.vel, s.turn)
	if not right then
		beats.RightLeg = 0
	end
	if not left then
		beats.LeftLeg = (1 - apartOf(k, pace)) % 1
	end
	if k.kind and Library.get(`{k.kind}_Idle`).info.HandZ then
		local slow, fast = Library.get(`{k.kind}_Walk`).info, Library.get(`{k.kind}_Run`).info
		local first = slow.Lead + (fast.Lead - slow.Lead) * pace.run
		if not s.missing.RightArm then
			beats.RightArm = first % 1
		end
		if not s.missing.LeftArm then
			beats.LeftArm = (first + slow.Pair + (fast.Pair - slow.Pair) * pace.run) % 1
		end
	end
	return beats
end

-- One leg. Hop_Cycle has three stretches: landing, bending and pushing off, flight. Which one it is in, and how far, is
-- read off the body's height, so the leg pushes when the body rises and reaches when it falls.
local function hop(k: Skeleton.Skeleton, s: State, left: boolean, p: Posture.Posture): number
	-- clips stand on the right leg
	local idle = Library.get(if s.weapon then "Hop_Idle" else "Hop_Unarmed", left)
	Clip.sample(idle, s.time / idle.length, walk)
	local at, on, trail = 0, 1, 0
	local hasty, sunk = 0, 0 -- a quick step to find one's balance leaves no time to swing the arms back first
	if s.air > 0 or (s.air == 0 and s.rise > TAKE_OFF) then -- it passes 0 as it leaves the ground
		local u = 0.5 - 0.5 * s.rise / math.sqrt(s.rise * s.rise + 2 * GRAVITY * s.air)
		at = 2 + u
		trail = 0.05 * math.sin(TAU * u)
	else
		-- standing again some time after the last landing
		on = 1 - smooth((s.landed - LAND - 0.02) / 0.3)
		at = math.min(1, s.landed / LAND)
		if s.air < 0 then
			sunk = math.min(1, -s.air / SINK)
			sunk += (1 - sunk) * math.clamp((s.rise - TAKE_OFF) / TAKE_OFF, 0, 1)
			on = math.max(on, smooth(3 * sunk))
			at = 1 + sunk
			hasty = smooth((-s.rise - 1.8) / 1.4)
		end
	end
	if on > 0 then
		Clip.sample(Library.get("Hop_Cycle", left), at, run)
		if hasty > 0 then
			Clip.sample(Library.get("Hop_Cycle", left), 1, landed, 13, 26)
			Clip.sample(Library.get("Hop_Cycle", left), 2, off, 13, 26)
			Posture.blend(landed, off, smooth(sunk), landed, 13, 26)
			Posture.blend(run, landed, hasty, run, 13, 26)
		end
		Posture.blend(walk, run, on, walk)
	end
	Posture.blend(p, walk, 1, p, 1, 12)
	-- the free arm balances, the armed one keeps the weapon up and gives with the body
	for _, arm in k.arms do
		local first = arm.first
		if arm.name ~= s.hand and p[38] < 0.5 then
			Posture.blend(p, walk, 1, p, first, first + 6)
		else
			-- a hand that hangs low comes up, or the weapon would touch the ground at every landing
			p[first + 1] += 0.35 * (walk[2] + 0.1) + 0.7 * math.max(0, -0.3 - p[first + 1])
		end
	end
	Posture.blend(p, walk, 1, p, 27, 36)
	-- the foot trails after the push and reaches ahead to land
	for _, g in k.legs do
		if not s.missing[g.name] then
			p[g.first] -= s.vel.X * trail / k.leg * g.side
			p[g.first + 2] -= s.vel.Z * trail / k.leg
		end
	end
	return on
end

-- Nobody near: some weapons are put down. The feet go to their places one after the other.
local function ease(s: State, mirror: boolean, p: Posture.Posture)
	if not s.weapon or not Library.own(`{s.weapon}_Rest`) or s.missing.LeftLeg or s.missing.RightLeg then
		return
	end
	local rest = Library.get(`{s.weapon}_Rest`, mirror)
	Clip.sample(rest, s.time / rest.length, walk)
	local u = math.min(1, ((s.rested or 0) - Pose.EASE) / (Pose.EASED - Pose.EASE))
	Posture.blend(p, walk, smooth(u), p, 1, 26)
	Posture.blend(p, walk, smooth(u), p, 37, 38)
	for i = 0, 1 do
		local c, own = Posture.RightLeg + 5 * i, math.clamp((u - 0.35 * i) / 0.65, 0, 1)
		Posture.blend(p, walk, smooth(own), p, c, c + 4)
		p[c + 1] += 0.06 * (4 * own * (1 - own)) ^ 2
	end
end

-- The weapon has grown to a giant's: it is carried upright, standing or going, and presses the body down.
local function bear(s: State, mirror: boolean, p: Posture.Posture)
	local grown = s.grown or 0
	if grown <= 0 or not s.weapon or not Library.own(`{s.weapon}_Grown`) then
		return
	end
	local clip, u = Library.get(`{s.weapon}_Grown`, mirror), smooth(grown)
	Clip.sample(clip, s.time / clip.length, walk)
	p[2] += 0.5 * (walk[2] - p[2]) * u
	Posture.blend(p, walk, 0.6 * u, p, 7, 12)
	Posture.blend(p, walk, u, p, 13, 26)
	Posture.blend(p, walk, u, p, 37, 38)
end

-- Fills in the posture of a body that only stands or goes; vel: what its legs have to walk. Returns the share of it that the legs need for that and
-- that an action must leave alone. tuned: hips and feet of the body that decides where a blow goes, see Library.tuned.
function Gait.base(k: Skeleton.Skeleton, s: State, vel: Vector3, pace: Pace, p: Posture.Posture, tuned: boolean?): number
	-- clips have the weapon in the right hand; those for one arm have lost the right one
	local mirror = if k.kind then false elseif s.weapon then s.hand == "LeftArm" else s.missing.LeftArm == true and not s.missing.RightArm
	local idle = clipOf(k, s, "Idle", mirror, tuned)
	Clip.sample(idle, s.time / idle.length, p)
	if s.rested and s.rested > Pose.EASE and not tuned then
		ease(s, mirror, p)
	end
	if (s.missing.LeftLeg or s.missing.RightLeg) and not k.limps then
		return hop(k, s, s.missing.RightLeg == true, p)
	end
	local legs = steps(k, s, vel, mirror, pace, p, tuned)
	if not tuned then
		bear(s, mirror, p)
	end
	return legs
end

return Gait
