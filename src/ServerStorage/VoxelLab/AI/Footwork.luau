--!strict
-- Where to stand and how to get there: the distance it wants, circling, giving ground, room for an ally's swing.

local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local Mind = require(script.Parent.Mind)

local Footwork = {}

Footwork.WAITING = 2.5 -- studs beyond its own reach at which it waits for its turn

local FLAT = Mind.FLAT
local BEHIND = 0.15 -- rad off its front from which it does not keep up with somebody
local STAYS, WHEELS = 1, 1 -- seconds that may go on before it begins to wheel round, and until it does so as fast as it can
local FOLLOWS = 0.35 -- share of its turnRate during a blow
local CALM_TURN = 1.6 -- rad/s, with nobody about
local RUSHED = 6 -- studs/s towards it
local USED = 4 -- studs beyond its reach from which its pause can still be used
local STALK = 5 -- studs beyond its reach up to which it does not run
local TROT = 1.2 -- how much rather it looks where it runs than at them, when it runs round them
local WALKING, HURRIED = 0.6, 0.8 -- shares of its speed; the second when others wait for their turn

-- The gap it wants to the target now.
function Footwork.wanted(self: Mind.Mind, view: Mind.View, turn: boolean, now: number): number
	local temper, rng = self.temper, self.rng
	local weapon, intent = view.weapon, self.intent
	local range = if weapon then view.reach else view.kickReach
	local wanted = range + temper.preferred
	if not weapon then
		wanted = view.kickReach - 0.3
	end
	local keep = if weapon then self.archetype.keep else nil
	if keep and view.distance < keep and now >= self.punishUntil then
		wanted = range -- somebody has got past the point: it makes room first
	elseif turn and self.shoves then
		wanted = view.kickReach - 0.4
	elseif turn and intent then
		wanted = (intent.near + intent.far) / 2 + 0.2 + self.sloppy
	elseif turn then
		wanted = range + self.sloppy - (if weapon then math.max(0.9, -temper.preferred) else 0.3)
	end
	if not turn and weapon then
		if now >= self.probeAt then
			self.probeAt = now + rng:NextNumber(1.5, 3.5)
			if rng:NextNumber() < temper.probe then
				self.probeUntil = now + 0.4
			end
		end
		if now < self.probeUntil then
			wanted = range - 0.1
		end
	end
	if not turn and weapon and self.io.crowded(view.target) then
		wanted = math.max(wanted, range + (if now < self.probeUntil then Footwork.WAITING * 0.4 else Footwork.WAITING)) -- steps up and back, out of reach
	end
	if view.hopping and not turn then
		wanted += 1.2 -- on one leg it waits further off, but still has to step in to strike
	end
	return wanted
end

function Footwork.place(self: Mind.Mind, view: Mind.View, wanted: number, turn: boolean, punishing: boolean, now: number)
	local temper = self.temper
	local direction = view.direction
	-- the pause after a blow is there to be used: with nobody near enough for that it walks on
	if now < self.stillUntil and view.distance < view.reach + USED then
		self.state, self.move = "Recover", Vector3.zero
		return
	end
	local crowded = not turn and self.io.crowded(view.target)
	local behind = crowded and view.seen.look:Dot(-direction) < 0.2
	local away, near = 1, 0
	if crowded then
		away, near = self.io.spread(view.target)
	end
	if behind then
		-- come round to where it can be seen
		self.side = if view.seen.look:Dot(Vector3.new(-direction.Z, 0, direction.X)) >= 0 then 1 else -1
	elseif near > 0 then
		self.side = away
	elseif now >= self.sideAt then
		self.sideAt = now + self.rng:NextNumber(1.2, 3.5)
		self.side = -self.side
	end
	local off = view.distance - wanted
	-- whoever comes running is let come: two bodies running at each other leave no time for anything
	if off > 0 and -view.seen.velocity:Dot(direction) > RUSHED and view.distance < view.reach + 6 then
		off = 0
	end
	-- it stalks up to somebody, goes in at a walk, and breaks into a run only if that is its way
	local runs = self.archetype.runs or 1
	local pace = if self.archetype.relentless or view.distance > view.reach + STALK or (turn and self.charging) then temper.walk
		elseif turn then math.min(temper.walk, if self.io.crowded(view.target) then HURRIED else WALKING)
		else temper.walk * 0.6
	local radial = direction * (if off > 0 then math.min(off / 1.2, if off > 2 then runs else 1) * pace else math.max(off / 1.2, -temper.yield) * temper.walk)
	local strafe = Vector3.new(-direction.Z, 0, direction.X) * self.side * math.max(temper.circle, if near > 0 then 0.35 + near else 0) * math.clamp(1.6 - math.abs(off) / 1.5, if near > 0 then 0.4 else 0, 1)
	local flank = self.archetype.flank
	if flank and turn and off > 0.5 then
		strafe = Vector3.new(-direction.Z, 0, direction.X) * self.side * flank * (if self.charging or punishing then 1 else WALKING) -- in on a curve
	end
	if self.cornered and near == 0 then
		strafe = Vector3.zero -- it has them where it wants them
	end
	if now < self.retreatUntil then
		self.state, self.move = "Retreat", -direction * 0.8 * runs + strafe
	else
		self.state = if punishing and turn then "Punish" elseif off > 1 then "Approach" else "Circle"
		self.move = if punishing and turn then direction * math.clamp(off, if self.archetype.relentless then 0 else -0.7, 1) else radial + strafe
	end
	if runs > 1 and not turn then
		if now < self.retreatUntil or off < -1.5 then
			self.move = (strafe * 0.7 - direction).Unit * runs -- away in a curve
			self.face = self.move
		elseif math.abs(off) < 3 and strafe.Magnitude > 0.1 then
			self.move = radial + strafe * (1 + runs) / 2
			self.face = (strafe.Unit * TROT + direction).Unit -- goes round them as a beast does, not sideways
		end
	end
	-- stands clear of an ally's swing
	for _, ally in self.io.allies() do
		local theirs = ally ~= self.fighter and ally.status.alive and ally.machine.action
		if theirs and theirs.kind == "Attack" then
			local from = (view.here - ally.character.now.frame.Position) * FLAT
			if from.Magnitude < view.reach + 1.5 and from.Magnitude > 1e-3 then
				self.move = from.Unit
			end
		end
	end
	if not view.weapon then
		self.state = "Disarmed"
	end
end

-- Every step: turns toward the wished facing no faster than the body can. Returns what the legs are told.
function Footwork.steer(self: Mind.Mind, dt: number): (Vector3, Vector3)
	local face = self.face
	if face and face.Magnitude > 1e-3 then
		local from = math.atan2(self.heading.X, self.heading.Z)
		local to = math.atan2(face.X, face.Z)
		local difference = (to - from + math.pi) % (2 * math.pi) - math.pi
		local action = self.fighter.machine.action
		local rate = if self.idle then math.min(self.archetype.turnRate, CALM_TURN) else self.archetype.turnRate
		local stiff, wheels = self.archetype.stiff or 1, self.archetype.wheels
		if wheels then
			-- to walk round it has to be worth something, and must not be the end of it
			self.behind = if math.abs(difference) > BEHIND and not self.idle then math.min(self.behind + dt, STAYS + WHEELS) else math.max(self.behind - dt, 0)
			rate *= 1 + (wheels - 1) * math.clamp((self.behind - STAYS) / WHEELS, 0, 1)
		end
		if action and action.kind == "Attack" then
			-- a committed blow barely follows, and one that is over even less if it leaves the body stiff
			local move = Weapons.get(action.weapon).moves[action.move]
			local struck = self.fighter.character.now.actionT >= action.startup + (if move then move.active else 0)
			rate *= if struck then math.min(FOLLOWS, stiff) else FOLLOWS
		elseif not action and self.state == "Recover" then
			rate *= stiff
		end
		local yaw = from + math.clamp(difference, -rate * dt, rate * dt)
		self.heading = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
	end
	local move, most = self.move, self.archetype.runs or 1
	if move.Magnitude > most then
		move = move.Unit * most
	end
	return move, self.heading
end

return Footwork
