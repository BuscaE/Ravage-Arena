--!strict
-- The client owns its capsule, so its position is a claim. This turns the observed root position into the ground
-- frame used for combat: horizontal travel is limited by a refilling allowance derived from the speed cap, climbing
-- is limited, and shoves ordered by the server widen the allowance for a moment.
--
-- On one leg a body travels only in the air. Travel seen while the capsule stands on the ground comes out of a second,
-- crawling allowance, so gliding does not pay. A stalled connection hides whole hops: while nothing moves at all that
-- allowance grows at the pace of hopping, which is all that standing still and jumping ahead can gain. Nobody flies: staying up above the last place stood on is put back.
--
-- A roll or a dash is faster than walking. When the server starts one it grants the studs it is worth, once: while it
-- lasts they replace the walking allowance instead of adding to it, so a client that rolls without leave, twice at once or
-- too far gets no further than one that walks.
--
-- While the server itself hangs, everybody walks on, and it sees all of that at once. The allowance has a ceiling, so what the
-- hang was worth beyond it is kept for this one time: only as much as really spilt over, only for a hang the server has
-- measured (hung), and gone after a moment. Nobody gets further than walking all along would have taken them.
--
-- check() is pure (numbers in, verdict out). step() is the engine adapter.

local MovementGuard = {}
MovementGuard.__index = MovementGuard

MovementGuard.SLACK = 1.2 -- multiple of the speed cap that is tolerated
MovementGuard.WINDOW = 0.5 -- seconds of travel that may arrive at once (a lag burst)
MovementGuard.MARGIN = 2 -- studs
MovementGuard.RISE_SPEED = 30 -- studs/s upward
MovementGuard.RISE_MARGIN = 2
MovementGuard.SHOVE_TIME = 0.6
MovementGuard.STRIKES = 3 -- consecutive rejections before the root is put back
MovementGuard.LIMIT = 10000 -- studs from the origin
MovementGuard.ROOT_HEIGHT = 3 -- root centre above the ground
MovementGuard.CRAWL = 1.5 -- studs/s a one-legged body may travel without leaving the ground
-- Studs; a whole hop (3.1) can arrive between two samples in a lag burst, and another before the allowance is full again. With
-- 4, one in twenty honest runs of 30 s on a line that stalls for 0.45 s was put back; with 4.5 none of 450.
MovementGuard.CRAWL_MARGIN = 4.5
MovementGuard.HOP_PACE = 5.4 -- studs/s of hopping along, time on the ground included
MovementGuard.STALL = 0.1 -- seconds without any movement from which on the connection may be stalled
MovementGuard.AIRBORNE = 0.12 -- studs above the ground from which the foot counts as off it
MovementGuard.AIR_TIME = 0.8 -- seconds after which something that does not fall is no longer a hop
MovementGuard.CLIMB = 3 -- studs above the last footing that staying up is allowed
MovementGuard.HOP_GRACE = 12 -- studs/s of shove allowance when a leg is lost: the client learns of it late

MovementGuard.HANG = 1.5 -- seconds of a hang of the server that count at most
MovementGuard.HANG_LATE = 0.25 -- seconds after it in which what it hid may still arrive

MovementGuard.RIDE_LATE = 0.35 -- seconds after a roll in which the last of it may still arrive
MovementGuard.RIDE_MARGIN = 2 -- studs beyond it: steps walked before and after that arrive among those of the roll

export type Verdict = { position: Vector3, accepted: boolean, correct: boolean }

type Fields = {
	position: Vector3, at: number, bank: number, shoveStuds: number, shoveUntil: number, strikes: number,
	rejected: number, yaw: number,
	corrected: number, why: string?, -- diagnostics: times the capsule was put back, and the last rejection
	footing: number, -- root height at which it last stood
	airtime: number, -- seconds off the ground
	grounded: boolean, -- at the last accepted sample
	crawl: number, -- what is left of the crawling allowance
	still: number, -- seconds since the capsule last moved
	hopping: boolean?,
	ride: { id: number, studs: number, spare: number, from: number, ends: number }?, -- a roll or dash the server has started
	spilt: number, -- studs that did not fit under the ceiling at the last sample
	hang: { seconds: number, ends: number, studs: number?, crawl: number, rode: boolean }?, -- the server's last hang; studs: what is left of it
	rode: number?, -- the last roll or dash that was granted
	holds: ((at: Vector3) -> boolean)?, -- whether a player may be there at all (open gateways); nil: everywhere
}
export type MovementGuard = typeof(setmetatable({} :: Fields, MovementGuard))

function MovementGuard.new(position: Vector3, now: number): MovementGuard
	return setmetatable({
		position = position, at = now, bank = MovementGuard.MARGIN, shoveStuds = 0, shoveUntil = 0, strikes = 0,
		rejected = 0, yaw = 0, corrected = 0, why = nil,
		footing = position.Y, airtime = 0, grounded = true, crawl = MovementGuard.CRAWL_MARGIN, still = 0, hopping = nil,
		ride = nil, rode = nil, spilt = 0, hang = nil, holds = nil,
	} :: Fields, MovementGuard)
end

local function finite(v: number): boolean
	return v == v and math.abs(v) <= MovementGuard.LIMIT
end

-- The server moved the capsule itself (spawn, teleport).
function MovementGuard.reset(self: MovementGuard, position: Vector3, now: number)
	self.position, self.at, self.bank, self.strikes = position, now, MovementGuard.MARGIN, 0
	self.shoveStuds, self.shoveUntil = 0, 0
	self.footing, self.airtime, self.grounded, self.crawl = position.Y, 0, true, MovementGuard.CRAWL_MARGIN
	self.still, self.ride, self.rode, self.spilt, self.hang = 0, nil, nil, 0, nil
end

-- Takes the capsule for where it is, whatever way it came: it goes after a body that something else moves.
function MovementGuard.trust(self: MovementGuard, position: Vector3, now: number)
	if finite(position.X) and finite(position.Y) and finite(position.Z) then
		self:reset(position, now)
	end
end

-- The server ordered the client to be pushed at this speed (studs/s).
function MovementGuard.shove(self: MovementGuard, speed: number, now: number)
	if now > self.shoveUntil then
		self.shoveStuds = 0
	end
	self.shoveStuds += math.abs(speed) * MovementGuard.SHOVE_TIME
	self.shoveUntil = now + MovementGuard.SHOVE_TIME
end

-- The server has started an action (by id) that carries the body this many studs within `seconds`. Told once or at every
-- step, it counts once; a new one takes the place of what was left of the last.
function MovementGuard.grant(self: MovementGuard, id: number, studs: number, seconds: number, now: number)
	if self.rode ~= id then
		self.rode = id
		self.ride = { id = id, studs = studs, spare = MovementGuard.RIDE_MARGIN, from = now, ends = now + seconds }
	end
end

-- The server has just stood still for so long, by its own clock. Told before the next sample; a second hang takes the place of the first.
function MovementGuard.hung(self: MovementGuard, seconds: number, now: number)
	if seconds > MovementGuard.STALL then
		-- one shorter than the window fits under the ceiling
		local studs = if seconds > MovementGuard.WINDOW then nil else 0
		self.hang = { seconds = math.min(seconds, MovementGuard.HANG), ends = now + MovementGuard.HANG_LATE, studs = studs, crawl = 0, rode = false }
	end
end

-- motion: whether the body is down to one leg, and how high its foot is above the ground (math.huge over a void).
-- Without it only speed and climbing are checked.
function MovementGuard.check(self: MovementGuard, observed: Vector3, now: number, speedCap: number, motion: { hop: boolean, air: number }?): Verdict
	local dt = math.max(0, now - self.at)
	self.at = now
	local hop = motion ~= nil and motion.hop
	if hop and self.hopping == false then
		self:shove(MovementGuard.HOP_GRACE, now)
	end
	self.hopping = hop
	local beyond = false
	local rate = math.max(0, speedCap) * MovementGuard.SLACK
	local ride = self.ride
	if ride and now > ride.ends + MovementGuard.RIDE_LATE then
		ride, self.ride = nil, nil
	end
	local riding = ride ~= nil and now <= ride.ends
	-- The ceiling follows the cap; a lower cap (a lost leg) also shrinks what was saved up. Nobody walks in a roll.
	local hang = self.hang
	if hang and now > hang.ends then
		hang, self.hang = nil, nil
	end
	-- a hang that the roll was waiting for lay before it
	local afoot = if not riding then dt elseif ride and hang then math.clamp(ride.from - (now - dt), 0, dt) else 0
	local filled, ceiling = self.bank + rate * afoot, rate * MovementGuard.WINDOW + MovementGuard.MARGIN
	self.bank = math.min(filled, ceiling)
	local fresh = hang ~= nil and hang.studs == nil
	if hang and fresh then
		-- the hang may have come within a step, and its time was counted before anything of it was seen
		hang.studs = math.min(self.spilt + filled - self.bank, rate * (hang.seconds - MovementGuard.WINDOW))
	end
	self.spilt = filled - self.bank
	local open = if hang then hang.studs :: number else 0
	if hang and ride and not hang.rode then
		hang.rode = true
		ride.spare += rate * hang.seconds -- the roll was over there before it began here; the bank still has to cover it
	end
	local moving = (observed - self.position).Magnitude >= 0.01
	if ride and moving and self.still > MovementGuard.STALL then
		ride.spare += rate * self.still -- walked while nothing arrived; the bank still has to cover it
	end
	self.still = if moving then 0 else self.still + dt
	local pace = if self.still > MovementGuard.STALL then MovementGuard.HOP_PACE else MovementGuard.CRAWL
	local crept = math.min(self.crawl + pace * dt, MovementGuard.CRAWL_MARGIN)
	if hang and fresh then -- whole hops are hidden in it
		hang.crawl = math.max(0, MovementGuard.HOP_PACE * hang.seconds - (crept - self.crawl))
	end
	self.crawl = crept
	if now > self.shoveUntil then
		self.shoveStuds = 0
	end
	local ok = finite(observed.X) and finite(observed.Y) and finite(observed.Z)
	local granted = if ride then ride.studs else 0
	local spare = if ride and riding then math.min(self.bank + open, ride.spare) else self.bank + open
	local distance, rose = 0, 0
	local grounded, airtime = true, 0
	local flying = false
	if ok then
		local dx, dz = observed.X - self.position.X, observed.Z - self.position.Z
		distance = math.sqrt(dx * dx + dz * dz)
		rose = observed.Y - self.position.Y
		if motion then
			grounded = motion.air <= MovementGuard.AIRBORNE
			airtime = if grounded then 0 elseif fresh then self.airtime else self.airtime + dt -- nobody saw it all that time
			flying = airtime > MovementGuard.AIR_TIME and rose > -0.05 and observed.Y > self.footing + MovementGuard.CLIMB
		end
		ok = distance <= granted + spare + self.shoveStuds and not flying
			and rose <= MovementGuard.RISE_SPEED * dt + MovementGuard.RISE_MARGIN
		-- whoever is outside already, however they came there, may walk in again
		beyond = ok and self.holds ~= nil and not self.holds(observed) and self.holds(self.position)
		ok = ok and not beyond
	end
	-- A foot that was down at both ends of this stretch, or that has been "up" for too long, did not hop it.
	local dragged = ok and hop and ((grounded and self.grounded) or (airtime > MovementGuard.AIR_TIME and rose > -0.05))
	local crawl = self.crawl + (if hang then hang.crawl else 0)
	if dragged and distance > crawl + self.shoveStuds then
		ok = false
	end
	if not ok then
		self.strikes += 1
		self.rejected += 1
		self.why = string.format("moved %.1f, allowed %.1f, rose %.1f, cap %.0f, after %.0f ms%s", distance,
			(if dragged then crawl else granted + spare) + self.shoveStuds, rose, speedCap, dt * 1000,
			if beyond then ", beyond the fence" elseif flying then ", flying" elseif dragged then ", on the ground on one leg" elseif riding then ", rolling" else "")
		self.corrected += if self.strikes >= MovementGuard.STRIKES then 1 else 0
		return { position = self.position, accepted = false, correct = self.strikes >= MovementGuard.STRIKES }
	end
	local fromShove = math.min(self.shoveStuds, distance)
	self.shoveStuds -= fromShove
	local walked = math.max(0, distance - fromShove - granted)
	if ride then
		ride.studs -= math.min(granted, distance - fromShove)
		ride.spare -= if riding then walked else 0
	end
	if hang then
		hang.studs = math.max(0, open - walked) -- first, for it is soon gone
	end
	self.bank = math.max(0, self.bank - math.max(0, walked - open))
	if dragged then
		local slid = distance - fromShove
		if hang then
			local covered = math.min(slid, hang.crawl)
			hang.crawl -= covered
			slid -= covered
		end
		self.crawl = math.max(0, self.crawl - slid)
	end
	self.strikes = 0
	self.position = observed
	self.airtime, self.grounded = airtime, grounded
	if grounded then
		self.footing = observed.Y
	end
	return { position = observed, accepted = true, correct = false }
end

-- Upright frame at ground height, facing the way look points. A vertical look keeps the previous facing.
function MovementGuard.frame(self: MovementGuard, position: Vector3, look: Vector3, groundY: number?): CFrame
	if look.X == look.X and look.Z == look.Z and look.X * look.X + look.Z * look.Z > 1e-6 then
		self.yaw = math.atan2(-look.X, -look.Z)
	end
	local standing = position.Y - MovementGuard.ROOT_HEIGHT
	-- Ground far below means the capsule is falling; the body falls with it.
	local y = if groundY and standing - groundY < 1.5 then groundY else standing
	return CFrame.new(position.X, y, position.Z) * CFrame.Angles(0, self.yaw, 0)
end

-- How high the body's feet are above the ground frame under them: a capsule that hops or crouches to take off shows it.
-- Uneven ground must not read as a hop, so a body on two legs only counts as off the ground when it clearly is.
function MovementGuard.lift(position: Vector3, frame: CFrame, hop: boolean): number
	local air = position.Y - MovementGuard.ROOT_HEIGHT - frame.Position.Y
	if math.abs(air) < (if hop then 0.06 else 0.5) then
		return 0
	end
	return math.clamp(air, -0.3, 1.5)
end

-- groundAt returns the height of the floor under a point, or nil. Returns the ground frame and the height above it.
function MovementGuard.step(self: MovementGuard, root: BasePart, now: number, speedCap: number, groundAt: ((Vector3) -> number?)?, hop: boolean?): (CFrame, number)
	local cf = root.CFrame
	local motion = nil :: { hop: boolean, air: number }?
	if groundAt then
		local under = groundAt(cf.Position)
		motion = { hop = hop == true, air = if under then cf.Position.Y - MovementGuard.ROOT_HEIGHT - under else math.huge }
	end
	local verdict = self:check(cf.Position, now, speedCap, motion)
	if verdict.correct then
		root.CFrame = cf - cf.Position + verdict.position
		root.AssemblyLinearVelocity = Vector3.zero
		self.strikes = 0
	end
	local ground = if groundAt then groundAt(verdict.position) else nil
	local frame = self:frame(verdict.position, cf.LookVector, ground)
	return frame, MovementGuard.lift(verdict.position, frame, hop == true)
end

return MovementGuard
