--!strict
-- Pure judgements an opponent makes: how far it can reach, where to aim, what the other is doing, which moves to use.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local CombatState = require(Core.CombatState)
local Config = require(Core.Config)
local Weapons = require(Core.Weapons)
local Archetypes = require(script.Parent.Archetypes)
local Perception = require(script.Parent.Perception)

export type Body = { shoulder: number, arm: number, hip: number, leg: number, radius: number }

local Strikes = require(script.Parent.Strikes)

local Tactics = {}

local EVADED = 0.12 -- seconds into a roll from which its end can be judged

local HEAD, LEGS = 0.1, 0.3 -- shares of blows aimed there
local AIM_PITCH = 0.6 -- beyond this the guard and the arcs clamp anyway

local bodies: { [any]: Body } = setmetatable({}, { __mode = "k" }) :: any -- by kit: it does not change in a fight

-- The measures of a whole body of that kind.
function Tactics.body(f: any): Body
	local kit = f.character.kit
	local known = bodies[kit]
	if known then
		return known
	end
	local unit = kit.unit or Config.BaseVoxelSize
	local arm, leg = kit.limbs.RightArm or kit.limbs.FrontRightLeg, kit.limbs.RightLeg or kit.limbs.BackRightLeg
	local grid = f.character.structure.grid
	local ahead = math.max((grid.sz / 2 - arm.root.Z) * unit, 0) -- on four legs the paws that strike are far before the middle
	local body = {
		shoulder = arm.root.Y * unit,
		arm = ((arm.root - arm.mid).Magnitude + (arm.mid - arm.tip).Magnitude) * unit + (if ahead > 0.6 then ahead else 0),
		hip = leg.root.Y * unit,
		leg = ((leg.root - leg.mid).Magnitude + (leg.mid - leg.tip).Magnitude) * unit,
		radius = grid.sx * grid.voxelSize * 0.2,
	}
	bodies[kit] = body
	return body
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

-- Where a blow without a strike of its own is aimed, as a share of the other's height.
function Tactics.part(rng: Random, hopping: boolean): number
	local roll = rng:NextNumber()
	local legs = if hopping then 2 * LEGS else LEGS -- the last leg is worth going for
	return if roll < HEAD then 0.9 elseif roll < HEAD + legs then 0.25 else 0.66 -- high enough on the trunk to meet an arm on the way
end

-- Why this is a good moment to hit it, or nil. windup: seconds its own quickest blow needs, `age` how old the sight is.
function Tactics.opening(seen: Perception.Seen, windup: number, age: number): string?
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
		elseif seen.startup - seen.t - age > windup then
			return "winding" -- whoever strikes first breaks the other's blow
		end
	end
	if seen.action == "Roll" and seen.t > EVADED then
		return "rolling" -- a blow begun now arrives as they come to their feet
	elseif not seen.weapon then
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
	far *= seen.grown
	local late = 0 -- seconds until a thing that flies is here
	local what = move.ultimate
	if what and what.kind == "Wave" then
		far, late = what.range, distance / what.speed
	elseif what and what.kind == "Dash" then
		far += what.distance
	end
	if distance > far + 1.2 or (distance > 0.5 and towards.Unit:Dot(seen.look) < 0.3) then
		return nil
	end
	local t = seen.t + (now - seen.at) -- it has been going on while the news travelled
	if t > seen.startup + move.active + late then
		return nil
	end
	return seen.startup - t + late
end

local SLOW = 0.3 -- seconds of windup from which on a blow can be seen coming

-- Can this blow be seen coming, and does iron turn it away?
function Tactics.slow(seen: Perception.Seen): boolean
	local weapon = Weapons.all[seen.actionWeapon or ""]
	local move = weapon and weapon.moves[seen.move or ""]
	return move ~= nil and seen.startup >= SLOW and not move.profile.unblockable and move.ultimate == nil
end

-- Does this weapon have such a blow to begin with, and one that this guard stops?
function Tactics.telegraphs(guard: Weapons.Weapon, weapon: Weapons.Weapon): boolean
	for _, id in weapon.openers do
		if weapon.moves[id].startup >= SLOW and CombatState.holds(guard, weapon, weapon.moves[id], true) then
			return true
		end
	end
	return false
end

-- Is it helpless enough that the blow through the middle is the thing to do? Somebody short of one limb still
-- gets to use what is left.
function Tactics.finishable(seen: Perception.Seen): boolean
	return seen.arms + seen.legs <= 2 or not seen.weapon or seen.action == "Stagger"
end

-- One of the strikes that `fits`, by weight; finishing blows only when `finishing`, and then before the others.
function Tactics.strike(strikes: { Archetypes.Strike }, rng: Random, finishing: boolean, fits: ((Archetypes.Strike) -> boolean | number)?): Archetypes.Strike?
	local total, list = 0, {}
	for _, s in strikes do
		local fit: boolean | number = if s.finish and not finishing then false elseif fits then fits(s) else true
		if fit then
			local weight = (if s.finish then s.weight * 3 else s.weight) * (if type(fit) == "number" then fit else 1)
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

-- The moves of one attack, first to last: from `first` on, or from any opener of a weapon without a table of strikes.
-- can: whether the body still has the arm for a move.
function Tactics.combo(weapon: string, first: string?, most: number, chain: number, rng: Random, can: (move: string) -> boolean): { string }
	local w = Weapons.get(weapon)
	local function pick(from: { string }): string?
		local list: { string } = {}
		for _, move in from do
			if can(move) then
				table.insert(list, move)
			end
		end
		return if #list > 0 then list[rng:NextInteger(1, #list)] else nil
	end
	local plan: { string } = {}
	local move: string? = first or pick(w.openers)
	while move do
		table.insert(plan, move :: string)
		move = if #plan < most and rng:NextNumber() < chain then pick(w.moves[move :: string].next) else nil
	end
	return plan
end

-- Is there a blow among them that goes beside the other?
function Tactics.wild(strikes: { Strikes.Strike }): boolean
	for _, s in strikes do
		if s.wild then
			return true
		end
	end
	return false
end

-- Is there a blow among them for somebody at its side?
function Tactics.beside(strikes: { Strikes.Strike }?): boolean
	for _, s in strikes or {} do
		if s.beside then
			return true
		end
	end
	return false
end

return Tactics
