--!strict
-- The Grid: nine plates with gaps between them. The current wanders over seven of them, so that no place is good for long; two corners have
-- none, but there a generator fills the corner and the edge is near. A gap can be jumped, a bridge walked. Of the four holes in the middle one
-- or two may be shut by a hatch this time: other ways, and other edges to push somebody over. What comes and goes stands in the middle of a
-- plate, more than five studs from its edge, and never where the current is on.

local Draw = require(script.Parent.Parent.Draw)
local NexusGround = require(script.Parent.Parent.NexusGround)
local Schema = require(script.Parent.Parent.Schema)

local ACROSS = CFrame.Angles(0, math.pi / 2, 0)
local deck = NexusGround.deck
local PITCH, PLATE = 23, 17
local plates: { Schema.Slab }, floors: { Schema.Trap } = {}, {}
for i = -1, 1 do
	for k = -1, 1 do
		table.insert(plates, deck(i * PITCH, k * PITCH, PLATE, PLATE))
		if k < 1 then
			table.insert(plates, deck(i * PITCH, (k + 0.5) * PITCH, 8, PITCH - PLATE))
			table.insert(plates, deck((k + 0.5) * PITCH, i * PITCH, PITCH - PLATE, 8))
		end
		if i * k == 1 then continue end -- the corners with a generator
		table.insert(floors, {
			id = `Plate{#floors + 1}`, kind = "ElectricFloor", at = CFrame.new(i * PITCH, 0, k * PITCH), size = Vector3.new(10, 1, 10), turn = #floors * 0.618 % 1,
		})
	end
end
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "Generator", at = CFrame.new(-28.6, 0, -28.6) * CFrame.Angles(0, math.rad(45), 0) },
	{ piece = "Console", at = CFrame.new(-7, 0, 29.6) },
	{ piece = "Console", at = CFrame.new(29.6, 0, 7) * ACROSS },
} :: { Schema.Obstacle }, 2)
local PLATE_SETS: { Schema.Props } = {
	{ name = "Free", of = {} },
	{ name = "Pylon", of = { { piece = "Pylon", at = CFrame.identity } } },
	{ name = "Consoles", of = { { piece = "Console", at = Draw.at(0, -1.3) }, { piece = "Console", at = Draw.at(0, 1.3, 180) } } }, -- back to back
}
local GAP = PITCH - PLATE
local plots: { Schema.Plot } = {
	{ name = "Hole", at = CFrame.new(PITCH / 2, 0, PITCH / 2), sides = 4, keeps = 2, of = {
		{ name = "Open", of = {}, ground = {}, often = 2 },
		{ name = "Shut", of = {}, items = { { piece = "GridLid", at = CFrame.identity } }, ground = {
			{ at = CFrame.identity, size = Vector3.new(GAP, NexusGround.THICK, PITCH - 8), look = "Hatch" },
			{ at = CFrame.identity, size = Vector3.new(PITCH - 8, NexusGround.THICK, GAP), look = "Hatch" },
		} },
	} },
	{ name = "Middle", at = CFrame.identity, of = PLATE_SETS },
	{ name = "Side", at = CFrame.new(PITCH, 0, 0) * ACROSS, sides = 2, of = PLATE_SETS },
	{ name = "End", at = CFrame.new(0, 0, PITCH), sides = 2, of = PLATE_SETS },
	{ name = "Corner", at = CFrame.new(PITCH, 0, -PITCH), sides = 2, of = PLATE_SETS },
}

local layout: Schema.Layout = {
	name = "TheGrid", title = "The Grid",
	items = { { piece = "GridDeck", at = CFrame.identity } },
	ground = NexusGround.with(plates, 31.5, 0, 31.5),
	obstacles = obstacles, plots = plots,
	traps = {
		{ name = "Plain", of = { floors[4] }, least = 1, most = 1, danger = 0.1 },
		{ name = "Slash", of = { floors[2], floors[4], floors[6] }, least = 3, most = 3, danger = 0.5 },
		{ name = "Cross", of = { floors[1], floors[3], floors[4], floors[5], floors[7] }, least = 3, most = 5, danger = 0.6 },
		{ name = "Wandering Current", of = floors, least = 5, most = 7, danger = 0.85 },
	},
	entrances = {
		{ "South", "North" }, { "South", "East", "North", "West" }, { "East", "West" }, { "South", "North", "SouthRight", "SouthLeft", "NorthRight", "NorthLeft" },
		{ "East", "West", "SouthRight", "NorthRight" },
	},
	-- On the bridges, where no current goes.
	starts = Draw.round({ CFrame.new(0, 0, 11.5), CFrame.new(11.5, 0, 0) * ACROSS, CFrame.new(PITCH, 0, 11.5) * ACROSS, CFrame.new(PITCH, 0, -11.5) * ACROSS }, 2),
	duel = Draw.round({ CFrame.new(0, 0, 11.5) }, 2),
}
return layout
