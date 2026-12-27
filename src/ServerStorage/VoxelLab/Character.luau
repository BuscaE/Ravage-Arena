--!strict
-- One posed voxel body on the server: where it is, what its limbs do, what it holds. Voxels, connectivity, separation and
-- the verdict on survival belong to World; what a fighter may do next belongs to CombatState.
--
-- Per simulation step: step() -> the body has moved -> sweeps -> commits -> settle(). stateAt(alpha) gives the state at any
-- fraction of the step, so a weapon is tested against the pose a body really had at that instant.

local Debris = game:GetService("Debris")
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Pose = require(Core.Pose)
local CombatState = require(Core.CombatState)
local Rig = require(Core.Rig)
local Attack = require(Core.Attack)
local Weapons = require(Core.Weapons)
local Integrity = require(Core.Integrity)
local WeaponModel = require(Core.WeaponModel)
local World = require(script.Parent.World)
local Lead = require(script.Parent.Lead)

type State = Pose.State
type Solved = { state: State, corner: CFrame, poses: Rig.Poses, grips: { [string]: CFrame }? }
export type Kit = Pose.Kit
export type SwingOptions = {
	elapsed: number?, -- latency compensation: the action starts this far in
	rewind: number?,
	visible: ((point: Vector3) -> boolean)?,
}

local Character = {}
Character.__index = Character

local PUSH_DECAY = 6 -- 1/s
local SOON = 2.2 -- studs by which others may take a player who comes towards them to be nearer
local CHEST, AIMED_AT = 0.65, 2.5 -- share of the height of a body, and studs ahead: where a dash cuts
local KEEP = Config.MaxRewind + 2 * Config.MaxStep -- seconds of past states kept for rewinding

type Fields = {
	world: World.World, kit: Kit, rig: Rig.Rig, structure: World.Structure, resolution: number, center: CFrame,
	past: { State }, prev: State, now: State, dt: number, -- past: older than prev, oldest first
	revision: number, active: boolean, voxels: number, -- when whole
	speed: number, turn: number, -- inputs: studs/s along the facing, rad/s
	-- Frame on the ground for the next step, and how high the feet are above it; replaces speed and turn.
	drive: ((dt: number) -> (CFrame, number?))?,
	attack: Attack.Attack?, nextAction: number,
	lead: { from: Lead.Lead, to: Lead.Lead }?, -- a player's: how far its body is ahead of `now`, at the start and end of the step
	late: number, -- a player's: seconds until what others do now has moved its player, and that is here; 0: run by the server
	push: Vector3, -- studs/s, from a blow; dies away. A driven body is pushed by its driver instead
	look: string?, -- of the weapon in hand (WeaponModel.build); no blow knows of it
	model: Model?, -- the held weapon, unless the world hides its standing bodies: clients draw it themselves
	grown: number?, -- how far its weapon has grown (Pose.State), for the next step
	-- While somebody has hold of it (Grabs): who, for the state; and where it is by the end of the next step, whatever its
	-- driver says. That one is still asked, so that it knows.
	held: Pose.Held?, carried: { frame: CFrame, air: number }?,
	blocked: boolean?, -- its driver ran into something solid with it in this step
	fell: { kind: "Falling" | "Landed", duration: number }?, -- there is no ground under it from this step on, or there is again (Legs)
	solved: { [number]: Solved }, solvedPrev: State?, solvedNow: State?, -- poses of the current step, by instant
	onDrop: ((model: Model, weapon: string) -> ())?,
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

function Character.new(world: World.World, kit: Kit, frame: CFrame, resolution: number, weapon: string?, look: string?): Character
	local grid, rig = kit.build(resolution, Config.BaseVoxelSize, Config.VoxelDurability)
	local state = Pose.rest(frame, rig.supports)
	local center = Pose.center(grid.sx, grid.sz, grid.voxelSize)
	local corner, poses = Pose.solve(kit, rig, center, state)
	local structure = world:spawn(grid, corner, true, false, poses, kit.CORE_REGION, bodyOf(kit, grid, resolution))
	local self: Character = setmetatable({
		world = world, kit = kit, rig = rig, structure = structure, resolution = resolution, center = center,
		past = {}, prev = state, now = state, dt = 1 / 60, revision = grid.revision, active = true, voxels = grid.count,
		speed = 0, turn = 0, drive = nil, attack = nil, nextAction = 1, late = 0,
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
	-- As with a guard, it counts in either view: now, or in the past that the attacker saw.
	structure.evades = function(alpha: number, rewind: number?): boolean
		local now = self:stateAt(alpha)
		if CombatState.evading(now.action, now.actionT) then
			return true
		elseif (rewind or 0) == 0 then
			return false
		end
		local seen = self:stateAt(alpha, rewind)
		return CombatState.evading(seen.action, seen.actionT)
	end
	structure.clings, structure.firm, structure.dense = kit.clings, kit.firm, kit.dense
	structure.reach = Rig.reach(rig, structure.bones, grid.voxelSize, -center.Position) + (kit.shift or 0)
	-- Without its head a body on its feet still folds up; one cut in two or without legs simply falls.
	structure.collapses = function(status: Integrity.Status): boolean
		if not kit.fall or (status.cause ~= "HeadLost" and status.cause ~= "HeadSplit") or self.now.air > 0.3 then
			return false
		end
		for name, limb in kit.limbs or {} do
			if limb.kind == "Leg" and status.limbs[name] then
				return true
			end
		end
		return false
	end
	if weapon then
		self:equip(weapon, look)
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

-- Where somebody at `from`, who keeps `gap` away from this body, should take it to be. A player who walks towards an
-- opponent goes on until the screen shows the two of them meet, and all of that arrives here later still.
function Character.soon(self: Character, from: Vector3, gap: number): Vector3
	local at = self.now.frame.Position
	local distance = ((at - from) * Vector3.new(1, 0, 1)).Magnitude
	if self.late <= 0 or self.held or distance <= gap or distance > gap + SOON then
		return at
	end
	local seen: { Lead.Seen } = {}
	for i = 0, 2 do
		seen[i + 1] = { at = self:stateAt(1, i * Lead.SPAN).frame.Position, yaw = 0 }
	end
	return Lead.nearer(at, Lead.guess(seen[1], seen[2], seen[3], self.late, 1.2 * Config.WalkSpeed, SOON).offset, from, gap)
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
		local state = self:stateAt(alpha, rewind)
		local corner, poses, grips = self:solve(state)
		found = { state = state, corner = corner, poses = poses, grips = grips }
		self.solved[key] = found
	end
	return found
end

-- World frame of what `limb` holds (default: the limb that strikes or guards, else the weapon hand); -Z runs along the weapon.
function Character.gripAt(self: Character, alpha: number, limb: string?, rewind: number?): CFrame
	local at = self:poseAt(alpha, rewind)
	local action = at.state.action
	local name = limb or (if action and (action.kind == "Attack" or action.kind == "Guard") then action.limb else at.state.hand)
	local held = (self.kit.limbs :: { [string]: Pose.Limb })[name :: string]
	local strap = Weapons.strap(action, name :: string)
	local grip = strap or (at.grips :: { [string]: CFrame })[name :: string]
	return at.corner * at.poses[if strap then held.lower else held.tail or held.lower] * (CFrame.new(held.tip * (self.kit.unit or Config.BaseVoxelSize)) * grip)
end

-- What belongs to the body, `thing` in the world, where the body's own player has it at that instant of the step. For what it
-- strikes with.
function Character.led(self: Character, alpha: number, thing: CFrame): CFrame
	local lead = self.lead
	return if lead then Lead.shift(self:stateAt(alpha).frame, Lead.mix(lead.from, lead.to, math.clamp(alpha, 0, 1))) * thing else thing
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

-- Whether it can hold what it has in its hand: with one arm a weapon for two only until a firm blow with it has cut to its end.
function Character.holding(self: Character): boolean
	local now = self.now
	local weapon, hand = now.weapon, now.hand
	if not (self.active and weapon and hand and works(self, hand)) then
		return false
	end
	return self:handFor(weapon) ~= nil or CombatState.clings(now.action, now.actionT, weapon, hand, { [hand] = true })
end

function Character.equip(self: Character, weapon: string, look: string?): boolean
	local hand = self:handFor(weapon)
	if self.now.weapon or not hand then
		return false
	end
	self.now = table.clone(self.now)
	self.now.weapon, self.now.hand, self.look = weapon, hand, look
	if not self.world.hidden then
		self.model = self:buildWeapon()
	end
	return true
end

function Character.buildWeapon(self: Character): Model
	local model = WeaponModel.build(self.now.weapon :: string, self.world.options.collisionGroup, self.look);
	(model.PrimaryPart :: BasePart).CFrame = self:gripAt(1, self.now.hand)
	model.Parent = self.world.folder
	return model
end

-- Puts the weapon away without a trace.
function Character.unequip(self: Character)
	self.now = table.clone(self.now)
	self.now.weapon, self.now.hand, self.look = nil, nil, nil
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

-- Lets go of the weapon. It becomes a loose object in the world, moving as the hand did.
function Character.dropWeapon(self: Character): Model?
	local weapon, hand = self.now.weapon, self.now.hand
	if not weapon or not hand then
		return nil
	end
	local model = self.model or self:buildWeapon()
	local velocity = (self:gripAt(1, hand).Position - self:gripAt(0, hand).Position) / self.dt
	self.now = table.clone(self.now)
	self.now.weapon, self.now.hand, self.look = nil, nil, nil
	self.model = nil
	local handle = model.PrimaryPart :: BasePart
	model.Name = `Weapon_{weapon}`
	WeaponModel.release(model)
	handle.AssemblyLinearVelocity = velocity
	self.world:drop(model, weapon)
	if self.onDrop then
		self.onDrop(model, weapon)
	end
	return model
end

-- One of a pair of blades falls with the arm that held it. Nobody can use a single one, so it is only something to see.
function Character.dropBlade(self: Character, limb: string)
	local model = WeaponModel.build(self.now.weapon :: string, self.world.options.collisionGroup, self.look)
	local handle = model.PrimaryPart :: BasePart
	handle.CFrame = self:gripAt(1, limb)
	model.Parent = self.world.folder
	WeaponModel.release(model)
	handle.AssemblyLinearVelocity = (handle.CFrame.Position - self:gripAt(0, limb).Position) / self.dt
	Debris:AddItem(model, Config.LooseCubeLifetime)
end

-- The body shakes under a blow. yaw: where it pushes, seen from the body (0 = backwards, positive = to the left).
function Character.flinch(self: Character, yaw: number, power: number)
	self.now = table.clone(self.now)
	self.now.flinch = { at = self.now.time, yaw = yaw, power = power }
end

-- Whether it is dead and still being posed.
function Character.dying(self: Character): boolean
	local status = self.structure.status
	return self.active and status ~= nil and not status.alive
end

-- The dead body folds up on its own; nobody steers it any more. yaw as for flinch.
function Character.die(self: Character, yaw: number)
	local state = self.now
	self.push = state.frame:VectorToWorldSpace(state.vel)
	self.drive, self.speed, self.turn = nil, 0, 0
	self:act({
		id = -1, kind = "Death", weapon = "", move = nil, limb = "", pitch = 0, startup = 0, duration = self.kit.fall or 0, yaw = yaw,
		from = if state.action then state.action else nil, fromT = if state.action then state.actionT else nil,
	})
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
		local move = weapon.moves[action.move :: string]
		local gripAt = function(alpha: number): CFrame
			return self:led(alpha, self:gripAt(alpha, limb))
		end
		if move.ultimate and move.ultimate.kind == "Dash" then
			-- The blade of a dash goes with the body, level, where the aim would meet somebody just ahead.
			local height = self.structure.grid.sy * self.structure.grid.voxelSize
			local at = CFrame.new(0, math.clamp(height * CHEST + math.tan(action.pitch) * AIMED_AT, 0.15 * height, 0.95 * height), 0)
			gripAt = function(alpha: number): CFrame
				return self:stateAt(alpha).frame * at
			end
		elseif move.rush then
			gripAt = function(alpha: number): CFrame
				local state = self:stateAt(alpha)
				return state.frame * CFrame.new(0, state.air, 0)
			end
		end
		self.attack = Attack.held({
			id = action.id, move = move, boxes = Weapons.boxes(weapon, action.move), gripAt = gripAt,
			owner = self.structure, startup = action.startup, elapsed = o.elapsed, rewind = o.rewind, visible = o.visible,
			weapon = action.weapon,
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
			if limb.tail then
				lost[limb.tail] = true
			end
		end
	end
	local before = self.now.missing
	self.now = table.clone(self.now)
	self.now.missing = missing
	self.now.supports = Pose.supports(self.rig, s.bones, s.grid.voxelSize, function(bone)
		return not lost[bone]
	end)
	local running = self.attack
	local action = self.now.action
	local dead = s.status ~= nil and not s.status.alive
	local weapon = self.now.weapon
	local other = if weapon and not released and not dead and Weapons.get(weapon).dual then self:handFor(weapon) else nil
	if other then
		for _, limb in Weapons.get(weapon :: string).limbs do
			if missing[limb] and not before[limb] then
				self:dropBlade(limb)
				self.now.hand = other
			end
		end
	end
	if weapon and (released or dead or not self:holding()) then
		self:dropWeapon()
	end
	local wielded = action and Weapons.all[action.weapon]
	if released then
		self.active = false -- World let the body go: it is physics now
	elseif dead then
		if action and action.kind == "Death" then
			return nil
		end
	elseif not action or action.kind == "Stagger" or not (missing[action.limb] or (wielded and wielded.hands > 0 and self.now.weapon == nil)) then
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
	if self.now.weapon and not self:holding() then
		self:dropWeapon() -- the blow is over that it was still held for
	end
	local a = self.now
	local frame, air
	self.blocked, self.fell = nil, nil
	if self.drive then
		frame, air = self.drive(dt)
	else
		frame = a.frame * CFrame.Angles(0, self.turn * dt, 0) * CFrame.new(0, 0, -self.speed * dt)
		if self.push ~= Vector3.zero then
			local left = math.exp(-PUSH_DECAY * dt)
			frame += self.push * ((1 - left) / PUSH_DECAY)
			self.push = if self.push.Magnitude * left < 0.1 then Vector3.zero else self.push * left
		end
	end
	local carried = self.carried
	if carried then
		frame, air, self.push = carried.frame, carried.air, Vector3.zero
	end
	local past = self.past
	if self.prev ~= a then
		table.insert(past, self.prev)
	end
	while #past > 1 and past[2].time < a.time - KEEP do
		table.remove(past, 1)
	end
	self.prev, self.dt = a, dt
	self.now = Pose.advance(a, self.kit, frame, dt, air)
	self.now.grown, self.now.held = self.grown, self.held -- nobody has seen this state yet
	local s = self.structure
	s.stepDt = dt
	local at = self:poseAt(1)
	s.view:setPoses(at.corner, at.poses)
	local handle = self.model and self.model.PrimaryPart
	if handle and self.now.hand then
		handle.CFrame = self:gripAt(1, self.now.hand)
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

-- Commits finished swings and what running ones have left behind, then the swings that this cut short, until nothing
-- changes. Every swing ends once.
function Character.commit(world: World.World, characters: { Character }, finished: { Attack.Attack }, running: { Attack.Attack }?): { World.Report }
	local reports = {}
	while #finished > 0 or running do
		for _, r in world:commitAll(finished, running) do
			table.insert(reports, r)
		end
		finished, running = {}, nil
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
	if dt <= 0 then
		return {}
	end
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
	local passing = {}
	for _, c in characters do
		local attack = c.attack
		if attack then
			local segments, done = attack:advance(dt)
			world:sweep(attack, segments)
			if done then
				table.insert(finished, attack)
			elseif world:landed(attack) then
				table.insert(passing, attack)
			end
			if attack:phase() == "Idle" then
				c:act(nil)
			end
		end
	end
	debug.profileend()
	for _, r in Character.commit(world, characters, finished, passing) do
		table.insert(reports, r)
	end
	return reports
end

return Character
