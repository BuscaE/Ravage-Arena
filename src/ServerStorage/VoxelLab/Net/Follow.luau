--!strict
-- Where the server has the body of a player. While it walks that is where its capsule is, which the client moves and the
-- guard checks. A roll or a dash is the server's own: the capsule arrives late and drawn out (a dash of 0.18 s was seen to
-- take a second), and a blade that hangs on it would cut where the player was. So the body leaves from where it stands and
-- travels as Locomotion.carried says, held up by the same walls and bodies as an opponent run by the server, and the
-- capsule may take its time: the body waits for it at the end, and what is left between the two is walked off.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Locomotion = require(Core.Locomotion)
local Character = require(script.Parent.Parent.Character)
local Legs = require(script.Parent.Parent.Legs)
local MovementGuard = require(script.Parent.MovementGuard)

export type Input = {
	root: BasePart, now: number, speedCap: number, hop: boolean,
	groundAt: ((Vector3) -> number?)?,
}
type Ride = {
	id: number, covered: number, -- studs of it, by Locomotion
	at: Vector3, way: Vector3, yaw: number, through: boolean, -- through: bodies do not stop it
	over: number, -- seconds since it ended
	seen: Vector3, quiet: number, -- the capsule, and seconds since it last moved
	gap: Vector3?, -- once the capsule is there: from it to the body
}
type Fields = { character: Character.Character, guard: MovementGuard.MovementGuard, legs: Legs.Legs, ride: Ride? }

local Follow = {}
Follow.__index = Follow
export type Follow = typeof(setmetatable({} :: Fields, Follow))

local FLAT = Vector3.new(1, 0, 1)
local LATE = 1.2 -- seconds the body waits for its capsule
local NEAR = 0.3 -- studs of the way that may be missing when the capsule counts as arrived
local QUIET, SHORT = 0.25, 2.5 -- one that has stood still so long, no farther away than this, has stopped somewhere else
local FAR = 4 -- studs between the two after that time that are not walked off: the capsule is put where the body is
local EASE = 8 -- studs/s at which the two come together

-- legs: what holds the body up during a ride; they do not drive it.
function Follow.new(character: Character.Character, guard: MovementGuard.MovementGuard, options: Legs.Options): Follow
	return setmetatable({ character = character, guard = guard, legs = Legs.new(character, options), ride = nil } :: Fields, Follow)
end

-- The next piece of a ride that is under way, or nil.
local function carry(self: Follow, capsule: Vector3, dt: number): CFrame?
	local state = self.character.now
	local action, t = state.action, state.actionT + dt
	local reached, _, carrying = Locomotion.carried(action, t)
	local ride = self.ride
	if not action or not (carrying or (ride and ride.id == action.id and reached > ride.covered)) then
		return nil
	end
	if not ride or ride.id ~= action.id then
		local yaw = Locomotion.yawOf(state.frame.LookVector, 0)
		ride = {
			id = action.id, covered = 0, at = state.frame.Position, yaw = yaw, through = action.kind == "Attack",
			way = Locomotion.direction(yaw, if action.kind == "Roll" then action.yaw or 0 else math.pi),
			over = 0, seen = capsule, quiet = 0, gap = nil,
		} :: Ride
		self.ride = ride
	end
	local r = ride :: Ride
	r.at = self.legs:travel(r.at, r.way * (reached - r.covered), dt, r.through)
	r.covered = reached
	return CFrame.new(r.at) * CFrame.Angles(0, r.yaw, 0)
end

-- After a ride: where the body is as long as the capsule (standing at `frame`) is somewhere else. Second result: the
-- capsule has to be put there.
local function meet(ride: Ride, frame: CFrame, dt: number): (CFrame?, boolean)
	local gap = ride.gap
	if not gap then
		local to = (ride.at - frame.Position) * FLAT
		ride.over += dt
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
	if left <= 0 then
		return nil, false
	end
	ride.gap = (gap :: Vector3).Unit * left
	return frame + ride.gap :: Vector3, false
end

-- The ground frame of the body for this step, and how high its feet are above it.
function Follow.step(self: Follow, dt: number, input: Input): (CFrame, number)
	local root = input.root
	local frame, air = self.guard:step(root, input.now, input.speedCap, input.groundAt, input.hop)
	local carried = carry(self, frame.Position, dt)
	if carried then
		return carried, 0
	end
	local ride = self.ride
	if not ride then
		return frame, air
	end
	local between, put = meet(ride, frame, dt)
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
