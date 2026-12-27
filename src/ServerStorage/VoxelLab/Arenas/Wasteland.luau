--!strict
-- The Wasteland: a basin of scorched rock, ten sides of different lengths and no right angle. Three gates of a fortress that is no more, four
-- clefts in the rock for men.

local Schema = require(script.Parent.Schema)

local CORNERS = { -- of the ground a body may be on; the rock stands 3 studs outside
	Vector3.new(8, 0, 50), Vector3.new(36, 0, 42), Vector3.new(52, 0, 18), Vector3.new(50, 0, -14), Vector3.new(30, 0, -42),
	Vector3.new(-4, 0, -52), Vector3.new(-36, 0, -44), Vector3.new(-54, 0, -16), Vector3.new(-50, 0, 16), Vector3.new(-28, 0, 44),
}

-- The middle of side i, looking into the basin.
local function side(i: number): CFrame
	local a, b = CORNERS[i], CORNERS[i % #CORNERS + 1]
	local along = (b - a).Unit
	local out = Vector3.new(-along.Z, 0, along.X)
	local middle = (a + b) / 2
	if out:Dot(middle) < 0 then out = -out end
	return CFrame.lookAt(middle + out * 3, middle)
end

local items: { Schema.Item } = {}
local entrances: { Schema.Entrance } = {}
-- What stands on a side besides its entrance: piece, studs along it, studs back, degrees turned.
local function put(i: number, list: { { any } })
	for _, one in list do
		table.insert(items, { piece = one[1], at = side(i) * CFrame.new(one[2], 0, one[3]) * CFrame.Angles(0, math.rad(one[4]), 0) })
	end
end
local GATE = {
	{ at = CFrame.new(-3.6, 0, 11.5), large = false }, { at = CFrame.new(3.6, 0, 11.5), large = false },
	{ at = CFrame.new(-3.6, 0, 19.5), large = false }, { at = CFrame.new(3.6, 0, 19.5), large = false },
	{ at = CFrame.new(0, 0, 14.5), large = true },
}
for _, one in { { id = "SouthGate", side = 10 }, { id = "NorthGate", side = 5 }, { id = "WestGate", side = 8 } } do
	local i = one.side
	table.insert(entrances, {
		id = one.id, kind = "Gate" :: "Gate", at = side(i), width = 15, height = 19, piece = "FortGate", room = "Chamber", behind = Vector3.new(17, 20, 25), waiting = GATE,
	})
	put(i, { { "FortWall", -24.4, 0.4, 2 }, { "Cliff", 24.4, 0.6, -3 } })
end
local CLEFT = {
	{ at = CFrame.new(0, 0, 8.5), large = false }, { at = CFrame.new(-2, 0, 13), large = false }, { at = CFrame.new(2, 0, 13), large = false },
}
for _, one in {
	{ id = "SouthCleft", side = 1 }, { id = "EastCleft", side = 4 }, { id = "NorthCleft", side = 6 }, { id = "WestCleft", side = 9 },
} do
	local i = one.side
	table.insert(entrances, {
		id = one.id, kind = "Door" :: "Door", at = side(i), width = 6, height = 9, piece = "Cleft", room = "Cell", behind = Vector3.new(8, 10, 18), waiting = CLEFT,
	})
	put(i, { { "Cliff", -21, 0.5, 2 }, { "Cliff", 21, 0.5, -2 } })
end
table.insert(items, { piece = "Skyline", at = CFrame.identity })
local ENGINE = (side(7) * CFrame.new(0, 30, 24)).Position -- of the old siege engine, on the rock behind the north-west side
put(2, { { "Cliff", -9.5, 0.2, 2 }, { "Cliff", 9.5, 0.6, -3 } })
put(3, { { "FortWall", -9.5, 0, 1 }, { "Cliff", 10, 0.6, -3 } })
put(7, { { "Cliff", -9.5, 0.6, 3 }, { "FortWall", 9.5, 0, -1 } })

local definition: Schema.Definition = {
	name = "Wasteland", title = "The Wasteland", light = "Wasteland",
	items = items, entrances = entrances,
	ground = { { at = CFrame.identity, size = Vector3.new(172, 20, 172), look = "Scorched" } }, -- reaches under the chambers
	layouts = { require(script.Parent.Layouts.TheCrater), require(script.Parent.Layouts.TheSlagworks), require(script.Parent.Layouts.FallenTower) },
	within = CORNERS, edge = "Wall",
	event = { id = "Engine", from = ENGINE },
}
return definition
