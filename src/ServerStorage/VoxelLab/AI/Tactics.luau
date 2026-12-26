--!strict
-- Pure judgements an opponent makes: how far it can reach, where to aim, what the other is doing, which moves to use.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Weapons = require(Core.Weapons)
local Archetypes = require(script.Parent.Archetypes)
local Perception = require(script.Parent.Perception)

export type Body = { shoulder: number, arm: number, hip: number, leg: number, radius: number }

local Tactics = {}

local AIM_PITCH = 0.6 -- beyond this the guard and the arcs clamp anyway

function Tactics.body(f: any): Body
	local kit = f.character.kit
	local unit = kit.unit or Config.BaseVoxelSize
	local arm, leg = kit.limbs.RightArm, kit.limbs.RightLeg
	local grid = f.character.structure.grid
	return {
		shoulder = arm.root.Y * unit,
		arm = ((arm.root - arm.mid).Magnitude + (arm.mid - arm.tip).Magnitude) * unit,
		hip = leg.root.Y * unit,
		leg = ((leg.root - leg.mid).Magnitude + (leg.mid - leg.tip).Magnitude) * unit,
		radius = grid.sx * grid.voxelSize * 0.2,
	}
end

-- Gap between the two ground points up to which a blow is worth starting.
function Tactics.reach(body: Body, weapon: string?): number
	if not weapon or weapon == "Kick" then
		local _, far = Weapons.reach(Weapons.get("Kick"), body.leg)
		return far - 0.1
	end
	local _, far = Weapons.reach(Weapons.get(weapon), body.arm)
	return far - 0.3
end

-- Aim at a height of the target given as a share of its own.
function Tactics.pitch(from: number, distance: number, height: number, share: number): number
	return math.clamp(math.atan2(height * share - from, math.max(distance, 1)), -AIM_PITCH, AIM_PITCH)
end

function Tactics.part(aim: Archetypes.Aim, rng: Random, hopping: boolean): number
	local roll = rng:NextNumber()
	local legs = if hopping then aim.legs * 2 else aim.legs -- the last leg is worth going for
	return if roll < aim.head then 0.9 elseif roll < aim.head + legs then 0.25 else 0.66 -- high enough on the trunk to meet an arm on the way
end

-- Why this is a good moment to hit it, or nil.
function Tactics.opening(seen: Perception.Seen): string?
	if not seen.alive then
		return nil
	elseif seen.action == "Stagger" then
		return "staggered"
	elseif seen.action == "Attack" and seen.move then
		if seen.stopped then
			return "recoil"
		end
		local weapon = Weapons.all[seen.actionWeapon :: string]
		local move = weapon and weapon.moves[seen.move]
		if move and seen.t > seen.startup + move.active then
			return "recovering"
		end
	end
	if not seen.weapon then
		return "disarmed"
	elseif seen.legs < 2 then
		return "hopping"
	end
	return nil
end

-- Seconds until a noticed swing goes live, if it is one that can still be answered and is coming this way.
function Tactics.threat(seen: Perception.Seen, mine: Vector3, now: number): number?
	if seen.action ~= "Attack" or seen.stopped or not seen.move then
		return nil
	end
	local weapon = Weapons.all[seen.actionWeapon :: string]
	local move = weapon and weapon.moves[seen.move]
	if not move then
		return nil
	end
	local towards = (mine - seen.position) * Vector3.new(1, 0, 1)
	local distance = towards.Magnitude
	local arm = if weapon.hands == 0 then 2.7 else 2.5
	local _, far = Weapons.reach(weapon, arm)
	if distance > far + 1.2 or (distance > 0.5 and towards.Unit:Dot(seen.look) < 0.3) then
		return nil
	end
	local t = seen.t + (now - seen.at) -- it has been going on while the news travelled
	if t > seen.startup + move.active then
		return nil
	end
	return seen.startup - t
end

local function weighted(combos: { Archetypes.Combo }, rng: Random): { string }
	local total = 0
	for _, c in combos do
		total += c.weight
	end
	local roll = rng:NextNumber() * total
	for _, c in combos do
		roll -= c.weight
		if roll <= 0 then
			return c.moves
		end
	end
	return combos[#combos].moves
end

-- Is it helpless enough that the blow through the middle is the thing to do? Somebody short of one limb still
-- gets to use what is left.
function Tactics.finishable(seen: Perception.Seen): boolean
	return seen.arms + seen.legs <= 2 or not seen.weapon or seen.action == "Stagger"
end

-- One of the strikes that `fits`, by weight; finishing blows only when `finishing`, and then before the others.
function Tactics.strike(strikes: { Archetypes.Strike }, rng: Random, finishing: boolean, fits: ((Archetypes.Strike) -> boolean)?): Archetypes.Strike?
	local total, list = 0, {}
	for _, s in strikes do
		if (finishing or not s.finish) and (not fits or fits(s)) then
			local weight = if s.finish then s.weight * 3 else s.weight
			total += weight
			table.insert(list, { strike = s, upto = total })
		end
	end
	local roll = rng:NextNumber() * total
	for _, entry in list do
		if roll <= entry.upto then
			return entry.strike
		end
	end
	return nil
end

-- The moves of one attack, first to last.
function Tactics.combo(archetype: Archetypes.Archetype, weapon: string, chain: number, rng: Random): { string }
	local plan: { string }
	if weapon == archetype.weapon then
		plan = table.clone(weighted(archetype.combos, rng))
	else
		local w = Weapons.get(weapon)
		plan = { w.openers[rng:NextInteger(1, #w.openers)] }
		local follow = w.moves[plan[1]].next
		if #follow > 0 then
			table.insert(plan, follow[rng:NextInteger(1, #follow)])
		end
	end
	for i = 2, #plan do
		if rng:NextNumber() > chain then
			for j = #plan, i, -1 do
				table.remove(plan, j)
			end
			break
		end
	end
	return plan
end

return Tactics
