--!strict
-- Moves the player's own capsule by Locomotion. The player's input arrives as the direction the default controls ask
-- the Humanoid to walk; the server sees only where the capsule is (MovementGuard).
--
-- On two legs the Humanoid still does the walking (slopes, steps and falls are its business) at the speed and in the
-- direction Locomotion says. On one leg its state machine is switched off and the capsule's velocity is set directly,
-- so that a planted foot does not slide at all and the hop has its own height and weight.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = ReplicatedStorage:WaitForChild("VoxelCore")
local Locomotion = require(Core.Locomotion)
local Pose = require(Core.Pose)
local MovementFrame = Vector3.new(1, 0, 1)

-- What the client knows about its own fighter.
export type Self = {
	kit: string,
	missing: { [string]: boolean }, -- limbs that no longer work
	action: Pose.Action?, actionT: number,
}
type Fields = {
	provide: () -> Self?, ignore: { Instance }, others: () -> { Vector3 },
	root: BasePart?, humanoid: Humanoid?,
	state: Locomotion.State, pushed: Vector3,
	wish: Vector3, face: number?,
	footing: number, fall: number, falling: boolean, -- one leg: height of the ground stood on, speed of a fall
	drift: Vector3, -- horizontal velocity kept while falling
}

local Mover = {}
Mover.__index = Mover
export type Mover = typeof(setmetatable({} :: Fields, Mover))

local ROOT_HEIGHT = 3 -- root centre above the ground, as the server spawns the capsule
local STEP = "Mover"
local STEP_UP, DROP = 1.5, 0.6 -- studs of ground rising or falling away that a hopper takes in its stride
local FEET = { Vector3.zero, Vector3.new(0.8, 0, 0), Vector3.new(-0.8, 0, 0), Vector3.new(0, 0, 0.4), Vector3.new(0, 0, -0.4) }

local function bind(self: Mover): (BasePart?, Humanoid?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		self.root, self.humanoid = nil, nil
		return nil, nil
	end
	if root ~= self.root or humanoid ~= self.humanoid then
		self.root, self.humanoid = root, humanoid
		self.state = Locomotion.new(Locomotion.yawOf(root.CFrame.LookVector, 0))
		self.pushed, self.wish, self.drift = Vector3.zero, Vector3.zero, Vector3.zero
		self.footing, self.fall, self.falling = root.Position.Y - ROOT_HEIGHT, 0, false
		humanoid.EvaluateStateMachine = true
	end
	return root, humanoid
end

local function mode(self: Mover, info: Self?): Locomotion.Mode
	if not info then
		return "Normal"
	end
	local left, right = info.missing.LeftLeg, info.missing.RightLeg
	return if left and right then "Dead" elseif left or right then "Hop" else "Normal"
end

local function advance(self: Mover, dt: number): Vector3
	local info = self.provide()
	if self.pushed ~= Vector3.zero then
		Locomotion.shove(self.state, self.pushed)
		self.pushed = Vector3.zero
	end
	return Locomotion.step(self.state, Locomotion.params(if info then info.kit else "Humanoid"), {
		wish = self.wish, face = self.face, mode = mode(self, info),
		action = if info then info.action else nil, actionT = if info then info.actionT else 0,
	}, dt)
end

-- What is left of a travel next to the other living bodies, as for server fighters.
local function apart(self: Mover, root: BasePart, move: Vector3, dt: number): Vector3
	local planted = self.state.mode == "Hop" and self.state.stage ~= "Flight"
	local feet = root.Position - Vector3.yAxis * (ROOT_HEIGHT + self.state.air)
	return Locomotion.separate(feet, move, self.others(), dt, not planted, -Locomotion.facing(self.state.yaw))
end

local function hopping(self: Mover): boolean
	return mode(self, self.provide()) == "Hop"
end

local function rayParams(self: Mover, root: BasePart): RaycastParams
	local ignore = table.clone(self.ignore)
	table.insert(ignore, root.Parent :: Instance)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.CollisionGroup = root.CollisionGroup
	return params
end

-- The ground under the capsule that its feet at height `feet` could stand on. The middle decides, as it does for the
-- server; the edges only hold a body that stands half over a drop.
local function groundUnder(self: Mover, root: BasePart, feet: number): number?
	local params = rayParams(self, root)
	local position = root.Position
	local turn = CFrame.Angles(0, self.state.yaw, 0)
	local best: number? = nil
	for i, offset in FEET do
		local from = position + turn:VectorToWorldSpace(offset)
		local hit = workspace:Raycast(from, Vector3.new(0, feet - STEP_UP - 3 - from.Y, 0), params)
		local y = hit and hit.Position.Y
		if y and y <= feet + STEP_UP then
			if i == 1 and y >= feet - DROP then
				return y
			end
			best = math.max(best or y, y)
		end
	end
	return best
end

-- Render step: read what the player wants; walk on two legs.
local function input(self: Mover, dt: number)
	if dt <= 0 then
		return -- the engine sometimes sends an empty frame; 0 / 0 would lose the capsule for good
	end
	local root, humanoid = bind(self)
	if not root or not humanoid then
		return
	end
	-- the control scripts have just asked for this frame's walk, relative to the camera
	self.wish = humanoid.MoveDirection * MovementFrame
	local camera = workspace.CurrentCamera
	if camera then
		self.face = Locomotion.yawOf(camera.CFrame.LookVector, self.state.yaw)
	end
	if hopping(self) then
		return
	end
	humanoid.EvaluateStateMachine = true
	dt = math.min(dt, 0.1)
	local moved = apart(self, root, advance(self, dt), dt)
	local speed = moved.Magnitude / math.max(dt, 1e-4)
	humanoid.WalkSpeed = speed
	humanoid:Move(if speed > 0.05 then moved.Unit else Vector3.zero, false)
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, self.state.yaw, 0)
	self.footing, self.fall, self.falling = root.Position.Y - ROOT_HEIGHT, 0, false
	self.drift = moved / math.max(dt, 1e-4)
end

-- Physics step: hop.
local function hop(self: Mover, dt: number)
	if dt <= 0 then
		return -- the engine sometimes sends an empty frame; 0 / 0 would lose the capsule for good
	end
	local root, humanoid = self.root, self.humanoid
	if not root or not root.Parent or not humanoid or not hopping(self) then
		return
	end
	if humanoid.EvaluateStateMachine then
		humanoid.EvaluateStateMachine = false
		self.footing = root.Position.Y - ROOT_HEIGHT
	end
	dt = math.min(dt, 0.1)
	local feet = root.Position.Y - ROOT_HEIGHT - self.state.air
	local velocity = advance(self, dt) / math.max(dt, 1e-4)
	local ground = groundUnder(self, root, feet)
	if ground and not self.falling and ground >= feet - DROP then
		self.footing = ground
	else
		self.falling = true
		self.fall -= workspace.Gravity * dt
		self.footing = feet + self.fall * dt
		if ground and self.footing <= ground then
			self.footing, self.falling, self.fall = ground, false, 0
		end
	end
	if self.falling then
		velocity = self.drift -- nothing stops a falling body mid air
	else
		self.drift = velocity
	end
	velocity = apart(self, root, velocity * dt, dt) / math.max(dt, 1e-4)
	local height = self.footing + ROOT_HEIGHT + self.state.air
	local vertical = math.clamp((height - root.Position.Y) / dt, -80, 30)
	-- gravity takes its share during this step before the capsule moves
	root.AssemblyLinearVelocity = Vector3.new(velocity.X, vertical + workspace.Gravity * dt, velocity.Z)
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, self.state.yaw, 0)
end

-- provide: what the client knows about its own fighter (nil before it has one). ignore: never ground. others: where the
-- other living fighters are shown to stand (on the ground).
function Mover.new(provide: () -> Self?, ignore: { Instance }, others: () -> { Vector3 }): Mover
	local self: Mover = setmetatable({
		provide = provide, ignore = ignore, others = others, root = nil, humanoid = nil,
		state = Locomotion.new(0), pushed = Vector3.zero, wish = Vector3.zero, face = nil,
		footing = 0, fall = 0, falling = false, drift = Vector3.zero,
	} :: Fields, Mover)
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Input.Value + 2, function(dt: number)
		input(self, dt)
	end)
	RunService.PreSimulation:Connect(function(dt: number)
		hop(self, dt)
	end)
	return self
end

-- A push ordered by the server (studs/s).
function Mover.shove(self: Mover, velocity: Vector3)
	self.pushed += velocity
end

-- The ground frame under the capsule and the height of its feet above it, for drawing the own body. nil: no capsule.
function Mover.read(self: Mover): (CFrame?, number)
	local root = self.root
	if not root or not root.Parent then
		return nil, 0
	end
	local position = root.Position
	local turn = CFrame.Angles(0, self.state.yaw, 0)
	if self.state.mode == "Hop" then
		return CFrame.new(position.X, self.footing, position.Z) * turn, self.state.air
	end
	local standing = position.Y - ROOT_HEIGHT
	local hit = workspace:Raycast(position, Vector3.new(0, -6, 0), rayParams(self, root))
	local y = if hit and standing - hit.Position.Y < 1.5 then hit.Position.Y else standing
	return CFrame.new(position.X, y, position.Z) * turn, if math.abs(standing - y) < 0.5 then 0 else standing - y
end

return Mover