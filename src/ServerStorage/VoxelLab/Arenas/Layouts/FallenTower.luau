--!strict
-- The Fallen Tower: a tower has come down across the whole basin. Nobody sees over it; there are two breaches in it, whose crust gives way
-- under weight, and the ways round its ends. What still stands sheds stones. One of its three parts may have gone to pieces.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local at = Draw.at

-- Along the tower, from its foot in the north-west to the south-east.
local LINE = CFrame.new(-34, 0, -22) * CFrame.Angles(0, math.rad(-29), 0)
local function lying(studs: number): CFrame
	return LINE * CFrame.new(studs, 0, 0)
end
local obstacles: { Schema.Obstacle } = {
	{ piece = "TowerFoot", at = LINE },
	{ piece = "TowerLying", at = lying(19.5) },
	{ piece = "Ruin", at = CFrame.new(18, 0, -26) * CFrame.Angles(0, math.rad(130), 0), id = "RuinNorth" },
	{ piece = "Ruin", at = CFrame.new(-18, 0, 24) * CFrame.Angles(0, math.rad(-50), 0), id = "RuinSouth" },
}
-- The foot of the tower, its first part and the two ruins are always there. Where one sees through the rest of it, whether both breaches are
-- open, and what cover there is on either side, is another matter every time.
local MIDDLE: Schema.Obstacle = { piece = "TowerLying", at = CFrame.new(47.5, 0, 0) * CFrame.Angles(0, math.rad(6), 0) }
local LAST: Schema.Obstacle = { piece = "TowerLying", at = CFrame.new(75.5, 0, 0) * CFrame.Angles(0, math.rad(-5), 0) }
local plots: { Schema.Plot } = {
	{ name = "Tower", at = LINE, of = {
		{ name = "Whole", of = { MIDDLE, LAST }, often = 2 },
		{ name = "Broken", of = { LAST, { piece = "BrokenWall", at = at(44.5, 1.5, 100) }, { piece = "Boulder", at = at(52, -2, 40) } } },
		{ name = "Short", of = { MIDDLE, { piece = "BrokenWall", at = at(72, -1, 70) }, { piece = "Boulder", at = at(80, 2, 15) } } },
	} },
	{ name = "BreachWest", at = lying(33.5), of = {
		{ name = "Free", of = {} },
		{ name = "Barred", of = { { piece = "Barricade", at = at(0, 0, 0), breaks = true } }, closes = true },
		{ name = "Rubble", of = { { piece = "Rubble", at = at(0, 4, 0) } }, mirror = true },
	} },
	{ name = "BreachEast", at = lying(61.5), of = {
		{ name = "Free", of = {} },
		{ name = "Barred", of = { { piece = "Barricade", at = at(0, 0, 0), breaks = true } }, closes = true },
		{ name = "Rubble", of = { { piece = "Rubble", at = at(0, -4, 0) } }, mirror = true },
	} },
	{ name = "North", at = CFrame.new(-10, 0, -33), of = {
		{ name = "Boulder", of = { { piece = "Boulder", at = CFrame.identity } } },
		{ name = "Wreck", of = { { piece = "Wreck", at = at(0, 0, 15) } } },
		{ name = "Wall", of = { { piece = "BrokenWall", at = at(0, 0, -20) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "South", at = CFrame.new(13, 0, 33), of = {
		{ name = "Boulder", of = { { piece = "Boulder", at = CFrame.identity } } },
		{ name = "Wreck", of = { { piece = "Wreck", at = at(0, 0, -10) } } },
		{ name = "Wall", of = { { piece = "BrokenWall", at = at(0, 0, 20) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "East", at = CFrame.new(38, 0, -7), of = {
		{ name = "Wall", of = { { piece = "BrokenWall", at = at(0, 0, 63) } } },
		{ name = "Boulder", of = { { piece = "Boulder", at = at(1, 0, 40) } } },
		{ name = "Wreck", of = { { piece = "Wreck", at = at(0, 0, 100) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "West", at = CFrame.new(-37, 0, 6), of = {
		{ name = "Wall", of = { { piece = "BrokenWall", at = at(0, 0, 80) } } },
		{ name = "Boulder", of = { { piece = "Boulder", at = at(0, 0, 20) } } },
		{ name = "Wreck", of = { { piece = "Wreck", at = at(0, 0, 75) } } },
		{ name = "Free", of = {} },
	} },
}
local CRUST, STONES, FIRE = Vector3.new(10, 2, 8), Vector3.new(10, 10, 10), Vector3.new(6, 7, 6)
local crust: { Schema.Trap } = {
	{ id = "BreachWest", kind = "CrumblingGround", at = lying(33.5) * CFrame.new(0, 1.3, 0), size = CRUST, turn = 0 },
	{ id = "BreachEast", kind = "CrumblingGround", at = lying(61.5) * CFrame.new(0, 1.3, 0), size = CRUST, turn = 0.5 },
}
local ruins: { Schema.Trap } = {
	{ id = "StonesNorth", kind = "Ruin", at = CFrame.new(18, 0, -26) * CFrame.Angles(0, math.rad(130), 0) * CFrame.new(0, 0, -9), size = STONES, of = "RuinNorth" },
	{ id = "StonesSouth", kind = "Ruin", at = CFrame.new(-18, 0, 24) * CFrame.Angles(0, math.rad(-50), 0) * CFrame.new(0, 0, -9), size = STONES, of = "RuinSouth" },
}
local fires: { Schema.Trap } = {
	{ id = "FireNorth", kind = "FireVent", at = CFrame.new(-1, 0, -22), size = FIRE, turn = 0.2 },
	{ id = "FireSouth", kind = "FireVent", at = CFrame.new(2, 0, 15), size = FIRE, turn = 0.7 },
	{ id = "FireEast", kind = "FireVent", at = CFrame.new(29, 0, -4), size = FIRE, turn = 0.95 },
	{ id = "FireWest", kind = "FireVent", at = CFrame.new(-29, 0, 13), size = FIRE, turn = 0.45 },
}

local layout: Schema.Layout = {
	name = "FallenTower", title = "The Fallen Tower",
	obstacles = obstacles, plots = plots,
	traps = {
		{ name = "Plain", of = { fires[1], fires[2] }, least = 2, most = 2, danger = 0.15 },
		{ name = "Thin Crust", of = { crust[1], crust[2], fires[1], fires[2] }, least = 3, most = 4, danger = 0.45 },
		{ name = "Nothing Stands", of = { ruins[1], ruins[2], crust[1], crust[2] }, least = 3, most = 4, danger = 0.6 },
		{ name = "Last Day", of = { ruins[1], ruins[2], crust[1], crust[2], fires[1], fires[2], fires[3], fires[4] }, least = 5, most = 7, danger = 0.85 },
	},
	entrances = {
		{ "SouthGate", "NorthGate" }, { "SouthGate", "NorthGate", "WestGate" }, { "WestGate", "EastCleft", "SouthCleft" },
		{ "SouthGate", "NorthGate", "EastCleft", "WestCleft" }, { "NorthGate", "WestCleft", "SouthCleft", "NorthCleft" },
	},
	starts = {
		CFrame.new(-12, 0, -22), CFrame.new(8, 0, -10), CFrame.new(20, 0, -10), CFrame.new(32, 0, 4),
		CFrame.new(-22, 0, 4), CFrame.new(-14, 0, 6), CFrame.new(6, 0, 24), CFrame.new(20, 0, 26),
	},
}
return layout
