--!strict
-- The legs of a fighter run by the server: Locomotion applied through character.drive, held off walls, other fighters
-- and drops. Whoever steers says where to go and where to look; what the body can do follows from its voxels.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Locomotion = require(Core.Locomotion)
local Character = require(script.Parent.Character)
local Obstacles = require(script.Parent.Obstacles)

export type Options = {
	others: (() -> { Character.Character })?, -- bodies to keep apart from (this one may be among them)
	exclude: { Instance }?, -- never walls or floor: fighters, fragments, dropped weapons
	group: string?, -- collision group of bodies and weapons
	params: Locomotion.Params?,
}
type Fields = {
	character: Character.Character, options: Options, params: Locomotion.Params, state: Locomotion.State,
	wish: Vector3, face: number?,
}

local Legs = {}
Legs.__index = Legs
export type Legs = typeof(setmetatable({} :: Fields, Legs))

local RADIUS = 1.1 -- studs a body keeps between its middle and a wall
local APART = 2.2 -- studs between the middles of two bodies
local WAIST = 2 -- studs above the ground at which walls are looked for
local STEP_UP, STEP_DOWN = 1.5, 2.5
local FLAT = Vector3.new(1, 0, 1)

local function floorAt(self: Legs, position: Vector3): number?
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = self.options.exclude or {}
	if self.options.group then
		params.CollisionGroup = self.options.group
	end
	local hit = workspace:Raycast(position + Vector3.yAxis * STEP_UP, Vector3.yAxis * -(STEP_UP + STEP_DOWN), params)
	return if hit then hit.Position.Y else nil
end

local function open(self: Legs, from: Vector3, move: Vector3): boolean
	local waist = from + Vector3.yAxis * WAIST
	return Obstacles.visible(waist, waist + move + move.Unit * RADIUS, self.options.exclude or {}, self.options.group)
end

-- What is left of a wanted move: walls stop it or turn it along them, drops and other bodies stop it.
local function allowed(self: Legs, from: Vector3, move: Vector3): Vector3
	if move.Magnitude < 1e-6 then
		return Vector3.zero
	end
	local result = move
	if not open(self, from, move) then
		result = Vector3.zero
		for _, part in { Vector3.new(move.X, 0, 0), Vector3.new(0, 0, move.Z) } do
			if part.Magnitude > 1e-6 and part.Magnitude > result.Magnitude and open(self, from, part) then
				result = part
			end
		end
	end
	local others = self.options.others
	if others then
		for _, other in others() do
			if other == self.character or not other.active then
				continue
			end
			local towards = (other.now.frame.Position - from) * FLAT
			local distance = towards.Magnitude
			if distance > 1e-3 and (towards - result).Magnitude < APART then
				local inward = result:Dot(towards.Unit)
				if inward > 0 then
					result -= towards.Unit * inward
				end
			end
		end
	end
	if result.Magnitude > 1e-6 and floorAt(self, from) and not floorAt(self, from + result + result.Unit * 0.5) then
		return Vector3.zero
	end
	return result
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
	local moved = Locomotion.step(s, self.params, {
		wish = self.wish, face = self.face, mode = if status then status.locomotion else "Normal",
		action = action, actionT = c.now.actionT + dt,
	}, dt)
	local from = frame.Position
	local result = allowed(self, from, moved)
	if (result - moved).Magnitude > 1e-4 then
		s.velocity, s.knock = Vector3.zero, Vector3.zero -- it ran into something
	end
	local to = from + result
	local floor = floorAt(self, to)
	if floor then
		to = Vector3.new(to.X, floor, to.Z)
	end
	return CFrame.new(to) * CFrame.Angles(0, s.yaw, 0), s.air
end

-- Takes over character.drive. The body stands still until it is steered.
function Legs.new(character: Character.Character, options: Options?): Legs
	local o: Options = options or {}
	local self: Legs = setmetatable({
		character = character, options = o, params = o.params or Locomotion.params(character.kit.name),
		state = Locomotion.new(Locomotion.yawOf(character.now.frame.LookVector, 0)),
		wish = Vector3.zero, face = nil,
	} :: Fields, Legs)
	character.drive = function(dt: number)
		return drive(self, dt)
	end
	return self
end

-- wish: world, planar, length 0..1 (share of full speed). face: yaw to turn to, nil to keep the current one. Both hold
-- until the next call.
function Legs.steer(self: Legs, wish: Vector3, face: number?)
	self.wish = if wish == wish then wish else Vector3.zero
	self.face = face
end

return Legs