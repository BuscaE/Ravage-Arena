--!strict
-- The way round what stands in the way, for somebody who says only which way they want to go: straight on where that is
-- free, else turned by the least angle that is, and then past the same side until the way ahead is clear again. Feels its way
-- with rays, so it needs no map: pillars, barricades and walls may come and go. Pure; who builds it hands the rays in.
-- It is made for obstacles that bulge towards whoever comes. It does not find the way out of a maze.

export type Options = {
	free: (from: Vector3, to: Vector3) -> boolean, -- nothing solid between the two, and `to` is a place where it may be
	radius: number, -- of the body
}
type Fields = {
	options: Options, clock: number, lookAt: number,
	side: number, keep: number, -- the side it passes (1 or -1), and until when it holds to that one
	turned: number, -- rad by which the wish is turned now
}

local Route = {}
Route.__index = Route
export type Route = typeof(setmetatable({} :: Fields, Route))

Route.AHEAD = 7 -- studs it looks ahead; a barricade is 9.6 wide
local EVERY = 0.12 -- seconds between two looks
local KEEP = 0.8 -- seconds the side holds after the way was last blocked, so that it does not dither in front of the middle
local TURN, MOST = math.rad(18), 7 -- a step to the side, and how many of them it tries
local ELBOW = 0.92 -- share of the radius that has to pass as well, left and right

function Route.new(options: Options): Route
	return setmetatable({ options = options, clock = 0, lookAt = 0, side = 1, keep = 0, turned = 0 } :: Fields, Route)
end

local function rotated(way: Vector3, angle: number): Vector3
	local c, s = math.cos(angle), math.sin(angle)
	return Vector3.new(way.X * c - way.Z * s, 0, way.X * s + way.Z * c)
end

local function passes(self: Route, from: Vector3, way: Vector3, far: number): boolean
	local free, elbow = self.options.free, Vector3.new(-way.Z, 0, way.X) * self.options.radius * ELBOW
	return free(from, from + way * far) and free(from + elbow, from + elbow + way * far) and free(from - elbow, from - elbow + way * far)
end

local function look(self: Route, from: Vector3, way: Vector3, far: number): number
	if passes(self, from, way, far) then
		return 0
	end
	local kept = self.clock < self.keep
	self.keep = self.clock + KEEP
	for i = 1, MOST do
		if passes(self, from, rotated(way, i * TURN * self.side), far) then
			return i * TURN * self.side
		elseif not kept and passes(self, from, rotated(way, -i * TURN * self.side), far) then
			self.side = -self.side
			return i * TURN * self.side
		end
	end
	for i = 1, if kept then MOST else 0 do -- that side was no good after all
		if passes(self, from, rotated(way, -i * TURN * self.side), far) then
			self.side = -self.side
			return i * TURN * self.side
		end
	end
	return 0
end

-- from: the middle of the body, at the height at which it feels. wish: where it wants to go, length 0..1. ahead: studs to
-- where it wants to be, so that nothing beyond that matters. Returns the wish, turned.
function Route.turn(self: Route, from: Vector3, wish: Vector3, ahead: number, dt: number): Vector3
	self.clock += dt
	if wish.Magnitude < 1e-3 then
		return wish
	end
	if self.clock >= self.lookAt then
		self.lookAt = self.clock + EVERY
		self.turned = look(self, from, wish.Unit, math.clamp(ahead, self.options.radius + 0.5, Route.AHEAD))
	end
	return if self.turned == 0 then wish else rotated(wish, self.turned)
end

return Route
