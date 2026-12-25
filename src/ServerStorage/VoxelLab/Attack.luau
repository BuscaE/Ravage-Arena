--!strict
-- Attack lifecycle: Startup -> Active -> Recovery -> Idle, plus the scripted weapon path.
-- The path is sampled on a fixed clock, so the swept poses are identical at any frame rate.

local Config = require(script.Parent.Config)

export type Phase = "Startup" | "Active" | "Recovery" | "Idle"
export type Swing = {
	roll: number, -- radians: 0 = horizontal plane, pi/2 = vertical
	height: number, -- pivot height above the attack frame, studs
	lateral: number?, -- pivot offset to the attacker's right, studs
	startAngle: number,
	endAngle: number,
}
export type Segment = { from: CFrame, to: CFrame, dt: number, alpha0: number, alpha1: number }

local Attack = {}
Attack.__index = Attack

Attack.STARTUP = 0.25
Attack.ACTIVE = 0.15
Attack.RECOVERY = 0.35
Attack.ARM = 0.5 -- pivot to grip, studs

-- Collision geometry of the blade; the visible sword is built from this, never the reverse.
Attack.BLADE = {
	size = Vector3.new(0.4, 0.1, 3.2), -- edge direction, thickness, length
	offset = CFrame.new(0, 0, -1.9),
}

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
	-- Set for a sword held by an articulated character: grip pose at a fraction of the current step.
	gripAt: ((alpha: number) -> CFrame)?,
	owner: any, -- the attacker's structure, which its own sword never hits
}
export type Attack = typeof(setmetatable({} :: Fields, Attack))

function Attack.new(id: number, swing: Swing, frame: CFrame): Attack
	return setmetatable({ id = id, swing = swing, frame = frame, elapsed = 0, tick = 0 } :: Fields, Attack)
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
	if t < Attack.STARTUP then
		return "Startup"
	elseif t < Attack.STARTUP + Attack.ACTIVE then
		return "Active"
	elseif t < Attack.STARTUP + Attack.ACTIVE + Attack.RECOVERY then
		return "Recovery"
	end
	return "Idle"
end

function Attack.progress(self: Attack): number
	return math.clamp((self.elapsed - Attack.STARTUP) / Attack.ACTIVE, 0, 1)
end

-- Advances time. Returns the weapon path segments whose collision must be evaluated this step (none outside
-- the active window), and whether the active window finished during this step.
-- alpha0/alpha1 locate each segment inside dt (0 = step start, 1 = step end) for sampling moving poses. alpha0 can
-- be slightly negative when a tick straddles the previous step; clamping it would leave a gap in the swept path.
function Attack.advance(self: Attack, dt: number): ({ Segment }, boolean)
	local before = self.elapsed
	self.elapsed += dt
	local h = 1 / Config.SweepTickRate
	local ticks = math.ceil(Attack.ACTIVE / h - 1e-6)
	if self.tick >= ticks then
		return {}, false
	end
	local activeTime = self.elapsed - Attack.STARTUP
	local target = math.clamp(math.floor(activeTime / h + 1e-6), 0, ticks)
	if activeTime >= Attack.ACTIVE then
		target = ticks
	end
	-- Derived from ticks, not time: rounding can consume the last tick while activeTime is still just short of
	-- ACTIVE, and the window must still report that it finished.
	local done = target == ticks
	local segments = {}
	while self.tick < target do
		local t0 = self.tick * h
		local t1 = math.min(t0 + h, Attack.ACTIVE)
		local alpha0 = (t0 + Attack.STARTUP - before) / dt
		local alpha1 = (t1 + Attack.STARTUP - before) / dt
		table.insert(segments, {
			from = if self.gripAt then self.gripAt(alpha0) else self:pose(t0 / Attack.ACTIVE),
			to = if self.gripAt then self.gripAt(alpha1) else self:pose(t1 / Attack.ACTIVE),
			dt = t1 - t0,
			alpha0 = alpha0,
			alpha1 = alpha1,
		})
		self.tick += 1
	end
	return segments, done
end

return Attack
