--!strict
-- The Container Yard: in the middle a yard between containers with two wide doorways and two narrow slits; round it a lane along the
-- walls. The doorways can shut: then only the slits are left, and those are too narrow to pass each other.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local ACROSS = CFrame.Angles(0, math.pi / 2, 0)
local at = Draw.at
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "Container", at = CFrame.new(-11.5, 0, 16) },
} :: { Schema.Obstacle }, 2)
-- The long walls of the yard and its doorways are always there. One of its short walls may be low this time, so that one sees in; and what
-- stands in it and in the lane round it is another matter every time.
local plots: { Schema.Plot } = {
	{ name = "Short", at = CFrame.new(19.7, 0, 4) * ACROSS, sides = 2, keeps = 1, of = {
		{ name = "Container", of = { { piece = "ContainerWorn", at = CFrame.identity } } },
		{ name = "Blocks", of = { { piece = "BarrierBlock", at = at(-4.6, 0, 4) }, { piece = "BarrierBlock", at = at(4.9, 0.6, -5) } } },
		{ name = "Pipes", of = { { piece = "PipeRun", at = at(0, 0, 0) } } },
	} },
	{ name = "Corner", at = CFrame.new(-38, 0, 19), sides = 2, of = {
		{ name = "Container", of = { { piece = "Container", at = at(0, 0, 62) } } },
		{ name = "Generator", of = { { piece = "Generator", at = at(1, 0, 80) } } },
		{ name = "Blocks", of = { { piece = "BarrierBlock", at = at(-3, -4, 90) }, { piece = "BarrierBlock", at = at(3, 4, 0) } }, mirror = true },
		{ name = "Free", of = {} },
	} },
	-- inside, near the middle
	{ name = "Yard", at = CFrame.new(1.5, 0, 4.2), sides = 2, of = {
		{ name = "Block", of = { { piece = "BarrierBlock", at = at(0, 0, 25) } } },
		{ name = "Generator", of = { { piece = "Generator", at = at(-2, 0.5, 15) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at(-1, 0, 20), breaks = true } } },
		{ name = "Free", of = {} },
	} },
	-- in the lane, behind the yard's short wall
	{ name = "Lane", at = CFrame.new(33, 0, 14), sides = 2, of = {
		{ name = "Block", of = { { piece = "BarrierBlock", at = at(0, 0, 90) } } },
		{ name = "Container", of = { { piece = "ContainerWorn", at = at(5, -6, 90) } } },
		{ name = "Pipes", of = { { piece = "PipeRun", at = at(1, -3, 70) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Wall", at = CFrame.new(14, 0, 29), sides = 2, of = {
		{ name = "Free", of = {} },
		{ name = "Generator", of = { { piece = "Generator", at = CFrame.identity } } },
		{ name = "Pipes", of = { { piece = "PipeRun", at = CFrame.identity } } },
	} },
}

local DOOR, SPIKES, RAM, PRESS = Vector3.new(14, 8, 1.6), Vector3.new(8, 2.6, 8), Vector3.new(8, 6, 9), Vector3.new(9, 18.5, 9)
local doors: { Schema.Trap } = Draw.turned({
	{ id = "Door", kind = "Bulkhead", at = CFrame.new(6.6, 0, 14.5), size = DOOR, turn = 0 },
} :: { Schema.Trap }, 2)
doors[2].turn = 0.5
local beds: { Schema.Trap } = Draw.turned({
	{ id = "Slit", kind = "Spikes", at = CFrame.new(28.5, 0, -7.6), size = SPIKES, turn = 0.3 },
	{ id = "Yard", kind = "Spikes", at = CFrame.new(-9.5, 0, 6), size = SPIKES, turn = 0.8 },
} :: { Schema.Trap }, 2)
local lane: { Schema.Trap } = Draw.turned({
	{ id = "Ram", kind = "Crusher", at = CFrame.new(-4, 0, 29), size = RAM, turn = 0.2 },
	{ id = "Press", kind = "HighPress", at = CFrame.new(-26, 0, 28), size = PRESS, turn = 0.65 },
} :: { Schema.Trap }, 2)
local all = table.clone(doors)
for _, list in { beds, lane } do
	for _, trap in list do table.insert(all, trap) end
end

local layout: Schema.Layout = {
	name = "ContainerYard", title = "Container Yard",
	obstacles = obstacles, plots = plots,
	traps = {
		{ name = "Plain", of = doors, least = 2, most = 2, danger = 0.15 },
		{ name = "Behind Shut Doors", of = { doors[1], doors[2], beds[2], beds[4] }, least = 3, most = 4, danger = 0.55 },
		{ name = "The Long Way", of = lane, least = 3, most = 4, danger = 0.6 },
		{ name = "Every Door a Trap", of = all, least = 5, most = 8, danger = 0.85 },
	},
	entrances = {
		{ "SouthDock", "NorthDock" }, { "SouthDock", "NorthDock", "WestGallery", "EastGallery" }, { "SouthDock", "NorthDock", "SouthDoor", "NorthDoor" },
		{ "SouthDock", "WestDoor", "EastGallery" }, { "NorthDock", "EastDoor", "WestGallery" },
	},
	-- Six in the lane, two in the yard.
	starts = Draw.round({ CFrame.new(5, 0, 21.5), CFrame.new(11, 0, 21.5), CFrame.new(33, 0, 22), CFrame.new(9, 0, 3) }, 2),
	duel = Draw.round({ CFrame.lookAt(Vector3.new(17, 0, -9), Vector3.new(-17, 0, 9)) }, 2), -- 38 studs apart along an open line
}
return layout
