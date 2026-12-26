--!strict
-- The Crater: the middle has been blown out, 48 across and 4 deep. Below there is room to fight and fire in the ground; whoever stands on
-- the rim strikes down at the others, and has rubble at the back.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local polar = Draw.polar
local RIM, FOOT, DEEP = 24, 10.5, 4
local SLOPE = math.atan2(DEEP, RIM - FOOT) -- 16.5 degrees

-- Round an octagonal hole: eight slabs that each begin at its rim, eight that lean down from there, and the ground below.
local ground: { Schema.Slab } = { { at = CFrame.new(0, -DEEP, 0), size = Vector3.new(24, 4, 24), look = "Scorched" } }
for k = 0, 7 do
	table.insert(ground, { at = polar(45 * k, RIM + 38), size = Vector3.new(80, 16, 76), look = "Scorched" })
	table.insert(ground, {
		at = polar(45 * k, (RIM + FOOT) / 2) * CFrame.new(0, -DEEP / 2, 0) * CFrame.Angles(-SLOPE, 0, 0), look = "Ash",
		size = Vector3.new(2 * RIM * math.tan(math.pi / 8), 3, math.sqrt((RIM - FOOT) ^ 2 + DEEP ^ 2)),
	})
end

local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "BrokenWall", at = polar(38, 36) * CFrame.Angles(0, 0.35, 0) },
	{ piece = "Boulder", at = polar(76, 40) },
	{ piece = "BrokenWall", at = polar(112, 33) * CFrame.Angles(0, -0.5, 0) },
	{ piece = "Boulder", at = polar(158, 34) * CFrame.Angles(0, 1, 0) },
	{ piece = "Boulder", at = polar(20, 6) * CFrame.new(0, -DEEP, 0) },
} :: { Schema.Obstacle }, 2)

local FIRE = Vector3.new(6, 7, 6)
local fires: { Schema.Trap } = Draw.turned({
	{ id = "Below", kind = "FireVent", at = CFrame.new(6.4, -DEEP, -5), size = FIRE, turn = 0 },
	{ id = "Rim", kind = "FireVent", at = polar(60, 31), size = FIRE, turn = 0.4 },
	{ id = "Wall", kind = "FireVent", at = polar(138, 37), size = FIRE, turn = 0.75 },
} :: { Schema.Trap }, 2)
fires[4].turn, fires[5].turn, fires[6].turn = 0.5, 0.9, 0.25

local layout: Schema.Layout = {
	name = "TheCrater", title = "The Crater",
	items = { { piece = "CraterRim", at = CFrame.identity } },
	ground = ground, obstacles = obstacles,
	traps = {
		{ name = "Plain", of = { fires[1], fires[4] }, least = 2, most = 2, danger = 0.2 },
		{ name = "Burning Rim", of = { fires[2], fires[3], fires[5], fires[6] }, least = 3, most = 4, danger = 0.45 },
		{ name = "Breathing Ground", of = fires, least = 4, most = 6, danger = 0.75 },
	},
	entrances = {
		{ "SouthGate", "NorthGate" }, { "SouthGate", "NorthGate", "WestGate" }, { "WestGate", "EastCleft", "SouthCleft" },
		{ "SouthGate", "NorthGate", "EastCleft", "WestCleft" }, { "NorthGate", "WestCleft", "SouthCleft", "NorthCleft" },
	},
	starts = Draw.round({ polar(12, 28), polar(-14, 29), polar(88, 28), polar(0, 17) * CFrame.new(0, -1.93, 0) }, 2),
	duel = Draw.round({ polar(0, 17) * CFrame.new(0, -1.93, 0) }, 2),
}
return layout
