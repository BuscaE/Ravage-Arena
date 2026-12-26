--!strict
-- The Underground: a hall of concrete, 120 by 72 and 26 high, in modules of 24. On each short side a gallery, 6 high, with one ramp and a door
-- of its own. Everything stands twice, turned about, so that neither half is the better one.

local Draw = require(script.Parent.Draw)
local Schema = require(script.Parent.Schema)

local WIDTH, LENGTH = 120, 72
local RISE = 6 -- of the galleries
local SLOPE = math.atan2(RISE, 18) -- of their ramps: 18.4 degrees, legs manage 20

-- A module of a wall: on the ground, looking into the hall. along: studs from the middle of that wall.
local function south(along: number): CFrame
	return CFrame.new(along, 0, LENGTH / 2)
end
local function west(along: number): CFrame
	return CFrame.new(-WIDTH / 2, 0, along) * CFrame.Angles(0, -math.pi / 2, 0)
end

-- One gallery: at its middle on the ground, its back to the wall, the ramp towards +Z.
local GALLERY = CFrame.new(-WIDTH / 2 + 6.5, 0, -22)
local half: { Schema.Item } = {
	{ piece = "HallWindow", at = south(-24) }, { piece = "HallWall", at = south(48) },
	{ piece = "HallWall", at = west(0) },
	{ piece = "Gallery", at = GALLERY },
}
local items = Draw.turned(half, 2)
-- The one thing that is not the same on both sides: in the south a furnace burns, so that everybody knows at a glance where he stands.
table.insert(items, { piece = "HallFurnace", at = south(0) })
table.insert(items, { piece = "HallWindow", at = CFrame.Angles(0, math.pi, 0) * south(0) })
table.insert(items, { piece = "HallFloor", at = CFrame.identity })
table.insert(items, { piece = "HallCeiling", at = CFrame.identity })

local slabs: { Schema.Slab } = {
	{ at = GALLERY * CFrame.new(0, RISE, 0), size = Vector3.new(13, RISE, 28), look = "Concrete" },
	{
		at = GALLERY * CFrame.new(0, RISE / 2, 14 + 9) * CFrame.Angles(SLOPE, 0, 0), look = "Concrete",
		size = Vector3.new(13, 4, math.sqrt(18 * 18 + RISE * RISE)),
	},
}
local ground: { Schema.Slab } = { { at = CFrame.identity, size = Vector3.new(172, 20, 128), look = "Concrete" } } -- reaches under the rooms
for _, slab in Draw.turned(slabs, 2) do
	table.insert(ground, slab)
end

local DOCK = {
	{ at = CFrame.new(-4, 0, 9), large = false }, { at = CFrame.new(4, 0, 9), large = false },
	{ at = CFrame.new(-4, 0, 17), large = false }, { at = CFrame.new(4, 0, 17), large = false },
	{ at = CFrame.new(0, 0, 13.5), large = true },
}
local ROOM = {
	{ at = CFrame.new(0, 0, 7), large = false }, { at = CFrame.new(-2, 0, 12.5), large = false }, { at = CFrame.new(2, 0, 12.5), large = false },
}
local entrances: { Schema.Entrance } = {}
local function twice(ids: { string }, at: CFrame, entrance: any)
	for i, id in ids do
		local one = table.clone(entrance)
		one.id, one.at = id, CFrame.Angles(0, (i - 1) * math.pi, 0) * at
		table.insert(entrances, one)
	end
end
twice({ "SouthDock", "NorthDock" }, south(24), {
	kind = "Gate", width = 16, height = 19, piece = "HallDock", room = "DockRoom", behind = Vector3.new(18, 21, 24), waiting = DOCK,
})
local DOOR = { kind = "Door", width = 6, height = 9, piece = "HallDoor", room = "ServiceRoom", behind = Vector3.new(8, 10, 18), waiting = ROOM }
twice({ "SouthDoor", "NorthDoor" }, south(-48), DOOR)
twice({ "WestDoor", "EastDoor" }, west(24), DOOR)
local UPPER = table.clone(DOOR)
UPPER.piece = "HallUpperDoor"
twice({ "WestGallery", "EastGallery" }, west(-24) + Vector3.new(0, RISE, 0), UPPER)

local definition: Schema.Definition = {
	name = "Underground", title = "The Underground", light = "Underground",
	items = items, ground = ground, entrances = entrances,
	layouts = { require(script.Parent.Layouts.AssemblyLine), require(script.Parent.Layouts.PumpHall), require(script.Parent.Layouts.ContainerYard) },
	within = Draw.hall(WIDTH - 5.4, LENGTH - 5.4), edge = "Wall",
}
return definition
