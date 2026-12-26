--!strict
-- The Broken Colosseum: a middle 48 studs wide where nothing stands, and round it a belt of fallen columns that cuts the outer ring
-- into chambers. In the open there is nowhere to hide; among the stones there is, but the spikes are there. Four columns still stand
-- at the edge of the open: brought down inwards they reach almost to its centre, so the open does not stay open.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local polar = Draw.polar

-- One half; the other is the same turned about, so neither of two duellists stands better.
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "FallingPillar", at = polar(45, 25), id = "Column" },
	{ piece = "FallingPillar", at = polar(135, 25), id = "Other" },
	{ piece = "LyingColumn", at = polar(20, 36.5, 72) }, -- across the belt: a chamber on either side
	{ piece = "LyingColumn", at = polar(112, 38, 12) }, -- along it: a corridor at the wall
	{ piece = "Stump", at = polar(69, 33) },
	{ piece = "Stump", at = polar(158, 31, 20) },
	{ piece = "Rubble", at = polar(29, 43.5, 30) },
	{ piece = "Rubble", at = polar(149, 40, -40) },
	{ piece = "Brazier", at = CFrame.new(-10.5, 0, 45) },
} :: { Schema.Obstacle }, 2)

local SPIKES, COLUMN = Vector3.new(8, 2.6, 8), Vector3.new(5.4, 16.2, 5.4)
local function spikes(id: string, degrees: number, radius: number, turn: number): Schema.Trap
	return { id = id, kind = "Spikes", at = polar(degrees, radius), size = SPIKES, turn = turn }
end
-- Ten places in the belt, where whoever leaves the open looks for cover.
local belt = {
	spikes("BeltA", 33, 34, 0), spikes("BeltB", 80, 41, 0.5), spikes("BeltC", 100, 31, 0.25), spikes("BeltD", 125, 43, 0.75), spikes("BeltE", 169, 40, 0),
	spikes("BeltF", 213, 34, 0.5), spikes("BeltG", 260, 41, 0), spikes("BeltH", 280, 31, 0.75), spikes("BeltI", 305, 43, 0.25), spikes("BeltJ", 349, 40, 0.5),
}
local columns: { Schema.Trap } = {}
for _, o in obstacles do
	if o.id then
		table.insert(columns, { id = `Fall{o.id}`, kind = "FallingPillar", at = o.at, size = COLUMN, of = o.id })
	end
end
local mixed = table.clone(columns)
for _, i in { 1, 3, 5, 6, 8, 10 } do
	table.insert(mixed, belt[i])
end

local layout: Schema.Layout = {
	name = "BrokenColosseum", title = "The Broken Colosseum",
	items = { { piece = "BrokenFloor", at = CFrame.identity } },
	obstacles = obstacles,
	traps = {
		{ name = "Plain", of = { belt[2], belt[7] }, least = 2, most = 2, danger = 0.2 },
		{ name = "The Belt", of = belt, least = 3, most = 5, danger = 0.55 },
		{ name = "Loose Columns", of = columns, least = 2, most = 4, danger = 0.45 },
		{ name = "Belt and Columns", of = mixed, least = 4, most = 6, danger = 0.8 },
	},
	entrances = {
		{ "South", "North" }, { "East", "West" }, { "South", "East" }, { "North", "West" }, { "South", "NorthEast", "NorthWest" }, { "North", "SouthEast", "SouthWest" },
	},
	-- A ring of eight that look outwards: whoever comes, comes over open ground.
	starts = Draw.round({ polar(22.5, 10, 180) }, 8),
	duel = Draw.round({ polar(0, 14) }, 2),
}
return layout
