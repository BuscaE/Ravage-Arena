--!strict
-- The Nexus: an octagonal shaft 108 across, in which every layout hangs its own decks. Nothing holds whoever goes over an edge.

local Draw = require(script.Parent.Draw)
local NexusGround = require(script.Parent.NexusGround)
local Schema = require(script.Parent.Schema)

local polar, APOTHEM = Draw.polar, NexusGround.APOTHEM

local items: { Schema.Item } = {
	{ piece = "ShaftLanding", at = polar(0, APOTHEM) }, { piece = "ShaftLanding", at = polar(180, APOTHEM) },
	{ piece = "ShaftSide", at = polar(90, APOTHEM) }, { piece = "ShaftSide", at = polar(270, APOTHEM) },
	{ piece = "ShaftEnds", at = CFrame.identity },
}
for k = 0, 3 do
	table.insert(items, { piece = "ShaftGlass", at = polar(45 + 90 * k, APOTHEM) })
end

local entrances: { Schema.Entrance } = {}
for i, id in { "South", "East", "North", "West" } do
	entrances[i] = {
		id = id, kind = "Gate", at = polar((i - 1) * 90, APOTHEM), width = 16, height = 19,
		piece = "BlastDoor", room = "DockRoom", behind = Vector3.new(18, 21, 24),
		waiting = {
			{ at = CFrame.new(-4, 0, 9), large = false }, { at = CFrame.new(4, 0, 9), large = false },
			{ at = CFrame.new(-4, 0, 17), large = false }, { at = CFrame.new(4, 0, 17), large = false },
			{ at = CFrame.new(0, 0, 13.5), large = true },
		},
	}
end
for i, id in { "SouthRight", "SouthLeft", "NorthRight", "NorthLeft" } do -- beside the two gates that have a landing
	entrances[i + 4] = {
		id = id, kind = "Door", at = polar(if i <= 2 then 0 else 180, APOTHEM) * CFrame.new(if i % 2 == 1 then 15.5 else -15.5, 0, 0), width = 6, height = 9,
		piece = "ShaftDoor", room = "ServiceRoom", behind = Vector3.new(8, 10, 18),
		waiting = {
			{ at = CFrame.new(0, 0, 7), large = false }, { at = CFrame.new(-2, 0, 12.5), large = false }, { at = CFrame.new(2, 0, 12.5), large = false },
		},
	}
end

local definition: Schema.Definition = {
	name = "Nexus", title = "The Nexus", light = "Afternoon", -- its own light comes with the fine pieces
	items = items, entrances = entrances,
	layouts = { require(script.Parent.Layouts.TheCore), require(script.Parent.Layouts.TwinDecks), require(script.Parent.Layouts.TheGrid) },
	within = NexusGround.within, edge = "Drop",
}
return definition
