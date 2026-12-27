--!strict
-- The legs of a fighter run by the server: Locomotion applied through character.drive, held off walls, other fighters
-- and drops. Whoever steers says where to go and where to look; what the body can do follows from its voxels.
-- No body goes over an edge by what it does itself, a dash included. A hard push or a throw takes it over, and where the ground goes
-- from under it, it falls as well (Falling).

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Falling = require(Core.Falling)
local Locomotion = require(Core.Locomotion)
local Pose = require(Core.Pose)
local Character = require(script.Parent.Character)
local Obstacles = require(script.Parent.Obstacles)
local Route = require(script.Parent.Route)

export type Options = {
	others: (() -> { Character.Character })?, -- bodies to keep apart from (this one may be among them)
	exclude: { Instance }?, -- never walls or floor: fighters, fragments, dropped weapons
	ground: (() -> { Instance }?)?, -- all that holds it up, whatever else lies under it; nil: everything solid that is not excluded
	group: string?, -- collision group of bodies and weapons
	params: Locomotion.Params?,
	within: ((Vector3) -> boolean)?, -- places it may walk to of its own will
	through: (() -> { Instance })?, -- what it does not walk round, because it breaks it
	falls: boolean?, -- where there is no ground it falls; nil: it keeps its height, as in a lab without a floor
	rim: boolean?, -- ground a little beside its middle still holds it up, as it does the capsule of a player
}
type Fields = {
	character: Character.Character, options: Options, params: Locomotion.Params, state: Locomotion.State,
	wish: Vector3, face: number?, ahead: number?, pace: number?,
	route: Route.Route,
	radius: number, -- studs it keeps between its middle and a wall
	fall: Falling.Fall?, -- there is no ground under it
	flew: Falling.Flight?, -- of the step before, while it was thrown or leapt
}

local Legs = {}
Legs.__index = Legs
export type Legs = typeof(setmetatable({} :: Fields, Legs))

local STEP_UP, STEP_DOWN = 1.5, Falling.REACH
-- Studs above the ground at which walls are looked for: just above the highest step, and the ground from a little above that. A
-- ledge is one or the other; between the two a body would walk into it and stay inside, where no ray sees it.
local WALL, FLOOR = STEP_UP + 0.05, STEP_UP + 0.1
local SLOPE = 0.7 -- upwards part of the normal of what is walked on: a ray along the ground meets a ramp as well
local FLAT = Vector3.new(1, 0, 1)
local function around(points: number, near: number, far: number): { Vector3 }
	local out = {}
	for k = 0, points - 1 do
		table.insert(out, CFrame.Angles(0, k * 2 * math.pi / points, 0) * Vector3.new(if k % 2 == 0 then far else near, 0, 0))
	end
	return out
end
-- Beside the middle. A crack in the floor is no drop. And of a capsule that hangs over an edge some floor is within RIM: more than its
-- client asks for (Mover, FEET), so that it is the player who falls first.
local CRACK, RIM = around(4, 0.35, 0.35), around(12, 0.7, 1.3)
local FAR = 1e6 -- a push that nothing withstands
local PIECE = 0.5 -- studs of a way that are looked at in one: what the fastest charge covers in a frame that does not hang
local SHOULDERS = { 0, math.rad(50), math.rad(-50) } -- beside the way it goes: there it feels for walls too, or it would graze into them
local AHEAD = 0.5 -- studs before its middle at which it sees an edge
local TURN, TURNS, HALVES = math.rad(30), 5, 4 -- how it feels for where an edge runs: in turns to either side, the last one halved
local SIDEWAYS = 0.15 -- share of a way that must be left along an edge: whoever wants straight out over it stands still
local HARDLY = 0.5 -- studs/s of a push that is as good as over

local function floorAt(self: Legs, position: Vector3, reach: number?): number?
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local ground = if self.options.ground then self.options.ground() else nil
	params.FilterType = if ground then Enum.RaycastFilterType.Include else Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ground or self.options.exclude or {}
	if self.options.group then
		params.CollisionGroup = self.options.group
	end
	local hit = workspace:Raycast(position + Vector3.yAxis * FLOOR, Vector3.yAxis * -(FLOOR + (reach or STEP_DOWN)), params)
	return if hit then hit.Position.Y else nil
end

-- Whether something beside its middle holds it up there.
function Legs.rests(self: Legs, position: Vector3): number?
	for _, offset in if self.options.rim then RIM else CRACK do
		local floor = floorAt(self, position + offset)
		if floor then
			return floor
		end
	end
	return nil
end

-- The way a wall between two points faces; nil: there is none.
local function wall(from: Vector3, to: Vector3, exclude: { Instance }, group: string?): Vector3?
	local normal = Obstacles.normal(from, to, exclude, group)
	return if normal and normal.Y < SLOPE then normal else nil
end

local function open(self: Legs, from: Vector3, move: Vector3): boolean
	local waist = from + Vector3.yAxis * WALL
	local to, exclude, group = waist + move + move.Unit * self.radius, self.options.exclude or {}, self.options.group
	return wall(waist, to, exclude, group) == nil and wall(to, waist, exclude, group) == nil -- a ray does not report what it starts in
end

-- What is left of a move next to the other living bodies.
local function apart(self: Legs, from: Vector3, move: Vector3, dt: number): Vector3
	local others = self.options.others
	if not others then
		return move
	end
	local at: { Vector3 }, gaps: { number } = {}, {}
	for _, other in others() do
		local status = other.structure.status
		if other ~= self.character and other.active and not (status and not status.alive) then
			local gap = self.radius + (other.kit.radius or Locomotion.RADIUS)
			table.insert(at, other:soon(from, gap))
			table.insert(gaps, gap)
		end
	end
	local planted = self.state.mode == "Hop" and self.state.stage ~= "Flight"
	return Locomotion.separate(from, move, at, dt, not planted, -Locomotion.facing(self.state.yaw), gaps)
end

-- What is left of a move over an edge if it goes along that. The drop begins and ends somewhere on a circle around the feet, and the edge
-- faces the middle between the two.
local function skirt(self: Legs, from: Vector3, move: Vector3): Vector3
	local reach = move.Unit * (AHEAD + move.Magnitude)
	local function drop(angle: number): boolean
		return floorAt(self, from + CFrame.Angles(0, angle, 0) * reach) == nil
	end
	local middle = 0
	for _, side in { 1, -1 } do
		local last, step = 0, TURN
		for _ = 1, TURNS do
			if not drop(side * (last + step)) then
				break
			end
			last += step
		end
		for _ = 1, HALVES do
			step /= 2
			last += if drop(side * (last + step)) then step else 0
		end
		middle += side * last / 2
	end
	local out = CFrame.Angles(0, middle, 0) * move.Unit
	local left = move - out * move:Dot(out)
	if left.Magnitude < SIDEWAYS * move.Magnitude or not floorAt(self, from + left + left.Unit * AHEAD) or not open(self, from, left) then
		return Vector3.zero
	end
	return left
end

-- What is left of a wanted move: walls stop it or turn it along them, drops stop it. over: a push that may take it over one.
-- walks: a drop turns it along the edge as well, or whoever cuts a corner of a bridge would stand there for good.
local function allowed(self: Legs, from: Vector3, move: Vector3, over: Vector3, walks: boolean): Vector3
	if move.Magnitude < 1e-6 then
		return Vector3.zero
	end
	local result = move
	local waist = from + Vector3.yAxis * WALL
	for _ = 1, 2 do -- a corner is two walls
		for _, angle in SHOULDERS do
			if result.Magnitude < 1e-6 then
				break
			end
			local way = CFrame.Angles(0, angle, 0) * result.Unit
			local normal = wall(waist, waist + (if angle == 0 then result else Vector3.zero) + way * self.radius, self.options.exclude or {}, self.options.group)
			local out = if normal then normal * FLAT else Vector3.zero
			if out.Magnitude > 0.1 then
				result -= out.Unit * math.min(0, result:Dot(out.Unit)) -- along the wall
			end
		end
	end
	if result.Magnitude < 1e-6 or not open(self, from, result) then
		return Vector3.zero
	end
	-- a player who hangs over the edge already is not held there, and in a lab without a floor nobody is
	if not Falling.over(over, result.Unit) and not floorAt(self, from + result + result.Unit * AHEAD)
		and ((self.options.falls and not self.options.rim) or floorAt(self, from)) then
		return if walks then skirt(self, from, result) else Vector3.zero
	end
	return result
end

local function piece(self: Legs, from: Vector3, move: Vector3, dt: number, through: boolean, over: Vector3, thrown: boolean, walks: boolean): (Vector3, boolean, boolean)
	local wanted = if through then move else apart(self, from, move, dt)
	local result = allowed(self, from, wanted, if thrown and wanted.Magnitude > 1e-6 then wanted.Unit * FAR else over, walks)
	local to = from + result
	local floor = floorAt(self, to)
	return if floor then Vector3.new(to.X, floor, to.Z) else to, (result - wanted).Magnitude > 1e-4,
		floor ~= nil or self:rests(to) ~= nil
end

-- Where a wanted move really ends, on the ground if there is any. through: other bodies do not matter. over: a push (studs/s) that may
-- take it over an edge; thrown: somebody has, wherever that goes. walks: it goes there step by step, and so along an edge.
-- Second result: whether something was in the way. Third: whether there is ground. A wall or a drop refuses all of what is asked for
-- at once, so a long way, after a frame that hung, is gone in pieces: it ends where it would have ended without, and follows a slope.
function Legs.travel(self: Legs, from: Vector3, move: Vector3, dt: number, through: boolean, over: Vector3?, thrown: boolean?, walks: boolean?): (Vector3, boolean, boolean)
	local count = math.max(1, math.ceil(move.Magnitude / PIECE))
	local at, held, grounded = from, false, false
	for _ = 1, count do
		local to, stopped, ground = piece(self, at, move / count, dt / count, through, over or Vector3.zero, thrown == true, walks == true)
		local stuck = stopped and ((to - at) * FLAT).Magnitude < 1e-3 -- along a wall it goes on
		at, held, grounded = to, held or stopped, ground
		if stuck then
			break
		end
	end
	return at, held, grounded
end

-- There is no ground under it: from here on `fallen` says where it is. feet: how high they are. velocity: its own until now. speed: downwards.
function Legs.drop(self: Legs, feet: number, velocity: Vector3, speed: number)
	self.fall = Falling.new(feet, velocity, speed)
	self.state = Locomotion.new(self.state.yaw) -- whatever its legs were at is over
	self.character.fell = { kind = "Falling", duration = 0 }
end

-- The next piece of a fall: the ground frame of the body, and how high its feet are above that. It ends (self.fall) on the ground.
function Legs.fallen(self: Legs, dt: number): (CFrame, number)
	local fall = self.fall :: Falling.Fall
	local c, s = self.character, self.state
	local at = c.now.frame.Position
	local from = Vector3.new(at.X, fall.feet, at.Z)
	local wanted = fall.drift * dt
	local moved = if wanted.Magnitude > 1e-6 then allowed(self, from, wanted, wanted.Unit * FAR, false) else Vector3.zero
	if (moved - wanted).Magnitude > 1e-4 then
		local along = if moved.Magnitude > 1e-6 then moved.Unit else Vector3.zero
		fall.drift = along * math.max(0, fall.drift:Dot(along))
	end
	local to = from + moved
	local function below(feet: number, reach: number): number?
		return floorAt(self, Vector3.new(to.X, feet, to.Z), reach)
	end
	local landed = Falling.step(fall, dt, below)
	local height, air = Falling.shown(fall, below)
	if landed then
		self.fall = nil
		s.velocity = fall.drift / 2
		c.fell = { kind = "Landed", duration = Falling.stagger(Falling.depth(fall)) }
	end
	return CFrame.new(to.X, height, to.Z) * CFrame.Angles(0, s.yaw, 0), air
end

-- What an action still does to a body that has no ground under it: a throw and a leap end first.
function Legs.flies(action: Pose.Action?, t: number): boolean
	return (Locomotion.airborne(action) and (action :: Pose.Action).move ~= "Falling" and t < (action :: Pose.Action).duration) or Locomotion.lifted(action, t) > 0
end

local function drive(self: Legs, dt: number): (CFrame, number?)
	if self.fall then
		if self.character.carried then
			self.fall = nil
		else
			self.character.push = Vector3.zero
			return self:fallen(dt)
		end
	end
	local c, s = self.character, self.state
	local status = c.structure.status
	local frame = c.now.frame
	s.yaw = Locomotion.yawOf(frame.LookVector, s.yaw) -- whoever placed the body decided which way it looks
	if c.push ~= Vector3.zero then
		Locomotion.shove(s, c.push)
		c.push = Vector3.zero
	end
	local action, t = c.now.action, c.now.actionT + dt
	local wish = self.wish
	if self.ahead then
		wish = self.route:turn(frame.Position + Vector3.yAxis * WALL, wish, self.ahead, dt)
	end
	local push = Falling.push(s)
	local moved = Locomotion.step(s, self.params, {
		wish = wish, face = self.face, pace = self.pace, mode = if status then status.locomotion else "Normal",
		action = action, actionT = t,
	}, dt)
	local dashing = action ~= nil and action.kind ~= "Roll" and select(3, Locomotion.carried(action, t)) == true
	local flies = Legs.flies(action, t)
	local walks = (action == nil or action.kind == "Guard") and push.Magnitude < HARDLY
	-- a dash goes through the others, and so does a body that is thrown
	local to, held, grounded = self:travel(frame.Position, moved, dt, dashing, push, flies and Locomotion.airborne(action), walks)
	c.blocked = held
	if held then -- it ran into something: only what goes along that is left
		local went = (to - frame.Position) * FLAT
		local along = if went.Magnitude > 1e-4 then went.Unit else Vector3.zero
		s.velocity, s.knock = along * math.max(0, s.velocity:Dot(along)), along * math.max(0, s.knock:Dot(along))
	end
	local feet, velocity = to.Y + s.air, (to - frame.Position) * FLAT / dt
	local flight = if flies or self.flew then Falling.flight(self.flew, feet, velocity, dt) else nil
	self.flew = if flies then flight else nil
	if self.options.falls and not grounded and not flies then
		self:drop(feet, if flight then flight.velocity else velocity, if flight then flight.sinks else 0)
		return CFrame.new(to) * CFrame.Angles(0, s.yaw, 0), feet - to.Y
	end
	return CFrame.new(to) * CFrame.Angles(0, s.yaw, 0), s.air
end

-- Takes over character.drive. The body stands still until it is steered.
function Legs.new(character: Character.Character, options: Options?): Legs
	local o: Options = options or {}
	local radius = character.kit.radius or Locomotion.RADIUS
	local route = Route.new({ radius = radius, free = function(from: Vector3, to: Vector3): boolean
		if o.within and not o.within(to) and o.within(from) then
			return false
		end
		local exclude = o.exclude or {}
		if o.through then
			exclude = table.clone(exclude)
			table.move(o.through(), 1, #o.through(), #exclude + 1, exclude)
		end
		return wall(from, to, exclude, o.group) == nil
	end })
	local self: Legs = setmetatable({
		character = character, options = o, params = o.params or Locomotion.params(character.kit.name),
		state = Locomotion.new(Locomotion.yawOf(character.now.frame.LookVector, 0)),
		wish = Vector3.zero, face = nil, ahead = nil, pace = nil, route = route, radius = radius, fall = nil, flew = nil,
	} :: Fields, Legs)
	character.drive = function(dt: number)
		return drive(self, dt)
	end
	return self
end

-- wish: world, planar, length 0..1 as a share of the walking speed, up to run / walk for a body that runs. face: yaw to turn
-- to, nil to keep the current one. Both hold until the next call. ahead: it finds its way round what stands there, up to so
-- many studs away; nil: straight on. pace: for two legs, times the walking speed; nil: 1.
function Legs.steer(self: Legs, wish: Vector3, face: number?, ahead: number?, pace: number?)
	self.wish = if wish == wish then wish else Vector3.zero
	self.face, self.ahead, self.pace = face, ahead, pace
end

return Legs