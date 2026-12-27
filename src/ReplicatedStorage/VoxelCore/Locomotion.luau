--!strict
-- How a body travels, on two legs or one. Pure and deterministic: no services, no clock, no randomness. Player capsules,
-- server fighters and tests run this same machine.
--
-- On one leg nothing travels while the foot is down: load (the leg bends), take-off, a ballistic flight whose direction
-- was fixed at take-off, landing. Height alone tells an observer which of these a body is in, see hopStage.
--
-- Time is integrated in steps of at most STEP that end exactly on stage boundaries, so the frame rate does not matter.

local Weapons = require(script.Parent.Weapons)
local Pose = require(script.Parent.Pose)

export type Mode = "Normal" | "Hop" | "Limp" | "Crawl" | "Kneel" | "Dead" -- as Integrity.Status.locomotion
export type Stage = "Stand" | "Load" | "Flight" | "Land"
export type Params = {
	walk: number, accel: number, brake: number, turn: number, -- two legs: studs/s, studs/s^2, rad/s
	run: number?, -- studs/s for a wish longer than 1, up to run / walk; nil: it knows no more than its walk
	back: number, side: number, -- shares of the speed when moving backwards or sideways
	load: number, flight: number, land: number, -- seconds of one hop
	speed: number, height: number, -- studs/s in flight, studs at the top
	turnPlanted: number, turnAir: number, -- rad/s on one leg
	crouch: number, -- studs the body sinks while loading
}
export type Input = {
	wish: Vector3, -- world, planar, length 0..1, for a body that runs up to run / walk
	face: number?, -- yaw to turn to; nil: stay
	mode: Mode,
	pace: number?, -- two legs: times its speed; nil: 1
	action: Pose.Action?, actionT: number?, -- what the fighter is doing: slows, lunges, hop kicks
}
export type State = {
	mode: Mode, stage: Stage, clock: number, -- seconds in the stage
	yaw: number,
	velocity: Vector3, -- own planar velocity, world, studs/s; zero whenever a hopping foot is down
	knock: Vector3, -- what is left of a shove (two legs)
	air: number, -- height of the foot above the ground, studs; negative while loading
	-- the hop under way
	load: number, flight: number, land: number, height: number, forced: boolean,
	launch: Vector3, -- take-off velocity of a forced hop
	momentum: number, -- 0..1, how much of the full flight speed the next hop takes over
	heading: Vector3, -- unit direction of the last take-off, zero if none
	kick: number, -- id of the last kick a hop was started for
	-- a roll or a dash under way: its action time so far (nil: none) and the studs of it already travelled
	rideT: number?, ride: number, rideOf: string?,
}

local Locomotion = {}

Locomotion.STEP = 1 / 240
Locomotion.RADIUS = 1.1 -- studs around the middle of a man that are his; larger bodies say so (Kit.radius)
Locomotion.APART = 2 * Locomotion.RADIUS -- studs between the middles of two living men
-- Degrees per second that a body turns at most while its blade cuts, a player's and any other. The camera is as free as ever, the
-- body comes after it. Without a limit a cut that is thrown round lands where only the own screen sees it: what the server knows
-- of the turn is a tenth of a second old. To feel the difference: math.huge is as if there were none.
Locomotion.CUT_TURN = 300
local AFTER_CUT = 0.15 -- seconds in which a body gets back to its full speed of turning
local PART_RATE, PART_SPEED = 4, 2 -- 1/s and studs/s at which two that overlap ease apart
local KNOCK_DECAY = 6 -- 1/s, as for bodies that are not driven
local AIR_CONTROL = 1.5 -- studs/s^2
local WISH = 0.15 -- less than this is not an intention to move
local BALANCE_TURN = 1.1 -- rad still to turn that unsettles a body standing on one leg
local FIRST_HOP = 0.75 -- momentum of a hop from a standstill
-- Flight, height and landing of the hops that are not travel.
local SETTLE = { load = 0.055, flight = 0.18, height = 0.35, land = 0.12, speed = 0.3 }
local BALANCE = { flight = 0.18, height = 0.3, land = 0.14 }
local STUMBLE = { load = 0.05, flight = 0.26, height = 0.35, land = 0.4 }
local STUMBLE_SPEED = 8 -- studs/s of shove from which a flying hopper also lands badly
local KICK_HEIGHT = 0.45
local STRAIGHTEN = 1.75 -- studs/s at which the leg straightens out of a load that was given up

-- A roll: seconds and studs in all, and between which action times nothing can hit the body (the arena tests that at the
-- instant the attacker saw). Everybody rolls the same.
Locomotion.ROLL = table.freeze({ time = 0.55, distance = 7, evadeFrom = 0.06, evadeTo = 0.3 })
-- Its speed: full after PUSH_OFF seconds, held until OVER (the body is over its shoulder), then eased down to RISING studs/s,
-- the pace at which the feet take over, so that a roll runs on into a walk instead of stopping dead.
local PUSH_OFF, OVER, RISING = 0.05, 0.26, 3
local CATCH_UP = 0.3 -- seconds of a ride that somebody who hears of it late, or whose machine hung as it began, makes good at once
local AIMED = 0.18 -- seconds before a dash from which its direction stands: by then everybody else knows it as well
local NEW_RIDE = 0.35 -- seconds its action time must fall back to be another ride of the same kind: more than a frame of any length
local ROLL_REST = Locomotion.ROLL.time - OVER
local ROLL_SPEED = (Locomotion.ROLL.distance - RISING * ROLL_REST / 2) / (OVER - PUSH_OFF / 2 + ROLL_REST / 2)

-- Out of the hand of somebody who throws it: studs along the ground, seconds until the body lies there, and the height it
-- starts from. Everybody flies the same. Whoever is only let go of falls from where they are.
Locomotion.THROW = table.freeze({ distance = 17, time = 0.7, height = 5 })
local GRAVITY = 60 -- studs/s^2 of both, and of every other fall (Falling): about that of a hop
Locomotion.GRAVITY = GRAVITY
Locomotion.GIVES = 0.6 -- share of a push with which somebody on one leg flies off

-- Share of its speed that is left to a body that moves without all of its legs and does not hop.
local PACE: { [string]: number } = { Limp = 0.6, Crawl = 0.25, Kneel = 0 }

local HUMAN: Params = {
	walk = 12, accel = 60, brake = 75, turn = 14, back = 0.7, side = 0.85,
	load = 0.14, flight = 0.32, land = 0.1, speed = 9.6, height = 0.75,
	turnPlanted = 6, turnAir = 2.2, crouch = 0.2,
}
local function monster(own: { [string]: number }): Params
	local p = table.clone(HUMAN) :: any
	for key, value in own do
		p[key] = value
	end
	return p
end
local KITS: { [string]: Params } = {
	Humanoid = HUMAN,
	Player = HUMAN,
	Raider = HUMAN,
	Brute = {
		walk = 10, accel = 40, brake = 50, turn = 10, back = 0.65, side = 0.8,
		load = 0.16, flight = 0.32, land = 0.11, speed = 8.7, height = 0.6,
		turnPlanted = 4.5, turnAir = 1.6, crouch = 0.22,
	},
	-- The monsters. None of them hops, so what belongs to a hop is that of a man. Whoever circles close around a heavy one
	-- gets behind it: at 5 studs a man walks 2.4 rad/s around it.
	Ravager = monster({ walk = 9, run = 24, accel = 32, brake = 45, turn = 5, back = 0.6, side = 0.75 }),
	Stalker = monster({ walk = 9, run = 18, accel = 50, brake = 65, turn = 8, back = 0.6, side = 0.8 }),
	Colossus = monster({ walk = 6.5, accel = 14, brake = 22, turn = 2.2, back = 0.6, side = 0.7 }),
}

function Locomotion.params(kit: string): Params
	return KITS[kit] or HUMAN
end

-- What a pose needs to know about a full hop of a kit: seconds the foot is down between two hops while travelling,
-- upward speed at take-off (studs/s) and the gravity of the flight.
export type Hop = { ground: number, speed: number, gravity: number }
function Locomotion.hop(kit: string): Hop
	local p = Locomotion.params(kit)
	return { ground = p.land + p.load, speed = 4 * p.height / p.flight, gravity = 8 * p.height / p.flight ^ 2 }
end

function Locomotion.new(yaw: number?): State
	return {
		mode = "Normal", stage = "Stand", clock = 0, yaw = yaw or 0, velocity = Vector3.zero, knock = Vector3.zero, air = 0,
		load = 0, flight = 0, land = 0, height = 0, forced = false, launch = Vector3.zero, momentum = 0, heading = Vector3.zero, kick = -1,
		rideT = nil, ride = 0, rideOf = nil,
	}
end

function Locomotion.facing(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

function Locomotion.yawOf(look: Vector3, fallback: number): number
	return if look.X * look.X + look.Z * look.Z > 1e-8 then math.atan2(-look.X, -look.Z) else fallback
end

-- World direction of a yaw as Pose.Action gives it: seen from a body with this facing, 0 = backwards, positive = to its left.
function Locomotion.direction(facing: number, yaw: number): Vector3
	return Vector3.new(math.sin(facing - yaw), 0, math.cos(facing - yaw))
end

-- The other way round: the Action.yaw of a world direction.
function Locomotion.bearing(facing: number, direction: Vector3): number
	return (facing - math.atan2(direction.X, direction.Z) + math.pi) % (2 * math.pi) - math.pi
end

-- How far a roll has carried the body `t` seconds after its start (studs), and how fast it goes then (studs/s). Whoever
-- moves, checks or draws a roll uses this: nothing before the start, the whole distance after the end.
function Locomotion.roll(t: number): (number, number)
	if t <= 0 then
		return 0, 0
	elseif t < PUSH_OFF then
		return ROLL_SPEED * t * t / (2 * PUSH_OFF), ROLL_SPEED * t / PUSH_OFF
	elseif t < OVER then
		return ROLL_SPEED * (t - PUSH_OFF / 2), ROLL_SPEED
	elseif t < Locomotion.ROLL.time then
		local s = (t - OVER) / ROLL_REST
		local slowed = ROLL_SPEED - RISING
		return ROLL_SPEED * (OVER - PUSH_OFF / 2) + ROLL_REST * (ROLL_SPEED * s - slowed * (s ^ 3 - s ^ 4 / 2)),
			ROLL_SPEED - slowed * s * s * (3 - 2 * s)
	end
	return Locomotion.ROLL.distance, 0
end

-- Whether an action is a fall through the air: Thrown or Dropped, which somebody else began, or Falling, where there is no ground
-- (Falling); staggers all three. Nothing changes its way but a wall, and nothing else can be done in it.
function Locomotion.airborne(action: Pose.Action?): boolean
	return action ~= nil and action.kind == "Stagger" and (action.move == "Thrown" or action.move == "Dropped" or action.move == "Falling")
end

-- Seconds to fall from this height.
function Locomotion.fall(height: number): number
	return math.sqrt(2 * math.max(height, 0) / GRAVITY)
end

-- The move of a blow that carries its body through its active window, how far, and how high its feet get.
local function dashing(action: Pose.Action): (Weapons.Move?, number, number)
	local weapon = if action.kind == "Attack" then Weapons.all[action.weapon] else nil
	local move = weapon and weapon.moves[action.move :: string]
	if move and move.rush then
		return move, move.rush.distance, move.rush.lift
	elseif move and move.ultimate and move.ultimate.kind == "Dash" then
		return move, move.ultimate.distance, 0
	end
	return nil, 0, 0
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Up a wall and down from it, at time t of a blow: how far the body has turned to the wall, how far it is on it (both 0..1), and
-- how high, as a share of the climb. Shares of the windup: it turns, goes up, and waits there; in the active window it lets go,
-- turns back in the air and comes down as whatever falls does.
function Locomotion.climbed(action: Pose.Action, t: number): (number, number, number)
	local move = dashing(action)
	if not move or not move.rush or not move.rush.climb or t <= 0 then
		return 0, 0, 0
	end
	local stop = action.stopAt or math.huge
	local at = math.min(t, stop)
	local u, v = at / action.startup, (at - action.startup) / move.active
	local turned, on = smooth((u - 0.05) / 0.16), smooth(u / 0.2) -- it rears up first, else its nose is in the wall
	local high = smooth((u - 0.08) / 0.5)
	if v > 0 then
		turned, on = 1 - smooth(v / 0.5), 1 - smooth(v / 0.42)
		high = math.max(0, 1 - v * v)
	end
	local left = 1 - smooth((t - at) / 0.2)
	return turned * left, on * left, high
end

-- Height of the feet at action time t of such a fall or of a leap, studs; 0 for every other action. In an arc, and straight down
-- from where something stopped it (stopAt). Dropped: its duration says from how high. How far down a fall over an edge goes no
-- action knows.
function Locomotion.lifted(action: Pose.Action?, t: number): number
	if not action or action.move == "Falling" then
		return 0
	end
	t = math.max(t, 0)
	local stop = action.stopAt or math.huge
	local at = math.min(t, stop)
	if not Locomotion.airborne(action) then
		local move, _, lift = dashing(action)
		local climb = move and move.rush and move.rush.climb
		if climb then
			local _, _, high = Locomotion.climbed(action, at)
			return math.max(0, climb.height * high - GRAVITY / 2 * (t - at) ^ 2)
		end
		local u = if move and lift > 0 then math.clamp((at - action.startup) / move.active, 0, 1) else 0
		return if u > 0 then math.max(0, 4 * lift * u * (1 - u) - GRAVITY / 2 * (t - at) ^ 2) else 0
	elseif action.move == "Dropped" then
		return math.max(0, GRAVITY / 2 * (action.duration ^ 2 - t * t))
	end
	local throw = Locomotion.THROW
	local height = (throw.time - at) * (throw.height / throw.time + GRAVITY / 2 * at)
	return if t < action.duration then math.max(0, height - GRAVITY / 2 * (t - at) ^ 2) else 0
end

-- An action that carries the body by itself, whatever the legs want, and holds its facing: a roll, a dash through the
-- active window of its move, or a fall. Studs covered at action time t, the speed then, and whether it is carrying the body.
function Locomotion.carried(action: Pose.Action?, t: number): (number, number, boolean)
	if not action then
		return 0, 0, false
	elseif action.kind == "Roll" then
		local at, speed = Locomotion.roll(t)
		return at, speed, t < Locomotion.ROLL.time
	elseif action.kind == "Attack" then
		local move, distance = dashing(action)
		if move then
			local u = (math.min(t, action.stopAt or math.huge) - action.startup) / move.active
			local under = u > 0 and u < 1 and t < (action.stopAt or math.huge)
			return distance * math.clamp(u, 0, 1), if under then distance / move.active else 0, under
		end
	elseif Locomotion.airborne(action) and action.move ~= "Falling" then
		local throw = Locomotion.THROW
		local over = math.min(throw.time, action.stopAt or math.huge)
		local speed = if action.move == "Thrown" then throw.distance / throw.time else 0
		return speed * math.clamp(t, 0, over), if t < over then speed else 0, t < action.duration
	end
	return 0, 0, false
end

-- What an action does to the feet: the share of the own speed that is left, and a forward speed it adds (two legs).
-- Heavier weapons root their wielder more. A move's `lunge` is the studs it steps forward around the start of the blow (< 0: back).
function Locomotion.combat(action: Pose.Action?, actionT: number): (number, number)
	if not action or action.kind == "Death" then
		return 1, 0
	elseif action.kind == "Roll" then
		return if actionT < Locomotion.ROLL.time then 0 else 1, 0 -- the roll itself moves the body, see carried
	end
	local weapon = Weapons.all[action.weapon]
	local heft = (weapon and weapon.heft) or 0.5
	if action.kind == "Guard" then
		return if action.releasedAt and actionT >= action.releasedAt then 1 else 0.65 - 0.25 * heft, 0
	elseif action.kind == "Stagger" then
		if action.move == "Draw" then
			return 0.8, 0
		elseif action.move == "Knockdown" then
			return 0, 0
		end
		return if action.move == "Feint" then 0.85 else 0.35, 0
	end
	local move = weapon and weapon.moves[action.move :: string]
	if not weapon or not move then
		return 1, 0
	end
	if move.rush and move.rush.climb and actionT < action.startup then
		return 0, 0 -- it hangs on a wall
	end
	local factor, lunge = 0, 0
	local strike = action.startup + move.active
	if action.stopAt and actionT >= action.stopAt then
		factor = 0.6 - 0.35 * heft
	elseif actionT < action.startup then
		factor = 0.85 - 0.3 * heft
	elseif actionT < strike then
		factor = 0.65 - 0.5 * heft
	else
		factor = 0.75 - 0.45 * heft
	end
	local distance = move.lunge or 0
	local from = action.startup * 0.6
	local to = math.min(strike, action.stopAt or math.huge)
	if distance ~= 0 and actionT >= from and actionT < to then
		lunge = distance / (strike - from)
	end
	return factor, lunge
end

local function directional(p: Params, direction: Vector3, yaw: number): number
	local along = direction:Dot(Locomotion.facing(yaw))
	return if along >= 0 then p.side + (1 - p.side) * along else p.side + (p.back - p.side) * -along
end

local function approach(v: Vector3, target: Vector3, most: number): Vector3
	local d = target - v
	local m = d.Magnitude
	return if m <= most then target else v + d * (most / m)
end

local function enter(s: State, stage: Stage)
	s.stage, s.clock = stage, 0
end

local function hop(s: State, load: number, flight: number, height: number, land: number)
	s.load, s.flight, s.height, s.land, s.forced, s.launch = load, flight, height, land, false, Vector3.zero
	enter(s, "Load")
end

-- Off the ground, not by choice: the leg gives for an instant and the body is carried away.
local function thrown(s: State, velocity: Vector3)
	hop(s, STUMBLE.load, STUMBLE.flight, STUMBLE.height, STUMBLE.land)
	s.velocity, s.launch, s.forced = Vector3.zero, velocity, true
	s.momentum = 0
end

-- A blow that pushes (studs/s, world). On one leg it throws the body further and can make it stumble.
function Locomotion.shove(s: State, velocity: Vector3)
	local v = velocity * Vector3.new(1, 0, 1)
	if s.mode ~= "Hop" then
		s.knock += v
		return
	end
	local speed = v.Magnitude
	if speed < 0.5 then
		return
	end
	if s.stage == "Flight" then
		s.velocity += v * 0.5
		if speed >= STUMBLE_SPEED then
			s.land = STUMBLE.land
		end
		s.momentum = 0
	else
		local most = math.min(speed * Locomotion.GIVES, 10)
		thrown(s, v.Unit * most)
	end
end

local function switch(s: State, mode: Mode)
	local was = s.mode
	s.mode = mode
	if mode == "Hop" then
		local velocity = s.velocity + s.knock
		s.knock, s.air, s.momentum, s.heading = Vector3.zero, 0, 0, Vector3.zero
		if was == "Normal" and velocity.Magnitude > 3 then
			thrown(s, velocity * 0.6) -- the leg went while running
		else
			s.velocity = Vector3.zero
			enter(s, "Stand")
		end
	else
		s.air, s.velocity, s.knock, s.momentum = 0, Vector3.zero, Vector3.zero, 0
		enter(s, "Stand")
	end
end

-- rad/s at which a body that turns with `rate` may do so at this time of its action.
function Locomotion.turning(rate: number, action: Pose.Action?, t: number): number
	if not action or action.kind ~= "Attack" then
		return rate
	end
	local weapon = Weapons.all[action.weapon]
	local move = weapon and weapon.moves[action.move :: string]
	local commit = move and move.commit
	if t < action.startup - (if commit then commit.before else 0) then
		return rate
	end
	local slow = math.rad(if commit then math.min(commit.turn, Locomotion.CUT_TURN) else Locomotion.CUT_TURN)
	if not move or slow >= rate then
		return rate
	end
	local over = t - math.min(action.startup + move.active, action.stopAt or math.huge)
	return slow + (rate - slow) * math.clamp(over / AFTER_CUT, 0, 1)
end

-- From one yaw towards another, by `most` rad at the farthest.
function Locomotion.towards(yaw: number, face: number, most: number): number
	return yaw + math.clamp((face - yaw + math.pi) % (2 * math.pi) - math.pi, -most, most)
end

local function turnTo(s: State, face: number?, rate: number, h: number): number
	if not face then
		return 0
	end
	local d = (face - s.yaw + math.pi) % (2 * math.pi) - math.pi
	s.yaw = Locomotion.towards(s.yaw, face, rate * h)
	return math.abs(d)
end

-- What is left of a shove carries the body for h seconds and dies away.
local function pushed(s: State, h: number): Vector3
	local left = math.exp(-KNOCK_DECAY * h)
	local moved = s.knock * ((1 - left) / KNOCK_DECAY)
	s.knock = if s.knock.Magnitude * left < 0.05 then Vector3.zero else s.knock * left
	return moved
end

-- Whether an action is one that Locomotion.carried knows a distance for.
local function rides(action: Pose.Action): boolean
	return action.kind == "Roll" or (Locomotion.airborne(action) and action.move ~= "Falling") or dashing(action) ~= nil
end

-- t: action time at the start of this slice; negative while the action has not begun.
local function walk(s: State, p: Params, input: Input, wish: Vector3, t: number, h: number): Vector3
	local action = input.action
	local face = input.face
	if action and rides(action) then
		if action.kind == "Attack" and t + h > action.startup - AIMED and t < action.startup then
			face = nil
		end
		-- What has been travelled is remembered, so the distance is exact whatever the caller's clock does between steps.
		local of = action.move or action.kind
		if s.rideT and (s.rideOf ~= of or t + h < s.rideT - NEW_RIDE) then
			s.rideT = nil
		end
		s.rideOf = of
		if not s.rideT then
			s.ride = Locomotion.carried(action, t - CATCH_UP)
		end
		-- Frames are not as long as the clock says they are, so a step may begin before the last one ended. The ride does not go
		-- back for that: the feet would take over at the speed of its middle once more, and coast for a stud.
		local reaches = math.max(t + h, s.rideT or -math.huge)
		s.rideT = reaches
		local reached, speed, carrying = Locomotion.carried(action, reaches)
		if carrying or reached > s.ride then
			local way = Locomotion.direction(s.yaw, if action.kind == "Attack" then math.pi else action.yaw or 0)
			local travel = math.max(0, reached - s.ride)
			s.ride += travel
			s.velocity = way * (if carrying then math.min(speed, p.walk) else RISING) -- what the feet go on with
			return way * travel + pushed(s, h)
		end
	else
		s.rideT = nil
	end
	local factor, lunge = Locomotion.combat(action, math.max(t, 0))
	turnTo(s, face, Locomotion.turning(p.turn, action, t), h)
	local target = Vector3.zero
	if wish ~= Vector3.zero then
		target = wish * (p.walk * directional(p, wish.Unit, s.yaw) * factor * (PACE[s.mode] or 1) * (input.pace or 1))
	end
	target += Locomotion.facing(s.yaw) * lunge
	local braking = target.Magnitude < s.velocity.Magnitude or target:Dot(s.velocity) < 0
	local before = s.velocity
	s.velocity = approach(s.velocity, target, (if braking or lunge ~= 0 then p.brake else p.accel) * h)
	return (before + s.velocity) * (h / 2) + pushed(s, h)
end

-- One slice of a hop, never longer than what is left of the stage. Returns the travel and the time used.
local function hopping(s: State, p: Params, input: Input, wish: Vector3, t: number, h: number): (Vector3, number)
	local action = input.action
	local staggered = action ~= nil and action.kind == "Stagger" and action.move ~= "Draw" and action.move ~= "Feint"
	local moving = wish ~= Vector3.zero and not staggered
	local planted = Locomotion.turning(p.turnPlanted, action, t)

	-- A kick on the only leg is a hop kick: the foot strikes at the top.
	if action and action.kind == "Attack" and action.weapon == "Kick" and action.id ~= s.kick then
		s.kick = action.id
		if s.stage ~= "Flight" then
			local move = Weapons.get("Kick").moves[action.move :: string]
			local load = math.max(0.05, action.startup + move.active / 2 - p.flight / 2 - t)
			hop(s, load, p.flight, KICK_HEIGHT, p.land)
			s.forced, s.momentum = true, 0
		end
	end

	if s.stage == "Stand" then
		local off = turnTo(s, input.face, planted, h)
		s.velocity, s.air, s.momentum = Vector3.zero, math.min(0, s.air + STRAIGHTEN * h), 0
		if moving then
			hop(s, p.load, p.flight, p.height, p.land)
		elseif off > BALANCE_TURN and not staggered then
			hop(s, p.load / 2, BALANCE.flight, BALANCE.height, BALANCE.land)
			s.forced = true
		end
		return Vector3.zero, h
	end

	local length = if s.stage == "Load" then s.load elseif s.stage == "Flight" then s.flight else s.land
	h = math.min(h, math.max(length - s.clock, 0))
	s.clock += h
	local u = if length > 0 then math.min(s.clock / length, 1) else 1
	local over = s.clock >= length - 1e-9
	local moved = Vector3.zero

	if s.stage == "Load" then
		turnTo(s, input.face, planted, h)
		s.velocity, s.air = Vector3.zero, math.min(s.air, -p.crouch * u) -- never up again before take-off
		if not s.forced and not moving then
			s.momentum = 0
			enter(s, "Stand")
		elseif over then
			s.velocity = s.launch
			if moving and not s.forced then
				local direction = wish.Unit
				local carried = if s.heading:Dot(direction) > 0.3 then s.momentum else 0
				s.momentum = math.min(1, carried + FIRST_HOP)
				s.heading = direction
				local factor = Locomotion.combat(action, t)
				local speed = p.speed * s.momentum * wish.Magnitude * directional(p, direction, s.yaw) * factor
				s.velocity = direction * speed
			end
			enter(s, "Flight")
			s.air = 0
		end
	elseif s.stage == "Flight" then
		turnTo(s, input.face, p.turnAir, h)
		local before = s.velocity
		if moving and before ~= Vector3.zero then
			s.velocity = approach(before, wish.Unit * before.Magnitude, AIR_CONTROL * h)
		end
		moved = (before + s.velocity) * (h / 2)
		s.air = 4 * s.height * u * (1 - u)
		if over then
			s.velocity, s.air = Vector3.zero, 0
			enter(s, "Land")
		end
	else
		turnTo(s, input.face, planted, h)
		s.velocity, s.air = Vector3.zero, 0
		if over then
			if moving then
				hop(s, p.load, p.flight, p.height, p.land)
			elseif s.momentum > 0.9 and not staggered then
				-- the body does not stop dead out of a fast hop: one short one to settle
				s.momentum = 0
				hop(s, SETTLE.load, SETTLE.flight, SETTLE.height, SETTLE.land)
				s.launch, s.forced = s.heading * (p.speed * SETTLE.speed), true
			else
				s.momentum = 0
				enter(s, "Stand")
			end
		end
	end
	return moved, h
end

-- What is left of a travel next to other bodies (all positions on the ground). The way into a body ends at its gap (the
-- sum of the two radii, APART where none is given), the way along it stays, so one slides past. Bodies that already overlap ease apart, the faster the deeper, and never
-- further than the gap, so two that see each other late do not jitter. part = false keeps a planted foot where it is.
-- back: a unit direction for the case of two bodies in one spot.
function Locomotion.separate(from: Vector3, move: Vector3, others: { Vector3 }, dt: number, part: boolean, back: Vector3, gaps: { number }?): Vector3
	local result = move
	local out = Vector3.zero
	for pass = 1, 2 do -- twice: keeping out of one body may lead into another
		for i, other in others do
			local gap = if gaps then gaps[i] else Locomotion.APART
			local towards = other - from
			if math.abs(towards.Y) > 4 then
				continue -- on another floor
			end
			towards *= Vector3.new(1, 0, 1)
			local distance = towards.Magnitude
			local direction = if distance > 1e-3 then towards / distance else -back
			local excess = result:Dot(direction) - math.max(0, distance - gap)
			if excess > 0 and (towards - result).Magnitude < gap then
				result -= direction * excess
			end
			local overlap = gap - distance
			if pass == 1 and part and overlap > 0 then
				out -= direction * math.min(overlap, math.min(overlap * PART_RATE, PART_SPEED) * dt)
			end
		end
	end
	return result + out
end

-- Advances the state and returns how far the body travelled (world, planar). s.air and s.yaw give the rest.
function Locomotion.step(s: State, p: Params, input: Input, dt: number): Vector3
	if input.mode ~= s.mode then
		switch(s, input.mode)
	end
	if s.mode == "Dead" or dt <= 0 then
		return Vector3.zero
	end
	local wish = input.wish * Vector3.new(1, 0, 1)
	local length = wish.Magnitude
	if length < WISH or length ~= length then
		wish = Vector3.zero
	else
		local most = if p.run then p.run / p.walk else 1
		if length > most then
			wish = wish.Unit * most
		end
	end
	local moved = Vector3.zero
	local done = 0
	local guard = 0
	local falls = Locomotion.airborne(input.action)
	if falls and s.mode == "Hop" then
		enter(s, "Stand") -- whatever hop it was in is over
		s.momentum = 0
	end
	while dt - done > 1e-9 and guard < 1000 do
		guard += 1
		local h = math.min(Locomotion.STEP, dt - done)
		local t = (input.actionT or 0) - dt + done -- actionT is the action's time at the end of this step
		if s.mode ~= "Hop" or falls then
			moved += walk(s, p, input, wish, t, h)
		else
			local travel, used = hopping(s, p, input, wish, math.max(t, 0), h)
			moved += travel
			h = used
		end
		done += h
	end
	if falls or s.mode ~= "Hop" then
		s.air = Locomotion.lifted(input.action, input.actionT or 0)
	end
	return moved
end

-- Which part of a hop a body seen from outside is in, and how far through it (0..1). Takes only what every observer of
-- a Pose.State has: height of the foot, its rate, and the time since it last touched down.
function Locomotion.hopStage(p: Params, air: number, rise: number, landed: number): (Stage, number)
	if air > 0.02 then
		local v0 = 4 * p.height / p.flight
		return "Flight", math.clamp(0.5 - rise / (2 * v0), 0, 1)
	elseif air < -0.02 then
		return "Load", math.clamp(-air / p.crouch, 0, 1)
	elseif landed < p.land then
		return "Land", math.clamp(landed / p.land, 0, 1)
	end
	return "Stand", 0
end

return Locomotion