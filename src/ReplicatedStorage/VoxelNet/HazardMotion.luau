--!strict
-- What the server writes on a danger of the arena, and everything that follows from it by formula: in which state it is, where
-- its moving parts are, how its sign on the ground looks. Pure, and used by both sides: the server harms bodies where this says
-- that something is, the clients draw it there, and nobody sends where a part is. A round is written down once, when its
-- warning begins (attribute Since, server time); all that comes after it is known from then on.

export type State = "Idle" | "Warning" | "Activation" | "Active" | "Deactivation" | "Cooldown"
export type Times = { Warning: number, Activation: number, Active: number, Deactivation: number, Cooldown: number } -- seconds
-- How a group of parts gets from its place at rest (share 0) to its place at share 1, seen from the origin of the piece: it
-- slides by `by`, or turns by `turn` degrees about an axis through `about`.
export type Move = { by: Vector3?, about: Vector3?, axis: Vector3?, turn: number? }
-- A place where a danger harms: a box, `at` in the middle of its lower face.
export type Area = { at: CFrame, size: Vector3 }

local HazardMotion = {}

-- On the model of a danger. Attributes: Kind, Size, Since (nil: it rests), the Times by name, Heading (degrees, of what can go
-- several ways), Strength (0..1, of what has to be broken first), Gone (when it was cleared away; nothing is left of it since),
-- Held (the share at which something holds its moving parts up in this round), Cast (it came up in the middle of a fight, for one round).
HazardMotion.TAG = "ArenaHazard"
HazardMotion.ORDER = { "Warning", "Activation", "Active", "Deactivation", "Cooldown" } :: { State }
HazardMotion.YELLOW, HazardMotion.SOOT = Color3.fromRGB(255, 236, 40), Color3.fromRGB(30, 27, 30) -- the sign lit and at rest, in every arena
-- Studs between two spikes, how thick they are at the foot and at the tip, how high, and how much wider than the iron the hole is that
-- it tears.
export type Spike = { gap: number, thick: number, tip: number, height: number, tears: number }
HazardMotion.SPIKE = { gap = 2, thick = 0.8, tip = 0.16, height = 2.6, tears = 0.7 } :: Spike -- they come out of the ground
HazardMotion.STAKE = { gap = 3, thick = 0.8, tip = 0.2, height = 3.4, tears = 1.1 } :: Spike -- at the bottom of a pit
HazardMotion.EVER = 1e6 -- seconds; what is over once and for all

local PLATE = 0.08 -- studs above the ground at which the plates of a sign lie, a little lower than its teeth (ArenaSign)
local TICKS = 6 -- knocks in a warning, faster and faster

local function lasts(times: Times, state: State): number
	return (times :: any)[state]
end

-- The state so many seconds after the warning began, how long it has been in it, and which share of that state.
function HazardMotion.at(times: Times, seconds: number): (State, number, number)
	local left = seconds
	for _, state in if seconds >= 0 then HazardMotion.ORDER else {} do
		local time = lasts(times, state)
		if left < time then
			return state, left, left / time
		end
		left -= time
	end
	return "Idle", math.max(0, left), 0
end

-- Seconds from the beginning of the warning to the beginning of a state.
function HazardMotion.start(times: Times, state: State): number
	local sum = 0
	for _, s in HazardMotion.ORDER do
		if s == state then
			break
		end
		sum += lasts(times, s)
	end
	return sum
end

-- Curves -------------------------------------------------------------------------------------------------------------
type Curve = {
	warn: ((u: number, seconds: number) -> number)?, -- share while it warns; nil: 0
	go: (u: number) -> number, -- share in Activation, from what the warning ended with to 1
	back: ((u: number) -> number)?, -- in Deactivation; nil: it stays where it is
	hits: number, -- share of Activation after which it harms
}
local function smooth(u: number): number
	return u * u * (3 - 2 * u)
end
local function away(u: number): number
	return 1 - smooth(u)
end
local LEAN = 0.035 -- share by which a breaking pillar leans before it goes

local CURVES: { [string]: Curve } = {
	-- The tips look out and rattle before they shoot up.
	Spikes = {
		warn = function(u, seconds) return if u < 0.45 then 0 else 0.07 + 0.025 * math.sin(seconds * 46) end,
		go = function(u) return 1 - 0.9 * (1 - u) ^ 2 end, back = away, hits = 0,
	},
	-- It leans, hangs, and goes over faster and faster.
	FallingPillar = {
		warn = function(u, seconds) return LEAN * smooth(u) + 0.0015 * math.sin(seconds * 38) * u end,
		go = function(u) return LEAN + (1 - LEAN) * u ^ 2.3 end, hits = 0.6,
	},
	FallingStone = { go = function(u) return u * u end, hits = 0.7 },
	HurledStone = { go = function(u) return u * u end, hits = 0.85 }, -- a giant's height above the ground
	Ruin = { go = function(u) return u * u end, hits = 0.7 },
	CrumblingGround = { warn = function(u, seconds) return (0.03 + 0.02 * math.sin(seconds * 40)) * u end, go = function(u) return math.max(0.05, u * u) end, hits = 1 },
	Sweep = { go = function(u) return u end, back = away, hits = 0 }, -- a steady pace, so that the roll can be timed
	SpikePit = { -- the bolts rattle, then the leaves drop
		warn = function(u, seconds) return if u < 0.3 then 0 else 0.012 + 0.012 * math.sin(seconds * 50) end,
		go = function(u) return math.max(0.024, u * u) end, back = away, hits = 0,
	},
	Press = {
		warn = function(u, seconds) return 0.05 * smooth(math.min(1, u * 1.5)) + 0.004 * math.sin(seconds * 45) * u end,
		go = function(u) return 0.05 + 0.95 * u * u end, back = away, hits = 0.45, -- a man's height above the plate
	},
	-- Twice as high as a Press, and at a man's head at the same moment: it falls faster.
	HighPress = {
		warn = function(u, seconds) return 0.03 * smooth(math.min(1, u * 1.5)) + 0.002 * math.sin(seconds * 45) * u end,
		go = function(u) return 0.03 + 0.97 * u * u end, back = away, hits = 0.79,
	},
	Crusher = {
		warn = function(u, seconds) return if u < 0.3 then 0 else 0.035 + 0.015 * math.sin(seconds * 42) end,
		go = function(u) return 0.05 + 0.95 * u * (2 - u) end, back = away, hits = 0,
	},
	Bulkhead = {
		warn = function(u, seconds) return if u < 0.3 then 0 else 0.02 + 0.012 * math.sin(seconds * 42) end,
		go = function(u) return 0.03 + 0.97 * u * u end, back = away, hits = 0.79,
	},
	-- One tug, and it is up.
	RingGate = {
		warn = function(u, seconds) return if u < 0.4 then 0 else 0.03 + 0.012 * math.sin(seconds * 40) end,
		go = function(u) return 1 - 0.97 * (1 - u) ^ 2 end, back = away, hits = 0,
	},
}
local PLAIN: Curve = { go = smooth, back = away, hits = 0 }

function HazardMotion.curve(kind: string): Curve
	return CURVES[kind] or PLAIN
end

-- Where the moving parts are: 0 at rest, 1 all the way. held: no farther than that, something is in the way.
function HazardMotion.share(kind: string, times: Times, seconds: number, held: number?): number
	local curve = HazardMotion.curve(kind)
	local state, inside, u = HazardMotion.at(times, seconds)
	local share = 0
	if state == "Warning" then
		share = if curve.warn then curve.warn(u, inside) else 0
	elseif state == "Activation" then
		share = curve.go(u)
	elseif state == "Active" or (state ~= "Idle" and not curve.back) then
		share = 1
	elseif state == "Deactivation" and curve.back then
		share = curve.back(u)
	end
	return math.min(share, held or 1)
end

function HazardMotion.moved(move: Move, share: number): CFrame
	if move.by then
		return CFrame.new(move.by * share)
	end
	local about = move.about or Vector3.zero
	return CFrame.new(about) * CFrame.fromAxisAngle((move.axis or Vector3.xAxis).Unit, math.rad(move.turn or 0) * share) * CFrame.new(-about)
end

-- From when on it harms, in seconds after its warning began, and until when.
function HazardMotion.harms(kind: string, times: Times): (number, number)
	return times.Warning + HazardMotion.curve(kind).hits * times.Activation, times.Warning + times.Activation + times.Active
end

-- When its moving parts have come to that share of their way.
function HazardMotion.comes(kind: string, times: Times, share: number): number
	local go, low, high = HazardMotion.curve(kind).go, 0, 1
	for _ = 1, 12 do
		local u = (low + high) / 2
		if go(u) < share then
			low = u
		else
			high = u
		end
	end
	return times.Warning + high * times.Activation
end

-- The sign on the ground: how far its plate has grown from the rim to the middle (it is full when the danger strikes, so it is
-- the clock as well), and how brightly it is lit.
function HazardMotion.sign(kind: string, times: Times, seconds: number): (number, number)
	local state = HazardMotion.at(times, seconds)
	if state == "Idle" or state == "Cooldown" then
		return 0, 0
	elseif state == "Deactivation" then
		return 1, 0.35
	end
	local from = HazardMotion.harms(kind, times)
	local u = if from > 0 then math.clamp(seconds / from, 0, 1) else 1
	return u, if u >= 1 then 1 else 0.7 + 0.3 * math.cos(2 * math.pi * TICKS * u * u)
end

-- Knocks heard so far in this warning; it is lit most brightly at each of them.
function HazardMotion.ticks(kind: string, times: Times, seconds: number): number
	local from = HazardMotion.harms(kind, times)
	return if seconds < 0 or seconds >= from then 0 else 1 + math.floor(TICKS * (seconds / from) ^ 2)
end

-- The four plates of a sign, grown from its rim by so many studs; they meet at half its shorter side. `at` is the middle of a plate.
function HazardMotion.rim(size: Vector3, wide: number): { Area }
	local x, z = math.clamp(wide, 0.05, size.X / 2), math.clamp(wide, 0.05, size.Z / 2)
	local long = math.max(0.05, size.Z - 2 * z)
	return {
		{ at = CFrame.new(0, PLATE, (z - size.Z) / 2), size = Vector3.new(size.X, 0.05, z) },
		{ at = CFrame.new((x - size.X) / 2, PLATE, 0), size = Vector3.new(x, 0.05, long) },
		{ at = CFrame.new(0, PLATE, (size.Z - z) / 2), size = Vector3.new(size.X, 0.05, z) },
		{ at = CFrame.new((size.X - x) / 2, PLATE, 0), size = Vector3.new(x, 0.05, long) },
	}
end

-- Shapes -------------------------------------------------------------------------------------------------------------
-- Along one side of a field: the first place, and how many there are.
local function row(length: number, spike: Spike): (number, number)
	local n = math.max(1, math.floor((length - spike.thick) / spike.gap) + 1)
	return -(n - 1) * spike.gap / 2, n
end

-- Where the spikes of a field stand, seen from its middle.
function HazardMotion.spikes(size: Vector3, spike: Spike?): { Vector3 }
	local form = spike or HazardMotion.SPIKE
	local out: { Vector3 }, gap = {}, form.gap
	local x0, nx = row(size.X, form)
	local z0, nz = row(size.Z, form)
	for i = 0, nx - 1 do
		for k = 0, nz - 1 do
			table.insert(out, Vector3.new(x0 + i * gap, 0, z0 + k * gap))
		end
	end
	return out
end

-- Whether a point, seen from the middle of the field, is torn by one of its spikes while they are out by that share.
function HazardMotion.spiked(size: Vector3, share: number, p: Vector3, form: Spike?): boolean
	local spike = form or HazardMotion.SPIKE
	local up = (p.Y + (1 - share) * spike.height) / spike.height -- 0 at the foot of the spike, 1 at its tip
	if p.Y < 0 or up >= 1 then
		return false
	end
	local x0, nx = row(size.X, spike)
	local z0, nz = row(size.Z, spike)
	local i, k = math.round((p.X - x0) / spike.gap), math.round((p.Z - z0) / spike.gap)
	local half = (spike.thick + (spike.tip - spike.thick) * up + spike.tears) / 2
	return i >= 0 and k >= 0 and i < nx and k < nz
		and math.abs(p.X - x0 - i * spike.gap) <= half and math.abs(p.Z - z0 - k * spike.gap) <= half
end

-- The foot of the spike that is nearest to a point, both seen from the middle of the field.
function HazardMotion.nearest(size: Vector3, p: Vector3, form: Spike?): Vector3
	local best, least = Vector3.zero, math.huge
	for _, foot in HazardMotion.spikes(size, form) do
		local d = ((foot - p) * Vector3.new(1, 0, 1)).Magnitude
		if d < least then
			best, least = foot, d
		end
	end
	return best
end

-- Where a danger of this kind and size harms, seen from its place. heading: degrees, once that is known; what can go several
-- ways may harm in all of them until then.
function HazardMotion.areas(kind: string, size: Vector3, heading: number?): { Area }
	if kind == "FallingPillar" then -- size is that of the standing pillar
		local out: { Area } = {}
		for _, way in if heading then { heading } else { 0, 90, 180, 270 } do
			table.insert(out, { at = CFrame.Angles(0, math.rad(way), 0) * CFrame.new(0, 0, -(size.X + size.Y) / 2), size = Vector3.new(size.X, size.X, size.Y) })
		end
		return out
	end
	return { { at = CFrame.identity, size = size } }
end

return HazardMotion
