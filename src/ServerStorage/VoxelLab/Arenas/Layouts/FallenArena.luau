--!strict
-- The Fallen Arena: the south side has come down and buried its gate. A fallen column divides the ground from one platform to the
-- other: one gap in the middle, or the long way round behind the platforms. These are 5 high and have one ramp each, on opposite
-- sides of the column, so whoever is up there sees both halves and can be shut in. Stones still fall.

local ColosseumRing = require(script.Parent.Parent.ColosseumRing)
local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local polar, at_ = Draw.polar, Draw.at

local SLOPE = math.atan2(5, 16) -- of the ramps: 5 up on 16
local WEST = CFrame.new(-27, 0, 7) * CFrame.Angles(0, math.pi / 2, 0) -- its ramp leads north
local EAST = CFrame.Angles(0, math.pi, 0) * WEST
local ground: { Schema.Slab } = { { at = CFrame.identity, size = Vector3.new(154, 20, 154), look = "Paving" } }
-- What brought the south gate down took the upper wall on both sides of it along.
local items = ColosseumRing.items(
	{ [15] = "WallGap", [1] = "WallGap", [13] = "WallBroken", [3] = "WallBroken", [9] = "WallBroken" },
	{ [15] = false, [1] = false, [14] = false, [2] = "BannerTorn", [3] = "BannerTorn", [13] = false, [9] = "BannerTorn", [6] = false }
)
table.insert(items, { piece = "FallenFloor", at = CFrame.identity })
for _, at in { WEST, EAST } do -- as the piece Dais draws their edges
	table.insert(ground, { at = at * CFrame.new(0, 5, 0), size = Vector3.new(20, 5, 14), look = "Stone" })
	table.insert(ground, { at = at * CFrame.new(18, 2.5, 0) * CFrame.Angles(0, 0, -SLOPE), size = Vector3.new(math.sqrt(16 * 16 + 5 * 5), 5, 10), look = "Stone" })
	table.insert(items, { piece = "Dais", at = at })
end

local obstacles: { Schema.Obstacle } = {
	{ piece = "Collapse", at = polar(0, 50.27) },
	-- The column that divides the ground, with the gap in the middle.
	{ piece = "LyingColumn", at = CFrame.new(-11.6, 0, 0.8) * CFrame.Angles(0, math.rad(5), 0) },
	{ piece = "LyingColumn", at = CFrame.new(11.6, 0, -0.8) * CFrame.Angles(0, math.rad(185), 0) },
	-- What has slid down from the south side, thinning out towards the middle.
	{ piece = "Rubble", at = CFrame.new(-11, 0, 37) * CFrame.Angles(0, 0.5, 0) }, { piece = "Rubble", at = CFrame.new(5, 0, 33) * CFrame.Angles(0, 2.2, 0) },
	{ piece = "FallingPillar", at = CFrame.new(0, 0, -27) * CFrame.Angles(0, math.rad(45), 0), id = "North" },
	{ piece = "Brazier", at = CFrame.new(10.5, 0, -45) }, { piece = "Brazier", at = CFrame.new(-45, 0, -10.5) }, { piece = "Brazier", at = CFrame.new(45, 0, 10.5) },
}

-- The column, the platforms and the buried gate are always there. How far the stones have come, and what still stands, is another matter
-- every time.
local plots: { Schema.Plot } = {
	{ name = "Slide", at = CFrame.new(-6, 0, 24), of = {
		{ name = "Rubble", of = { { piece = "Rubble", at = at_(0, 0, 69) } } },
		{ name = "Column", of = { { piece = "LyingColumn", at = at_(4, 1, 20) } } },
		{ name = "Stumps", of = { { piece = "Stump", at = at_(-1, -2, 10) }, { piece = "Stump", at = at_(7, 1, 50) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "West", at = CFrame.new(-17, 0, 27), of = {
		{ name = "Stump", of = { { piece = "Stump", at = at_(0, 0, 17) } } },
		{ name = "Pillar", of = { { piece = "Pillar", at = at_(-1, 0, 10) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at_(-1, 0, 215), breaks = true } } },
		{ name = "Free", of = {} },
	} },
	{ name = "South", at = CFrame.new(23, 0, 37), of = {
		{ name = "Rubble", of = { { piece = "Rubble", at = at_(0, 0, -23) } } },
		{ name = "Column", of = { { piece = "LyingColumn", at = at_(1, -1, 30) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at_(0, 0, 150), breaks = true } } },
		{ name = "Free", of = {} },
	} },
	{ name = "North", at = CFrame.new(16, 0, -28), of = {
		{ name = "Stump", of = { { piece = "Stump", at = at_(0, 0, 57) } } },
		{ name = "Pillar", of = { { piece = "Pillar", at = at_(2, -1, 0) } } },
		{ name = "Wall", of = { { piece = "LowWall", at = at_(2, -1, 25) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Corner", at = CFrame.new(-17, 0, -34), of = {
		{ name = "Free", of = {} },
		{ name = "Pillar", of = { { piece = "Pillar", at = at_(0, 0, 25) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at_(0, 0, 25), breaks = true } } },
		{ name = "Rubble", of = { { piece = "Rubble", at = at_(0, 0, 40) }, { piece = "Rubble", at = at_(-6, 3, -20) } } },
	} },
}

local STONE, SPIKES, COLUMN = Vector3.new(7, 7, 7), Vector3.new(8, 2.6, 8), Vector3.new(5.4, 16.2, 5.4)
local stones: { Schema.Trap } = {}
for i, at in {
	CFrame.new(0, 0, 13), CFrame.new(0, 0, -12.5), CFrame.new(-21.5, 0, 37.5), CFrame.new(13.2, 0, 40.8), CFrame.new(-40.5, 0, 15), CFrame.new(40.5, 0, -15),
	CFrame.new(-38.5, 0, -20), CFrame.new(38.5, 0, 20), WEST * CFrame.new(-4, 5, 0), EAST * CFrame.new(-4, 5, 0),
} do
	stones[i] = { id = `Stone{i}`, kind = "FallingStone", at = at, size = STONE, turn = i * 0.618 % 1 }
end
local north: Schema.Trap = { id = "FallNorth", kind = "FallingPillar", at = CFrame.new(0, 0, -27) * CFrame.Angles(0, math.rad(45), 0), size = COLUMN, of = "North" }
-- At the foot of the ramps: the way up has its price.
local feet: { Schema.Trap } = {
	{ id = "FootWest", kind = "Spikes", at = WEST * CFrame.new(30.5, 0, 0), size = SPIKES, turn = 0 },
	{ id = "FootEast", kind = "Spikes", at = EAST * CFrame.new(30.5, 0, 0), size = SPIKES, turn = 0.5 },
}

local layout: Schema.Layout = {
	name = "FallenArena", title = "The Fallen Arena",
	items = items, obstacles = obstacles, plots = plots, ground = ground,
	traps = {
		{ name = "Plain", of = { stones[1], stones[2] }, least = 2, most = 2, danger = 0.2 },
		{ name = "Stones", of = stones, least = 4, most = 6, danger = 0.6 },
		{ name = "The Price of Height", of = { feet[1], feet[2], stones[9], stones[10], stones[1], stones[2] }, least = 3, most = 5, danger = 0.7 },
		{ name = "Nothing Holds", of = { north, feet[1], feet[2], stones[1], stones[3], stones[4], stones[5], stones[6], stones[7], stones[8] }, least = 5, most = 7, danger = 0.85 },
	},
	entrances = {
		{ "East", "West" }, { "North", "SouthEast", "SouthWest" }, { "North", "East" }, { "North", "West" }, { "East", "West", "NorthEast", "NorthWest" },
	},
	-- Four on either side of the column, all looking north, from where most of them come.
	starts = {
		CFrame.new(-14, 0, -8), CFrame.new(-7.5, 0, -8.5), CFrame.new(7.5, 0, -8.5), CFrame.new(14, 0, -8),
		CFrame.new(-14, 0, 9), CFrame.new(-7.5, 0, 9), CFrame.new(7.5, 0, 9), CFrame.new(14, 0, 9),
	},
}
return layout
