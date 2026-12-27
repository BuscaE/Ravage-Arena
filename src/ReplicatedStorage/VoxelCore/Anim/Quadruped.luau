--!strict
--!native
--!optimize 2
-- Animates a body on four legs, a pure function of Pose.State like Biped. The gait alone decides where paws stand: one on the
-- ground moves against the body exactly as the ground does. Everything else (strikes, blows it takes) moves the trunk over
-- them, and the one paw it strikes with. Without a leg it limps on three, on two it drags the end that has none.

local Body = require(script.Parent.QuadrupedBody)
local Clip = require(script.Parent.Clip)
local Gait = require(script.Parent.Gait)
local Keys = require(script.Parent.Keys)
local Strain = require(script.Parent.Strain)
local Daze = require(script.Parent.Daze)
local Skeleton = require(script.Parent.Skeleton)
local Biped = require(script.Parent.Biped)
local Pose = require(script.Parent.Parent.Pose)
local Rig = require(script.Parent.Parent.Rig)
local Weapons = require(script.Parent.Parent.Weapons)
local Locomotion = require(script.Parent.Parent.Locomotion)

type State = Pose.State
type Posture = Body.Posture

local Quadruped = {}

local TAU = 2 * math.pi
local LEG = 2.25 -- studs; longer legs step slower
local TURN_STEP = 0.6 -- leg lengths from the middle of the body at which turning moves the paws
local FALL = 0.8 -- seconds a dying body is posed
local GLIDE = 0.09 -- seconds an interrupted action runs on
local MOVED = 1.7 -- leg lengths the pelvis is moved at most
local ON_WALL = 6 -- studs more than that when it goes up a wall
local LAY = 1.42 -- rad a body on its side is turned over
local FIRST, EACH = Body.FIRST, Body.EACH
local HAUNCH = 0.34 -- leg lengths

-- How far each leg is ahead, in cycles, and how long it stands, as a share of one. Order as Body.LEGS: front right, front
-- left, back right, back left. Walking the four follow one another, trotting two go diagonally, running the hind legs push
-- together and the forelegs catch. From one gait to the next no leg has to make up more than a third of a step.
local WALK, TROT, RUN = { 0.75, 1.25, 0.5, 0 }, { 0.5, 1, 0.5, 0 }, { 0.82, 0.7, 0.32, 0.2 }
local WALK_STANCE, TROT_STANCE, RUN_STANCE = 0.66, 0.46, 0.3
local LIMP_STANCE, CRAWL_STANCE = 0.62, 0.6

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

-- Strikes ---------------------------------------------------------------------------------------------------------
-- Trunk channels are added to what the body does; those of the paw that strikes say where it is, from where it stands at rest.
-- Written for the right forepaw, mirrored for the left.
local LAYOUT = { NAMES = Body.NAMES, new = Body.new, mirror = Body.mirror }
local function strike(data: Clip.Data): { [boolean]: Clip.Clip }
	return { [false] = Clip.load(data, false, LAYOUT), [true] = Clip.load(data, true, LAYOUT) }
end

local STRIKES: { [string]: { [boolean]: Clip.Clip } } = {
	-- The weight goes back onto the hind legs and the paw up beside the head, then it rakes across and down.
	Claw = strike(Keys.blow({ 0.45, 0.14, 0.4 }, {}, {
		Y = { 0.6, 0.02, 1, 0.04, 2, -0.08, 2.4, -0.08 }, Z = { 0.7, 0.2, 1, 0.16, 2, -0.16, 2.4, -0.12 },
		Yaw = { 0.7, -0.16, 1, -0.12, 2, 0.16, 2.4, 0.12 }, Pitch = { 0.7, 0.24, 1, 0.24, 2, -0.04, 2.4, -0.04 }, Roll = { 0.7, 0.14, 1, 0.12, 2, -0.12, 2.4, -0.08 },
		BendYaw = { 0.7, -0.3, 1, -0.24, 2, 0.34, 2.4, 0.28 }, BendPitch = { 0.7, 0.12, 2, -0.08 },
		HeadPitch = { 0.7, 0.1, 2, -0.1 }, Jaw = { 0.6, 0.25, 1, 0.5, 2.2, 0.3 }, TailYaw = { 0.7, 0.4, 2, -0.6 }, TailPitch = { 0.7, 0.3, 2, 0.1 },
		FrontRightX = { 0.6, 0.5, 1, 0.62, 1.5, 0.05, 2, -0.6, 2.35, -0.55 }, FrontRightY = { 0.6, 0.85, 1, 1.0, 1.5, 0.85, 2, 0.42, 2.35, 0.3 },
		FrontRightZ = { 0.6, -0.3, 1, -0.42, 1.5, -0.95, 2, -0.8, 2.35, -0.6 }, FrontRightPitch = { 0.6, 0.5, 1, 0.35, 1.5, -0.25, 2, 0.1 },
	})),
	-- Ducks behind its paws, jaws open, and thrusts the whole head forward; they shut on whatever is between them.
	-- Flat behind its paws, the haunches rocking, then stretched out through the air, and down on the forepaws.
	Pounce = strike(Keys.blow({ 0.7, 0.5, 0.75 }, {}, {
		Y = { 0.55, -0.19, 0.95, -0.2, 1.15, 0.12, 1.7, 0.02, 2.02, -0.08, 2.15, -0.17, 2.45, -0.1 }, Z = { 0.55, 0.34, 0.95, 0.38, 1.2, -0.12, 2.1, -0.2, 2.5, -0.08 },
		Pitch = { 0.55, -0.1, 0.95, -0.12, 1.12, 0.4, 1.5, 0.05, 1.9, -0.34, 2.15, -0.2, 2.5, -0.05 },
		Roll = { 0.45, 0, 0.55, 0.1, 0.65, -0.1, 0.75, 0.1, 0.85, -0.1, 0.95, 0 },
		BendPitch = { 0.55, 0.2, 0.95, 0.24, 1.15, -0.18, 1.6, -0.1, 2, 0.2, 2.4, 0.1 },
		HeadPitch = { 0.55, 0.05, 0.95, 0.05, 1.3, -0.1, 1.9, 0.2, 2.3, 0 }, Jaw = { 0.6, 0.2, 1, 0.5, 1.8, 0.9, 2.2, 0.3 },
		TailPitch = { 0.55, 0.5, 0.95, 0.6, 1.3, -0.2, 2, 0.3, 2.5, 0 }, TailYaw = { 0.5, 0.3, 0.65, -0.3, 0.8, 0.3, 0.95, 0 },
		FrontRightY = { 0.9, 0, 1.12, 0.5, 1.6, 0.7, 1.95, 0.05, 2.05, 0 }, FrontLeftY = { 0.9, 0, 1.14, 0.44, 1.6, 0.66, 1.92, 0.05, 2.05, 0 },
		FrontRightZ = { 0.5, -0.1, 0.9, -0.12, 1.2, -0.75, 1.6, -0.95, 2, -0.5, 2.5, -0.2 }, FrontLeftZ = { 0.5, -0.1, 0.9, -0.12, 1.24, -0.65, 1.6, -0.9, 2, -0.42, 2.5, -0.15 },
		FrontRightPitch = { 0.9, 0, 1.3, -0.4, 1.8, 0.2, 2.1, 0 }, FrontLeftPitch = { 0.9, 0, 1.3, -0.4, 1.8, 0.2, 2.1, 0 },
		BackRightY = { 1.04, 0, 1.25, 0.22, 1.7, 0.45, 2, 0.06, 2.08, 0 }, BackLeftY = { 1.06, 0, 1.28, 0.2, 1.7, 0.42, 2.02, 0.06, 2.1, 0 },
		BackRightZ = { 0.6, 0.02, 1, 0.1, 1.25, 0.95, 1.6, 0.7, 2, -0.1, 2.5, 0 }, BackLeftZ = { 0.6, 0.02, 1, 0.1, 1.28, 0.9, 1.6, 0.66, 2, -0.16, 2.5, 0 },
		BackRightPitch = { 1, 0, 1.3, 0.8, 1.8, 0.3, 2.05, 0 }, BackLeftPitch = { 1, 0, 1.3, 0.8, 1.8, 0.3, 2.05, 0 },
	})),
	-- On the wall it presses itself flat and looks over its back at whom it wants. Then as in Pounce, but down.
	Drop = strike(Keys.blow({ 1.3, 0.55, 0.85 }, {}, {
		Y = { 0.55, 0, 0.8, -0.2, 0.97, -0.24, 1.15, 0.1, 1.6, 0.02, 2.02, -0.1, 2.15, -0.2, 2.45, -0.1 }, Z = { 0.6, 0, 0.9, -0.12, 1.2, 0, 2.1, -0.2, 2.5, -0.08 },
		Pitch = { 1.4, 0, 1.7, -0.3, 1.95, -0.3, 2.15, -0.2, 2.5, -0.05 }, Roll = { 0.7, 0, 0.78, 0.08, 0.86, -0.08, 0.94, 0 },
		BendPitch = { 0.6, 0, 0.9, 0.2, 1.15, -0.2, 1.6, -0.1, 2, 0.2, 2.4, 0.1 },
		HeadPitch = { 0.5, 0, 0.68, 1.15, 0.97, 1.25, 1.2, 0.3, 1.9, 0.2, 2.3, 0 }, Jaw = { 0.66, 0, 0.8, 0.8, 1, 0.6, 1.8, 0.9, 2.2, 0.3 },
		TailPitch = { 0.1, 3.8, 0.25, 3.8, 0.5, 0.6, 0.9, 0.5, 1.3, -0.2, 2, 0.3, 2.5, 0 }, TailYaw = { 0.6, 0, 0.7, 0.4, 0.82, -0.4, 0.94, 0 },
		FrontRightY = { 0.98, 0, 1.15, 0.5, 1.6, 0.7, 1.95, 0.05, 2.05, 0 }, FrontLeftY = { 0.98, 0, 1.17, 0.44, 1.6, 0.66, 1.92, 0.05, 2.05, 0 },
		FrontRightZ = { 0.98, 0, 1.22, -0.7, 1.6, -0.95, 2, -0.5, 2.5, -0.2 }, FrontLeftZ = { 0.98, 0, 1.25, -0.62, 1.6, -0.9, 2, -0.42, 2.5, -0.15 },
		FrontRightPitch = { 0.98, 0, 1.3, -0.4, 1.8, 0.2, 2.1, 0 }, FrontLeftPitch = { 0.98, 0, 1.3, -0.4, 1.8, 0.2, 2.1, 0 },
		BackRightY = { 1.02, 0, 1.25, 0.22, 1.7, 0.45, 2, 0.06, 2.08, 0 }, BackLeftY = { 1.02, 0, 1.28, 0.2, 1.7, 0.42, 2.02, 0.06, 2.1, 0 },
		BackRightZ = { 1, 0, 1.25, 0.9, 1.6, 0.7, 2, -0.1, 2.5, 0 }, BackLeftZ = { 1, 0, 1.28, 0.86, 1.6, 0.66, 2, -0.16, 2.5, 0 },
		BackRightPitch = { 1, 0, 1.3, 0.8, 1.8, 0.3, 2.05, 0 }, BackLeftPitch = { 1, 0, 1.3, 0.8, 1.8, 0.3, 2.05, 0 },
	})),
	Bite = strike(Keys.blow({ 0.5, 0.12, 0.55 }, {}, {
		Y = { 0.7, -0.12, 1, -0.1, 1.6, 0.02, 2, 0.02, 2.4, -0.04 }, Z = { 0.7, 0.34, 0.95, 0.34, 2, -0.42, 2.3, -0.36 }, Pitch = { 0.7, -0.06, 1.5, 0.08, 2, 0.06 },
		BendPitch = { 0.7, 0.16, 1, 0.16, 2, -0.12, 2.4, -0.08 }, HeadPitch = { 0.7, 0.16, 1, 0.12, 2, -0.12, 2.4, -0.16 },
		Jaw = { 0.5, 0.5, 0.95, 0.85, 1.35, 0.85, 1.9, 0.02, 2.3, 0.04 }, HeadRoll = { 1, 0, 2.15, 0.2, 2.45, -0.22, 2.7, 0.08 }, TailPitch = { 0.7, 0.45, 2, -0.1 },
	})),
}

-- Lying on its left side, legs away from the body. The ground carries it, however deep Y asks for it.
local SIDE = Body.new()
SIDE[2], SIDE[6], SIDE[7], SIDE[10], SIDE[12], SIDE[14], SIDE[15] = -1, LAY, 0.1, -0.1, 0.35, -0.2, 1
for i = 0, 3 do
	local c = FIRST + EACH * i
	SIDE[c + 1], SIDE[c + 2], SIDE[c + 3] = 0.16, if i < 2 then -0.22 else 0.1, 0.5
end
local OTHER_SIDE = table.clone(SIDE)
Body.mirror(OTHER_SIDE)

-- Down on the side it is pushed to: how far the body is, and how far the legs have let go of the ground, which comes first.
local function lay(p: Posture, left: number, over: number, loose: number)
	local limp = if left >= 0 then SIDE else OTHER_SIDE
	Body.blend(p, limp, over, p, 1, FIRST - 2)
	Body.blend(p, limp, loose, p, FIRST - 1)
end

function Quadruped.new(spec: Skeleton.Spec): Biped.Animator
	local k = Body.build(spec)
	local L = k.leg
	local belly = k.belly / L -- how far the trunk can sink before it lies on the ground
	local span = (k.legs[3].ankle.Z - k.legs[1].ankle.Z) / L

	export type Pace = { speed: number, cadence: number, run: number, trot: number, moving: number }

	local function lost(missing: { [string]: boolean }): (number, number)
		local front, back = 0, 0
		for _, g in k.legs do
			if missing[g.name] then
				if g.front then
					front += 1
				else
					back += 1
				end
			end
		end
		return front, back
	end

	local function paceOf(s: State, gone: number): Pace
		local speed = math.sqrt(s.vel.X * s.vel.X + s.vel.Z * s.vel.Z) / L + TURN_STEP * math.abs(s.turn)
		return {
			speed = speed, trot = smooth((speed - 0.9) / 0.7), run = smooth((speed - 2.2) / 2.6),
			-- fewer legs take shorter steps
			cadence = (0.85 + 0.42 * speed) * (1 + 0.15 * gone) * math.sqrt(LEG / L),
			moving = smooth((speed - 0.1) / 0.6),
		}
	end

	-- What the body does by itself: standing, going, limping, crawling.
	local function base(s: State, p: Posture)
		local missing = s.missing
		local front, back = lost(missing)
		local gone = front + back
		local pace = paceOf(s, gone)
		local moving, whole = pace.moving, if gone == 0 then 1 else 0
		local run = pace.run * whole
		local at = (s.phase / TAU) % 1
		local swing, twice = math.sin(TAU * at), math.sin(2 * TAU * at)
		local breath = math.sin(s.time * 2.1)

		for i = 1, FIRST - 1 do
			p[i] = 0
		end
		-- Low between its shoulders, ready to spring. An end that has lost a leg sinks, one that has lost both lies.
		local function drop(count: number): number
			return if count == 0 then 0.2 else if count == 1 then (if gone == 2 then belly * 0.45 else 0.24) else belly + 0.02
		end
		local ahead, behind = drop(front), drop(back)
		if back == 2 then
			behind -= HAUNCH -- it sits on what is left of its thighs, which are thicker than its belly is low
		end
		if gone == 0 then
			ahead += 0.03 * (1 - run)
		end
		p[2] = -(ahead + behind) / 2 + 0.012 * breath * (1 - moving) + moving * mix(0.02, 0.05, run) * (if run > 0.5 then swing else twice)
		p[5] = math.atan2(behind - ahead, span)
		p[8] = 0.02 * breath * (1 - moving)
		p[10] = -0.08
		p[9] = 0.12 * math.sin(s.time * 0.7) * (1 - moving)
		p[13] = (0.3 * math.sin(s.time * 1.3) + 0.1 * math.sin(s.time * 3.1)) * (1 - moving) + 0.3 * swing * moving
		p[14] = mix(-0.25, 0.25, moving) + p[5] -- it does not drag behind a body that sits on its haunches
		-- walking the shoulders sway, running the back bends and stretches
		local sway = moving * (1 - run)
		p[6] += 0.04 * swing * sway
		p[7] += 0.09 * math.cos(TAU * at) * sway
		p[8] += 0.24 * math.cos(TAU * (at - 0.1)) * run * moving
		p[5] += 0.09 * math.sin(TAU * (at - 0.1)) * run * moving
		p[3] += 0.03 * run
		-- into a turn: the head first, then the back
		p[9] += math.clamp(0.14 * s.turn, -0.5, 0.5)
		p[7] += math.clamp(0.07 * s.turn, -0.3, 0.3)
		p[6] += math.clamp(0.02 * s.turn * pace.speed, -0.22, 0.22)
		p[13] += math.clamp(0.12 * s.turn, -0.5, 0.5)

		-- the legs that are left, in the order in which they step
		local step = 0
		for i, g in k.legs do
			local c = g.first
			if missing[g.name] then
				-- what is left of it is folded back along the body
				p[c], p[c + 1], p[c + 2], p[c + 3], p[c + 4], p[c + 5] = 0, 0.85, 0.75, 0.6, 0, 1
				-- and the body leans over it whenever it should have carried
				local when = math.max(0, math.sin(TAU * (at + 0.15))) ^ 2 * moving
				p[6] -= g.side * (if gone == 1 then 0.06 + 0.07 * when else 0.05)
				p[2] -= 0.05 * when
				continue
			end
			local offset, stance, lift
			if gone == 0 then
				offset = mix(mix(WALK[i], TROT[i], pace.trot), RUN[i], pace.run)
				stance = mix(mix(WALK_STANCE, TROT_STANCE, pace.trot), RUN_STANCE, pace.run)
				lift = mix(mix(0.14, 0.2, pace.trot), 0.3, pace.run)
			else
				offset = step / (4 - gone)
				stance = if gone == 1 then LIMP_STANCE else CRAWL_STANCE
				lift = if gone == 1 then 0.18 else 0.12
			end
			step += 1
			local own = (at + offset) % 1
			local z = Gait.stride(own, stance)
			local time = stance / pace.cadence -- seconds a paw stands
			-- a single leg of a pair comes under the middle
			local alone = (g.front and front == 1) or (not g.front and back == 1)
			local x0 = if g.front then 0.05 else 0
			if alone then
				x0 -= 0.55 * math.abs(g.ankle.X - k.middle.X) / L
			end
			local z0 = if g.front then -0.04 else 0.14 * (1 - moving)
			if gone == 2 then
				z0 += if g.front then -0.35 else 0.25 -- they pull, or push, far from the body
			end
			-- Halfway through its stand it is at h; from there it goes with the ground, which turns and slides under the body.
			local hx, hz = g.ankle.X - k.middle.X + x0 * g.side * L, g.ankle.Z - k.middle.Z + z0 * L
			local vx, vz, turn = s.vel.X, s.vel.Z, s.turn * time * z
			local cos, sin = math.cos(turn), math.sin(turn)
			local straight = if math.abs(turn) > 1e-3 then sin / s.turn else time * z
			local bent = if math.abs(turn) > 1e-3 then (1 - cos) / s.turn else 0
			p[c] = x0 + (hx * (cos - 1) + hz * sin + straight * vx + bent * vz) / L * g.side
			p[c + 2] = z0 + (hz * (cos - 1) - hx * sin + straight * vz - bent * vx) / L
			p[c + 1], p[c + 3], p[c + 4], p[c + 5] = 0, 0, -turn * g.side, 0
			if own > stance then
				local u = (own - stance) / (1 - stance)
				local up = math.min(1, pace.speed / 0.35) -- also a slow paw leaves the ground
				p[c + 1] = lift * up * 4 * u * (1 - u)
				p[c + 3] = 0.7 * up * math.sin(math.pi * u) ^ 2 * (1 - 0.6 * u)
			end
		end

		-- the last blow it took
		local f = s.flinch
		if f then
			local t = s.time - f.at
			if t > 0 and t < 1.2 then
				local away, left = math.cos(f.yaw) * f.power, math.sin(f.yaw) * f.power
				local hit, late = Strain.pulse(t, 0.05), Strain.pulse(t - 0.03, 0.12)
				p[1] -= 0.08 * left * late
				p[2] -= 0.07 * f.power * late
				p[3] += 0.1 * away * late
				p[7] += 0.3 * left * hit
				p[8] += 0.16 * away * hit
				p[6] += 0.12 * left * late
				p[9] += 0.35 * left * late
				p[10] += 0.3 * away * late
				p[12] += 0.6 * f.power * late
			end
		end
	end

	local posture: (State, Pose.Action, number, Posture, number) -> number

	-- The same body before it lost the limb this action is about.
	local function before(s: State, action: Pose.Action): State
		if not s.missing[action.limb] then
			return s
		end
		local state = table.clone(s)
		state.missing = table.clone(s.missing)
		state.missing[action.limb] = nil
		return state
	end

	-- What an action starts out of: the one it interrupted, running out over a moment, or the body's own posture. Returns the
	-- height above the ground, studs, as all of these do.
	local function origin(s: State, action: Pose.Action, t: number, out: Posture, depth: number): number
		if action.kind == "Stagger" and action.move == "LimbLost" then
			s = before(s, action)
		end
		local from = action.from
		if from and depth <= 4 then
			return posture(s, from, (action.fromT or 0) + GLIDE * (1 - math.exp(-t / GLIDE)), out, depth + 1)
		end
		base(s, out)
		return 0
	end

	-- In a leap it is carried and does not run, nor where a blow has ended one: what is left of its speed is what the legs have to do.
	local function leaping(s: State, action: Pose.Action, t: number): State
		local from = action.from
		if action.kind ~= "Attack" and from then
			action, t = from, (action.fromT or 0) + t
		end
		local move = if action.kind == "Attack" then Weapons.get(action.weapon).moves[action.move :: string] else nil
		if not move or not move.rush or t <= action.startup or s.vel.Z >= 0 then
			return s
		end
		s = table.clone(s)
		s.vel = Vector3.new(s.vel.X, 0, math.min(0, s.vel.Z + move.rush.distance / move.active))
		return s
	end

	-- On a wall it goes as on the ground, only that the ground stands upright and it goes faster than its place on the map says.
	local function onWall(s: State, action: Pose.Action, t: number): State
		local _, on, high = Locomotion.climbed(action, t)
		if on <= 0 or t >= action.startup then
			return s
		end
		local _, _, before = Locomotion.climbed(action, t - 0.02)
		local rush = Weapons.get(action.weapon).moves[action.move :: string].rush :: Weapons.Rush
		s = table.clone(s)
		s.vel, s.turn, s.phase = Vector3.new(0, 0, -on * (high - before) / 0.02 * (rush.climb :: Weapons.Climb).height), 0, TAU * 2.6 * t
		return s
	end

	-- How the ground under its paws is turned: up the wall it climbs, and back while it leaps or falls from there.
	local function tipOf(s: State): CFrame?
		local action, t, share = s.action, s.actionT, 1
		if action and action.kind ~= "Attack" and action.from then
			share, action, t = 1 - smooth(t / math.min(0.25, action.duration)), action.from, action.fromT or 0
		end
		if not action or action.kind ~= "Attack" or share <= 0 then
			return nil
		end
		local turned, on = Locomotion.climbed(action, t)
		if turned <= 0 and on <= 0 then
			return nil
		end
		local look = s.frame.LookVector
		local yaw = ((action.yaw or 0) - math.atan2(-look.X, -look.Z) + math.pi) % TAU - math.pi
		local rush = Weapons.get(action.weapon).moves[action.move :: string].rush :: Weapons.Rush
		local foot = CFrame.new(k.middle.X, 0, k.middle.Z)
		return foot * CFrame.Angles(0, yaw * turned * share, 0) * CFrame.new(0, 0, -(rush.climb :: Weapons.Climb).gap * on * share)
			* CFrame.Angles(math.pi / 2 * on * share, 0, 0) * foot:Inverse()
	end

	-- out is what an action wants; over the first `into` seconds it comes out of what was there before.
	local function enter(s: State, action: Pose.Action, t: number, into: number, out: Posture, high: number, depth: number): number
		if t >= into then
			return high
		end
		local old = Body.new()
		local was = origin(s, action, t, old, depth)
		local share = smooth(t / into)
		Body.blend(old, out, share, out)
		return mix(was, high, share)
	end

	local function attack(s: State, action: Pose.Action, t: number, p: Posture, depth: number): number
		local w = Weapons.get(action.weapon)
		local move = w.moves[action.move :: string]
		local clips = STRIKES[action.move :: string]
		local stopped = if action.stopAt then t - action.stopAt else -1
		if clips then
			local at = math.min(t, action.stopAt or math.huge)
			local x = if at < action.startup then at / action.startup
				elseif at < action.startup + move.active then 1 + (at - action.startup) / move.active
				else 2 + (at - action.startup - move.active) / move.recovery
			local share = 1
			if stopped > 0 then
				if x > 1 and x <= 2 then
					x -= math.min(x - 1 + 0.15, 0.5) * (1 - math.exp(-stopped / 0.08)) -- thrown back the way it came
				end
				local left = action.duration - (action.stopAt :: number)
				share = 1 - (if move.rush then smooth(stopped / 0.28) else smooth((stopped - 0.3 * left) / (0.7 * left))) -- out of a leap it lands on its paws
			end
			local clip = clips[action.limb == "FrontLeftLeg"]
			local q = Body.new()
			Clip.sample(clip, x, q)
			local aim = math.clamp(action.pitch, move.arc.pitchMin, move.arc.pitchMax)
			local reach = smooth(x / 0.8) * (1 - smooth((x - 2.2) / 0.7)) * share
			for i = 1, FIRST - 1 do
				p[i] += q[i] * share
			end
			p[5] += 0.35 * aim * reach
			p[10] += 0.4 * aim * reach
			local paw = smooth(x / 0.45) * (1 - smooth((x - 2.25) / 0.7)) * share
			if move.rush and move.rush.climb then
				paw *= smooth((x - 0.98) / 0.14) -- until then they hold on to the wall
			end
			for _, g in k.legs do
				if g.name == action.limb or (move.rush and not s.missing[g.name]) then -- in a leap all four leave the ground
					local c = g.first
					-- aimed higher or lower it turns about the shoulder
					local y, z = q[c + 1] - 1, q[c + 2]
					local cos, sin = math.cos(aim * 0.8), math.sin(aim * 0.8)
					q[c + 1], q[c + 2] = 1 + y * cos - z * sin, y * sin + z * cos
					for i = c, c + EACH - 1 do
						p[i] = mix(p[i], q[i], paw)
					end
				end
			end
		end
		local dazed, since = Daze.of(action, move, t)
		if since > 0 then
			Daze.quadruped(p, dazed, since)
		end
		return enter(s, action, t, (if action.from then 0.6 else 0.3) * action.startup, p, 0, depth)
	end

	local function stagger(s: State, action: Pose.Action, t: number, p: Posture, depth: number): number
		local why = action.move
		local x = t / action.duration
		if why == "Feint" then
			return enter(s, action, t, action.duration, p, 0, depth)
		end
		local yaw = action.yaw or 0
		local away, left = math.cos(yaw), math.sin(yaw)
		if why == "Knockdown" then
			lay(p, left, smooth(t / 0.32) * (1 - smooth((x - 0.58) / 0.3)), smooth(t / 0.14) * (1 - smooth((x - 0.74) / 0.26)))
			return enter(s, action, t, 0.12, p, 0, depth)
		end
		local hard = math.clamp(action.duration / 0.5, 0.4, 1.3)
		local peak = 0.16 * action.duration
		local hit, late = Strain.pulse(t, 0.5 * peak) * hard, Strain.pulse(t, peak) * hard
		if why == "LimbLost" then
			-- the end that has lost its leg goes down before the others take the weight
			for _, g in k.legs do
				if g.name == action.limb then
					p[5] += (if g.front then -0.25 else 0.2) * late
					p[6] -= 0.3 * g.side * late
					p[2] -= 0.12 * late
				end
			end
			p[12] += 0.8 * late
			p[10] += 0.35 * hit
			return enter(s, action, t, 0.22, p, 0, depth)
		elseif why == "Parried" then
			p[5] += 0.3 * late -- thrown up by the forelegs
			p[8] += 0.15 * hit
			away = 1
		end
		p[1] -= 0.12 * left * late
		p[2] -= 0.1 * late
		p[3] += 0.22 * away * late
		p[4] += 0.12 * left * late
		p[5] += 0.08 * away * late
		p[6] += 0.16 * left * late
		p[7] += 0.32 * left * hit
		p[9] += 0.4 * left * late
		p[10] += 0.35 * away * hit
		p[12] += 0.7 * late
		p[13] -= 0.5 * left * late
		return enter(s, action, t, 0.08, p, 0, depth)
	end

	posture = function(s: State, action: Pose.Action, t: number, p: Posture, depth: number): number
		base(if action.kind == "Attack" then onWall(leaping(s, action, t), action, t) else leaping(s, action, t), p)
		if action.kind == "Attack" then
			return attack(s, action, t, p, depth)
		elseif action.kind == "Stagger" then
			return stagger(s, action, t, p, depth)
		elseif action.kind == "Death" then
			lay(p, math.sin(action.yaw or 0), smooth(t / (0.85 * FALL)), smooth(t / 0.3))
			return enter(s, action, t, 0.12, p, 0, depth)
		end
		return 0
	end

	local rump = Vector3.new(k.middle.X, 0.5 * L, k.pelvis.Z + 0.55 * L) -- the lowest of it in a body that stands upright
	return {
		animate = function(s: State): (Rig.Poses, number?, { [string]: CFrame }?)
			local p = Body.new()
			local high = 0
			if s.action then
				high = posture(s, s.action, s.actionT, p, 1)
			else
				base(s, p)
			end
			local tip = tipOf(s)
			local locals, grips, low = Body.pose(k, p, s.missing, tip)
			-- Pose.solve puts the lowest paw on the ground; here it is known how high that is meant to be. A body that turns up a wall
			-- does so about its middle: what is behind that goes down, but not into the ground.
			if tip then
				low += math.max(0, -math.max(0, s.air) - math.min(low, (tip * rump).Y))
			end
			return locals, (if #s.supports > 0 then low else 0) + high, grips
		end,
		gait = function(s: State, _move: Vector3, _turn: number, dt: number): number
			local front, back = lost(s.missing)
			return TAU * paceOf(s, front + back).cadence * dt
		end,
		STRIDE = 1.8 * L,
		shift = MOVED * L + ON_WALL,
		fall = FALL,
	}
end

return Quadruped
