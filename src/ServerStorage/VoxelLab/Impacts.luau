--!strict
-- What a weapon met, as something to be seen and heard: which kind of hit, where, how hard. The arena tells it to its
-- listener. A touch is told at once; what it did to the body is told when that is known. Nothing here changes a voxel.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Attack = require(Core.Attack)
local BladeSweep = require(Core.BladeSweep)
local ClashSweep = require(Core.ClashSweep)
local VoxelGrid = require(Core.VoxelGrid)
local Weapons = require(Core.Weapons)
local World = require(script.Parent.World)

export type Impact = {
	kind: string, -- see the plan, "Impact events"
	point: Vector3, direction: Vector3, -- world; direction of the blow, a unit vector or zero
	power: number, -- 0..1
	by: number?, on: number?, -- fighters: whose blow, and whom it met; `on` is nil for walls and loose pieces
	weapon: string?, swing: number?, -- the weapon, and the id of the action it struck in
}
export type Touch = { kind: string, point: Vector3, direction: Vector3, power: number }

local Impacts = {}

local FULL_FORCE = 400 -- striking mass x studs/s of a blow of power 1: a hammer at full swing
local WEAKEST, SMALLEST = 0.15, 0.3 -- power of the lightest touch, and of the smallest thing that comes off
local DEEP = 1 -- cubic studs of flesh from which a cut is a heavy one

local function unit(v: Vector3): Vector3
	return if v.Magnitude > 1e-6 then v.Unit else Vector3.zero
end

local function force(profile: Weapons.DamageProfile, speed: number): number
	return math.clamp(profile.mass * speed / FULL_FORCE, WEAKEST, 1)
end

local function material(grid: VoxelGrid.VoxelGrid, idx: number, profile: Weapons.DamageProfile): string
	local plate = grid:plateAt(idx)
	return if plate == "Shield" then "Shield" elseif plate or grid:armored(idx) then "Armor"
		elseif profile.kind == "Blunt" then "Crush" else "Flesh"
end

local function touch(s: World.Structure, hits: BladeSweep.Hits, idx: number, profile: Weapons.DamageProfile): Touch
	local velocity = World.cellMotion(s, idx, hits.map[idx])
	return { kind = material(s.grid, idx, profile), point = World.cellPosition(s, idx), direction = unit(velocity), power = force(profile, velocity.Magnitude) }
end

-- Where a weapon touched this body first.
function Impacts.first(s: World.Structure, hits: BladeSweep.Hits, profile: Weapons.DamageProfile): Touch?
	local best, at = nil :: number?, math.huge
	for _, idx in hits.order do
		local t = hits.at[idx] or 0
		if t < at then
			best, at = idx, t
		end
	end
	return if best then touch(s, hits, best, profile) else nil
end

-- Where armour of this body held a blade; nil if it met none.
function Impacts.held(s: World.Structure, hits: BladeSweep.Hits, profile: Weapons.DamageProfile): Touch?
	local best, at = nil :: number?, -math.huge
	for _, idx in hits.order do
		local t = hits.at[idx] or 0
		if t > at and s.grid:endures(idx, profile.damage) then
			best, at = idx, t
		end
	end
	return if best then touch(s, hits, best, profile) else nil
end

-- Where flesh of this body holds a blade: the last it cut; nil if another body holds it.
function Impacts.stuck(s: World.Structure, hits: BladeSweep.Hits, profile: Weapons.DamageProfile): Touch?
	local best, at = nil :: number?, -math.huge
	for _, idx in if hits.held then hits.order else {} do
		local t = hits.at[idx] or 0
		if t > at then
			best, at = idx, t
		end
	end
	if not best then
		return nil
	end
	local found = touch(s, hits, best, profile)
	found.kind = "Stuck"
	return found
end

-- A weapon that would have struck a body which got out of its way.
function Impacts.missed(e: World.Evasion): Touch
	return { kind = "Evaded", point = e.point, direction = unit(e.velocity), power = 0.5 }
end

-- What a mark of a committed batch is to eyes and ears. Everything but a deep cut keeps its kind.
function Impacts.marked(mark: World.Mark): Touch
	return {
		kind = if mark.kind == "Flesh" and mark.volume >= DEEP then "Heavy" else mark.kind,
		point = mark.point, direction = mark.direction, power = math.clamp(math.sqrt(mark.volume), SMALLEST, 1),
	}
end

-- Where a swing was stopped at a fraction of the step: by another weapon in a grip, or at a point of a wall.
function Impacts.stopped(attack: Attack.Attack, alpha: number, other: { boxes: { Weapons.Box }, grip: CFrame }?, wall: Vector3?): (Vector3, Vector3, number)
	local gripAt = attack.gripAt :: (number) -> CFrame
	local grip = gripAt(alpha)
	local point = wall or (if other then ClashSweep.point(attack.boxes, grip, other.boxes, other.grip) else (grip * attack.boxes[1].offset).Position)
	local before = gripAt(alpha - 0.25) * grip:PointToObjectSpace(point)
	local weapon = Weapons.all[attack.weapon or ""]
	return point, unit(point - before), 0.3 + 0.7 * ((weapon and weapon.heft) or 0.5)
end

return Impacts
