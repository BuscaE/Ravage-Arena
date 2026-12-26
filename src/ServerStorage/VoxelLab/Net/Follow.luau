--!strict
-- Where the server has the body of a player. While it walks that is where its capsule is, which the client moves and the
-- guard checks. A roll or a dash is the server's own: the capsule arrives late and drawn out (a dash of 0.18 s was seen to
-- take a second), and a blade that hangs on it would cut where the player was. So the body leaves from where it stands and
-- travels as Locomotion.carried says, held up by the same walls and bodies as an opponent run by the server, and the
-- capsule may take its time: the body waits for it at the end, and what is left between the two is walked off.
-- The ride starts where the player is by then, not where the capsule still is: that much is made good on the way (Lead).

local Core = game:GetService("ReplicatedStorage").VoxelCore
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
	owed: Vector3, -- studs by which the player began it ahead of the body
	over: number, -- seconds since it ended
	seen: Vector3, quiet: number, -- the capsule, and seconds since it last moved
	gap: Vector3?, -- once the capsule is there: from it to the body
}
type Fields = { character: Character.Character, guard: MovementGuard.MovementGuard, legs: Legs.Legs, ride: Ride?,
	facing: { yaw: number, at: number }?, -- as the player last told it with a roll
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
local EASE = 8 -- studs/s at which the two come together

-- legs: what holds the body up during a ride; they do not drive it.
function Follow.new(character: Character.Character, guard: MovementGuard.MovementGuard, options: Legs.Options): Follow
	return setmetatable({ character = character, guard = guard, legs = Legs.new(character, options), ride = nil, facing = nil } :: Fields, Follow)
end

-- How far the player is ahead of what has arrived of the body. A swing's ride begins `advance` earlier than on the way.
local function ahead(self: Follow, late: number): Vector3
	local c = self.character
	local seen: { Lead.Seen } = {}
	for i = 0, 2 do
		local state = c:stateAt(1, i * Lead.SPAN)
		local action = state.action
		if action and (action.kind == "Stagger" or action.kind == "Held" or select(3, Locomotion.carried(action, state.actionT))) then
			return Vector3.zero -- its legs were not what moved it
		end
		seen[i + 1] = { at = state.frame.Position, yaw = 0 }
	end
	return Lead.guess(seen[1], seen[2], seen[3], late, Locomotion.params(c.kit.name).walk * MovementGuard.SLACK).offset
end

-- The next piece of a ride that is under way, or nil.
local function carry(self: Follow, input: Input, capsule: Vector3, dt: number): CFrame?
	local state = self.character.now
	local action, t = state.action, state.actionT + dt
	local reached, _, carrying = Locomotion.carried(action, t)
	local ride = self.ride
	if not action or not (carrying or (ride and ride.id == action.id and reached > ride.covered)) then
		return nil
	end
	if not ride or ride.id ~= action.id then
		local told = self.facing
		local rolls = action.kind == "Roll"
		local yaw = if rolls and told and input.now - told.at < HEARD then told.yaw else Locomotion.yawOf(state.frame.LookVector, 0)
		ride = {
			id = action.id, covered = 0, at = state.frame.Position, yaw = yaw, through = not rolls,
			way = Locomotion.direction(yaw, if rolls then action.yaw or 0 else math.pi),
			owed = ahead(self, Lead.ARRIVES + (if rolls then 0 else input.advance or 0)),
			over = 0, seen = capsule, quiet = 0, gap = nil,
		} :: Ride
		self.ride = ride
	end
	local r = ride :: Ride
	local owed = if r.owed.Magnitude > AHEAD * dt then r.owed.Unit * (AHEAD * dt) else r.owed
	r.owed -= owed
	r.at = self.legs:travel(r.at, r.way * (reached - r.covered) + owed, dt, r.through)
	r.covered = reached
	return CFrame.new(r.at) * CFrame.Angles(0, r.yaw, 0)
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
		if to:Dot(ride.way) > NEAR and not stopped then
			if ride.over < LATE then
				return CFrame.new(ride.at) * frame.Rotation, false
			elseif to.Magnitude > FAR then
				return CFrame.new(ride.at) * frame.Rotation, true
			end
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

-- The ground frame of the body for this step, and how high its feet are above it.
function Follow.step(self: Follow, dt: number, input: Input): (CFrame, number)
	local root = input.root
	local frame, air = self.guard:step(root, input.now, input.speedCap, input.groundAt, input.hop)
	local carried = carry(self, input, frame.Position, dt)
	if carried then
		return carried, 0
	end
	local ride = self.ride
	if not ride then
		return frame, air
	end
	local between, put = meet(ride, frame, dt, Locomotion.params(self.character.kit.name).walk * MovementGuard.SLACK)
	if put and between then
		local position = between.Position + Vector3.yAxis * MovementGuard.ROOT_HEIGHT
		root.CFrame = CFrame.new(position) * root.CFrame.Rotation
		root.AssemblyLinearVelocity = Vector3.zero
		self.guard:reset(position, input.now)
	end
	if put or not between then
		self.ride = nil
	end
	return between or frame, air
end

return Follow
