--!strict
-- The Broken Colosseum: a middle 48 studs wide where nothing stands, and round it a belt of fallen stone that cuts the outer ring into
-- chambers. In the open there is nowhere to hide; among the stones there is, but the spikes are there. Four columns still stand at
-- the edge of the open: brought down they lie across it, so the open does not stay open.

local ColosseumRing = require(script.Parent.Parent.ColosseumRing)
local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local AWAY, at = CFrame.Angles(0, math.pi, 0), Draw.at

-- One half; the other is the same turned about, so neither of two duellists stands better. Nothing stands on the ground that a
-- column can fall on, whichever way it goes.
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "FallingPillar", at = CFrame.new(19.2, 0, 19.2), id = "Column" },
	{ piece = "FallingPillar", at = CFrame.new(19.2, 0, -19.2), id = "Other" },
	{ piece = "Rubble", at = CFrame.new(26, 0, 37.5) * CFrame.Angles(0, 0.3, 0) },
	{ piece = "Rubble", at = CFrame.new(26.6, 0, -26.6) * CFrame.Angles(0, -0.785, 0) }, -- before the side door
	{ piece = "Brazier", at = CFrame.new(-10.5, 0, 45) },
} :: { Schema.Obstacle }, 2)
-- The belt is another every time; the open and its four columns are what one knows it by.
local plots: { Schema.Plot } = {
	-- beside the way out of the gate: a chamber behind it
	{ name = "Chamber", at = CFrame.new(10.8, 0, 29.5), sides = 2, of = {
		{ name = "Column", of = { { piece = "LyingColumn", at = at(0, 0, 90) } } }, -- lying from the middle outwards
		{ name = "Pillar", of = { { piece = "Pillar", at = at(1.5, 1, 0) } } },
		{ name = "Walls", of = { { piece = "LowWall", at = at(0, -2, 90) }, { piece = "LowWall", at = at(6.5, 6, 15) } } },
		{ name = "Free", of = {} },
	} },
	-- along the wall: a corridor
	{ name = "Corridor", at = CFrame.new(41.2, 0, -15.8), sides = 2, of = {
		{ name = "Column", of = { { piece = "LyingColumn", at = at(0, 0, 95) } } },
		{ name = "Pillar", of = { { piece = "Pillar", at = at(-3.5, -1, 20) } } },
		{ name = "Stones", of = { { piece = "Rubble", at = at(0.5, -5, 60) }, { piece = "Stump", at = at(-3, 4, 10) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Side", at = CFrame.new(27.5, 0, 9), sides = 2, of = {
		{ name = "Stump", of = { { piece = "Stump", at = CFrame.identity } } },
		{ name = "Wall", of = { { piece = "LowWall", at = at(2, 0, 75) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at(1, 0, 100), breaks = true } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Gate", at = CFrame.new(10.5, 0, -26.5), sides = 2, of = {
		{ name = "Stump", of = { { piece = "Stump", at = at(0, 0, 23) } } },
		{ name = "Wall", of = { { piece = "LowWall", at = at(2.5, -1, -15) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at(1, 0, 15), breaks = true } } },
		{ name = "Free", of = {} },
	} },
}

local SPIKES, COLUMN = Vector3.new(8, 2.6, 8), Vector3.new(5.4, 16.2, 5.4)
-- Eight places in the belt, where whoever leaves the open looks for cover.
local belt: { Schema.Trap } = Draw.turned({
	{ id = "Door", kind = "Spikes", at = CFrame.new(26.1, 0, 26.1), size = SPIKES, turn = 0 },
	{ id = "Wall", kind = "Spikes", at = CFrame.new(41, 0, 11.5), size = SPIKES, turn = 0.5 },
	{ id = "Way", kind = "Spikes", at = CFrame.new(29, 0, -8.5), size = SPIKES, turn = 0.25 },
	{ id = "Stump", kind = "Spikes", at = CFrame.new(11.2, 0, -35.5), size = SPIKES, turn = 0.75 },
} :: { Schema.Trap }, 2)
local columns: { Schema.Trap } = {}
for _, o in obstacles do
	if o.id then
		table.insert(columns, { id = `Fall{o.id}`, kind = "FallingPillar", at = o.at, size = COLUMN, of = o.id })
	end
end
local mixed = table.clone(columns)
for _, i in { 1, 2, 4, 5, 6, 8 } do
	table.insert(mixed, belt[i])
end

-- The east side has burned: there the wall is open to the sky.
local items = ColosseumRing.items({ [5] = "WallGap", [7] = "WallBroken", [13] = "WallBroken" }, { [5] = false, [7] = "BannerTorn", [13] = "BannerTorn", [1] = "BannerTorn", [10] = false })
table.insert(items, { piece = "BrokenFloor", at = CFrame.identity })

local layout: Schema.Layout = {
	name = "BrokenColosseum", title = "The Broken Colosseum",
	items = items,
	obstacles = obstacles, plots = plots,
	traps = {
		{ name = "Plain", of = { belt[2], belt[6] }, least = 2, most = 2, danger = 0.2 },
		{ name = "The Belt", of = belt, least = 3, most = 5, danger = 0.55 },
		{ name = "Loose Columns", of = columns, least = 2, most = 4, danger = 0.45 },
		{ name = "Belt and Columns", of = mixed, least = 4, most = 6, danger = 0.8 },
	},
	entrances = {
		{ "South", "North" }, { "East", "West" }, { "South", "East" }, { "North", "West" }, { "South", "NorthEast", "NorthWest" }, { "North", "SouthEast", "SouthWest" },
	},
	-- Two for every gate, looking at it: whoever comes, comes over open ground.
	starts = Draw.round({ CFrame.new(-3.5, 0, 10) * AWAY, CFrame.new(3.5, 0, 10) * AWAY }, 4),
	duel = Draw.round({ CFrame.new(0, 0, 12) }, 2),
}
return layout
