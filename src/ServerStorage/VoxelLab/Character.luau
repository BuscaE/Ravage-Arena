--!strict
-- Moves one voxel structure through a kit's animation. Owns motion state only; voxels, connectivity and separation
-- belong to World. If World lets the body fall, the character stops driving it.
--
-- Per simulation step: Character.updateAll -> (each character: new state -> pose) -> sweeps -> commits.
-- sample(alpha) re-solves the skeleton at any fraction of the step, so the sword is tested against the pose the
-- character really had at that instant, not against the rest pose or the last rendered one.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local VoxelGrid = require(Core.VoxelGrid)
local VoxelView = require(Core.VoxelView)
local Rig = require(Core.Rig)
local Humanoid = require(Core.Humanoid)
local Attack = require(Core.Attack)
local World = require(script.Parent.World)

type State = Humanoid.State
export type Kit = {
	build: (resolution: number, baseVoxelSize: number, durability: number) -> (VoxelGrid.VoxelGrid, Rig.Rig),
	animate: (State) -> Rig.Poses,
	STRIDE: number,
	CORE_REGION: number,
	grip: ((State, number) -> CFrame)?,
	HAND: { bone: number, min: Vector3, max: Vector3 }?,
}

local Character = {}
Character.__index = Character

local ATTACK_TOTAL = Attack.STARTUP + Attack.ACTIVE + Attack.RECOVERY

type Fields = {
	world: World.World, kit: Kit, rig: Rig.Rig, structure: World.Structure,
	resolution: number, center: CFrame,
	-- Last three states: sampling can reach slightly before the current step.
	before: State, prev: State, now: State, prevDt: number, dt: number,
	supports: { Rig.Support }, revision: number,
	speed: number, turn: number, -- inputs: studs/s along the facing, rad/s
	attack: Attack.Attack?, active: boolean, sword: { Part },
}
export type Character = typeof(setmetatable({} :: Fields, Character))

function Character.new(world: World.World, kit: Kit, frame: CFrame, resolution: number, armed: boolean): Character
	local grid, rig = kit.build(resolution, Config.BaseVoxelSize, Config.VoxelDurability)
	local state: State = {
		frame = frame, time = 0, phase = 0, walk = 0, attackT = ATTACK_TOTAL, swing = "Slash", armed = armed,
	}
	local self = setmetatable({
		world = world, kit = kit, rig = rig, resolution = resolution,
		center = CFrame.new(-grid.sx * grid.voxelSize / 2, 0, -grid.sz * grid.voxelSize / 2),
		before = state, prev = state, now = state, prevDt = 1 / 60, dt = 1 / 60,
		supports = rig.supports, revision = 0, speed = 0, turn = 0, active = true, sword = {},
	} :: any, Character) :: Character
	local corner, poses = self:solve(state)
	local s = world:spawn(grid, corner, true, false, poses, kit.CORE_REGION)
	self.structure = s
	s.sample = function(alpha: number)
		return self:solve(self:stateAt(alpha))
	end
	if armed then
		self.sword = Character.makeSword(world.folder)
		self:placeSword()
	end
	return self
end

function Character.makeSword(parent: Instance): { Part }
	local parts = {}
	for i, size in { Attack.BLADE.size, Vector3.new(0.2, 0.2, 0.6) } do
		local p = Instance.new("Part")
		p.Name = if i == 1 then "Blade" else "Handle"
		p.Size = size
		p.Color = if i == 1 then Color3.fromRGB(230, 240, 255) else Color3.fromRGB(90, 60, 40)
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Parent = parent
		parts[i] = p
	end
	return parts
end

local function mix(a: State, b: State, t: number): State
	if t == 1 or a == b then
		return b
	end
	local function n(x: number, y: number) return x + (y - x) * t end
	return {
		frame = a.frame:Lerp(b.frame, t), time = n(a.time, b.time), phase = n(a.phase, b.phase), walk = n(a.walk, b.walk),
		attackT = n(a.attackT, b.attackT), swing = b.swing, armed = b.armed,
	}
end

-- alpha 0 = start of the current step, 1 = its end; negative reaches into the previous step.
function Character.stateAt(self: Character, alpha: number): State
	if alpha >= 0 then
		return mix(self.prev, self.now, alpha)
	end
	return mix(self.before, self.prev, math.max(0, 1 + alpha * self.dt / self.prevDt))
end

-- Structure corner and bone poses for a state. The body is raised or lowered so the lowest foot is on the ground.
function Character.solve(self: Character, state: State): (CFrame, VoxelView.Poses)
	local poses = Rig.solve(self.rig, self.kit.animate(state))
	local low = math.huge
	for _, p in self.supports do
		low = math.min(low, (poses[p.bone] * p.point).Y)
	end
	if low == math.huge then
		low = 0
	end
	return state.frame * self.center * CFrame.new(0, -low, 0), poses
end

function Character.gripAt(self: Character, alpha: number): CFrame
	local state = self:stateAt(alpha)
	local corner, poses = self:solve(state)
	return corner * poses[(self.kit.HAND :: any).bone] * (self.kit.grip :: any)(state, Config.BaseVoxelSize)
end

-- Read from canonical voxels: is enough of the hand still part of this body?
function Character.holding(self: Character): boolean
	local hand = self.kit.HAND
	if not hand or not self.now.armed then
		return false
	end
	local grid = self.structure.grid
	local a, b = hand.min * self.resolution, hand.max * self.resolution
	local have, total = 0, 0
	for z = a.Z, b.Z - 1 do
		for y = a.Y, b.Y - 1 do
			for x = a.X, b.X - 1 do
				total += 1
				have += if grid:isOccupied(grid:index(x, y, z)) then 1 else 0
			end
		end
	end
	return have >= total * Config.GripIntegrity
end

function Character.placeSword(self: Character)
	if self.sword[1] then
		local grip = self:gripAt(1)
		self.sword[1].CFrame = grip * Attack.BLADE.offset
		self.sword[2].CFrame = grip
	end
end

function Character.dropSword(self: Character)
	local blade, handle = self.sword[1], self.sword[2]
	self.now = table.clone(self.now)
	self.now.armed = false
	self.now.attackT = ATTACK_TOTAL
	self.sword = {}
	if self.attack then
		self.world.contacts[self.attack] = nil :: any
		self.attack = nil
	end
	if blade then
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = blade, handle
		weld.Parent = blade
		for _, p in { blade, handle } do
			p.CanCollide = true
			p.Anchored = false
		end
	end
end

function Character.startAttack(self: Character, swing: string): boolean
	if not self.active or self.attack or not self:holding() or (swing ~= "Slash" and swing ~= "Chop") then
		return false
	end
	local attack = Attack.new(self.structure.id, Attack.SWINGS.Waist, CFrame.identity)
	attack.gripAt = function(alpha: number)
		return self:gripAt(alpha)
	end
	attack.owner = self.structure
	self.attack = attack
	self.now = table.clone(self.now)
	self.now.attackT = 0 -- same pose as not attacking; the pose is continuous
	self.now.swing = swing
	return true
end

-- Advances motion by dt and moves the derived representation to the new pose.
function Character.step(self: Character, dt: number)
	if not self.active then
		return
	end
	local s = self.structure
	if s.sample == nil or s.view.model.Parent == nil then
		self.active = false -- World released the body: it is physics now
		self:dropSword()
		return
	end
	if s.grid.revision ~= self.revision then
		self.revision = s.grid.revision
		if self.now.armed and not self:holding() then
			self:dropSword()
		end
		local present = {}
		for _, b in s.bones do
			present[b.bone] = true
		end
		self.supports = {}
		for _, p in self.rig.supports do
			if present[p.bone] then
				table.insert(self.supports, p)
			end
		end
	end
	local a = self.now
	local goal = math.clamp(math.max(math.abs(self.speed) / 6, math.abs(self.turn) / 5), 0, 1)
	local travel = self.speed * dt
	self.before, self.prev, self.prevDt, self.dt = self.prev, a, self.dt, dt
	self.now = {
		frame = a.frame * CFrame.Angles(0, self.turn * dt, 0) * CFrame.new(0, 0, -travel),
		time = a.time + dt,
		phase = a.phase + 2 * math.pi * (travel + 0.6 * math.abs(self.turn) * dt) / self.kit.STRIDE,
		walk = a.walk + math.clamp(goal - a.walk, -6 * dt, 6 * dt),
		attackT = math.min(a.attackT + dt, ATTACK_TOTAL),
		swing = a.swing, armed = a.armed,
	}
	s.stepDt = dt
	s.view:setPoses(self:solve(self.now))
	self:placeSword()
end

-- One simulation step for a group of characters. All bodies move first and all sweeps finish before any commit, so
-- the result does not depend on list order within the sweep. The caller runs world:endStep() afterwards.
function Character.updateAll(world: World.World, characters: { Character }, dt: number): { World.Report }
	debug.profilebegin("VoxelPose")
	for _, c in characters do
		c:step(dt)
	end
	debug.profileend()
	debug.profilebegin("VoxelSweep")
	local finished = {}
	for _, c in characters do
		local attack = c.attack
		if attack then
			local segments, done = attack:advance(dt)
			world:sweep(attack, segments)
			if done then
				table.insert(finished, attack)
			end
			if attack:phase() == "Idle" then
				c.attack = nil
			end
		end
	end
	debug.profileend()
	local reports = {}
	for _, attack in finished do
		for _, r in world:commit(attack) do
			table.insert(reports, r)
		end
	end
	return reports
end

return Character
