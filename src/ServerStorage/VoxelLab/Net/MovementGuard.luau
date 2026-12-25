--!strict
-- The client owns its capsule, so its position is a claim. This turns the observed root position into the ground
-- frame used for combat: horizontal travel is limited by a refilling allowance derived from the speed cap, climbing
-- is limited, and shoves ordered by the server widen the allowance for a moment.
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

export type Verdict = { position: Vector3, accepted: boolean, correct: boolean }

type Fields = {
	position: Vector3, at: number, bank: number, shoveStuds: number, shoveUntil: number, strikes: number,
	rejected: number, yaw: number,
	corrected: number, why: string?, -- diagnostics: times the capsule was put back, and the last rejection
}
export type MovementGuard = typeof(setmetatable({} :: Fields, MovementGuard))

function MovementGuard.new(position: Vector3, now: number): MovementGuard
	return setmetatable({
		position = position, at = now, bank = MovementGuard.MARGIN, shoveStuds = 0, shoveUntil = 0, strikes = 0,
		rejected = 0, yaw = 0, corrected = 0, why = nil,
	} :: Fields, MovementGuard)
end

-- The server moved the capsule itself (spawn, teleport).
function MovementGuard.reset(self: MovementGuard, position: Vector3, now: number)
	self.position, self.at, self.bank, self.strikes = position, now, MovementGuard.MARGIN, 0
	self.shoveStuds, self.shoveUntil = 0, 0
end

-- The server ordered the client to be pushed at this speed (studs/s).
function MovementGuard.shove(self: MovementGuard, speed: number, now: number)
	if now > self.shoveUntil then
		self.shoveStuds = 0
	end
	self.shoveStuds += math.abs(speed) * MovementGuard.SHOVE_TIME
	self.shoveUntil = now + MovementGuard.SHOVE_TIME
end

local function finite(v: number): boolean
	return v == v and math.abs(v) <= MovementGuard.LIMIT
end

function MovementGuard.check(self: MovementGuard, observed: Vector3, now: number, speedCap: number): Verdict
	local dt = math.max(0, now - self.at)
	self.at = now
	local rate = math.max(0, speedCap) * MovementGuard.SLACK
	-- The ceiling follows the cap; a lower cap (a lost leg) also shrinks what was saved up.
	self.bank = math.min(self.bank + rate * dt, rate * MovementGuard.WINDOW + MovementGuard.MARGIN)
	if now > self.shoveUntil then
		self.shoveStuds = 0
	end
	local ok = finite(observed.X) and finite(observed.Y) and finite(observed.Z)
	local distance = 0
	if ok then
		local dx, dz = observed.X - self.position.X, observed.Z - self.position.Z
		distance = math.sqrt(dx * dx + dz * dz)
		ok = distance <= self.bank + self.shoveStuds
			and observed.Y - self.position.Y <= MovementGuard.RISE_SPEED * dt + MovementGuard.RISE_MARGIN
	end
	if not ok then
		self.strikes += 1
		self.rejected += 1
		self.why = string.format("moved %.1f, allowed %.1f, rose %.1f, cap %.0f, after %.0f ms", distance,
			self.bank + self.shoveStuds, if ok == false and finite(observed.Y) then observed.Y - self.position.Y else 0, speedCap, dt * 1000)
		self.corrected += if self.strikes >= MovementGuard.STRIKES then 1 else 0
		return { position = self.position, accepted = false, correct = self.strikes >= MovementGuard.STRIKES }
	end
	local fromShove = math.min(self.shoveStuds, distance)
	self.shoveStuds -= fromShove
	self.bank = math.max(0, self.bank - (distance - fromShove))
	self.strikes = 0
	self.position = observed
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

-- groundAt returns the height of the floor under a point, or nil.
function MovementGuard.step(self: MovementGuard, root: BasePart, now: number, speedCap: number, groundAt: ((Vector3) -> number?)?): CFrame
	local cf = root.CFrame
	local verdict = self:check(cf.Position, now, speedCap)
	if verdict.correct then
		root.CFrame = cf - cf.Position + verdict.position
		root.AssemblyLinearVelocity = Vector3.zero
		self.strikes = 0
	end
	local ground = if groundAt then groundAt(verdict.position) else nil
	return self:frame(verdict.position, cf.LookVector, ground)
end

return MovementGuard
