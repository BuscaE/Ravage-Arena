--!strict
-- Whoever has no ground under them falls. One rule for every body, on the server (Legs) and on the screen of whoever plays it
-- (Mover): when a fall begins, how fast it goes, what an observer sees of it, and how hard it ends. Pure.

local Locomotion = require(script.Parent.Locomotion)
local Pose = require(script.Parent.Pose)

local Falling = {}

Falling.REACH = 2.5 -- studs under the feet within which there has to be ground; that much is a step down
Falling.HOLD = 4 -- studs/s of a push at an edge that a body still withstands
Falling.SLIDE = 5 -- studs/s at least at which it comes off the edge, or it would fall through the side of the floor it stood on
Falling.FASTEST = 75 -- studs/s
Falling.RISES = 40 -- studs/s: no throw comes down faster than this
Falling.FLIES = 26 -- studs/s, and across; what a screen makes good at the end of a ride is faster
Falling.LASTS = 8 -- seconds, as an action. The ground ends it, or the abyss, long before
Falling.SOFT = 4.5 -- studs that legs take without a stagger
Falling.STAGGER = { least = 0.35, stud = 0.05, most = 1 } -- seconds of one after a higher fall, and for every stud beyond that

local PIECE = 2 -- studs at a time, so that no floor is passed in a long frame

export type Fall = {
	from: number, -- height of the feet as it began
	head: number, -- studs that it had fallen already, by its speed then
	feet: number, speed: number, -- downwards
	drift: Vector3, -- horizontal, studs/s: nothing steers a falling body
}
-- How a body moves that is thrown or leaps: so it goes on where it comes down over nothing. sinks: studs/s downwards.
export type Flight = { feet: number, velocity: Vector3, sinks: number }
-- The ground at most `reach` studs under feet at a height.
export type Below = (feet: number, reach: number) -> number?

-- drift: how it was moving. speed: how fast it was falling already, out of a throw.
function Falling.new(feet: number, drift: Vector3, speed: number?): Fall
	local flat = drift * Vector3.new(1, 0, 1)
	if flat.Magnitude > 0.1 and flat.Magnitude < Falling.SLIDE then
		flat = flat.Unit * Falling.SLIDE
	end
	local v = math.clamp(speed or 0, 0, Falling.FASTEST)
	return { from = feet, head = v * v / (2 * Locomotion.GRAVITY), feet = feet, speed = v, drift = if flat.Magnitude > 0.1 then flat else Vector3.zero }
end

-- The next step of a flight. Its last step may cover only a part of the frame, so the fastest counts.
function Falling.flight(before: Flight?, feet: number, velocity: Vector3, dt: number): Flight
	if velocity.Magnitude > Falling.FLIES then
		velocity = velocity.Unit * Falling.FLIES
	end
	if not before then
		return { feet = feet, velocity = velocity, sinks = 0 }
	end
	return {
		feet = feet, velocity = if velocity.Magnitude < before.velocity.Magnitude then before.velocity else velocity,
		sinks = math.clamp((before.feet - feet) / math.max(dt, 1e-4), before.sinks, Falling.RISES),
	}
end

-- dt later. Whether it has landed.
function Falling.step(fall: Fall, dt: number, below: Below): boolean
	local speed = math.min(fall.speed + Locomotion.GRAVITY * dt, Falling.FASTEST)
	local left = (fall.speed + speed) / 2 * dt
	fall.speed = speed
	while left > 1e-9 do
		local piece = math.min(left, PIECE)
		local ground = below(fall.feet, piece)
		if ground then
			fall.feet = ground
			return true
		end
		fall.feet -= piece
		left -= piece
	end
	return false
end

-- Studs it has fallen by now.
function Falling.depth(fall: Fall): number
	return math.max(0, fall.from - fall.feet) + fall.head
end

-- What the others see of it: the height of its ground frame, and of its feet above that. Far from any ground there is still
-- some air under them, or it would seem to stand there (Pose.State.air).
function Falling.shown(fall: Fall, below: Below): (number, number)
	local ground = below(fall.feet, Falling.REACH)
	local air = math.clamp(Falling.depth(fall), 0, Falling.REACH)
	if ground then
		air = math.clamp(fall.feet - ground, 0, air)
	end
	return fall.feet - air, air
end

-- Where the feet of a body are. While it falls its frame is somewhere under them; a hop is no fall.
function Falling.feet(state: Pose.State): Vector3
	local action = state.action
	return state.frame.Position + Vector3.yAxis * (if action and action.move == "Falling" then state.air else 0)
end

-- Seconds for which a body staggers that has landed after so many studs; 0: it goes on.
function Falling.stagger(depth: number): number
	local S = Falling.STAGGER
	return if depth <= Falling.SOFT then 0 else math.min(S.least + S.stud * (depth - Falling.SOFT), S.most)
end

-- What others do to it, as far as it can carry a body over an edge.
function Falling.push(s: Locomotion.State): Vector3
	if s.mode == "Hop" then
		return if s.forced and s.stage == "Flight" then s.velocity / Locomotion.GIVES else Vector3.zero
	end
	return s.knock
end

-- Whether a push takes it over an edge in this direction (a unit vector).
function Falling.over(push: Vector3, way: Vector3): boolean
	return push:Dot(way) > Falling.HOLD
end

return Falling
