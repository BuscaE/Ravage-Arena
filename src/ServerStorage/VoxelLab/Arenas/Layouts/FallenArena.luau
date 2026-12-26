--!strict
-- The Fallen Arena: the south side has come down and buried its gate. Two platforms, 5 high, face each other across a middle that a
-- broken column divides; each has one ramp, so whoever is up there can be shut in as well as looked up to. Stones still fall.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local polar = Draw.polar

local SLOPE = math.atan2(5, 16) -- of the ramps: 5 up on 16
local WEST = CFrame.new(-27, 0, 3) * CFrame.Angles(0, math.pi / 2, 0) -- its ramp leads north
local EAST = CFrame.Angles(0, math.pi, 0) * WEST
local ground: { Schema.Slab } = { { at = CFrame.identity, size = Vector3.new(154, 20, 154), look = "Paving" } }
local items: { Schema.Item } = { { piece = "FallenFloor", at = CFrame.identity } }
for _, at in { WEST, EAST } do -- as the piece Dais draws their edges
	table.insert(ground, { at = at * CFrame.new(0, 5, 0), size = Vector3.new(20, 5, 14), look = "Stone" })
	table.insert(ground, { at = at * CFrame.new(18, 2.5, 0) * CFrame.Angles(0, 0, -SLOPE), size = Vector3.new(math.sqrt(16 * 16 + 5 * 5), 5, 10), look = "Stone" })
	table.insert(items, { piece = "Dais", at = at })
end

local obstacles: { Schema.Obstacle } = {
	{ piece = "Collapse", at = polar(0, 50.27) },
	-- The column that divides the middle, with a gap that one body fills.
	{ piece = "LyingColumn", at = CFrame.new(-7.5, 0, -7) * CFrame.Angles(0, math.rad(-38), 0) },
	{ piece = "LyingColumn", at = CFrame.new(8, 0, 8) * CFrame.Angles(0, math.rad(142), 0) },
	-- What has slid down from the south side, thinning out towards the middle.
	{ piece = "Rubble", at = CFrame.new(-10, 0, 37) * CFrame.Angles(0, 0.5, 0) }, { piece = "Rubble", at = CFrame.new(7, 0, 33) * CFrame.Angles(0, 2.2, 0) },
	{ piece = "Rubble", at = CFrame.new(-6, 0, 25) * CFrame.Angles(0, 1.2, 0) }, { piece = "Rubble", at = CFrame.new(22, 0, 38) * CFrame.Angles(0, -0.4, 0) },
	{ piece = "Stump", at = CFrame.new(-24, 0, 32) * CFrame.Angles(0, 0.3, 0) },
	{ piece = "Stump", at = CFrame.new(9, 0, -25) * CFrame.Angles(0, 1, 0) },
	{ piece = "FallingPillar", at = CFrame.new(-10, 0, -31) * CFrame.Angles(0, math.rad(20), 0), id = "North" },
	{ piece = "FallingPillar", at = CFrame.new(21, 0, 25) * CFrame.Angles(0, math.rad(35), 0), id = "South" },
	{ piece = "Brazier", at = CFrame.new(10.5, 0, -45) }, { piece = "Brazier", at = CFrame.new(-45, 0, -10.5) }, { piece = "Brazier", at = CFrame.new(45, 0, 10.5) },
}

local STONE, SPIKES, COLUMN = Vector3.new(7, 7, 7), Vector3.new(8, 2.6, 8), Vector3.new(5.4, 16.2, 5.4)
local stones: { Schema.Trap } = {}
for i, at in {
	CFrame.new(0, 0, 17), CFrame.new(-15, 0, 40), CFrame.new(14, 0, 40.5), CFrame.new(-41, 0, 8), CFrame.new(41, 0, -8),
	CFrame.new(1, 0, -17), CFrame.new(-26, 0, -31), CFrame.new(27, 0, -32), WEST * CFrame.new(-4, 5, 0), EAST * CFrame.new(-4, 5, 0),
} do
	stones[i] = { id = `Stone{i}`, kind = "FallingStone", at = at, size = STONE, turn = i * 0.618 % 1 }
end
local columns: { Schema.Trap } = {
	{ id = "FallNorth", kind = "FallingPillar", at = obstacles[10].at, size = COLUMN, of = "North" },
	{ id = "FallSouth", kind = "FallingPillar", at = obstacles[11].at, size = COLUMN, of = "South" },
}
-- At the foot of the ramps: the way up has its price.
local feet: { Schema.Trap } = {
	{ id = "FootWest", kind = "Spikes", at = WEST * CFrame.new(31, 0, 0), size = SPIKES, turn = 0 },
	{ id = "FootEast", kind = "Spikes", at = EAST * CFrame.new(31, 0, 0), size = SPIKES, turn = 0.5 },
}

local layout: Schema.Layout = {
	name = "FallenArena", title = "The Fallen Arena",
	items = items, obstacles = obstacles, ground = ground,
	traps = {
		{ name = "Plain", of = { stones[1], stones[6] }, least = 2, most = 2, danger = 0.2 },
		{ name = "Stones", of = stones, least = 4, most = 6, danger = 0.6 },
		{ name = "The Price of Height", of = { feet[1], feet[2], stones[9], stones[10], columns[1], columns[2] }, least = 3, most = 5, danger = 0.7 },
		{ name = "Nothing Holds", of = { columns[1], columns[2], stones[1], stones[4], stones[5], stones[6], stones[7], stones[8] }, least = 5, most = 7, danger = 0.85 },
	},
	entrances = {
		{ "East", "West" }, { "North", "SouthEast", "SouthWest" }, { "North", "East" }, { "North", "West" }, { "East", "West", "NorthEast", "NorthWest" },
	},
	-- Four on either side of the column, all looking north, from where most of them come.
	starts = {
		CFrame.new(-13, 0, -15), CFrame.new(-6, 0, -20), CFrame.new(3, 0, -9.5), CFrame.new(12, 0, -13),
		CFrame.new(-13, 0, 10), CFrame.new(-10, 0, 17), CFrame.new(-2, 0, 9), CFrame.new(12, 0, 19),
	},
}
return layout
