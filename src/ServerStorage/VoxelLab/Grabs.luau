--!strict
-- Taking hold of somebody: whom a hand finds, where it carries them, when it opens. The one who holds does it with two moves
-- of their weapon: one that seizes (Move.grab) and turns into another one (Move.throws) as soon as it has somebody. So
-- whatever ends a blow opens the hand as well: a stagger, a lost arm, a wall, death.
--
-- The one who is held goes on fighting: only their legs are taken from them. Where they are is decided here (Character.carried),
-- after the holder has moved. What they fall through once they are let go is Locomotion's: Thrown and Dropped are staggers with a
-- path, which every client works out alike.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Attack = require(Core.Attack)
local CombatState = require(Core.CombatState)
local Integrity = require(Core.Integrity)
local Locomotion = require(Core.Locomotion)
local VoxelGrid = require(Core.VoxelGrid)
local Weapons = require(Core.Weapons)
local Character = require(script.Parent.Character)
local Ultimates = require(script.Parent.Ultimates)

-- What of a fighter of the arena matters here.
export type Body = {
	id: number, character: Character.Character, machine: CombatState.Machine, status: Integrity.Status,
	grip: Grip?, -- whom it holds
	heldBy: Body?,
	loose: number?, -- arena clock until which nobody can seize it (again)
}
export type Grip = {
	on: Body, limb: string, weapon: string,
	action: number, -- id of the action that holds and throws
	since: number, -- arena clock
	from: Vector3, yaw: number, -- where its feet were as the hand closed, seen from the hand (facing of the holder), and its facing
	harm: number, -- cubic studs that the arm has lost since
	stuck: boolean, -- a wall keeps the body back
}

local Grabs = {}

local LIGHT = 1.2 -- weight up to which a body is lifted off its feet
local SLIM = 0.8 -- share of its radius at which a hand has got hold of a body: less than what keeps two of them apart
local WAIST = 0.55 -- share of its height at which it is held
local PULL = 0.18 -- seconds until it hangs in the hand
local KEPT = 1 -- studs a wall may hold it back before it slips out
local SHAKEN = 0.25 -- seconds in which it cannot act, unless it is in the middle of a blow
local HURT = 0.5 -- seconds the holder staggers whose arm was cut open
local SAFE = 3 -- seconds after which it can be seized again
local FLAT = Vector3.new(1, 0, 1)

local function height(b: Body): number
	local grid = b.character.structure.grid
	return grid.sy * grid.voxelSize
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- The middle of the closed hand at the end of this step.
local function palm(by: Body, g: Grip): Vector3
	return (by.character:gripAt(1, g.limb) * Weapons.get(g.weapon).boxes[1].offset).Position
end

-- Whether somebody can be taken hold of now: light enough, on their feet, and not only just let go of.
function Grabs.free(b: Body, clock: number): boolean
	local action = b.machine.action
	return b.status.alive and b.character.active and not b.heldBy and not b.grip and (b.character.kit.weight or 1) <= LIGHT
		and clock >= (b.loose or 0) and not (action and (action.move == "Knockdown" or Locomotion.airborne(action)))
end

-- The first one whom the hand of a seizing blow meets on this path: who, at which fraction of the step, and where. A guard does
-- not help, a wall does, and so does a roll. missed: told of everybody whom it would have got.
function Grabs.reach(by: Body, others: { Body }, attack: Attack.Attack, segments: { Attack.Segment }, clock: number,
	missed: (Body, Vector3, Vector3) -> ()): (Body?, number, Vector3)
	local met = attack.met or {}
	attack.met = met
	for _, seg in segments do
		local best: Body?, nearest, where = nil, math.huge, Vector3.zero
		local hand = (seg.to * attack.boxes[1].offset).Position
		for _, other in others do
			local s = other.character.structure
			local place = s.place
			if other == by or met[s] or not place or (attack.past and attack.past[s]) or not Grabs.free(other, clock) then
				continue
			end
			local radius = (other.character.kit.radius or Locomotion.RADIUS) * SLIM
			local point = Ultimates.meets(attack.boxes, seg.to, place(seg.alpha1, attack.rewind), height(other), radius)
			if not point or (attack.visible and not attack.visible(point)) then
				continue
			end
			if s.evades and s.evades(seg.alpha1, attack.rewind) then
				met[s] = true
				missed(other, point, (seg.to * seg.from:PointToObjectSpace(point) - point) / seg.dt)
			elseif (point - hand).Magnitude < nearest then
				best, nearest, where = other, (point - hand).Magnitude, point
			end
		end
		if best then
			return best, seg.alpha1, where
		end
	end
	return nil, 1, Vector3.zero
end

-- The hand closes. The blow that found the body becomes the one that throws it.
function Grabs.seize(by: Body, on: Body, clock: number)
	local action = assert(by.machine.action, "nobody seizes without a blow")
	local grab = Weapons.get(action.weapon).moves[action.move :: string].grab :: Weapons.Grab
	CombatState.follow(by.machine, clock, action.weapon, grab.into, action.limb)
	local c, frame = on.character, by.character.now.frame
	local g: Grip = {
		on = on, limb = action.limb, weapon = action.weapon, action = (by.machine.action :: any).id, since = clock,
		from = Vector3.zero, yaw = Locomotion.yawOf(c.now.frame.LookVector, 0), harm = 0, stuck = false,
	}
	g.from = frame:VectorToObjectSpace(c.now.frame.Position + Vector3.yAxis * math.max(0, c.now.air) - palm(by, g))
	by.grip, on.heldBy = g, by
	c.held = { by = by.id, limb = action.limb, at = c.now.time }
	-- A blow that is on its way goes on, and may be what frees it.
	on.machine.buffered = nil
	if not (on.machine.action and on.machine.action.kind == "Attack") then
		CombatState.interrupt(on.machine, { kind = "Hit", duration = SHAKEN }, clock)
	end
end

-- Where the held body is by the end of this step, once its holder has moved. solid: where a path first meets a wall.
function Grabs.carry(by: Body, clock: number, solid: (from: Vector3, to: Vector3) -> Vector3?)
	local g = by.grip
	if not g then
		return
	end
	local c, frame = g.on.character, by.character.now.frame
	local share = smooth((clock - g.since) / PULL)
	local waist = height(g.on) * WAIST
	local hand = palm(by, g)
	local feet = hand + frame:VectorToWorldSpace(g.from):Lerp(Vector3.yAxis * -waist, share)
	local ground = frame.Position.Y
	feet = Vector3.new(feet.X, math.max(feet.Y, ground), feet.Z)
	-- not into a wall: it stays where it was, and if the hand goes on without it, it slips out
	local chest = Vector3.yAxis * waist
	local was = c.now.frame.Position + Vector3.yAxis * math.max(0, c.now.air)
	local way = (feet - was) * FLAT
	if way.Magnitude > 1e-3 then
		local radius = c.kit.radius or Locomotion.RADIUS
		local wall = solid(was + chest, was + chest + way.Unit * (way.Magnitude + radius))
		if wall then
			local room = math.clamp(((wall - was) * FLAT).Magnitude - radius, 0, way.Magnitude)
			local kept = was + way.Unit * room
			g.stuck = way.Magnitude - room > KEPT
			feet = Vector3.new(kept.X, feet.Y, kept.Z)
		end
	end
	local facing = Locomotion.yawOf((frame.Position - feet) * FLAT, g.yaw)
	local turn = (facing - g.yaw + math.pi) % (2 * math.pi) - math.pi
	c.carried = { frame = CFrame.new(feet.X, ground, feet.Z) * CFrame.Angles(0, g.yaw + turn * share, 0), air = feet.Y - ground }
end

-- Every way in which it ends goes through here: the hand is open, whoever hung in it is free. thrown: they fly where the holder
-- looks; else they fall where they are and land on their feet.
function Grabs.open(by: Body, clock: number, thrown: boolean?)
	local g = by.grip
	if not g then
		return
	end
	local on = g.on
	local c = on.character
	by.grip, on.heldBy, on.loose = nil, nil, clock + SAFE
	c.carried, c.held = nil, nil
	if not on.status.alive or not c.active then
		return
	elseif thrown then
		local facing = Locomotion.yawOf(c.now.frame.LookVector, 0)
		CombatState.interrupt(on.machine, { kind = "Thrown", yaw = Locomotion.bearing(facing, by.character.now.frame.LookVector) }, clock)
	elseif c.now.air > 0.1 then
		CombatState.interrupt(on.machine, { kind = "Dropped", duration = Locomotion.fall(c.now.air) }, clock)
	end
end

-- What a blow has cut out of the arm that holds somebody.
function Grabs.harmed(by: Body, cells: { number })
	local g = by.grip
	local limb = g and by.character.kit.limbs and by.character.kit.limbs[g.limb]
	if not g or not limb then
		return
	end
	local grid: VoxelGrid.VoxelGrid = by.character.structure.grid
	for _, idx in cells do
		local bone = buffer.readu8(grid.bone, idx)
		if bone == limb.upper or bone == limb.lower or bone == limb.tail then
			g.harm += grid.voxelSize ^ 3
		end
	end
end

-- Once a step, when everybody's state is up to date: does the hand still hold, and is it time to throw?
function Grabs.step(by: Body, clock: number)
	local g = by.grip
	if not g then
		return
	end
	local machine = by.machine
	local action = machine.action
	if not by.status.alive or not by.character.active or not action or action.id ~= g.action or action.stopAt or not g.on.status.alive
		or not g.on.character.active or g.stuck then
		Grabs.open(by, clock)
		return
	end
	local move = Weapons.get(action.weapon).moves[action.move :: string]
	local throws = move.throws :: Weapons.Throws
	if g.harm >= throws.breaks then
		CombatState.interrupt(machine, { kind = "Hit", duration = HURT }, clock)
		Grabs.open(by, clock)
	elseif clock - machine.since >= action.startup + throws.opens * move.active then
		Grabs.open(by, clock, true)
	end
end

return Grabs
