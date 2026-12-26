--!strict
-- What an opponent knows of itself: its wounds, what it holds, what it carries, and what it could pick up.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local CombatState = require(Core.CombatState)
local Config = require(Core.Config)
local Weapons = require(Core.Weapons)
local Archetypes = require(script.Parent.Archetypes)
local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)
local Personalities = require(script.Parent.Personalities)

local Body = {}

local DROP_SEARCH = 35

-- Wounds change how it chooses, at once: its own body it knows.
function Body.takeStock(self: Mind.Mind)
	local body, status = self.fighter.character, self.fighter.status
	local hurt = Personalities.hurt(1 - body.structure.grid.count / body.voxels, 4 - status.arms - status.legs)
	if math.abs(hurt - self.hurt) > 0.02 then
		self.hurt, self.temper = hurt, Personalities.temper(self.archetype.temper, self.personality, hurt)
	end
end

-- The held weapon if the body can still use it, or what a monster strikes with.
function Body.weapon(self: Mind.Mind): string?
	local c = self.fighter.character
	if c.now.weapon then
		return if c:holding() then c.now.weapon else nil
	end
	return Perception.armed(c)
end

-- What it guards with: its shield, as long as it has that and the arm for it, else what it holds.
function Body.guards(self: Mind.Mind): Weapons.Weapon?
	local c, status = self.fighter.character, self.fighter.status
	return (CombatState.guards({
		alive = status.alive, limbs = status.limbs, weapon = if c:holding() then c.now.weapon else nil, hand = c.now.hand,
		natural = Weapons.natural(c.kit.natural, status.plates),
	}))
end

-- Strikes are written for the right hand: the left swings them the other way round. A blow bound to one arm is written for
-- that arm.
function Body.handed(self: Mind.Mind, strike: Archetypes.Strike): number
	local state = self.fighter.character.now
	local weapon = Weapons.all[state.weapon or ""]
	local move = weapon and weapon.moves[strike.move]
	return if state.hand == "LeftArm" and not (move and move.limb) then -strike.yaw else strike.yaw
end

-- Is the arm that this blow needs still there?
function Body.able(self: Mind.Mind, weapon: string, move: string): boolean
	local m = Weapons.get(weapon).moves[move]
	return m ~= nil and Weapons.usable(m, self.fighter.status.limbs)
end

-- Takes another carried weapon in hand when it has none it can use.
function Body.rearm(self: Mind.Mind, now: number): boolean
	local c = self.fighter.character
	if self.fighter.machine.action or c.now.weapon or now < self.drawAt then
		return false
	end
	local best: number?
	for place, weapon in self.fighter.loadout do
		if c:handFor(weapon) and (not best or place < best) then
			best = place
		end
	end
	if not best then
		return false
	end
	self.drawAt = now + 0.5
	return (self.io.request({ kind = "Equip", place = best }))
end

-- Nearest weapon lying in sight that this body could still hold.
function Body.findDrop(self: Mind.Mind): Vector3?
	local c = self.fighter.character
	if c.now.weapon then
		return nil
	end
	local eye = Perception.eye(self.fighter)
	local best, nearest = nil :: Vector3?, DROP_SEARCH
	for _, drop in self.io.drops() do
		local handle = drop.model.PrimaryPart
		if handle and c:handFor(drop.weapon) then
			local distance = (handle.CFrame.Position - c.now.frame.Position).Magnitude
			if distance < nearest and self.io.visible(eye, handle.CFrame.Position + Vector3.yAxis * 0.5) then
				best, nearest = handle.CFrame.Position, distance
			end
		end
	end
	return best
end

function Body.fetch(self: Mind.Mind, at: Vector3, now: number)
	local c = self.fighter.character
	local to = (at - c.now.frame.Position) * Mind.FLAT
	self.state, self.goal = "Disarmed", at
	self.face = if to.Magnitude > 0.1 then to.Unit else self.face
	if (at - c.now.frame.Position).Magnitude <= Config.PickupReach - 1 then
		self.move = Vector3.zero
		if not self.fighter.machine.action and now >= self.pickupAt then
			self.pickupAt = now + 0.5
			self.io.request({ kind = "Pickup" })
		end
	else
		self.move = to.Unit
	end
end

return Body
