--!strict
-- Moves the player's own capsule by Locomotion. The player's input arrives as the direction the default controls ask
-- the Humanoid to walk; the server sees only where the capsule is (MovementGuard).
--
-- On two legs the Humanoid still does the walking (slopes and steps are its business) at the speed and in the
-- direction Locomotion says. Where there is no ground at all the capsule falls as every body does (Falling), on two legs as well.
-- Walking, a player may go over an edge; a roll, a dash, the step of a blow and a weak push stop there, as on the server (Legs). On one leg, and while a roll or a dash carries the body, its state machine is switched off
-- and the capsule's velocity is set directly: a planted foot does not slide at all, a hop has its own height and weight,
-- and a roll goes exactly as far as Locomotion.roll says and stops at a wall. What a velocity makes of a capsule depends on
-- how long the engine's physics runs in that frame, so a ride steers to where it should be by now, and the Humanoid gets the
-- capsule back only once it is there, at the speed of a walk.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = ReplicatedStorage:WaitForChild("VoxelCore")
local Falling = require(Core.Falling)
local Locomotion = require(Core.Locomotion)
local Pose = require(Core.Pose)
local Breach = require(ReplicatedStorage:WaitForChild("VoxelNet").Breach)
local MovementFrame = Vector3.new(1, 0, 1)

-- What the client knows about its own fighter.
export type Self = {
	kit: string,
	missing: { [string]: boolean }, -- limbs that no longer work
	action: Pose.Action?, actionT: number,
}
type Fields = {
	provide: () -> Self?, ignore: { Instance }, others: () -> ({ Vector3 }, { number }), born: ((BasePart) -> ())?, ground: (() -> { Instance }?)?,
	root: BasePart?, humanoid: Humanoid?,
	state: Locomotion.State, pushed: Vector3,
	wish: Vector3, face: number?,
	footing: number, -- height of the ground stood on
	fall: Falling.Fall?, lift: number, -- no ground under it; and how far its feet are shown above its frame
	drift: Vector3, -- horizontal velocity, kept while falling
	flew: Falling.Flight?, -- of the frame before, while it was thrown or leapt
	deep: boolean, -- it falls farther than into a shallow place
	direct: boolean, -- the capsule's velocity is set here, not by the Humanoid
	hung: boolean, -- in somebody's hand: see hang
	still: boolean, -- its feet stay where they are, whatever the player asks for; it turns
	away: boolean, -- the camera looks at something else, and the body goes on looking where it did
	due: Vector3?, late: number, -- a ride: where it should have the capsule by now, and seconds since it ended
	opened: { [BasePart]: number }, -- what it has gone through before the server said so, and how many seconds ago
}

local Mover = {}
Mover.__index = Mover
export type Mover = typeof(setmetatable({} :: Fields, Mover))

local ROOT_HEIGHT = 3 -- root centre above the ground, as the server spawns the capsule
local STEP = "Mover"
local RADIUS = Locomotion.RADIUS -- studs between the middle of the capsule and a wall that stops a roll or a dash
local STEP_UP, DROP = 1.5, 0.6 -- studs of ground rising or falling away that a hopper takes in its stride
local SHALLOW, SOON = 5, 0.4 -- studs that no camera stays behind for, and seconds of a fall that far
local BOTTOM = 90 -- studs of a fall after which the capsule waits for its next body: far below, the engine would destroy it
local PAST = 0.5 -- studs before an edge at which what the body does by itself stops, as on the server
local THERE, LATEST = 0.12, 0.25 -- studs from its end at which a ride hands over, and seconds after which it does so anyway
local FASTEST = 110 -- studs/s
local PHYSICS = 1 / 240 -- seconds of one step of the engine's physics
local OPEN = 1 -- seconds after which the server has broken what a dash went through; what still stands then is solid again
local LONGEST = 0.3 -- seconds of a frame that are made up for; what hung longer than that goes on from where it stands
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
		self.footing, self.fall, self.lift, self.flew = root.Position.Y - ROOT_HEIGHT, nil, 0, nil
		self.direct, self.due, self.late, self.hung = false, nil, 0, false
		humanoid.EvaluateStateMachine = true
		if self.born then
			self.born(root)
		end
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

-- ahead: seconds from the instant the action's time was read to the end of this step. Second result: whether a ride was part
-- of it, which can be after the action has let go: a frame may be longer than what was left of a dash, or than all of it.
local function advance(self: Mover, dt: number, ahead: number): (Vector3, boolean)
	local info = self.provide()
	local ridden = self.state.ride
	if self.pushed ~= Vector3.zero then
		Locomotion.shove(self.state, self.pushed)
		self.pushed = Vector3.zero
	end
	local travel = Locomotion.step(self.state, Locomotion.params(if info then info.kit else "Humanoid"), {
		wish = self.wish, face = self.face, mode = mode(self, info),
		action = if info then info.action else nil, actionT = if info then info.actionT + ahead else 0,
	}, dt)
	return travel, self.state.ride > ridden
end

-- A roll or a dash is under way.
local function carried(info: Self?): boolean
	return info ~= nil and select(3, Locomotion.carried(info.action, info.actionT)) == true
end

-- What is left of a travel next to the other living bodies, as for server fighters. A dash goes through them, and so does whoever
-- is thrown.
local function apart(self: Mover, root: BasePart, move: Vector3, dt: number): Vector3
	local info = self.provide()
	if info and info.action and info.action.kind ~= "Roll" and carried(info) then
		return move
	end
	local planted = self.state.mode == "Hop" and self.state.stage ~= "Flight"
	local feet = root.Position - Vector3.yAxis * (ROOT_HEIGHT + self.state.air)
	local at, gaps = self.others()
	return Locomotion.separate(feet, move, at, dt, not planted, -Locomotion.facing(self.state.yaw), gaps)
end

-- Whether the capsule's velocity is this module's business now, not the Humanoid's.
local function driven(self: Mover): boolean
	local info = self.provide()
	return self.fall ~= nil or mode(self, info) == "Hop" or carried(info) or self.due ~= nil
end

local function rayParams(self: Mover, root: BasePart?): RaycastParams
	local ignore = table.clone(self.ignore)
	local params = RaycastParams.new()
	if root then
		table.insert(ignore, root.Parent :: Instance)
		params.CollisionGroup = root.CollisionGroup
	end
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return params
end

-- For rays that ask for ground: what else lies under an edge holds nobody up, as on the server (Arena.ground).
local function groundParams(self: Mover, root: BasePart?): RaycastParams
	local params = rayParams(self, root)
	local ground = if self.ground then self.ground() else nil
	if ground then
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = ground
	end
	return params
end

-- What is left of a fast travel in front of a wall: the capsule would hit it with more force than it can be held with.
local function beforeWall(self: Mover, root: BasePart, move: Vector3): Vector3
	local distance = move.Magnitude
	if distance < 1e-4 then
		return move
	end
	local hit = workspace:Raycast(root.Position, move.Unit * (distance + RADIUS), rayParams(self, root))
	if not hit then
		return move
	end
	local into = -hit.Normal * Vector3.new(1, 0, 1)
	if into.Magnitude < 0.3 then
		return move -- a slope, not a wall
	end
	into = into.Unit
	local room = math.max(0, (hit.Position - root.Position):Dot(into) - RADIUS)
	return move - into * math.max(0, move:Dot(into) - room) -- along the wall it goes on
end

-- A dash goes through what the server is about to break for it (Breach).
local function breach(self: Mover, root: BasePart, info: Self?, move: Vector3, dt: number)
	if not info or select(2, Breach.coming(info.action, info.actionT, self.state.yaw, dt)) < Breach.FAST then
		return
	end
	local feet = root.Position - Vector3.yAxis * ROOT_HEIGHT
	for _, part in CollectionService:GetTagged(Breach.TAG) do
		if part:IsA("BasePart") and part.CanCollide and Breach.meets(part.CFrame, part.Size, feet, move, RADIUS) then
			part.CanCollide = false
			self.opened[part] = 0
		end
	end
end

local function close(self: Mover, root: BasePart, dt: number)
	for part, since in self.opened do
		if not part.Parent then
			self.opened[part] = nil
		elseif since + dt < OPEN or Breach.meets(part.CFrame, part.Size, root.Position - Vector3.yAxis * ROOT_HEIGHT, Vector3.zero, RADIUS) then
			self.opened[part] = since + dt
		else
			part.CanCollide = true
			self.opened[part] = nil
		end
	end
end

-- The ground under the capsule that its feet at height `feet` could stand on. The middle decides, as it does for the
-- server; the edges only hold a body that stands half over a drop. reach: how far under the feet.
local function groundUnder(self: Mover, root: BasePart, feet: number, reach: number): number?
	local params = groundParams(self, root)
	local position = root.Position
	local turn = CFrame.Angles(0, self.state.yaw, 0)
	local best: number? = nil
	for i, offset in FEET do
		local from = position + turn:VectorToWorldSpace(offset)
		local hit = workspace:Raycast(from, Vector3.new(0, feet - math.max(reach, STEP_UP + 3) - from.Y, 0), params)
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

-- What is left of a travel that the body makes by itself: it ends before an edge, unless the body is over it already. Then it is not
-- held any more, or, if it only comes to a stop there (stops), as long as one of its feet has ground. over: a push, which may take it
-- farther.
local function beforeEdge(self: Mover, root: BasePart, move: Vector3, feet: number, over: Vector3, stops: boolean): Vector3
	local distance = move.Magnitude
	if distance < 1e-6 or Falling.over(over, move.Unit) then
		return move
	end
	local params = groundParams(self, root)
	local way, last = move.Unit, 0
	local function ground(far: number): boolean
		local from = root.Position + way * far
		return workspace:Raycast(from, Vector3.new(0, feet - Falling.REACH - from.Y, 0), params) ~= nil
	end
	if not ground(0) then
		local held = false
		for _, offset in if stops then FEET else {} do
			local from = root.Position + move + CFrame.Angles(0, self.state.yaw, 0):VectorToWorldSpace(offset)
			held = held or workspace:Raycast(from, Vector3.new(0, feet - Falling.REACH - from.Y, 0), params) ~= nil
		end
		return if held or not stops then move else Vector3.zero
	end
	while last < distance do
		local next = math.min(last + 1, distance)
		if not ground(next + PAST) then
			return way * last
		end
		last = next
	end
	return move
end

-- Whether somebody who falls there with their feet at that height comes down in no shallow place.
function Mover.hollow(self: Mover, from: Vector3, feet: number): boolean
	return workspace:Raycast(from, Vector3.new(0, feet - SHALLOW - from.Y, 0), groundParams(self, self.root)) == nil
end

-- There is no ground: from here on the capsule falls. feet: how high they are now.
local function drop(self: Mover, root: BasePart, feet: number, velocity: Vector3): Falling.Fall
	local flew = self.flew
	local fall = Falling.new(feet, if flew then flew.velocity else velocity, if flew then flew.sinks else 0)
	self.state = Locomotion.new(self.state.yaw) -- whatever the legs were at is over
	self.fall, self.lift, self.due, self.flew, self.pushed = fall, 0, nil, nil, Vector3.zero
	self.deep = Mover.hollow(self, root.Position + fall.drift * SOON, feet)
	return fall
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
	close(self, root, dt)
	-- the control scripts have just asked for this frame's walk, relative to the camera
	self.wish = if self.still then Vector3.zero else humanoid.MoveDirection * MovementFrame
	local camera = workspace.CurrentCamera
	if camera and not self.away then
		self.face = Locomotion.yawOf(camera.CFrame.LookVector, self.state.yaw)
	end
	if self.hung or driven(self) then
		return
	end
	dt = math.min(dt, LONGEST)
	local feet = root.Position.Y - ROOT_HEIGHT
	local ground = groundUnder(self, root, feet, 0)
	if not ground or ground < feet - Falling.REACH then
		drop(self, root, feet, self.drift)
		return
	end
	local info = self.provide()
	local free = self.wish ~= Vector3.zero and not (info and info.action and info.action.kind == "Attack")
	local push = Falling.push(self.state) + self.pushed
	local travel, rode = advance(self, dt, 0)
	if rode then -- all of it fell between two frames: the capsule is brought there as at the end of any other
		self.due, self.late = root.Position * MovementFrame + travel, 0
		return
	end
	self.direct = false
	humanoid.EvaluateStateMachine = true
	local moved = apart(self, root, travel, dt)
	if not free then
		moved = beforeEdge(self, root, moved, feet, push, true)
	end
	local speed = moved.Magnitude / math.max(dt, 1e-4)
	humanoid.WalkSpeed = speed
	humanoid:Move(if speed > 0.05 then moved.Unit else Vector3.zero, false)
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, self.state.yaw, 0)
	self.footing, self.flew = root.Position.Y - ROOT_HEIGHT, nil
	self.drift = moved / math.max(dt, 1e-4)
end

-- Sets the capsule's velocity so that this step takes it so far across and its feet to a height.
local function set(self: Mover, root: BasePart, dt: number, move: Vector3, feet: number)
	local velocity = move / math.max(dt, 1e-4)
	if velocity.Magnitude > FASTEST then
		velocity = velocity.Unit * FASTEST
	end
	local vertical = math.clamp((feet + ROOT_HEIGHT - root.Position.Y) / dt, -80, 30)
	-- Gravity pulls all the while: so much faster upwards, and at the end of the step it is where it should be. (All of g * dt,
	-- as it was, threw the capsule 0.9 studs up in a frame of 0.13 s, and it sailed on for three studs at the speed of the dash.)
	root.AssemblyLinearVelocity = Vector3.new(velocity.X, vertical + workspace.Gravity * (dt + PHYSICS) / 2, velocity.Z)
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, self.state.yaw, 0)
end

-- Physics step of a fall. Nothing steers it.
local function sink(self: Mover, root: BasePart, fall: Falling.Fall, dt: number)
	fall.feet = root.Position.Y - ROOT_HEIGHT -- something may have held the capsule up
	local params = groundParams(self, root)
	local move = beforeWall(self, root, fall.drift * dt)
	local at = root.Position + move
	local function below(feet: number, reach: number): number?
		local from = math.max(root.Position.Y, feet + STEP_UP)
		local hit = workspace:Raycast(Vector3.new(at.X, from, at.Z), Vector3.new(0, feet - reach - from, 0), params)
		return if hit and hit.Position.Y <= feet + STEP_UP then hit.Position.Y else nil
	end
	local landed = Falling.depth(fall) <= BOTTOM and Falling.step(fall, dt, below)
	local _, air = Falling.shown(fall, below)
	self.lift, self.footing, self.drift = air, fall.feet, fall.drift
	if landed then
		self.fall, self.lift = nil, 0
		self.state.velocity = if self.state.mode == "Normal" then fall.drift / 2 else Vector3.zero
	end
	set(self, root, dt, move, fall.feet)
end

-- Physics step: hop, roll or dash.
local function drive(self: Mover, dt: number)
	if dt <= 0 then
		return -- the engine sometimes sends an empty frame; 0 / 0 would lose the capsule for good
	end
	local root, humanoid = self.root, self.humanoid
	if not root or not root.Parent or not humanoid then
		return
	elseif self.hung then
		root.AssemblyLinearVelocity = Vector3.yAxis * workspace.Gravity * (dt + PHYSICS) / 2 -- stays where it was put
		root.AssemblyAngularVelocity = Vector3.zero
		return
	elseif not driven(self) then
		return
	end
	if not self.direct then
		self.direct = true
		humanoid.EvaluateStateMachine = false
		self.footing = root.Position.Y - ROOT_HEIGHT
	end
	if self.fall then
		sink(self, root, self.fall, math.min(dt, LONGEST))
		return
	end
	-- What is set here holds for as long as the physics runs now, which after a long frame is long: a capsule that is held up
	-- against less gravity than comes would be thrown into the air.
	local feet = root.Position.Y - ROOT_HEIGHT - self.state.air
	local info = self.provide()
	-- the next frame shows the body where this step takes it, so it must be there by then
	local travel, rode = advance(self, math.min(dt, LONGEST), math.min(dt, LONGEST))
	local riding = rode or carried(info) -- never let go of at the speed of a ride: the Humanoid would slide on for studs
	local velocity = travel / math.max(dt, 1e-4)
	local action = if info then info.action else nil
	local thrown = riding and Locomotion.airborne(action)
	local flies = thrown or (riding and self.state.air > 0)
	local ground = groundUnder(self, root, feet, 0)
	if ground and ground >= feet - Falling.REACH then
		self.footing = ground
	elseif not flies then
		sink(self, root, drop(self, root, root.Position.Y - ROOT_HEIGHT, velocity), math.min(dt, LONGEST))
		return
	end
	self.drift = if riding then self.state.velocity else velocity -- a ride leaves the body no more speed than a walk
	self.flew = if flies then Falling.flight(self.flew, self.footing + self.state.air, velocity, dt) else nil
	local move = apart(self, root, velocity * dt, dt)
	if riding and not thrown then
		move = beforeEdge(self, root, move, feet, Vector3.zero, false)
	end
	local at = root.Position * MovementFrame
	self.late = if riding then 0 else self.late + dt
	local due = if riding then self.due or at else self.due
	if due and (mode(self, info) == "Hop" or (not riding and ((due - at).Magnitude < THERE or self.late > LATEST))) then
		due = nil -- over; what is set now is the speed of the feet
	end
	if due then
		move += due - at
	end
	breach(self, root, info, move, dt)
	move = beforeWall(self, root, move)
	self.due = if due then at + move else nil
	set(self, root, dt, move, self.footing + self.state.air)
end

-- An action that says that the body falls says nothing about its legs: whether it does the capsule knows by itself, and earlier.
local function unfallen(provide: () -> Self?): () -> Self?
	return function(): Self?
		local info = provide()
		if info and info.action and info.action.move == "Falling" then
			info = table.clone(info);
			(info :: Self).action = nil
		end
		return info
	end
end

-- provide: what the client knows about its own fighter (nil before it has one). ignore: never ground. others: where the
-- other living fighters are shown to stand (on the ground), and how near to each this one may come. born: called with a new capsule
-- before anything moves or turns it. ground: all that can be stood on; nil, or as long as it returns nil: everything solid.
function Mover.new(provide: () -> Self?, ignore: { Instance }, others: () -> ({ Vector3 }, { number }), born: ((BasePart) -> ())?, ground: (() -> { Instance }?)?): Mover
	local self: Mover = setmetatable({
		provide = unfallen(provide), ignore = ignore, others = others, born = born, ground = ground, root = nil, humanoid = nil,
		state = Locomotion.new(0), pushed = Vector3.zero, wish = Vector3.zero, face = nil,
		footing = 0, fall = nil, lift = 0, flew = nil, deep = false, drift = Vector3.zero, direct = false, hung = false, still = false, away = false, due = nil, late = 0, opened = {},
	} :: Fields, Mover)
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Input.Value + 2, function(dt: number)
		input(self, dt)
	end)
	RunService.PreSimulation:Connect(function(dt: number)
		drive(self, dt)
	end)
	return self
end

-- A push ordered by the server (studs/s).
function Mover.shove(self: Mover, velocity: Vector3)
	self.pushed += velocity
end

-- The body hangs in somebody's hand: `frame` on the ground under it, its feet `air` above that. The capsule goes along, so that
-- the camera does and a throw begins from there. nil: it is free.
function Mover.hang(self: Mover, frame: CFrame?, air: number)
	local root, humanoid = self.root, self.humanoid
	if not frame or not root or not root.Parent or not humanoid then
		self.hung = false
		return
	end
	if not self.hung then
		self.hung, self.direct, self.due = true, true, nil
		humanoid.EvaluateStateMachine = false
	end
	self.state = Locomotion.new(Locomotion.yawOf(frame.LookVector, self.state.yaw))
	self.state.air, self.pushed, self.drift = air, Vector3.zero, Vector3.zero
	self.footing, self.fall, self.lift, self.flew = frame.Position.Y, nil, 0, nil
	root.CFrame = CFrame.new(frame.Position + Vector3.yAxis * (ROOT_HEIGHT + air)) * CFrame.Angles(0, self.state.yaw, 0)
end

-- It has been let go of there. What of the fall is over by now the next step makes good (Locomotion.step), as far as walls let it.
function Mover.loose(self: Mover, frame: CFrame, air: number)
	self:hang(frame, air)
	if self.hung then
		self.hung, self.due, self.late = false, frame.Position * MovementFrame, 0
	end
end

-- Whether the body falls, and not only into a shallow place.
function Mover.plunges(self: Mover): boolean
	return self.fall ~= nil and self.deep
end

-- Where a roll would go now: the direction the player asks to walk in, as Pose.Action.yaw; without one, backwards.
function Mover.rollYaw(self: Mover): number
	return if self.wish.Magnitude > 0.15 then Locomotion.bearing(self.state.yaw, self.wish) else 0
end

-- The way the capsule looks, as Pose.State.yaw.
function Mover.facing(self: Mover): number
	return self.state.yaw
end

-- The ground frame under the capsule and the height of its feet above it, for drawing the own body. nil: no capsule.
function Mover.read(self: Mover): (CFrame?, number)
	local root = self.root
	if not root or not root.Parent then
		return nil, 0
	end
	local position = root.Position
	local turn = CFrame.Angles(0, self.state.yaw, 0)
	if self.fall then
		return CFrame.new(position.X, position.Y - ROOT_HEIGHT - self.lift, position.Z) * turn, self.lift
	end
	if self.direct or self.state.mode == "Hop" then
		return CFrame.new(position.X, self.footing, position.Z) * turn, self.state.air
	end
	local standing = position.Y - ROOT_HEIGHT
	local hit = workspace:Raycast(position, Vector3.new(0, -6, 0), groundParams(self, root))
	local y = if hit and standing - hit.Position.Y < 1.5 then hit.Position.Y else standing
	return CFrame.new(position.X, y, position.Z) * turn, if math.abs(standing - y) < 0.5 then 0 else standing - y
end

return Mover