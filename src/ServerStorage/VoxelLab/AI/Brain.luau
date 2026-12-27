--!strict
-- One opponent's mind: an explicit state, decided a few times a second from what its senses let it know, and a steering
-- wish that is followed every step. It acts only through `io.request` (Arena:request) and its legs, so it is bound by the
-- same rules as a player. Its own body it knows at once; others only as they looked a reaction ago.
-- This module is the order in which one decision is made; what is decided is in the modules it calls.

local Adaptation = require(script.Parent.Adaptation)
local Approach = require(script.Parent.Approach)
local Archetypes = require(script.Parent.Archetypes)
local Body = require(script.Parent.Body)
local Defence = require(script.Parent.Defence)
local Footwork = require(script.Parent.Footwork)
local Mastery = require(script.Parent.Mastery)
local Ground = require(script.Parent.Ground)
local Mind = require(script.Parent.Mind)
local Offence = require(script.Parent.Offence)
local Perception = require(script.Parent.Perception)
local Senses = require(script.Parent.Senses)
local Targeting = require(script.Parent.Targeting)
local Watch = require(script.Parent.Watch)
local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)

export type Io = Mind.Io

local SHOWN = 0.3 -- whoever guards at least this readily greets a newcomer with it

local Brain = {}
Brain.__index = Brain
export type Brain = typeof(setmetatable({} :: Mind.Mind, Brain))

function Brain.new(fighter: any, archetype: Archetypes.Archetype, rng: Random, io: Mind.Io, personality: string?, learns: Adaptation.Options?): Brain
	return setmetatable(Mind.new(fighter, archetype, rng, io, personality, learns), Brain)
end

-- Somebody has just lost a limb: it watches for a while, so that they can use what is left.
local function respite(self: Mind.Mind, view: Mind.View, now: number)
	if view.whole < (self.limbs[view.target] or view.whole) then
		self.respiteUntil = now + Mind.draw(self.rng, self.archetype.respite)
		self.retreatUntil, self.punishUntil = if self.archetype.relentless then 0 else now + 0.7, 0
		local bow = self.archetype.bow
		if bow then
			self.stillUntil = now + Mind.draw(self.rng, bow) -- stops to be admired
		end
	end
	self.limbs[view.target] = view.whole
end

local MEASURE = 10.5 -- studs at which it stops coming and takes the measure of a newcomer
local UNPROVOKED = 6 -- seconds before it runs somebody down who only keeps away: never the first thing it does

-- Somebody new has come near: it takes its guard and looks at them, so that they can look at it.
local function greet(self: Mind.Mind, view: Mind.View, now: number)
	local rush = self.archetype.rush -- whoever can run somebody down takes their measure from that far
	local comes = view.reach + math.max(self.temper.preferred, Footwork.WAITING) + 1.5 -- who is cautious, or waits for others, comes no nearer
	if self.met[view.target] or view.distance > math.max(MEASURE, comes, if rush then rush.far else 0) then
		return
	end
	local taken = Mind.draw(self.rng, self.temper.greet)
	self.met[view.target], self.idleSince = now + taken, now
	if not self.proven then
		self.rushAt = now + taken + UNPROVOKED
	end
	if self.temper.guard >= SHOWN then
		Defence.show(self, view, now, taken * self.rng:NextNumber(0.4, 0.7))
	end
end

-- Whoever is within their own reach already is not looked at any longer.
local function closed(self: Mind.Mind, view: Mind.View, now: number)
	local met, weapon = self.met[view.target], view.seen.weapon
	if met and met > now and weapon and view.distance < select(2, Weapons.reach(Weapons.get(weapon), 2.5)) then
		self.met[view.target] = now
	end
end

-- Is it ready to attack?
local function rested(self: Mind.Mind, target: any, now: number): boolean
	if now < self.respiteUntil or now < self.stillUntil or now < self.breathUntil then
		return false
	end
	return Mind.overdue(self, target, now, 0) or (now >= self.nextAttack and Mind.sized(self, target, now) and Offence.dares(self, target, now))
end

local function fight(self: Mind.Mind, target: any, seen: Perception.Seen, now: number)
	local view = Targeting.view(self, target, seen, Body.weapon(self))
	self.face = view.direction
	self.shown = self.shown or now
	respite(self, view, now)
	closed(self, view, now)

	if not self.fighter.machine.action then
		greet(self, view, now)
	end
	local action = self.fighter.machine.action
	if action then
		if action.kind == "Guard" then
			-- straight out of the guard at whoever has just run into it
			if now < self.counterUntil and self.io.claim(target) then
				Offence.intend(self, view, true, now)
				if Offence.strike(self, view, true, now) then
					self.counterUntil = 0
					return
				end
			end
			if Offence.push(self, view, now) then
				self.state = "Attack"
				return
			end
			Approach.read(self, view, now)
			Defence.hold(self, view, now)
		elseif action.kind == "Attack" then
			Offence.carryOn(self, view, now)
		else
			self.state, self.move = "Recover", Vector3.zero
		end
		return
	end

	if self.archetype.master and (Mastery.unleash(self, view, now) or Mastery.change(self, view, now) or Mastery.nod(self, view, now)) then
		self.move = Vector3.zero
		return
	end
	Offence.chances(self, view, now)
	Ground.corner(self, view, now)
	if Approach.read(self, view, now) then
		self.state = "Guard"
		return
	end
	local punishing = now < self.punishUntil
	local ready = rested(self, target, now)
	local turn = ready and self.io.claim(target)
	if turn and not self.wall and Offence.rush(self, view, now) then
		return
	elseif (ready or now < self.retreatUntil) and now >= self.stillUntil and Offence.perch(self, view, now) then
		return
	end
	local gathers = turn and Offence.gathers(self, view, now)
	turn = turn and not gathers
	Offence.intend(self, view, turn, now)
	local wanted = Footwork.wanted(self, view, turn, now)
	if gathers then
		wanted = (self.archetype.rush :: any).near + 2
	end
	if not (turn and (punishing or Mind.overdue(self, target, now, 0))) and Defence.ward(self, view, now) then
		self.state = "Guard"
		return
	end
	if turn and not self.guardAt and not self.rollAt then
		if Offence.strike(self, view, punishing, now) then
			return
		end
	elseif not turn and not gathers then
		self.io.release(true)
	end
	Footwork.place(self, view, wanted, turn, punishing, now)
end

function Brain.forget(self: Brain, living: { [any]: boolean })
	Mind.forget(self, living)
end

-- Every step, between decisions: answers to swings, whose moment does not wait.
function Brain.react(self: Brain, now: number)
	local fighter = self.fighter
	if not fighter.status.alive or not fighter.character.active then
		return
	end
	Senses.notice(self, now, function(by, seen)
		Defence.answer(self, by, seen, now)
	end)
	Defence.feel(self, now)
	Defence.raise(self, now)
end

local function decide(self: Mind.Mind, now: number)
	local fighter = self.fighter
	Body.takeStock(self)
	Senses.observe(self, now)
	Senses.feel(self, now)
	local action = fighter.machine.action
	if self.swing and not (action and action.kind == "Attack") then
		Offence.finish(self, now)
	end

	local target, seen = Targeting.choose(self, now)
	self.target = target
	self.goal = nil
	if target and seen then
		self.idle, self.lastAt, self.goal = false, seen.position, seen.position
	end

	if not Body.weapon(self) then
		if Body.rearm(self, now) then
			self.state, self.move = "Recover", Vector3.zero
			return
		end
		local drop = Body.findDrop(self)
		-- not across an enemy who is in striking distance
		if drop and (not seen or (seen.position - fighter.character.now.frame.Position).Magnitude > 4 or seen.weapon == nil) then
			self.idle = false
			Body.fetch(self, drop, now)
			return
		end
	end

	if target and seen then
		if self.tracks[target].visible then
			fight(self, target, seen, now)
		else
			self.io.release()
			Watch.search(self, seen)
		end
	else
		self.io.release()
		Watch.idle(self, now)
	end
	if action and action.kind == "Guard" and not action.releasedAt and (not seen or not target) then
		self.io.request({ kind = "GuardDown" })
	end
end

function Brain.think(self: Brain, now: number)
	local fighter = self.fighter
	if not fighter.status.alive or not fighter.character.active then
		self.state, self.move, self.face = "Dead", Vector3.zero, nil
		self.io.release()
		return
	end
	decide(self, now)
	local guide = self.io.guide
	if guide and self.goal and self.move.Magnitude > 0.05 then
		self.move = guide(self.move, self.goal)
	end
	if Ground.heed(self, now) then
		self.io.release() -- it has something else to do now than its turn
	end
end

function Brain.steer(self: Brain, dt: number): (Vector3, Vector3)
	return Footwork.steer(self, dt)
end

return Brain
