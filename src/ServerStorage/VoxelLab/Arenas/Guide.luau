--!strict
-- The way for opponents. Whoever wants to get to somebody knows only where that one stands; where walls, pits and platforms lie between,
-- this turns the wish towards the next place on the way there. The last steps round a pillar or a barricade are Route's, which feels
-- them; the map is for what one cannot feel from here. Pure; who builds it hands the map in (ArenaPlace.way).

export type Map = (from: Vector3, to: Vector3, radius: number, heavy: boolean) -> (Vector3?, boolean)
type Known = { at: Vector3?, askAt: number }
type Fields = { map: Map, known: { [any]: Known }, turnOf: number }

local Guide = {}
Guide.__index = Guide
export type Guide = typeof(setmetatable({} :: Fields, Guide))

local EVERY = 0.3 -- seconds between two looks at the map
local THERE = 1.5 -- studs from the next place at which it asks at once for the one after
local TOWARDS = 0.35 -- share of the wish that has to go towards the goal. Whoever steps aside or back does not want to get there
local GIANT = 2 -- Kit.weight of a body that goes through barricades (ArenaPlace)
local FLAT = Vector3.new(1, 0, 1)

function Guide.new(map: Map): Guide
	return setmetatable({ map = map, known = setmetatable({}, { __mode = "k" }) :: any, turnOf = 0 } :: Fields, Guide)
end

-- who: a fighter. wish: where it wants to go, planar, length 0..1. to: where whoever it goes for stands. Returns the wish, turned, and the
-- next place on the way: what stands beyond that is not in its way. nil: it goes straight to where it wants to.
function Guide.turn(self: Guide, who: any, wish: Vector3, to: Vector3, now: number): (Vector3, Vector3?)
	local character = who.character
	local from = character.now.frame.Position
	local straight = (to - from) * FLAT
	if wish.Magnitude < 1e-3 or straight.Magnitude < 1e-3 or wish:Dot(straight.Unit) < TOWARDS * wish.Magnitude then
		return wish, nil
	end
	local known: Known? = self.known[who]
	local at: Vector3? = if known then known.at else nil
	if not known or now >= known.askAt or (at and ((at - from) * FLAT).Magnitude < THERE) then
		local wait = EVERY
		if not known then -- from now on not all of them in the same step
			self.turnOf += 1
			wait *= self.turnOf * 0.618 % 1
		end
		at = self.map(from, to, character.kit.radius or 1, (character.kit.weight or 1) >= GIANT)
		self.known[who] = { at = at, askAt = now + wait }
	end
	if not at then
		return wish, nil
	end
	local way = (at - from) * FLAT
	if way.Magnitude < 0.2 then
		return wish, nil
	end
	-- What it does besides going there, a step to the side, it goes on doing.
	local a, b = straight.Unit, way.Unit
	local c, s = a:Dot(b), a.X * b.Z - a.Z * b.X
	return Vector3.new(wish.X * c - wish.Z * s, wish.Y, wish.X * s + wish.Z * c), at
end

return Guide
