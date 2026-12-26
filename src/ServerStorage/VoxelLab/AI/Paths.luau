--!strict
-- Round what stands in the way. The arena is a ring with a handful of solid things in it that stand well apart, so no path
-- is searched for: whoever would walk into one of them takes the tangent past it, on the side that is nearer, and stays on
-- that side until it is past. Pure.

export type Solid = { position: Vector3, radius: number } -- the circle it fits into

local Paths = {}

local FLAT = Vector3.new(1, 0, 1)
local AHEAD = 9 -- studs at which something in the way is noticed
local ROOM = 0.4 -- studs left free beside it
local EDGE = 1.5 -- studs from the edge of the ring at which a step outwards is turned along it

-- move: the wish of the legs (0..1). side: which way it is going round something now (0: nothing). goal: studs along `move`
-- to where it wants to be: what stands behind that is not in the way. Returns the wish to follow instead, and the side.
function Paths.around(here: Vector3, move: Vector3, body: number, solids: { Solid }, ring: number?, side: number, goal: number?): (Vector3, number)
	local pace = move.Magnitude
	if pace < 1e-3 then
		return move, 0
	end
	local way = move / pace
	local nearest, first: Solid? = AHEAD, nil
	for _, s in solids do
		local to = (s.position - here) * FLAT
		local along, clear = to:Dot(way), s.radius + body + ROOM
		local beside = math.abs(way.X * to.Z - way.Z * to.X)
		local entry = along - math.sqrt(math.max(clear * clear - beside * beside, 0)) -- where the way enters the circle
		if along > 0 and beside < clear and entry < nearest and entry < (goal or math.huge) then
			nearest, first = entry, s
		end
	end
	if first then
		local to = (first.position - here) * FLAT
		local distance, clear = to.Magnitude, first.radius + body + ROOM
		local turned = if side ~= 0 then side elseif way.X * to.Z - way.Z * to.X > 0 then -1 else 1
		if distance > 1e-3 then
			local straight = to / distance
			-- the angle at which the way just touches the circle; from within it the way leads out again
			local angle = if distance > clear then math.asin(clear / distance) else math.pi / 2 + math.min((clear - distance) / clear, 1) * 0.6
			angle *= turned
			way = Vector3.new(straight.X * math.cos(angle) - straight.Z * math.sin(angle), 0, straight.X * math.sin(angle) + straight.Z * math.cos(angle))
		end
		side = turned
	else
		side = 0
	end
	if ring then
		local out = here * FLAT
		local at = out.Magnitude
		if at > ring - EDGE and at > 1e-3 then
			local outwards = way:Dot(out / at)
			if outwards > 0 then
				way -= out / at * outwards * math.clamp((at - ring + EDGE) / EDGE, 0, 1)
			end
		end
	end
	return way * pace, side
end

return Paths
