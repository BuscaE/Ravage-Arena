--!strict
-- The Fallen Tower: a tower has come down across the whole basin. Nobody sees over it; there are two breaches in it, whose crust gives way
-- under weight, and the ways round its ends. What still stands sheds stones.

local Schema = require(script.Parent.Parent.Schema)

-- Along the tower, from its foot in the north-west to the south-east.
local LINE = CFrame.new(-34, 0, -22) * CFrame.Angles(0, math.rad(-29), 0)
local function lying(studs: number): CFrame
	return LINE * CFrame.new(studs, 0, 0)
end
local obstacles: { Schema.Obstacle } = {
	{ piece = "TowerFoot", at = LINE },
	{ piece = "TowerLying", at = lying(19.5) },
	{ piece = "TowerLying", at = lying(47.5) * CFrame.Angles(0, math.rad(6), 0) },
	{ piece = "TowerLying", at = lying(75.5) * CFrame.Angles(0, math.rad(-5), 0) },
	{ piece = "Ruin", at = CFrame.new(18, 0, -26) * CFrame.Angles(0, math.rad(130), 0), id = "RuinNorth" },
	{ piece = "Ruin", at = CFrame.new(-18, 0, 24) * CFrame.Angles(0, math.rad(-60), 0), id = "RuinSouth" },
	{ piece = "Boulder", at = CFrame.new(-10, 0, -33) },
	{ piece = "Boulder", at = CFrame.new(13, 0, 33) },
	{ piece = "BrokenWall", at = CFrame.new(38, 0, -7) * CFrame.Angles(0, 1.1, 0) },
	{ piece = "BrokenWall", at = CFrame.new(-37, 0, 6) * CFrame.Angles(0, 1.4, 0) },
}
local CRUST, STONES, FIRE = Vector3.new(10, 2, 10), Vector3.new(10, 10, 10), Vector3.new(6, 7, 6)
local crust: { Schema.Trap } = {
	{ id = "BreachWest", kind = "CrumblingGround", at = lying(33.5) * CFrame.new(0, 1.3, 0), size = CRUST, turn = 0 },
	{ id = "BreachEast", kind = "CrumblingGround", at = lying(61.5) * CFrame.new(0, 1.3, 0), size = CRUST, turn = 0.5 },
}
local ruins: { Schema.Trap } = {
	{ id = "StonesNorth", kind = "Ruin", at = CFrame.new(18, 0, -26) * CFrame.Angles(0, math.rad(130), 0) * CFrame.new(0, 0, -9), size = STONES, of = "RuinNorth" },
	{ id = "StonesSouth", kind = "Ruin", at = CFrame.new(-18, 0, 24) * CFrame.Angles(0, math.rad(-60), 0) * CFrame.new(0, 0, -9), size = STONES, of = "RuinSouth" },
}
local fires: { Schema.Trap } = {
	{ id = "FireNorth", kind = "FireVent", at = CFrame.new(-1, 0, -22), size = FIRE, turn = 0.2 },
	{ id = "FireSouth", kind = "FireVent", at = CFrame.new(2, 0, 15), size = FIRE, turn = 0.7 },
	{ id = "FireEast", kind = "FireVent", at = CFrame.new(29, 0, -4), size = FIRE, turn = 0.45 },
	{ id = "FireWest", kind = "FireVent", at = CFrame.new(-29, 0, 13), size = FIRE, turn = 0.95 },
}

local layout: Schema.Layout = {
	name = "FallenTower", title = "The Fallen Tower",
	obstacles = obstacles,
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
