--!strict
-- One posed voxel body on the server: where it is, what its limbs do, what it holds. Voxels, connectivity, separation and
-- the verdict on survival belong to World; what a fighter may do next belongs to CombatState.
--
-- Per simulation step: step() -> the body has moved -> sweeps -> commits -> settle(). stateAt(alpha) gives the state at any
-- fraction of the step, so a weapon is tested against the pose a body really had at that instant.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Pose = require(Core.Pose)
local Rig = require(Core.Rig)
local Attack = require(Core.Attack)
local Weapons = require(Core.Weapons)
local Integrity = require(Core.Integrity)
local World = require(script.Parent.World)

type State = Pose.State
type Solved = { corner: CFrame, poses: Rig.Poses, grips: { [string]: CFrame }? }
export type Kit = Pose.Kit
export type SwingOptions = {
	elapsed: number?, -- latency compensation: the action starts this far in
	rewind: number?,
	visible: ((point: Vector3) -> boolean)?,
}

local Character = {}
Character.__index = Character

local PUSH_DECAY = 6 -- 1/s
local KEEP = Config.MaxRewind + 2 * Config.MaxStep -- seconds of past states kept for rewinding

type Fields = {
	world: World.World, kit: Kit, rig: Rig.Rig, structure: World.Structure, resolution: number, center: CFrame,
	past: { State }, prev: State, now: State, dt: number, -- past: older than prev, oldest first
	revision: number, active: boolean,
	speed: number, turn: number, -- inputs: studs/s along the facing, rad/s
	drive: ((dt: number) -> CFrame)?, -- ground frame for the next step; replaces speed and turn
	attack: Attack.Attack?, nextAction: number,
	push: Vector3, -- studs/s, from a blow; dies away. A driven body is pushed by its driver instead
	model: Model?, -- the held weapon
	solved: { [number]: Solved }, solvedPrev: State?, solvedNow: State?, -- poses of the current step, by instant
	onDrop: ((model: Model) -> ())?,
}
export type Character = typeof(setmetatable({} :: Fields, Character))

-- Plans are bound to an undamaged grid, which is the same for every body of a kit.
local bodies: { [any]: { [number]: Integrity.Body } } = {}
local function bodyOf(kit: Kit, grid: any, resolution: number): Integrity.Body?
	if not kit.body then
		return nil
	end
	local byResolution = bodies[kit.body] or {}
	bodies[kit.body] = byResolution
	local body = byResolution[resolution] or Integrity.bind(kit.body, grid, resolution)
	byResolution[resolution] = body
	return body
end

function Character.new(world: World.World, kit: Kit, frame: CFrame, resolution: number, weapon: string?): Character
	local grid, rig = kit.build(resolution, Config.BaseVoxelSize, Config.VoxelDurability)
	local state = Pose.rest(frame, rig.supports)
	local center = Pose.center(grid.sx, grid.sz, grid.voxelSize)
	local corner, poses = Pose.solve(kit, rig, center, state)
	local structure = world:spawn(grid, corner, true, false, poses, kit.CORE_REGION, bodyOf(kit, grid, resolution))
	local self: Character = setmetatable({
		world = world, kit = kit, rig = rig, structure = structure, resolution = resolution, center = center,
		past = {}, prev = state, now = state, dt = 1 / 60, revision = grid.revision, active = true,
		speed = 0, turn = 0, drive = nil, attack = nil, nextAction = 1,
		push = Vector3.zero, model = nil, solved = {}, solvedPrev = nil, solvedNow = nil, onDrop = nil,
	} :: Fields, Character)
	structure.sample = function(alpha: number, rewind: number?)
		local at = self:poseAt(alpha, rewind)
		return at.corner, at.poses
	end
	structure.place = function(alpha: number, rewind: number?): Vector3
		if alpha >= 0 and (rewind or 0) == 0 then
			return self.prev.frame.Position:Lerp(self.now.frame.Position, alpha)
		end
		return self:stateAt(alpha, rewind).frame.Position
	end
	structure.reach = Rig.reach(rig, structure.bones, grid.voxelSize, -center.Position) + (kit.shift or 0)
	if weapon then
		self:equip(weapon)
	end
	return self
end

-- State at a fraction of the current step (0 = its start, 1 = its end, negative reaches into earlier steps), optionally
-- some seconds before that.
function Character.stateAt(self: Character, alpha: number, rewind: number?): State
	local prev, now = self.prev, self.now
	local back = rewind or 0
	if back == 0 and alpha >= 0 then
		return Pose.mix(prev, now, alpha)
	end
	local t = prev.time + alpha * self.dt - back
	if t >= prev.time then
		return if now.time > prev.time then Pose.mix(prev, now, (t - prev.time) / (now.time - prev.time)) else now
	end
	local later = prev
	for i = #self.past, 1, -1 do
		local earlier = self.past[i]
		if earlier.time <= t then
			return Pose.mix(earlier, later, (t - earlier.time) / (later.time - earlier.time))
		end
		later = earlier
	end
	return later
end

function Character.solve(self: Character, state: State): (CFrame, Rig.Poses, { [string]: CFrame }?)
	return Pose.solve(self.kit, self.rig, self.center, state)
end

-- The solved pose at an instant of the current step. Everyone who asks for the same instant shares one solution, so the
-- result must not be changed. States are replaced, never mutated, so the pair of them identifies the step.
function Character.poseAt(self: Character, alpha: number, rewind: number?): Solved
	if self.solvedPrev ~= self.prev or self.solvedNow ~= self.now then
		self.solved, self.solvedPrev, self.solvedNow = {}, self.prev, self.now
	end
	local key = alpha - (rewind or 0) / self.dt
	local found = self.solved[key]
	if not found then
		local corner, poses, grips = self:solve(self:stateAt(alpha, rewind))
		found = { corner = corner, poses = poses, grips = grips }
		self.solved[key] = found
	end
	return found
end

-- World frame of what `limb` holds (default: the limb that is acting, else the weapon hand); -Z runs along the weapon.
function Character.gripAt(self: Character, alpha: number, limb: string?, rewind: number?): CFrame
	local name = limb
	if not name then
		local state = self:stateAt(alpha, rewind)
		name = if state.action then state.action.limb else state.hand
	end
	local at = self:poseAt(alpha, rewind)
	local held = (self.kit.limbs :: { [string]: Pose.Limb })[name :: string]
	local grip = (at.grips :: { [string]: CFrame })[name :: string]
	return at.corner * at.poses[held.lower] * (CFrame.new(held.tip * Config.BaseVoxelSize) * grip)
end

local function works(self: Character, limb: string): boolean
	local status = self.structure.status
	return if status then status.limbs[limb] == true else true
end

-- The hand that could hold this weapon now, if the body has enough working arms for it.
function Character.handFor(self: Character, weapon: string): string?
	local w = Weapons.get(weapon)
	local hand: string?, count = nil, 0
	for _, limb in w.limbs do
		if self.kit.limbs and self.kit.limbs[limb] and works(self, limb) then
			hand = hand or limb
			count += 1
		end
	end
	return if self.active and hand and count >= math.max(1, w.hands) then hand else nil
end

function Character.holding(self: Character): boolean
	local weapon, hand = self.now.weapon, self.now.hand
	return self.active and weapon ~= nil and hand ~= nil and works(self, hand) and self:handFor(weapon) ~= nil
end

local function weaponModel(id: string, group: string?): Model
	local model = Instance.new("Model")
	model.Name = "Weapon"
	model:SetAttribute("WeaponId", id)
	local function part(name: string, size: Vector3, offset: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color, p.CFrame = name, size, color, offset
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		p.CollisionGroup = group or "Default"
		p.Parent = model
		return p
	end
	model.PrimaryPart = part("Handle", Vector3.new(0.2, 0.2, 0.6), CFrame.identity, Color3.fromRGB(90, 60, 40))
	for _, box in Weapons.get(id).boxes do
		part("Blade", box.size, box.offset, Color3.fromRGB(230, 240, 255))
	end
	return model
end

function Character.equip(self: Character, weapon: string): boolean
	local hand = self:handFor(weapon)
	if self.now.weapon or not hand then
		return false
	end
	self.now = table.clone(self.now)
	self.now.weapon, self.now.hand = weapon, hand
	local world = self.world
	local model = weaponModel(weapon, world.options.collisionGroup)
	model.Parent = world.hidden or world.folder
	self.model = model
	model:PivotTo(self:gripAt(1, hand))
	return true
end

-- Lets go of the weapon. It becomes a loose object in the world, moving as the hand did.
function Character.dropWeapon(self: Character): Model?
	local model, weapon, hand = self.model, self.now.weapon, self.now.hand
	if not model or not weapon or not hand then
		return nil
	end
	local velocity = (self:gripAt(1, hand).Position - self:gripAt(0, hand).Position) / self.dt
	self.now = table.clone(self.now)
	self.now.weapon, self.now.hand = nil, nil
	self.model = nil
	local handle = model.PrimaryPart :: BasePart
	model.Name = `Weapon_{weapon}`
	model.Parent = self.world.folder
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			if p ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = handle, p
				weld.Parent = p
			end
			p.CanCollide, p.CanQuery = true, true
		end
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
		end
	end
	handle.AssemblyLinearVelocity = velocity
	self.world:drop(model, weapon)
	if self.onDrop then
		self.onDrop(model)
	end
	return model
end

-- Makes the body perform an action (nil = none). A new attack gets its swing; a changed clone of the running action only
-- changes the pose.
function Character.act(self: Character, action: Pose.Action?, options: SwingOptions?)
	local old = self.now.action
	if old == action then
		return
	end
	local same = old ~= nil and action ~= nil and old.id == action.id
	self.now = table.clone(self.now)
	self.now.action = action
	if same then
		return
	end
	local o: SwingOptions = options or {}
	self.now.actionT = o.elapsed or 0
	self.attack = nil
	if action and action.kind == "Attack" then
		local weapon = Weapons.get(action.weapon)
		local limb = action.limb
		self.attack = Attack.held({
			id = action.id, move = weapon.moves[action.move :: string], boxes = weapon.boxes,
			gripAt = function(alpha: number)
				return self:gripAt(alpha, limb)
			end,
			owner = self.structure, startup = action.startup, elapsed = o.elapsed, rewind = o.rewind, visible = o.visible,
		})
	end
end

-- A single swing without a combat state machine, for labs and tests.
function Character.startAttack(self: Character, id: string): boolean
	local weapon, hand = self.now.weapon, self.now.hand
	if self.attack or not weapon or not hand or not self:holding() then
		return false
	end
	local move = Weapons.get(weapon).moves[id]
	if not move then
		return false
	end
	self:act({
		id = self.nextAction, kind = "Attack", weapon = weapon, move = id, limb = hand, pitch = 0,
		startup = move.startup, duration = Weapons.duration(move),
	})
	self.nextAction += 1
	return true
end

-- Reads the body after its voxels changed. Returns the swing this ended, which still has to be committed.
function Character.refresh(self: Character): Attack.Attack?
	if not self.active then
		return nil
	end
	local s = self.structure
	local released = s.sample == nil or s.view.model.Parent == nil
	if not released and s.grid.revision == self.revision then
		return nil
	end
	self.revision = s.grid.revision
	local missing: { [string]: boolean }, lost: { [number]: boolean } = {}, {}
	for name, limb in self.kit.limbs or {} do
		if not works(self, name) then
			missing[name] = true
			lost[limb.upper], lost[limb.lower] = true, true
		end
	end
	self.now = table.clone(self.now)
	self.now.missing = missing
	self.now.supports = Pose.supports(self.rig, s.bones, s.grid.voxelSize, function(bone)
		return not lost[bone]
	end)
	local running = self.attack
	local action = self.now.action
	if self.now.weapon and (released or not self:holding()) then
		self:dropWeapon()
	end
	if released then
		self.active = false -- World let the body go: it is physics now
	elseif not action or not (missing[action.limb] or (action.weapon ~= "Kick" and self.now.weapon == nil)) then
		return nil
	end
	self:act(nil)
	return running
end

-- Advances motion by dt and moves the derived representation to the new pose.
function Character.step(self: Character, dt: number)
	self:refresh()
	if not self.active then
		return
	end
	local a = self.now
	local frame
	if self.drive then
		frame = self.drive(dt)
	else
		frame = a.frame * CFrame.Angles(0, self.turn * dt, 0) * CFrame.new(0, 0, -self.speed * dt)
		if self.push ~= Vector3.zero then
			local left = math.exp(-PUSH_DECAY * dt)
			frame += self.push * ((1 - left) / PUSH_DECAY)
			self.push = if self.push.Magnitude * left < 0.1 then Vector3.zero else self.push * left
		end
	end
	local past = self.past
	if self.prev ~= a then
		table.insert(past, self.prev)
	end
	while #past > 1 and past[2].time < a.time - KEEP do
		table.remove(past, 1)
	end
	self.prev, self.dt = a, dt
	self.now = Pose.advance(a, self.kit, frame, dt)
	local s = self.structure
	s.stepDt = dt
	local at = self:poseAt(1)
	s.view:setPoses(at.corner, at.poses)
	if self.model and self.now.hand then
		self.model:PivotTo(self:gripAt(1, self.now.hand))
	end
end

-- Leaves the world. A body that is still standing goes with it; a corpse stays as debris.
function Character.destroy(self: Character)
	if self.attack then
		self.world:cancel(self.attack)
		self.attack = nil
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
	if self.structure.standing then
		self.world:remove(self.structure)
	else
		self.structure.isFragment = true
	end
	self.active = false
end

-- Commits finished swings, then the swings that this cut short, until nothing changes. Every swing is committed once.
function Character.commit(world: World.World, characters: { Character }, finished: { Attack.Attack }): { World.Report }
	local reports = {}
	while #finished > 0 do
		for _, r in world:commitAll(finished) do
			table.insert(reports, r)
		end
		finished = {}
		for _, c in characters do
			local ended = c:refresh()
			if ended then
				table.insert(finished, ended)
			end
		end
	end
	return reports
end

-- One step for a group of characters without a combat state machine. All bodies move first and all sweeps finish before
-- any commit, so the result does not depend on list order. The caller runs world:endStep() afterwards.
function Character.updateAll(world: World.World, characters: { Character }, dt: number): { World.Report }
	local finished = {}
	for _, c in characters do
		local ended = c:refresh() -- voxels may have been changed by someone else since the last step
		if ended then
			table.insert(finished, ended)
		end
	end
	local reports = Character.commit(world, characters, finished)
	debug.profilebegin("VoxelPose")
	for _, c in characters do
		c:step(dt)
	end
	debug.profileend()
	debug.profilebegin("VoxelSweep")
	finished = {}
	for _, c in characters do
		local attack = c.attack
		if attack then
			local segments, done = attack:advance(dt)
			world:sweep(attack, segments)
			if done then
				table.insert(finished, attack)
			end
			if attack:phase() == "Idle" then
				c:act(nil)
			end
		end
	end
	debug.profileend()
	for _, r in Character.commit(world, characters, finished) do
		table.insert(reports, r)
	end
	return reports
end

return Character
