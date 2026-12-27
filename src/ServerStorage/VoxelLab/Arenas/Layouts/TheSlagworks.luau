--!strict
-- The Slagworks: cold furnaces, burned engines and drums that are still full. The vents between them breathe fire; the shelf in the east is
-- 4 high and out of their reach, but two ramps lead up to it and nothing covers whoever stands there.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local on = Draw.at

local HIGH, RUN = 4, 14
-- On the rock in the south-east, 3 studs behind the edge of the ground a body may be on (Wasteland: CORNERS 2 and 3).
local SLAG = CFrame.lookAt(Vector3.new(46.5, 0, 31.67), Vector3.new(44, 0, 30))
local SLOPE = math.atan2(HIGH, RUN)
local SHELF = CFrame.new(38.5, 0, 2) * CFrame.Angles(0, math.rad(-3), 0)
local ground: { Schema.Slab } = {
	{ at = CFrame.identity, size = Vector3.new(172, 20, 172), look = "Scorched" },
	{ at = SHELF * CFrame.new(0, HIGH, 0), size = Vector3.new(24, HIGH, 34), look = "Ash" },
	{ at = SHELF * CFrame.new(-12 - RUN / 2, HIGH / 2, -8) * CFrame.Angles(0, 0, SLOPE), size = Vector3.new(math.sqrt(RUN * RUN + HIGH * HIGH), 3, 11), look = "Ash" },
	{ at = SHELF * CFrame.new(-5, HIGH / 2, 17 + RUN / 2) * CFrame.Angles(SLOPE, 0, 0), size = Vector3.new(11, 3, math.sqrt(RUN * RUN + HIGH * HIGH)), look = "Ash" },
}

local obstacles: { Schema.Obstacle } = {
	{ piece = "Furnace", at = CFrame.new(-6, 0, 6) * CFrame.Angles(0, 0.4, 0) },
	{ piece = "Drum", at = CFrame.new(9.5, 0, 12.3), id = "DrumMiddle" },
	{ piece = "Drum", at = CFrame.new(-15.5, 0, -26.5), id = "DrumNorth" },
	{ piece = "Drum", at = CFrame.new(-13, 0, 27.4), id = "DrumSouth" },
}
-- The furnace in the middle, the shelf and the drums are always there; the rest of the works stands or lies differently every time.
local plots: { Schema.Plot } = {
	{ name = "North", at = CFrame.new(10, 0, -24), of = {
		{ name = "Furnace", of = { { piece = "Furnace", at = on(0, 0, -149) } } },
		{ name = "Wreck", of = { { piece = "Wreck", at = on(0, 0, 30) } } },
		{ name = "Wall", of = { { piece = "BrokenWall", at = on(0, -1, -20) } } },
	} },
	{ name = "West", at = CFrame.new(-31, 0, -20), of = {
		{ name = "Furnace", of = { { piece = "Furnace", at = on(0, 0, 126) } } },
		{ name = "Ruin", of = { { piece = "Ruin", at = on(0, 0, 60) } } },
		{ name = "Boulders", of = { { piece = "Boulder", at = on(-3, -3, 20) }, { piece = "Boulder", at = on(4, 4, 80) } } },
	} },
	{ name = "Engine", at = CFrame.new(-27, 0, 18), of = {
		{ name = "Wreck", of = { { piece = "Wreck", at = on(0, 0, 40) } } },
		{ name = "Wall", of = { { piece = "BrokenWall", at = on(0, 0, 25) } } },
		{ name = "Boulder", of = { { piece = "Boulder", at = on(0, 0, 70) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "South", at = CFrame.new(14, 0, 28), of = {
		{ name = "Wreck", of = { { piece = "Wreck", at = on(0, 0, -20) } } },
		{ name = "Wall", of = { { piece = "BrokenWall", at = on(0, 0, 15) } } },
		{ name = "Boulder", of = { { piece = "Boulder", at = on(0, 0, 30) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Back", at = CFrame.new(-28, 0, -1), of = {
		{ name = "Wall", of = { { piece = "BrokenWall", at = on(0, 0, 69) } } },
		{ name = "Boulder", of = { { piece = "Boulder", at = on(-1, 0, 10) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Rock", at = CFrame.new(-10, 0, -37), of = {
		{ name = "Boulder", of = { { piece = "Boulder", at = CFrame.identity } } },
		{ name = "Wall", of = { { piece = "BrokenWall", at = on(0, 0, 10) } } },
		{ name = "Free", of = {} },
	} },
}
local FIRE, BLAST = Vector3.new(6, 7, 6), Vector3.new(14, 7, 14)
local fires: { Schema.Trap } = {}
for i, at in {
	CFrame.new(9, 0, -9), CFrame.new(-13.5, 0, -9), CFrame.new(-18, 0, 8), CFrame.new(0, 0, 24), CFrame.new(22, 0, 17.2), CFrame.new(-37, 0, 10), CFrame.new(24, 0, -25),
} do
	fires[i] = { id = `Vent{i}`, kind = "FireVent", at = at, size = FIRE, turn = i * 0.618 % 1 }
end
local drums: { Schema.Trap } = {
	{ id = "BlastMiddle", kind = "Drum", at = CFrame.new(9.5, 0, 12.3), size = BLAST, of = "DrumMiddle" },
	{ id = "BlastNorth", kind = "Drum", at = CFrame.new(-15.5, 0, -26.5), size = BLAST, of = "DrumNorth" },
	{ id = "BlastSouth", kind = "Drum", at = CFrame.new(-13, 0, 27.4), size = BLAST, of = "DrumSouth" },
}
local all = table.clone(fires)
for _, drum in drums do table.insert(all, drum) end

local layout: Schema.Layout = {
	name = "TheSlagworks", title = "The Slagworks",
	items = { { piece = "SlagFall", at = SLAG } } :: { Schema.Item },
	ground = ground, obstacles = obstacles, plots = plots,
	traps = {
		{ name = "Plain", of = { fires[1], fires[3] }, least = 2, most = 2, danger = 0.2 },
		{ name = "Breathing Fire", of = fires, least = 4, most = 6, danger = 0.55 },
		{ name = "Full Drums", of = { drums[1], drums[2], drums[3], fires[1], fires[6] }, least = 3, most = 5, danger = 0.6 },
		{ name = "Everything Burns", of = all, least = 6, most = 8, danger = 0.9 },
	},
	entrances = {
		{ "SouthGate", "NorthGate" }, { "SouthGate", "NorthGate", "WestGate" }, { "WestGate", "EastCleft", "SouthCleft" },
		{ "SouthGate", "NorthGate", "EastCleft", "WestCleft" }, { "NorthGate", "WestCleft", "SouthCleft", "NorthCleft" },
	},
	starts = {
		CFrame.new(-3, 0, -12), CFrame.new(3, 0, -4), CFrame.new(-19, 0, -3), CFrame.new(20, 0, 8),
		CFrame.new(-2, 0, 33), CFrame.new(24.5, 0, 36), CFrame.new(-38, 0, -8), CFrame.new(-23, 0, 33),
	},
}
return layout
