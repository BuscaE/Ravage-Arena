--!strict
-- The legs of a fighter run by the server: Locomotion applied through character.drive, held off walls, other fighters
-- and drops. Whoever steers says where to go and where to look; what the body can do follows from its voxels.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Locomotion = require(Core.Locomotion)
local Character = require(script.Parent.Character)
local Obstacles = require(script.Parent.Obstacles)
local Route = require(script.Parent.Route)

export type Options = {
	others: (() -> { Character.Character })?, -- bodies to keep apart from (this one may be among them)
	exclude: { Instance }?, -- never walls or floor: fighters, fragments, dropped weapons
	group: string?, -- collision group of bodies and weapons
	params: Locomotion.Params?,
	within: ((Vector3) -> boolean)?, -- places it may walk to of its own will
	through: (() -> { Instance })?, -- what it does not walk round, because it breaks it
}
type Fields = {
	character: Character.Character, options: Options, params: Locomotion.Params, state: Locomotion.State,
	wish: Vector3, face: number?, ahead: number?, pace: number?,
	route: Route.Route,
	radius: number, -- studs it keeps between its middle and a wall
}

local Legs = {}
Legs.__index = Legs
export type Legs = typeof(setmetatable({} :: Fields, Legs))

local STEP_UP, STEP_DOWN = 1.5, 2.5
-- Studs above the ground at which walls are looked for: just above the highest step, and the ground from a little above that. A
-- ledge is one or the other; between the two a body would walk into it and stay inside, where no ray sees it.
local WALL, FLOOR = STEP_UP + 0.05, STEP_UP + 0.1
local SLOPE = 0.7 -- upwards part of the normal of what is walked on: a ray along the ground meets a ramp as well
local FLAT = Vector3.new(1, 0, 1)
local SHOULDERS = { 0, math.rad(50), math.rad(-50) } -- beside the way it goes: there it feels for walls too, or it would graze into them

local function floorAt(self: Legs, position: Vector3): number?
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = self.options.exclude or {}
	if self.options.group then
		params.CollisionGroup = self.options.group
	end
	local hit = workspace:Raycast(position + Vector3.yAxis * FLOOR, Vector3.yAxis * -(FLOOR + STEP_DOWN), params)
	return if hit then hit.Position.Y else nil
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

-- What is left of a wanted move: walls stop it or turn it along them, drops stop it.
local function allowed(self: Legs, from: Vector3, move: Vector3): Vector3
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
	if result.Magnitude > 1e-6 and floorAt(self, from) and not floorAt(self, from + result + result.Unit * 0.5) then
		return Vector3.zero
	end
	return result
end

-- Where a wanted move really ends, on the ground if there is any. through: other bodies do not matter. Second result:
-- whether something was in the way.
function Legs.travel(self: Legs, from: Vector3, move: Vector3, dt: number, through: boolean): (Vector3, boolean)
	local wanted = if through then move else apart(self, from, move, dt)
	local result = allowed(self, from, wanted)
	local to = from + result
	local floor = floorAt(self, to)
	return if floor then Vector3.new(to.X, floor, to.Z) else to, (result - wanted).Magnitude > 1e-4
end

local function drive(self: Legs, dt: number): (CFrame, number?)
	local c, s = self.character, self.state
	local status = c.structure.status
	local frame = c.now.frame
	s.yaw = Locomotion.yawOf(frame.LookVector, s.yaw) -- whoever placed the body decided which way it looks
	if c.push ~= Vector3.zero then
		Locomotion.shove(s, c.push)
		c.push = Vector3.zero
	end
	local action = c.now.action
	local wish = self.wish
	if self.ahead then
		wish = self.route:turn(frame.Position + Vector3.yAxis * WALL, wish, self.ahead, dt)
	end
	local moved = Locomotion.step(s, self.params, {
		wish = wish, face = self.face, pace = self.pace, mode = if status then status.locomotion else "Normal",
		action = action, actionT = c.now.actionT + dt,
	}, dt)
	local dashing = action ~= nil and action.kind ~= "Roll" and select(3, Locomotion.carried(action, c.now.actionT + dt)) == true
	local to, held = self:travel(frame.Position, moved, dt, dashing) -- a dash goes through the others, and so does a body that is thrown
	c.blocked = held
	if held then -- it ran into something: only what goes along that is left
		local went = (to - frame.Position) * FLAT
		local along = if went.Magnitude > 1e-4 then went.Unit else Vector3.zero
		s.velocity, s.knock = along * math.max(0, s.velocity:Dot(along)), along * math.max(0, s.knock:Dot(along))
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
		wish = Vector3.zero, face = nil, ahead = nil, pace = nil, route = route, radius = radius,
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