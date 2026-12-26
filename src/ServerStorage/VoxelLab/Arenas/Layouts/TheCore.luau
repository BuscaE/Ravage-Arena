--!strict
-- The Core: one round deck, and the core in its middle that nobody sees through. Everything runs in a ring between the core and the edge;
-- barriers cut the ring, beams sweep along it, and outside is nothing.

local Draw = require(script.Parent.Parent.Draw)
local NexusGround = require(script.Parent.Parent.NexusGround)
local Schema = require(script.Parent.Parent.Schema)

local ACROSS = CFrame.Angles(0, math.pi / 2, 0)
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "Generator", at = CFrame.new(15.5, 0, 18.5) * CFrame.Angles(0, math.rad(-45), 0) },
	{ piece = "GlassScreen", at = CFrame.new(-18.5, 0, 20.5) * CFrame.Angles(0, math.rad(-45), 0) },
	{ piece = "Console", at = CFrame.new(-9.5, 0, 15) * ACROSS },
} :: { Schema.Obstacle }, 2)
table.insert(obstacles, { piece = "Core", at = CFrame.identity })

local FLOOR, FIELD, SWEEP = Vector3.new(10, 1, 10), Vector3.new(16, 8, 1), Vector3.new(20, 5, 24)
local floors: { Schema.Trap } = Draw.turned({
	{ id = "Gate", kind = "ElectricFloor", at = CFrame.new(0, 0, 16.5), size = FLOOR, turn = 0 },
} :: { Schema.Trap }, 2)
local fields: { Schema.Trap } = Draw.turned({
	{ id = "Field", kind = "Barrier", at = CFrame.new(9, 0, 21.3) * ACROSS, size = FIELD, turn = 0.5 },
} :: { Schema.Trap }, 2)
local sweeps: { Schema.Trap } = Draw.turned({
	{ id = "Sweep", kind = "Sweep", at = CFrame.new(19, 0, 0), size = SWEEP, turn = 0.15 },
} :: { Schema.Trap }, 2)
sweeps[2].turn = 0.65

local layout: Schema.Layout = {
	name = "TheCore", title = "The Core",
	items = { { piece = "CoreDeck", at = CFrame.identity } },
	ground = NexusGround.with(NexusGround.octagon(30), 30, 0, 30),
	obstacles = obstacles,
	traps = {
		{ name = "Plain", of = { floors[1], floors[2] }, least = 2, most = 2, danger = 0.2 },
		{ name = "Cut Ring", of = { fields[1], fields[2], floors[1], floors[2] }, least = 3, most = 4, danger = 0.5 },
		{ name = "Beams", of = { sweeps[1], sweeps[2], floors[1], floors[2] }, least = 2, most = 4, danger = 0.6 },
		{ name = "Overload", of = { sweeps[1], sweeps[2], fields[1], fields[2], floors[1], floors[2] }, least = 5, most = 6, danger = 0.9 },
	},
	entrances = {
		{ "South", "North" }, { "South", "East", "North", "West" }, { "East", "West" }, { "South", "North", "SouthRight", "SouthLeft", "NorthRight", "NorthLeft" },
		{ "East", "West", "SouthRight", "NorthRight" },
	},
	starts = Draw.round({ CFrame.new(4.5, 0, 24.5), CFrame.new(-2.5, 0, 25), CFrame.new(-9, 0, 24), CFrame.new(22, 0, 14.6) }, 2),
	duel = Draw.round({ CFrame.new(-2.5, 0, 25) }, 2),
}
return layout
