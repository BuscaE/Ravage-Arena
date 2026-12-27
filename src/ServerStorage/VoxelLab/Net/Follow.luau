--!strict
-- Where the server has the body of a player. While it walks that is where its capsule is, which the client moves and the
-- guard checks. A roll or a dash is the server's own: the capsule arrives late and drawn out (a dash of 0.18 s was seen to
-- take a second), and a blade that hangs on it would cut where the player was. So the body leaves from where it stands and
-- travels as Locomotion.carried says, held up by the same walls and bodies as an opponent run by the server, and the
-- capsule may take its time: the body waits for it at the end, and what is left between the two is walked off.
-- The ride starts where the player is by then, not where the capsule still is: that much is made good on the way (Lead).
-- Whoever is held is where the hand is (Grabs), and flies from there when it throws them. The capsule comes after, and what it
-- does until it is there again is not asked. Nor is it while the body falls because there is no ground: that takes as long as for
-- everybody (Falling), so nobody stays in the air by not moving their capsule.
-- While its blade cuts it turns no faster than Locomotion.turning allows, whatever the capsule says: the client keeps to the same.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Falling = require(Core.Falling)
local Locomotion = require(Core.Locomotion)
local Character = require(script.Parent.Parent.Character)
local Lead = require(script.Parent.Parent.Lead)
local Legs = require(script.Parent.Parent.Legs)
local MovementGuard = require(script.Parent.MovementGuard)

export type Input = {
	root: BasePart, now: number, speedCap: number, hop: boolean,
	groundAt: ((Vector3) -> number?)?,
	advance: number?, -- how far into it the action was started, for the latency
}
type Ride = {
	id: number, covered: number, -- studs of it, by Locomotion
	at: Vector3, way: Vector3, yaw: number, through: boolean, -- through: bodies do not stop it
	falls: boolean, -- it is no act of the player: thrown, dropped or let go of
	owed: Vector3, -- studs by which the player began it ahead of the body
	over: number, -- seconds since it ended
	seen: Vector3, quiet: number, -- the capsule, and seconds since it last moved
	gap: Vector3?, -- once the capsule is there: from it to the body
}
type Fields = { character: Character.Character, guard: MovementGuard.MovementGuard, legs: Legs.Legs, ride: Ride?,
	hung: boolean, -- somebody held it until now
	facing: { yaw: number, at: number }?, -- as the player last told it with a roll
	behind: boolean, -- it has yet to turn to where the capsule looks
	flew: Falling.Flight?, -- of the step before, while it was thrown
	falls: boolean, -- there is ground to be asked for, so it can be missing
	above: number, lowest: number, -- seconds for which its capsule has not come down after it, and how far that has come
}

local Follow = {}
Follow.__index = Follow
export type Follow = typeof(setmetatable({} :: Fields, Follow))

local FLAT = Vector3.new(1, 0, 1)
local LATE = 1.2 -- seconds the body waits for its capsule
local WATCHED = 0.6 -- seconds after its end in which more of it may arrive than there was
local NEAR = 0.3 -- studs of the way that may be missing when the capsule counts as arrived
local QUIET, SHORT = 0.25, 2.5 -- one that has stood still so long, no farther away than this, has stopped somewhere else
local FAR = 4 -- studs between the two after that time that are not walked off: the capsule is put where the body is
local HEARD = 0.6 -- seconds a facing that came with a roll holds; it may have waited for the end of a swing
local AHEAD = 25 -- studs/s at which the start is made good, besides the ride itself
local HOVERS = 0.5 -- seconds after which a capsule that does not fall with its body is put there
local SINKING = 0.2 -- studs that it must have come down in that time
local SINKS = 1.5 -- studs under the floor beside it at which a capsule has fallen past the edge
local BEFORE = 0.1 -- seconds back from which on its speed is taken as it falls
local HIGH = 1 -- studs above the ground at which the capsule of somebody who fell is still in the air
local EASE = 8 -- studs/s at which the two come together
local TURNS = 1.2 -- multiple of the speed of turning that is tolerated: what arrives comes in steps

-- legs: what holds the body up during a ride; they do not drive it.
function Follow.new(character: Character.Character, guard: MovementGuard.MovementGuard, options: Legs.Options): Follow
	local own = table.clone(options)
	own.rim = true
	return setmetatable({ character = character, guard = guard, legs = Legs.new(character, own), ride = nil, hung = false, facing = nil, behind = false, flew = nil, falls = false, above = 0, lowest = 0 } :: Fields, Follow)
end

-- How far the player is ahead of what has arrived of the body. A swing's ride begins `advance` earlier than on the way.
local function ahead(self: Follow, late: number): Vector3
	local c = self.character
	local seen: { Lead.Seen } = {}
	for i = 0, 2 do
		local state = c:stateAt(1, i * Lead.SPAN)
		local action = state.action
		if state.held or (action and (action.kind == "Stagger" or select(3, Locomotion.carried(action, state.actionT)))) then
			return Vector3.zero -- its legs were not what moved it
		end
		seen[i + 1] = { at = state.frame.Position, yaw = 0 }
	end
	return Lead.guess(seen[1], seen[2], seen[3], late, Locomotion.params(c.kit.name).walk * MovementGuard.SLACK).offset
end

-- The way from the capsule to the body, for a ride that has none of its own.
local function towards(capsule: Vector3, body: Vector3): Vector3
	local to = (body - capsule) * FLAT
	return if to.Magnitude > 1e-3 then to.Unit else Vector3.xAxis
end

-- From here on the body falls, and its capsule after it, if that has not begun already. velocity: if it is not known from a throw.
-- sunk: studs that it has fallen by now.
local function fall(self: Follow, feet: number, velocity: Vector3, dt: number, sunk: number?)
	local flew = if self.flew then Falling.flight(self.flew, feet, Vector3.zero, dt) else nil
	self.legs:drop(feet, if flew then flew.velocity else velocity, if flew then flew.sinks else math.sqrt(2 * Locomotion.GRAVITY * (sunk or 0)))
	self.ride, self.flew, self.above, self.lowest = nil, nil, 0, math.huge
end

-- The next piece of a ride that is under way, and how high it is above the ground; or nil.
local function carry(self: Follow, now: number, advance: number, capsule: Vector3, dt: number): (CFrame?, number)
	local state = self.character.now
	local action, t = state.action, state.actionT + dt
	local reached, _, carrying = Locomotion.carried(action, t)
	local ride = self.ride
	if not action or not (carrying or (ride and ride.id == action.id and reached > ride.covered)) then
		return nil, 0
	end
	if not ride or ride.id ~= action.id then
		local told = self.facing
		local rolls, falls = action.kind == "Roll", Locomotion.airborne(action)
		local yaw = if rolls and told and now - told.at < HEARD then told.yaw else Locomotion.yawOf(state.frame.LookVector, 0)
		ride = {
			id = action.id, covered = 0, at = state.frame.Position, yaw = yaw, through = not rolls, falls = falls,
			way = if action.move == "Dropped" then towards(capsule, state.frame.Position)
				else Locomotion.direction(yaw, if rolls or falls then action.yaw or 0 else math.pi),
			owed = ahead(self, Lead.ARRIVES + (if rolls then 0 else advance)),
			over = 0, seen = capsule, quiet = 0, gap = nil,
		} :: Ride
		self.ride = ride
	end
	local r = ride :: Ride
	local owed = if r.owed.Magnitude > AHEAD * dt then r.owed.Unit * (AHEAD * dt) else r.owed
	r.owed -= owed
	local thrown = r.falls and Legs.flies(action, t)
	local grounded: boolean
	r.at, self.character.blocked, grounded = self.legs:travel(r.at, r.way * (reached - r.covered) + owed, dt, r.through, nil, thrown)
	r.covered = reached
	if self.falls and not grounded and not Legs.flies(action, t) then -- the ground it went over is gone
		fall(self, r.at.Y, r.way * Falling.FLIES / 2, dt)
	end
	return CFrame.new(r.at) * CFrame.Angles(0, r.yaw, 0), Locomotion.lifted(action, t)
end

-- After a ride: where the body is as long as the capsule (standing at `frame`) is somewhere else; nil: they are together. Second
-- result: the capsule has to be put there. pace: studs/s that somebody may walk. A capsule that has gone farther than the ride
-- (its machine hung in the middle of it, or it cheats) does not take the body along any faster than that.
local function meet(ride: Ride, frame: CFrame, dt: number, pace: number): (CFrame?, boolean)
	ride.over += dt
	local gap = ride.gap
	if not gap then
		local to = (ride.at - frame.Position) * FLAT
		if (frame.Position - ride.seen).Magnitude > 0.02 then
			ride.seen, ride.quiet = frame.Position, 0
		else
			ride.quiet += dt
		end
		local stopped = ride.quiet > QUIET and to.Magnitude < SHORT
		local high = ride.falls and frame.Position.Y > ride.at.Y + HIGH
		local far = to.Magnitude > FAR or high
		if (to:Dot(ride.way) > NEAR and not stopped) or high then
			if ride.over < LATE then
				return CFrame.new(ride.at) * frame.Rotation, false
			elseif far then
				return CFrame.new(ride.at) * frame.Rotation, true
			end
		elseif ride.falls and far then -- it has gone somewhere else
			return CFrame.new(ride.at) * frame.Rotation, true
		end
		gap = to
	end
	local left = (gap :: Vector3).Magnitude - EASE * dt
	local rest = if left > 0 then (gap :: Vector3).Unit * left else Vector3.zero
	ride.gap = rest
	local body = frame + rest
	local beyond = (body.Position - ride.at):Dot(ride.way) - pace * ride.over
	if beyond > 0 then
		return body - ride.way * beyond, false
	end
	return if left > 0 or ride.over < WATCHED then body else nil, false
end

-- The body as the capsule has it, turned no farther than it may be by now. What arrives of the capsule is as old as Lead.time says
-- when the swing is timed, so the first of it is still the windup, in which everybody turns as they like.
local function turned(self: Follow, frame: CFrame, dt: number, advance: number): CFrame
	local c = self.character
	local state, params = c.now, Locomotion.params(c.kit.name)
	local rate, t = params.turn, state.actionT - Lead.time(advance)
	local slow = math.min(Locomotion.turning(rate, state.action, t), Locomotion.turning(rate, state.action, t + dt))
	if slow >= rate and not self.behind then
		return frame
	end
	local from, to = Locomotion.yawOf(state.frame.LookVector, 0), Locomotion.yawOf(frame.LookVector, 0)
	local yaw = Locomotion.towards(from, to, TURNS * slow * dt)
	self.behind = math.abs(Locomotion.towards(yaw, to, math.pi) - yaw) > 1e-3
	return if self.behind then CFrame.new(frame.Position) * CFrame.Angles(0, yaw, 0) else frame
end

-- After the capsule has come together with a body that somebody or something else has moved.
local function joins(self: Follow, capsule: Vector3)
	local at = self.character.now.frame.Position
	self.ride = {
		id = -1, covered = 0, at = at, way = towards(capsule, at), yaw = 0, through = true, falls = true, owed = Vector3.zero,
		over = 0, seen = capsule, quiet = 0, gap = nil,
	}
end

local function put(self: Follow, root: BasePart, at: Vector3, now: number)
	local position = at + Vector3.yAxis * MovementGuard.ROOT_HEIGHT
	root.CFrame = CFrame.new(position) * root.CFrame.Rotation
	root.AssemblyLinearVelocity = Vector3.zero
	self.guard:reset(position, now)
end

-- Whether there is still ground under a body that stands or walks at `frame`, as high as its capsule says; else it falls from here on.
-- That is a claim: a capsule that stands in the air holds nobody up.
local function footed(self: Follow, frame: CFrame, dt: number, input: Input): (CFrame, boolean)
	local c, groundAt = self.character, input.groundAt
	if not groundAt then
		return frame, true
	end
	local at = frame.Position
	local under = groundAt(Vector3.new(at.X, at.Y + MovementGuard.ROOT_HEIGHT, at.Z))
	if under and math.abs(at.Y - under) < SINKS then
		return frame, true
	end
	local level = Vector3.new(at.X, c.now.frame.Position.Y, at.Z)
	under = groundAt(level + Vector3.yAxis * MovementGuard.ROOT_HEIGHT)
	if under and under >= level.Y - Falling.REACH then -- its capsule is above that: on the way down a step, or late
		return CFrame.new(at.X, under, at.Z) * frame.Rotation, true
	end
	local rim = self.legs:rests(level)
	if rim and at.Y > rim - SINKS then
		return CFrame.new(at.X, math.min(at.Y, rim), at.Z) * frame.Rotation, true
	end
	local before = c:stateAt(1, BEFORE).frame.Position
	local velocity = (at - before) * FLAT / BEFORE
	local feet = math.min(level.Y, at.Y)
	fall(self, feet, if velocity.Magnitude > Falling.FLIES then velocity.Unit * Falling.FLIES else velocity, dt, level.Y - feet)
	return CFrame.new(at.X, feet, at.Z) * frame.Rotation, false
end

-- The next piece of such a fall, whatever its capsule does.
local function falling(self: Follow, dt: number, root: BasePart, now: number): (CFrame, number)
	local legs = self.legs
	legs.state.yaw = Locomotion.yawOf(root.CFrame.LookVector, legs.state.yaw)
	self.guard:trust(root.CFrame.Position, now)
	local frame, air = legs:fallen(dt)
	local capsule = root.CFrame.Position - Vector3.yAxis * MovementGuard.ROOT_HEIGHT
	local body = frame.Position + Vector3.yAxis * air
	if capsule.Y < self.lowest - SINKING then -- it is on its way, only later: that may be a lot at this speed
		self.lowest, self.above = capsule.Y, 0
	elseif (capsule - body).Magnitude > FAR then
		self.above += dt
	end
	if self.above > HOVERS then
		self.above = 0
		put(self, root, body, now)
	end
	return frame, air
end

-- How it moves while it is thrown: so it goes on where there is no ground at the end.
local function remember(self: Follow, frame: CFrame, air: number, dt: number)
	local state = self.character.now
	local action = state.action
	if not action or not Locomotion.airborne(action) or self.legs.fall then
		self.flew = nil
		return
	end
	local way, _, speed = Locomotion.direction(Locomotion.yawOf(frame.LookVector, 0), action.yaw or 0), Locomotion.carried(action, state.actionT)
	self.flew = Falling.flight(self.flew, frame.Position.Y + air, way * speed, dt)
end

local function stands(self: Follow, frame: CFrame, air: number, dt: number, input: Input): (CFrame, number)
	local on, footing = footed(self, frame, dt, input)
	self.flew = nil
	return on, if footing then air else 0
end

-- The ground frame of the body for this step, and how high its feet are above it.
function Follow.step(self: Follow, dt: number, input: Input): (CFrame, number)
	local root, c = input.root, self.character
	self.falls = input.groundAt ~= nil
	if self.legs.fall then
		if not c.carried then
			local frame, air = falling(self, dt, root, input.now)
			self.hung = self.legs.fall == nil -- on the ground its capsule is waited for, as after somebody has let go of it
			return frame, air
		end
		self.legs.fall = nil
	end
	local loose = self.ride ~= nil and (self.ride :: Ride).falls and (self.ride :: Ride).gap == nil
	if c.carried or self.hung or loose then
		self.guard:trust(root.CFrame.Position, input.now)
	end
	if c.carried then
		self.ride, self.hung = nil, true
		return c.now.frame, c.now.air -- it is where the hand says, not here
	end
	local frame, air = self.guard:step(root, input.now, input.speedCap, input.groundAt, input.hop)
	if self.hung then
		self.hung = false
		if not Locomotion.airborne(c.now.action) then -- let go of on the ground
			joins(self, frame.Position)
		end
	end
	frame = turned(self, frame, dt, input.advance or 0)
	local carried, height = carry(self, input.now, input.advance or 0, frame.Position, dt)
	if carried then
		remember(self, carried, height, dt)
		return carried, height
	end
	local ride = self.ride
	if not ride then
		return stands(self, frame, air, dt, input)
	end
	local between, away = meet(ride, frame, dt, Locomotion.params(c.kit.name).walk * MovementGuard.SLACK)
	if away and between then
		put(self, root, between.Position, input.now)
	end
	if away or not between then
		self.ride = nil
	end
	return stands(self, between or frame, air, dt, input)
end

-- The same for a body that has lost its capsule: it stays where it is, but what carries it goes on, so that nobody hangs in the air.
function Follow.alone(self: Follow, dt: number, now: number): (CFrame, number)
	local c = self.character
	if c.carried then
		return c.now.frame, c.now.air
	end
	local at = c.now.frame
	if self.legs.fall then
		return self.legs:fallen(dt)
	end
	local carried, air = carry(self, now, 0, at.Position, dt)
	local frame = carried or at
	if self.falls and self.legs.fall == nil and not Legs.flies(c.now.action, c.now.actionT + dt) and not select(3, self.legs:travel(frame.Position, Vector3.zero, dt, true)) then
		fall(self, frame.Position.Y + air, Vector3.zero, dt)
	end
	remember(self, frame, air, dt)
	return frame, air
end

return Follow
