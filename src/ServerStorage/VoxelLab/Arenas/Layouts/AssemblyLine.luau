--!strict
-- The Assembly Line: two rows of belts part the hall into three lanes. Straight on one runs fast and is seen from afar; from lane to lane
-- there are only the gaps between the belts, and in each of them stands a press, or the long way round the ends.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local ACROSS = CFrame.Angles(0, math.pi / 2, 0)
local at = Draw.at
-- One half; the other is the same turned about.
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "Conveyor", at = CFrame.new(-21.5, 0, -11) },
	{ piece = "Conveyor", at = CFrame.new(16.2, 0, -11) },
	{ piece = "ConcretePillar", at = CFrame.new(-34, 0, 22) },
} :: { Schema.Obstacle }, 2)
-- The belts, the presses' gaps and the pillars are always there. What has been left standing in the lanes is another matter every time.
local plots: { Schema.Plot } = {
	-- where the middle lane begins
	{ name = "Mouth", at = CFrame.new(-37, 0, 3), sides = 2, of = {
		{ name = "Block", of = { { piece = "BarrierBlock", at = at(0, 0, 90) } } },
		{ name = "Container", of = { { piece = "ContainerWorn", at = at(-2, 2, 0) } } },
		{ name = "Generator", of = { { piece = "Generator", at = at(0, -2, 70) } }, mirror = true },
		{ name = "Free", of = {} },
	} },
	-- in the middle lane, between a gap and a press
	{ name = "Lane", at = CFrame.new(8, 0, 2.5), sides = 2, of = {
		{ name = "Free", of = {} },
		{ name = "Generator", of = { { piece = "Generator", at = at(1, 0.5, 0) } } },
		{ name = "Block", of = { { piece = "BarrierBlock", at = at(1, -1, 35) } } },
		{ name = "Blocked", of = {
			{ piece = "Barricade", at = at(4, -6, 90), breaks = true }, { piece = "Barricade", at = at(6, 1.2, 90), breaks = true },
		}, closes = true },
	} },
	-- in the outer lane, along the wall
	{ name = "Wall", at = CFrame.new(-9, 0, 28), sides = 2, of = {
		{ name = "Block", of = { { piece = "BarrierBlock", at = CFrame.identity } } },
		{ name = "Container", of = { { piece = "Container", at = at(-3, 1, 0) } } },
		{ name = "Pipes", of = { { piece = "PipeRun", at = at(0, 0, 0) } } },
		{ name = "Free", of = {} },
	} },
	{ name = "Corner", at = CFrame.new(36, 0, 21), sides = 2, of = {
		{ name = "Free", of = {} },
		{ name = "Container", of = { { piece = "Container", at = at(2, 0, 80) } } },
		{ name = "Generator", of = { { piece = "Generator", at = at(0, 0, 20) } }, mirror = true },
	} },
}

local PRESS, RAM, STEAM = Vector3.new(9, 18.5, 9), Vector3.new(8, 6, 9), Vector3.new(6, 6, 14)
local presses: { Schema.Trap } = Draw.turned({
	{ id = "Gap", kind = "HighPress", at = CFrame.new(-2.6, 0, -11), size = PRESS, turn = 0 },
	{ id = "Lane", kind = "HighPress", at = CFrame.new(-21, 0, 0), size = PRESS, turn = 0.5 },
} :: { Schema.Trap }, 2)
local rams: { Schema.Trap } = Draw.turned({
	{ id = "RamNear", kind = "Crusher", at = CFrame.new(0, 0, 29), size = RAM, turn = 0.25 },
	{ id = "RamFar", kind = "Crusher", at = CFrame.new(-24, 0, 29), size = RAM, turn = 0.75 },
} :: { Schema.Trap }, 2)
local steam: { Schema.Trap } = Draw.turned({
	{ id = "Steam", kind = "Steam", at = CFrame.new(39.5, 0, 29), size = STEAM, turn = 0.4 },
} :: { Schema.Trap }, 2)
local all = table.clone(presses)
for _, list in { rams, steam } do
	for _, trap in list do table.insert(all, trap) end
end

local layout: Schema.Layout = {
	name = "AssemblyLine", title = "Assembly Line",
	items = Draw.turned({
		{ piece = "Hoist", at = CFrame.new(-26, 0, -11) }, { piece = "Hoist", at = CFrame.new(13, 0, -11) * ACROSS },
	} :: { Schema.Item }, 2),
	obstacles = obstacles, plots = plots,
	traps = {
		{ name = "Plain", of = { presses[1], presses[3] }, least = 2, most = 2, danger = 0.25 },
		{ name = "The Presses", of = presses, least = 3, most = 4, danger = 0.55 },
		{ name = "Out of the Wall", of = { rams[1], rams[2], rams[3], rams[4], steam[1], steam[2] }, least = 3, most = 5, danger = 0.6 },
		{ name = "Full Shift", of = all, least = 5, most = 7, danger = 0.9 },
	},
	entrances = {
		{ "SouthDock", "NorthDock" }, { "SouthDock", "NorthDock", "WestGallery", "EastGallery" }, { "SouthDock", "NorthDock", "SouthDoor", "NorthDoor" },
		{ "SouthDock", "WestDoor", "EastGallery" }, { "NorthDock", "EastDoor", "WestGallery" },
	},
	-- Four in each outer lane, looking at the belts.
	starts = Draw.round({ CFrame.new(-20, 0, 20), CFrame.new(-13, 0, 20), CFrame.new(-6, 0, 20), CFrame.new(9, 0, 20) }, 2),
	duel = Draw.round({ CFrame.new(0, 0, 20) }, 2),
}
return layout
