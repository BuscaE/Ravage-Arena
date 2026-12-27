--!strict
-- Attack lifecycle: Startup -> Active -> Recovery -> Idle, plus the scripted weapon path.
-- The path is sampled on a fixed clock, so the swept poses are identical at any frame rate.

local Config = require(script.Parent.Config)
local Weapons = require(script.Parent.Weapons)

export type Phase = "Startup" | "Active" | "Recovery" | "Idle"
export type Swing = {
	roll: number, -- radians: 0 = horizontal plane, pi/2 = vertical
	height: number, -- pivot height above the attack frame, studs
	lateral: number?, -- pivot offset to the attacker's right, studs
	startAngle: number,
	endAngle: number,
}
-- time is the attack time at `from`.
export type Segment = { from: CFrame, to: CFrame, dt: number, alpha0: number, alpha1: number, time: number }

local Attack = {}
Attack.__index = Attack

-- Timing, reach and blade of the scripted lab swings. Held weapons take theirs from Weapons.
Attack.STARTUP = 0.25
Attack.ACTIVE = 0.15
Attack.RECOVERY = 0.35
Attack.ARM = 0.5 -- pivot to grip, studs
Attack.BLADE = Weapons.all.Sword.boxes[1]

local A = math.rad(75)
Attack.SWINGS = {
	Waist = { roll = 0, height = 2.55, startAngle = -A, endAngle = A },
	Neck = { roll = 0, height = 4.05, startAngle = -A, endAngle = A },
	Vertical = { roll = math.pi / 2, height = 2.7, lateral = 0.2, startAngle = -A, endAngle = A },
	Diagonal = { roll = math.pi / 4, height = 2.7, startAngle = -A, endAngle = A },
	Arm = { roll = math.pi / 2, height = 2.7, lateral = 0.9, startAngle = -A, endAngle = A },
	Legs = { roll = 0, height = 0.95, startAngle = -A, endAngle = A },
	Miss = { roll = 0, height = 6.5, startAngle = -A, endAngle = A },
} :: { [string]: Swing }

type Fields = {
	id: number, swing: Swing, frame: CFrame, elapsed: number, tick: number,
	startup: number, active: number, recovery: number,
	boxes: { Weapons.Box }, profile: Weapons.DamageProfile,
	-- Set for a sword held by an articulated character: grip pose at a fraction of the current step.
	gripAt: ((alpha: number) -> CFrame)?,
	owner: any, -- the attacker's structure, which its own sword never hits
	past: { [any]: boolean }?, -- bodies it goes through without touching them, as long as they stand
	rewind: number?, -- seconds into the past at which targets are posed (latency compensation)
	visible: ((point: Vector3) -> boolean)?, -- false: something solid is between the attacker and that contact
	stoppedAt: number?, -- attack time at which a clash, block or wall ended the swing
	stepStart: number, stepDt: number, -- attack time at the start of the last advance, and its length
	weapon: string?, -- what it is made with
	ultimate: Weapons.Ultimate?, quake: Weapons.Quake?, -- of its move; ultimate also of the weapon, while that is grown
	light: boolean?, firm: number?, -- as its move is
	live: boolean?, -- its active window has begun
	giant: boolean?, -- made with a grown weapon: it is not swept against voxels
	spares: boolean?, -- goes through loose pieces without touching them
	grab: Weapons.Grab?, throws: Weapons.Throws?, -- of its move: such a hand harms nobody
	rush: Weapons.Rush?,
	danger: string?, -- no hand behind it: the kind of danger of the arena that this is (Harm)
	most: number?, met: { [any]: boolean }?, -- how many bodies it may harm, and those it has
	touchedAt: { [any]: number }, -- when it first touched each body, on the clock of whoever runs it
	told: { [number]: { [string]: boolean } }, -- kinds of impact already told, by body
}
export type Attack = typeof(setmetatable({} :: Fields, Attack))

function Attack.new(id: number, swing: Swing, frame: CFrame): Attack
	return setmetatable({
		id = id, swing = swing, frame = frame, elapsed = 0, tick = 0,
		startup = Attack.STARTUP, active = Attack.ACTIVE, recovery = Attack.RECOVERY,
		boxes = { Attack.BLADE }, profile = Weapons.SCRIPTED, stepStart = 0, stepDt = 0, touchedAt = {}, told = {},
	} :: Fields, Attack)
end

export type Held = {
	id: number,
	move: Weapons.Move,
	boxes: { Weapons.Box },
	gripAt: (alpha: number) -> CFrame,
	owner: any,
	startup: number?, -- shorter when chained
	elapsed: number?, -- latency advance
	rewind: number?,
	visible: ((point: Vector3) -> boolean)?,
	weapon: string?,
}

-- A swing of a held weapon (or a kick): the path comes from the posed body, the timing from the move.
function Attack.held(spec: Held): Attack
	local startup = spec.startup or spec.move.startup
	local elapsed = spec.elapsed or 0
	assert(elapsed < startup, "a swing cannot start inside its active window")
	local self = Attack.new(spec.id, Attack.SWINGS.Waist, CFrame.identity)
	self.startup, self.active, self.recovery = startup, spec.move.active, spec.move.recovery
	self.boxes, self.profile = spec.boxes, spec.move.profile
	self.gripAt, self.owner, self.rewind, self.visible = spec.gripAt, spec.owner, spec.rewind, spec.visible
	self.elapsed, self.weapon, self.ultimate, self.quake = elapsed, spec.weapon, spec.move.ultimate, spec.move.quake
	self.grab, self.throws, self.rush, self.light, self.firm = spec.move.grab, spec.move.throws, spec.move.rush, spec.move.light, spec.move.firm
	return self
end

-- Grip pose at progress u (0..1) through the active window.
function Attack.pose(self: Attack, u: number): CFrame
	local s = self.swing
	return self.frame
		* CFrame.new(s.lateral or 0, s.height, 0)
		* CFrame.Angles(0, 0, s.roll)
		* CFrame.Angles(0, s.startAngle + (s.endAngle - s.startAngle) * u, 0)
		* CFrame.new(0, 0, -Attack.ARM)
end

function Attack.phase(self: Attack): Phase
	local t = self.elapsed
	if self.stoppedAt then
		return if t < self.stoppedAt + self.recovery then "Recovery" else "Idle"
	elseif t < self.startup then
		return "Startup"
	elseif t < self.startup + self.active then
		return "Active"
	elseif t < self.startup + self.active + self.recovery then
		return "Recovery"
	end
	return "Idle"
end

function Attack.progress(self: Attack): number
	return math.clamp(((self.stoppedAt or self.elapsed) - self.startup) / self.active, 0, 1)
end

-- Advances time. Returns the weapon path segments whose collision must be evaluated this step (none outside
-- the active window), and whether the active window finished during this step.
-- alpha0/alpha1 locate each segment inside dt (0 = step start, 1 = step end) for sampling moving poses. alpha0 can
-- be slightly negative when a tick straddles the previous step; clamping it would leave a gap in the swept path.
function Attack.advance(self: Attack, dt: number): ({ Segment }, boolean)
	local before = self.elapsed
	self.elapsed += dt
	self.stepStart, self.stepDt = before, dt
	local h = 1 / Config.SweepTickRate
	local active, startup = self.active, self.startup
	local ticks = math.ceil(active / h - 1e-6)
	if self.tick >= ticks or self.stoppedAt then
		return {}, false
	end
	local activeTime = self.elapsed - startup
	local target = math.clamp(math.floor(activeTime / h + 1e-6), 0, ticks)
	if activeTime >= active then
		target = ticks
	end
	-- Derived from ticks, not time: rounding can consume the last tick while activeTime is still just short of
	-- the window, and the window must still report that it finished.
	local done = target == ticks
	local segments: { Segment } = {}
	local gripAt = self.gripAt
	local last: Segment? = nil -- each segment starts exactly where the one before it ended
	while self.tick < target do
		local t0 = self.tick * h
		local t1 = math.min(t0 + h, active)
		local alpha0 = if last then last.alpha1 else (t0 + startup - before) / dt
		local alpha1 = (t1 + startup - before) / dt
		local segment: Segment = {
			from = if last then last.to elseif gripAt then gripAt(alpha0) else self:pose(t0 / active),
			to = if gripAt then gripAt(alpha1) else self:pose(t1 / active),
			dt = t1 - t0,
			alpha0 = alpha0,
			alpha1 = alpha1,
			time = t0 + startup,
		}
		table.insert(segments, segment)
		last = segment
		self.tick += 1
	end
	return segments, done
end

-- Ends the swing at fraction `alpha` of the step just advanced and returns that step's path up to there. Nothing
-- after it is ever swept. Contacts already recorded stand.
function Attack.stop(self: Attack, alpha: number, segments: { Segment }): { Segment }
	local at = self.stepStart + alpha * self.stepDt
	self.stoppedAt = at
	local out: { Segment } = {}
	for _, s in segments do
		if s.time + 1e-9 >= at then
			break
		elseif s.time + s.dt <= at then
			table.insert(out, s)
		else
			local dt = at - s.time
			local gripAt = self.gripAt
			table.insert(out, {
				from = s.from, dt = dt, alpha0 = s.alpha0, alpha1 = alpha, time = s.time,
				to = if gripAt then gripAt(alpha) else self:pose((at - self.startup) / self.active),
			})
		end
	end
	return out
end

return Attack
