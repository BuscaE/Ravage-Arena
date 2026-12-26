--!strict
-- Twin Decks: two decks with the shaft between them, joined by one wide bridge and two narrow ones. Whoever holds the wide one holds the
-- middle, until its barrier shuts; the narrow ones are quick, and one good blow ends there.

local Draw = require(script.Parent.Parent.Draw)
local NexusGround = require(script.Parent.Parent.NexusGround)
local Schema = require(script.Parent.Parent.Schema)

local ACROSS = CFrame.Angles(0, math.pi / 2, 0)
local deck = NexusGround.deck
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "Generator", at = CFrame.new(-29.5, 0, -17.5) },
	{ piece = "Generator", at = CFrame.new(-36.5, 0, 17) * ACROSS },
	{ piece = "GlassScreen", at = CFrame.new(-19.4, 0, 18.2) * ACROSS },
	{ piece = "Console", at = CFrame.new(-11, 0, 14) * ACROSS },
	{ piece = "Console", at = CFrame.new(-30, 0, -25.8) },
} :: { Schema.Obstacle }, 2)

local FLOOR, FIELD, SWEEP = Vector3.new(10, 1, 10), Vector3.new(16, 8, 1), Vector3.new(20, 5, 24)
local fields: { Schema.Trap } = Draw.turned({
	{ id = "Bridge", kind = "Barrier", at = CFrame.new(-9.2, 0, 0) * ACROSS, size = FIELD, turn = 0 },
} :: { Schema.Trap }, 2)
local floors: { Schema.Trap } = Draw.turned({
	{ id = "Narrow", kind = "ElectricFloor", at = CFrame.new(-14, 0, -18), size = FLOOR, turn = 0.25 },
	{ id = "Deck", kind = "ElectricFloor", at = CFrame.new(-27, 0, 19), size = FLOOR, turn = 0.6 },
} :: { Schema.Trap }, 2)
local sweeps: { Schema.Trap } = Draw.turned({
	{ id = "Sweep", kind = "Sweep", at = CFrame.new(-30, 0, 0), size = SWEEP, turn = 0.4 },
} :: { Schema.Trap }, 2)

local layout: Schema.Layout = {
	name = "TwinDecks", title = "Twin Decks",
	items = { { piece = "TwinDeck", at = CFrame.identity } },
	ground = NexusGround.with({
		deck(-25, 0, 34, 56), deck(25, 0, 34, 56),
		deck(0, 0, 16, 10), deck(0, 21.5, 16, 5), deck(0, -21.5, 16, 5),
	}, 28, 18, 42),
	obstacles = obstacles,
	traps = {
		{ name = "Plain", of = fields, least = 2, most = 2, danger = 0.15 },
		{ name = "No Easy Bridge", of = { fields[1], fields[2], floors[1], floors[3] }, least = 3, most = 4, danger = 0.5 },
		{ name = "Live Decks", of = floors, least = 3, most = 4, danger = 0.55 },
		{ name = "Overload", of = { fields[1], fields[2], floors[1], floors[2], floors[3], floors[4], sweeps[1], sweeps[2] }, least = 5, most = 7, danger = 0.9 },
	},
	entrances = {
		{ "South", "North" }, { "South", "East", "North", "West" }, { "East", "West" }, { "South", "North", "SouthRight", "SouthLeft", "NorthRight", "NorthLeft" },
		{ "East", "West", "SouthRight", "NorthRight" },
	},
	starts = Draw.round({
		CFrame.new(-37, 0, -22) * CFrame.Angles(0, -math.pi / 2, 0), CFrame.new(-22, 0, -21) * CFrame.Angles(0, -math.pi / 2, 0),
		CFrame.new(-15, 0, 23) * CFrame.Angles(0, -math.pi / 2, 0), CFrame.new(-37, 0, 25.5) * CFrame.Angles(0, -math.pi / 2, 0),
	}, 2),
	duel = Draw.round({ CFrame.new(-16, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0) }, 2),
}
return layout
