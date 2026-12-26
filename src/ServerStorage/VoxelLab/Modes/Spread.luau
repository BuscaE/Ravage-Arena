--!strict
-- Where players enter who fight each other: anywhere in the arena where there is room, far from everybody else. The start
-- places that come with an arena stand in groups, for friends; of eight there two would begin seven studs apart. Pure.

local Grid = require(script.Parent.Parent.Arenas.Grid)
local Schema = require(script.Parent.Parent.Arenas.Schema)

local Spread = {}

Spread.ROOM = 3 -- studs to the nearest wall
Spread.EVERY = 4 -- studs between two spots
local MAN: Grid.Body = { radius = 1.1, heavy = false } -- as Check has it
local GOOD = 0.85 -- share of the best distance that is as good: so nobody can wait where the next one will stand
local FLAT = Vector3.new(1, 0, 1)

-- Every spot of a configuration, seen from its middle: level ground all round, from which one gets to the start places and back.
-- breathe: called now and then, for whoever wants to spread the work over frames.
function Spread.spots(c: Schema.Configuration, grid: Grid.Grid, breathe: (() -> ())?): { Vector3 }
	local from: { number } = {}
	for _, start in c.starts do
		local n = grid:nearest(start.Position, MAN, Grid.ROOM)
		if n then
			table.insert(from, n)
		end
	end
	local there = grid:reach(from, MAN)
	if breathe then
		breathe()
	end
	local back = grid:reach(from, MAN, true)
	local out: { Vector3 } = {}
	local taken: { [string]: boolean } = {}
	for n = 1, grid.count do
		if breathe and n % 200 == 0 then
			breathe()
		end
		if not there[n] or not back[n] or grid.room[n] < Spread.ROOM then
			continue
		end
		local around = true
		for turn = 1, 8 do
			local m = grid.to[(n - 1) * 8 + turn]
			around = around and m ~= 0 and math.abs(grid.y[m] - grid.y[n]) < 0.5
		end
		local key = `{grid.x[n] // Spread.EVERY} {grid.z[n] // Spread.EVERY} {grid.y[n] // 5}`
		if around and not taken[key] then
			taken[key] = true
			table.insert(out, Vector3.new(grid.x[n], grid.y[n], grid.z[n]))
		end
	end
	return out
end

-- One of the spots as far from all others as one gets, or nearly. nil: there are no spots.
function Spread.choose(spots: { Vector3 }, others: { Vector3 }, random: Random): Vector3?
	local far: { number }, most = {}, 0
	for i, spot in spots do
		local least = math.huge
		for _, other in others do
			least = math.min(least, ((spot - other) * FLAT).Magnitude)
		end
		far[i] = least
		most = math.max(most, least)
	end
	local good: { Vector3 } = {}
	for i, spot in spots do
		if #others == 0 or far[i] >= GOOD * most then
			table.insert(good, spot)
		end
	end
	return if #good > 0 then good[random:NextInteger(1, #good)] else nil
end

return Spread
