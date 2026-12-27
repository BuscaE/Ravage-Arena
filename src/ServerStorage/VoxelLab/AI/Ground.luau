--!strict
-- What the ground can do, and what somebody makes of it: goes round a trap that rests, gets out of one that warns, and, if
-- it is that sort, stands so that the other has one at their back. It is told no more than a player can see (Io.danger).
-- How soon somebody understands a warning is theirs: their eyes, and the blunders they are prone to.

local Locomotion = require(game:GetService("ReplicatedStorage").VoxelCore.Locomotion)
local VoxelGrid = require(game:GetService("ReplicatedStorage").VoxelCore.VoxelGrid)
local Mind = require(script.Parent.Mind)
local World = require(script.Parent.Parent.World)

local Ground = {}

local MARGIN = 0.6 -- studs it keeps between itself and a trap
local SOON = 1.5 -- seconds within which a trap that warns is one to get out of
local LOOK = { 1.5, 3.5 } -- studs ahead at which it looks where it is going
local TURNS = { 40, 75, 110, 150 } -- degrees by which it goes another way, the least first
local WORTH = 0.08 -- level below which it does not mind: what costs a man a leg is nothing to a giant
local ROUND = 1.5 -- seconds for which it stays on the side on which it goes round a trap, after the last time it had to turn
local TRIES, NOWHERE = 1, 1.5 -- seconds in which it has to have come so many studs, or it tries the other side
local PATIENCE, FREE = 5, 4 -- seconds for which it tries one side of the same trap, and after which one that is no longer in its way is a new one
local CROSSES = 4 -- seconds for which it does not mind what rests, once there is no way on either side
local GIANT, SHARE = 2, 0.3 -- weight from which on a body is a giant, and how much of a level is left for it
local TWICE = 2.2 -- times its reaction until a warning on the ground is understood: nobody stares at their feet
local OVERLOOKS, LATER = 0.6, { 0.5, 1.1 } -- how much of its blunders it makes here, and the seconds that costs
local FORGETS = 6 -- seconds after which the same trap can only have begun again
local SWINGS = 1.4 -- studs around the foremost cell of a head that belong to it as well: it is broad, and it moves
local FLAT = Vector3.new(1, 0, 1)
local BACK, NARROW = 5, 0.2 -- studs behind the other at which a trap is of use, and how near it has to be to that point
local SHREWD = 0.6 -- insight from which on somebody thinks of that
local FLIES = 17 -- studs that somebody flies who is thrown
local REACHES = { 0, 15, -15, 30, -30 } -- degrees it can turn until it lets go
local PLANS = 0.7 -- seconds for which it keeps to a way round
local SHOVES, SHOVING = 0.6, 2 -- how likely it then goes for a shove and not for a cut, and for how many seconds it wants to

local function fear(self: Mind.Mind, danger: Mind.Danger?): number
	if not danger then
		return 0
	end
	local minor = (self.fighter.character.kit.weight or 1) >= GIANT and not (danger.trap.kind and danger.trap.kind.giants)
	return danger.level * (if minor then SHARE else 1)
end

-- Has it understood that this one is about to strike? Until then it walks as if there were nothing.
local function sees(self: Mind.Mind, danger: Mind.Danger?, now: number): boolean
	if not danger then
		return false
	elseif not danger.due then
		self.warned[danger.trap] = nil
		return true -- what rests is there to be seen
	end
	local at = self.warned[danger.trap]
	if not at or now > at + FORGETS then
		at = now + Mind.draw(self.rng, self.archetype.reaction) * TWICE
			+ (if self.rng:NextNumber() < self.temper.mistake * OVERLOOKS then Mind.draw(self.rng, LATER) else 0)
		self.warned[danger.trap] = at
	end
	return now >= at
end

local function radius(self: Mind.Mind): number
	return (self.fighter.character.kit.radius or 1) + MARGIN
end

-- The foremost cell of its head, from its middle over the ground: on four legs the head is far outside its radius.
local function snout(self: Mind.Mind): Vector3
	local character = self.fighter.character
	local s, frame = character.structure, character.now.frame
	local grid, idx = s.grid, self.snout
	if not idx or not grid:isOccupied(idx) then
		local far = -math.huge
		idx = nil
		for _, cell in grid:occupied() do
			if buffer.readu8(grid.region, cell) == VoxelGrid.Region.Head then
				local ahead = (World.cellPosition(s, cell) - frame.Position):Dot(frame.LookVector)
				if ahead > far then
					idx, far = cell, ahead
				end
			end
		end
		self.snout = idx
	end
	return if idx then (World.cellPosition(s, idx) - frame.Position) * FLAT else Vector3.zero
end

local function rolls(self: Mind.Mind, way: Vector3): boolean
	local look = self.fighter.character.now.frame.LookVector
	return (self.io.request({ kind = "Roll", yaw = Locomotion.bearing(Locomotion.yawOf(look, 0), way) }))
end

-- After every decision: has the last word on where it walks. True while it gets out of something, whatever it had in mind.
function Ground.heed(self: Mind.Mind, now: number): boolean
	local sense = self.io.danger
	if not sense then
		return false
	end
	local at, size = self.fighter.character.now.frame.Position, radius(self)
	local head: Vector3? = nil
	-- What threatens it if it stands there: its body, and from the warning on its head as well.
	local function feels(there: Vector3): Mind.Danger?
		local body = sense(there, size, SOON)
		local before = head or snout(self)
		head = before
		if before.Magnitude + SWINGS > size + MARGIN then
			local first = sense(there + before, SWINGS, SOON)
			if first and first.due then
				-- both: out on the side that is nearest to the body, and as far as the head needs
				local both = body and body.level >= first.level
				if not both or ((body :: Mind.Danger).trap == first.trap and first.way:Dot((body :: Mind.Danger).way) > 0.7 and first.out > (body :: Mind.Danger).out) then
					return first
				end
			end
		end
		return body
	end
	local here = feels(at)
	local crosses = now < self.crossesUntil
	if fear(self, here) < WORTH or not sees(self, here, now) or (crosses and not (here and here.due)) then
		here = nil
	end
	if here and here.due then
		local action = self.fighter.machine.action
		if not (action and action.kind == "Attack") then
			local runs = self.archetype.runs or 1
			self.move = here.way * runs
			-- too late to walk, or no use
			local pace = Locomotion.params(self.fighter.character.kit.name).walk
			if not action and (here.trap.kind and here.trap.kind.rolled or here.out > pace * runs * math.max(here.due, 0)) then
				rolls(self, here.way)
			end
			return true
		end
	end

	local move = self.move
	if move.Magnitude < 0.05 then
		if here then
			self.move = here.way * 0.5 -- nobody chooses to stand there
		end
		return false
	end
	local function ahead(way: Vector3): number
		local worst = 0
		for _, far in LOOK do
			local there = feels(at + way * far)
			worst = math.max(worst, if sees(self, there, now) and not (crosses and not (there and there.due)) then fear(self, there) else 0)
		end
		return worst
	end
	local way = move.Unit
	local straight = ahead(way)
	if straight < WORTH then
		return false
	end
	-- Round it on the side it has begun with: the side of its circling changes, and it would turn back before every corner.
	if now > self.metAt + FREE then
		self.metSince, self.tried = now, 0
	end
	self.metAt = now
	local nowhere, late = false, now > self.metSince + PATIENCE
	if now >= self.roundAt or self.fighter.machine.action then
		self.roundSince, self.roundFrom = now, at -- it only begins, or does not walk
	elseif now > self.roundSince + TRIES then
		nowhere = (at - self.roundFrom).Magnitude < NOWHERE -- something is in the way there
		self.roundSince, self.roundFrom = now, at
	end
	local keeps = now < self.roundAt or late
	self.roundAt = math.max(self.roundAt, now + ROUND)
	if nowhere or late then
		self.round, self.tried = -self.round, self.tried + 1
		self.metSince, self.roundAt = now, now + PATIENCE
		if self.tried == 2 then
			self.tried, self.crossesUntil = 0, now + CROSSES
		end
	end
	local best, least = nil :: Vector3?, straight
	local function turns(sides: { number })
		for _, degrees in TURNS do
			for _, side in sides do
				local other = Mind.turned(way, -degrees * side) -- side 1 goes to the right, like the circling
				local level = ahead(other)
				if level < least - 1e-3 then
					best, least, self.round = other, level, side
				end
			end
			if least < WORTH then
				break
			end
		end
	end
	if keeps then
		turns({ self.round })
	end
	if not best then
		turns({ self.side, -self.side })
	end
	self.move = if best then best * move.Magnitude elseif here then here.way else Vector3.zero
	return false
end

-- Before it decides where to stand: has the other a trap right at their back (cornered), and is that worth a shove (shoves)?
-- If not, which way round them is it shorter to have it so?
function Ground.corner(self: Mind.Mind, view: Mind.View, now: number)
	local sense = self.io.danger
	if not sense or (self.personality ~= "Tactical" and self.archetype.insight < SHREWD) then
		return
	end
	local there = view.here + view.direction * view.distance
	self.cornered = sense(there + view.direction * BACK, NARROW, SOON) ~= nil
	if now < self.plansAt then
		self.shoves = self.shoves and self.cornered
		return
	end
	self.shoves = self.cornered and self.rng:NextNumber() < SHOVES
	self.plansAt = now + (if self.cornered then SHOVING else PLANS)
	for _, degrees in if self.cornered then {} else { 35, 70, 105, 140 } do
		for _, side in { self.side, -self.side } do
			-- circling to the right brings the line round to the left behind the other
			if sense(there + Mind.turned(view.direction, degrees * side) * BACK, NARROW, SOON) then
				self.side, self.sideAt = side, now + PLANS * 2
				return
			end
		end
	end
end

-- Which way to throw somebody, of those it can still turn to: into a trap, against a wall, or where it looks anyway.
function Ground.hurts(self: Mind.Mind): Vector3
	local at, sense = self.fighter.character.now.frame.Position, self.io.danger
	local best, most = self.heading, 0
	for _, degrees in REACHES do
		local way = Mind.turned(self.heading, degrees)
		local worth = 0
		if sense then
			local there = sense(at + way * FLIES, 1.5, 2)
			worth = if there then 1 + there.level else 0
		end
		if worth == 0 and not self.io.visible(at, at + way * FLIES) then
			worth = 0.5
		end
		if worth > most then
			best, most = way, worth
		end
	end
	return best
end

return Ground
