--!strict
--!native
--!optimize 2
-- Weapon against weapon, and the order in which a step's stops happen. Pure math; no Workspace queries.
--
-- Two blades 0.1 studs thick close at up to 200 studs/s, so they are tested continuously: inside a substep the second
-- box keeps its mid orientation relative to the first and translates, which a moving separating-axis test solves
-- exactly. All times are alpha, the fraction of the current step, on which every swing agrees.

local Weapons = require(script.Parent.Weapons)

export type Box = Weapons.Box
export type Participant = {
	id: number,
	kind: "Swing" | "Guard",
	owner: any, -- the fighter; nothing collides with its own weapon
	spares: ((other: number) -> boolean)?, -- Swing: goes past the guard of that one, and past a swing that goes past it as well
	boxes: { Box },
	pose: (alpha: number) -> CFrame, -- grip in the world
	from: number, to: number, -- alpha span in which it can collide
	knots: { number }?, -- where the path bends (ends of sweep segments)
	seen: ((attacker: number, alpha: number) -> CFrame)?, -- Guard: the pose the attacker saw (lag compensation)
	parry: ((alpha: number) -> boolean)?, -- Guard: is a block at this moment a parry
	-- Swing: how near the other's blade must pass to count as met, studs between their flanks. Two blades that fly at each
	-- other at 100 studs/s are 3 studs further with every frame: nobody sees whether they touched or missed by a hand.
	room: ((other: number) -> number)?,
	against: ((attacker: number) -> boolean)?, -- Guard: can it be braced against this attacker at all
	timed: ((attacker: number) -> boolean)?, -- Guard: what this attacker does is stopped by a parry only
	flesh: boolean?, -- Swing: made with a limb, other swings go into it instead of meeting it
}
export type Wall = { id: number, alpha: number, point: Vector3? }
export type Kind = "Clash" | "Blocked" | "Parried" | "Wall"
export type Event = { alpha: number, kind: Kind, a: number, b: number?, point: Vector3? } -- a is always a swing; point: of a wall
export type Stop = { alpha: number, reason: Kind, other: number? }

local ClashSweep = {}

local TOLERANCE = 0.01 -- studs: bound of the rotation error, added to the first box so it errs towards contact
local MAX_SUBSTEPS = 64
local TIE = 1e-6
-- A participant that is not there is posed far away. A jump this long between two samples is an appearance, not a
-- motion, and nothing is swept along it.
local APPEARS = 50

-- First moment in [0, 1] at which box b touches box a while their grips move a0 -> a1 and b0 -> b1, or comes within `room`
-- of its flanks; it never makes a weapon longer.
function ClashSweep.time(a: Box, a0: CFrame, a1: CFrame, b: Box, b0: CFrame, b1: CFrame, room: number?): number?
	local ha, hb = a.size * 0.5 + Vector3.one * TOLERANCE + Vector3.new(room or 0, room or 0, 0), b.size * 0.5
	local function relative(s: number): CFrame
		local at = (a0:Lerp(a1, s) * a.offset):ToObjectSpace(b0:Lerp(b1, s) * b.offset)
		return at
	end
	local first, last = relative(0), relative(1)
	local travel = (last.Position - first.Position).Magnitude
	local radius = hb.Magnitude
	local _, angle = first:ToObjectSpace(last):ToAxisAngle()
	angle = math.abs(angle)
	if math.min(first.Position.Magnitude, last.Position.Magnitude) - travel - angle * first.Position.Magnitude > ha.Magnitude + radius then
		return nil
	end
	local steps = math.clamp(math.ceil(math.max(radius * angle / (2 * TOLERANCE), angle / 0.1)), 1, MAX_SUBSTEPS)
	local prev = first
	for step = 1, steps do
		local nextPose = if step == steps then last else relative(step / steps)
		local mid = prev:Lerp(nextPose, 0.5)
		local c0 = prev.Position
		local d = nextPose.Position - c0
		local u = { mid.XVector, mid.YVector, mid.ZVector }
		local t0, t1 = 0, 1
		local function overlaps(axis: Vector3): boolean
			local m = axis.Magnitude
			if m < 1e-4 then
				return true -- parallel edges: covered by a face axis
			end
			local n = axis / m
			local r = ha.X * math.abs(n.X) + ha.Y * math.abs(n.Y) + ha.Z * math.abs(n.Z)
				+ hb.X * math.abs(u[1]:Dot(n)) + hb.Y * math.abs(u[2]:Dot(n)) + hb.Z * math.abs(u[3]:Dot(n))
			local s, v = c0:Dot(n), d:Dot(n)
			if math.abs(v) < 1e-9 then
				return math.abs(s) < r
			end
			local x, y = (-r - s) / v, (r - s) / v
			if x > y then
				x, y = y, x
			end
			t0, t1 = math.max(t0, x), math.min(t1, y)
			return t0 <= t1
		end
		local hit = overlaps(Vector3.xAxis) and overlaps(Vector3.yAxis) and overlaps(Vector3.zAxis)
		if hit then
			for _, axis in u do
				if not (overlaps(axis) and overlaps(Vector3.xAxis:Cross(axis)) and overlaps(Vector3.yAxis:Cross(axis)) and overlaps(Vector3.zAxis:Cross(axis))) then
					hit = false
					break
				end
			end
		end
		if hit then
			return (step - 1 + t0) / steps
		end
		prev = nextPose
	end
	return nil
end

-- Where two weapons cross: the middle of the shortest line between the middle lines of their boxes.
function ClashSweep.point(a: { Box }, gripA: CFrame, b: { Box }, gripB: CFrame): Vector3
	local best, nearest = gripA.Position, math.huge
	for _, boxA in a do
		local fa = gripA * boxA.offset
		local pa, da = fa.Position, fa.ZVector * boxA.size.Z / 2
		for _, boxB in b do
			local fb = gripB * boxB.offset
			local pb, db = fb.Position, fb.ZVector * boxB.size.Z / 2
			local r = pa - pb
			local aa, bb, ab, ar, br = da:Dot(da), db:Dot(db), da:Dot(db), da:Dot(r), db:Dot(r)
			local det = aa * bb - ab * ab
			local s = if det > 1e-6 * aa * bb then math.clamp((ab * br - bb * ar) / det, -1, 1) else 0
			local t = math.clamp((ab * s + br) / bb, -1, 1)
			s = math.clamp((ab * t - ar) / aa, -1, 1)
			local x, y = pa + da * s, pb + db * t
			if (x - y).Magnitude < nearest then
				best, nearest = (x + y) / 2, (x - y).Magnitude
			end
		end
	end
	return best
end

-- First alpha at which two participants touch within [lo, hi]. a must be a swing.
local function meet(a: Participant, b: Participant, lo: number, hi: number, bPose: (number) -> CFrame): number?
	local knots = { lo, hi }
	for _, p in { a, b } do
		for _, k in p.knots or {} do
			if k > lo and k < hi then
				table.insert(knots, k)
			end
		end
	end
	table.sort(knots)
	local room = if a.room and b.kind == "Swing" then a.room(b.id) else 0
	local x = knots[1]
	local a0, b0 = a.pose(x), bPose(x)
	for i = 2, #knots do
		local y = knots[i]
		if y - x > 1e-9 then
			local a1, b1 = a.pose(y), bPose(y)
			local best: number? = nil
			local appears = (b1.Position - b0.Position).Magnitude > APPEARS
			for _, boxA in if appears then {} else a.boxes do
				for _, boxB in b.boxes do
					local f = ClashSweep.time(boxA, a0, a1, boxB, b0, b1, room)
					if f and (not best or f < best) then
						best = f
					end
				end
			end
			if best then
				return x + (y - x) * best
			end
			x, a0, b0 = y, a1, b1
		end
	end
	return nil
end

local RANK: { [Kind]: number } = { Wall = 1, Clash = 2, Blocked = 3, Parried = 4 }

-- Every clash, block, parry and wall stop of one step, in the order they happen. An event counts only if every swing
-- in it is still moving at that moment, so a blade stopped earlier can neither clash nor be clashed with later.
-- Returns the accepted events and, per stopped swing, where it stops. Independent of the order of the lists.
function ClashSweep.resolve(participants: { Participant }, walls: { Wall }?): ({ Event }, { [number]: Stop })
	local list = table.clone(participants)
	table.sort(list, function(x: Participant, y: Participant) return x.id < y.id end)
	local events: { Event } = {}
	for i = 1, #list do
		for j = i + 1, #list do
			local a, b = list[i], list[j]
			if a.owner == b.owner or (a.kind == "Guard" and b.kind == "Guard") or (a.kind == b.kind and (a.flesh or b.flesh)) then
				continue
			end
			if a.kind == "Guard" then
				a, b = b, a
			end
			if a.spares and a.spares(b.id) and (b.kind == "Guard" or (b.spares and b.spares(a.id))) then
				continue
			end
			if b.against and not b.against(a.id) then
				continue
			end
			local lo, hi = math.max(a.from, b.from), math.min(a.to, b.to)
			if hi - lo <= 1e-9 then
				continue
			end
			local at = meet(a, b, lo, hi, b.pose)
			local seen = b.seen
			if seen then
				local other = meet(a, b, lo, hi, function(alpha) return seen(a.id, alpha) end)
				if other and (not at or other < at) then
					at = other
				end
			end
			if at then
				local kind: Kind = if b.kind == "Swing" then "Clash" elseif b.parry and b.parry(at) then "Parried" else "Blocked"
				if kind == "Blocked" and b.timed and b.timed(a.id) then
					continue
				end
				table.insert(events, { alpha = at, kind = kind, a = a.id, b = b.id })
			end
		end
	end
	for _, w in walls or {} do
		table.insert(events, { alpha = w.alpha, kind = "Wall" :: Kind, a = w.id, point = w.point })
	end
	table.sort(events, function(x: Event, y: Event)
		if x.alpha ~= y.alpha then
			return x.alpha < y.alpha
		elseif x.a ~= y.a then
			return x.a < y.a
		end
		local xb: number, yb: number = x.b or 0, y.b or 0
		return xb < yb
	end)

	local stops: { [number]: Stop } = {}
	local accepted: { Event } = {}
	local function moving(id: number, alpha: number): boolean
		local s = stops[id]
		return not s or s.alpha >= alpha - TIE
	end
	local function stop(id: number, e: Event, other: number?)
		local s = stops[id]
		if not s then
			stops[id] = { alpha = e.alpha, reason = e.kind, other = other }
		elseif RANK[e.kind] > RANK[s.reason] then
			s.reason, s.other = e.kind, other -- simultaneous: the harsher outcome
		end
	end
	for _, e in events do
		local both = e.kind == "Clash"
		if moving(e.a, e.alpha) and (not both or moving(e.b :: number, e.alpha)) then
			table.insert(accepted, e)
			stop(e.a, e, e.b)
			if both then
				stop(e.b :: number, e, e.a)
			end
		end
	end
	return accepted, stops
end

return ClashSweep
