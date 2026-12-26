--!strict
-- With nobody to fight: it waits, looks round in slow sweeps and now and then strolls to another spot near its post. It
-- knows nothing of where anybody is beyond what it last sensed.

local Mind = require(script.Parent.Mind)
local Perception = require(script.Parent.Perception)

local Watch = {}

local FLAT = Mind.FLAT
local FIRST_WAIT = { 3.2, 4.2 }
local WAIT = { 1.5, 2.8 }
local SWEEP = { 1.9, 2.5 } -- rad turned at a time, always the same way round, so that nothing stays behind it
local SWEEP_TIME = 1.6 -- rad/s it reckons with
local ROAM = 6 -- studs from its post
local STROLL = 0.3

-- Gone from sight: go and look where it was, never swing at the memory.
function Watch.search(self: Mind.Mind, seen: Perception.Seen)
	local to = (seen.position - self.fighter.character.now.frame.Position) * FLAT
	self.state = "Alert"
	self.face = if to.Magnitude > 0.5 then to.Unit else Vector3.new(self.heading.Z, 0, -self.heading.X)
	self.move = if to.Magnitude > 2 then to.Unit * self.temper.walk else Vector3.zero
end

function Watch.idle(self: Mind.Mind, now: number)
	local rng = self.rng
	local here = self.fighter.character.now.frame.Position
	self.state = "Idle"
	if not self.idle then
		self.idle, self.spot, self.looks = true, nil, 0
		self.waitUntil = now + Mind.draw(rng, FIRST_WAIT)
		self.move = Vector3.zero
		local last = self.lastAt
		local to = if last then (last - here) * FLAT else Vector3.zero
		self.face = if to.Magnitude > 0.5 then to.Unit else self.heading
		return
	end
	local spot = self.spot
	if spot then
		local to = (spot - here) * FLAT
		if to.Magnitude > 1 and now < self.waitUntil then
			self.face, self.move, self.goal = to.Unit, to.Unit * STROLL, spot
			return
		end
		self.spot, self.waitUntil = nil, now + Mind.draw(rng, WAIT)
	end
	self.move = Vector3.zero
	if now < self.waitUntil then
		return
	end
	self.looks += 1
	if self.looks % 3 == 0 then
		local angle = rng:NextNumber(0, 2 * math.pi)
		self.spot = self.post + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(2, ROAM)
		self.waitUntil = now + 4 -- gives up on a spot it cannot get to
	else
		local angle = Mind.draw(rng, SWEEP)
		local h = self.heading
		self.face = Vector3.new(h.X * math.cos(angle) - h.Z * math.sin(angle), 0, h.X * math.sin(angle) + h.Z * math.cos(angle))
		self.waitUntil = now + angle / SWEEP_TIME + Mind.draw(rng, WAIT)
	end
end

return Watch
