--!strict
-- What an arena does once of its own while a wave is fought in it: an event. Which one is the arena's (Schema.Definition.event). It comes
-- in the third wave of an arena, if at all, never beside a great opponent, and it is told before anything happens. Pure: what it does in
-- the world it does through Io, and nothing here knows a body.

local Grid = require(script.Parent.Parent.Arenas.Grid)

-- One who lives and can be met. at: where they stand, seen from the middle of the arena.
export type Body = { id: any, player: boolean, at: Vector3 }
export type Io = {
	bodies: () -> { Body },
	stone: (at: Vector3) -> boolean, -- one comes down there, or as near as it can; false: there is no room for one
}
-- For the clients: seconds from now until it begins (below 0: it has) and until it is over.
export type Shown = { id: string, starts: number, ends: number }
type Act = (clock: number) -> ()
type Kind = { seconds: number, act: (io: Io, random: Random) -> Act }
type Fields = { id: string, kind: Kind, act: Act, clock: number, told: boolean, over: boolean }

local Events = {}
Events.__index = Events
export type Event = typeof(setmetatable({} :: Fields, Events))

Events.LATER = 3 -- seconds of the fight before it is told: whoever comes first is met first
Events.WARNING = 4 -- seconds between that and its beginning
Events.WAVE = 3 -- of those in one arena
Events.LEAST = 0.25 -- danger (Difficulty) below which there is none: the first arena of an easy run
Events.OFTEN = 0.7 -- how often it comes where it could: whoever knows the arena does not know that

-- The old engine ---------------------------------------------------------------------------------------------------
-- Stones from beyond the rim, each at somebody who stands there at that moment: at the players in turn, every third one at an opponent.
local STONES, EVERY = 8, 3.1 -- seconds from one to the next: the last mark is gone before a new one is there
local AGAIN = 0.4 -- seconds until it looks once more, if there was room beside nobody
local FALLS = 2.5 -- seconds a stone takes from its mark on: none begins that would be late

-- Those of one sort first, and of them whoever has been aimed at least.
local function aims(bodies: { Body }, players: boolean, before: { [any]: number }, random: Random): { Body }
	type Aim = { body: Body, worth: number }
	local order: { Aim } = {}
	for i, body in bodies do
		order[i] = { body = body, worth = (if body.player == players then 0 else 1000) + (before[body.id] or 0) + random:NextNumber() * 0.5 }
	end
	table.sort(order, function(a: Aim, b: Aim): boolean
		return a.worth < b.worth
	end)
	local out: { Body } = {}
	for i, one in order do
		out[i] = one.body
	end
	return out
end

local Engine: Kind = {
	seconds = 25,
	act = function(io: Io, random: Random): Act
		local thrown, due = 0, 0
		local before: { [any]: number } = {}
		return function(clock: number)
			if thrown >= STONES or clock < due or clock > 25 - FALLS then
				return
			end
			for _, body in aims(io.bodies(), (thrown + 1) % 3 ~= 0, before, random) do
				if io.stone(body.at) then
					before[body.id] = (before[body.id] or 0) + 1
					thrown += 1
					due = clock + EVERY
					return
				end
			end
			due = clock + AGAIN
		end
	end,
}

-- Every name here has its words in SessionModel.EVENTS.
Events.KINDS = { Engine = Engine } :: { [string]: Kind }

-- Whether this fight has one. nth: of the waves in this arena. danger: of this wave (Difficulty). seed: of the arena, so that it is settled.
function Events.comes(id: string?, nth: number, boss: boolean, danger: number, seed: number): boolean
	return id ~= nil and nth == Events.WAVE and not boss and danger >= Events.LEAST and Random.new(seed + 7):NextNumber() < Events.OFTEN
end

-- Made when a fight begins.
function Events.new(id: string, io: Io, random: Random): Event
	local kind = assert(Events.KINDS[id], `there is no event {id}`)
	return setmetatable({ id = id, kind = kind, act = kind.act(io, random), clock = -(Events.LATER + Events.WARNING), told = false, over = false } :: Fields, Events)
end

-- For the clients; nil: they know nothing of it yet, or it is over.
function Events.shown(self: Event): Shown?
	return if self.told and not self.over then { id = self.id, starts = -self.clock, ends = self.kind.seconds - self.clock } else nil
end

-- True if what the clients see of it has changed.
function Events.step(self: Event, dt: number): boolean
	if self.over then
		return false
	end
	self.clock += dt
	if self.clock >= self.kind.seconds then
		self.over = true
		return true
	elseif self.clock >= 0 then
		self.act(self.clock)
	elseif self.clock >= -Events.WARNING and not self.told then
		self.told = true
		return true
	end
	return false
end

-- Where a stone can come down that is meant for a place: on ground that is even or leans as a whole, and beside nothing it would fall
-- into. Its front looks to where the stone comes from, its up is that of the ground. size: of the stone's mark. nil: nowhere near.
local NEAR, UNEVEN, BESIDE = 5, 0.35, 1.9 -- studs: from there at most; between the ground and its mark; from its middle to a wall
function Events.spot(grid: Grid.Grid, at: Vector3, size: number, from: Vector3): CFrame?
	type Near = { n: number, far: number }
	local order: { Near } = {}
	for _, n in grid:inside(CFrame.new(at.X, at.Y - 4, at.Z), Vector3.new(2 * NEAR, 8, 2 * NEAR)) do
		if grid.room[n] >= BESIDE then
			table.insert(order, { n = n, far = (Vector3.new(grid.x[n], at.Y, grid.z[n]) - at).Magnitude })
		end
	end
	table.sort(order, function(a: Near, b: Near): boolean
		return a.far < b.far
	end)
	for _, one in order do
		local x, y, z = grid.x[one.n], grid.y[one.n], grid.z[one.n]
		-- the plane that goes through all of its ground best
		local count, sum, xx, zz, xy, zy = 0, 0, 0, 0, 0, 0
		local ground = grid:inside(CFrame.new(x, y - 4, z), Vector3.new(size, 8, size))
		for _, m in ground do
			local dx, dy, dz = grid.x[m] - x, grid.y[m] - y, grid.z[m] - z
			count += 1; sum += dy; xx += dx * dx; zz += dz * dz; xy += dx * dy; zy += dz * dy
		end
		if xx <= 0 or zz <= 0 or count < (size // Grid.CELL) ^ 2 then
			continue -- there is an edge
		end
		local alongX, alongZ, middle = xy / xx, zy / zz, sum / count
		local even = true
		for _, m in ground do
			even = even and math.abs(grid.y[m] - y - middle - alongX * (grid.x[m] - x) - alongZ * (grid.z[m] - z)) <= UNEVEN
		end
		if even then
			local up, place = Vector3.new(-alongX, 1, -alongZ).Unit, Vector3.new(x, y + middle, z)
			local right = (from - place):Cross(up).Unit
			return CFrame.fromMatrix(place, right, up, right:Cross(up))
		end
	end
	return nil
end

return Events
