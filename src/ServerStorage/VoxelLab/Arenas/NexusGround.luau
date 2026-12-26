--!strict
-- The ground every layout of the Nexus shares: a landing before the north and the south side, the floors behind the doors, and the ways
-- from there to its decks. What no slab covers is the shaft.

local Draw = require(script.Parent.Draw)
local Schema = require(script.Parent.Schema)

local NexusGround = {}
NexusGround.APOTHEM = 54 -- from the middle to a side of the shaft
NexusGround.THICK = 3

local LANDING = NexusGround.APOTHEM - 10 -- where the landings begin

-- x, z: the middle; wide, long: along X and Z; turn: degrees.
function NexusGround.deck(x: number, z: number, wide: number, long: number, turn: number?): Schema.Slab
	return { at = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn or 0), 0), size = Vector3.new(wide, NexusGround.THICK, long), look = "Deck" }
end

-- With the bridges: from the landings to a deck that begins `north` studs from the middle, at x = `aside` (and once more at -aside), and from
-- the east and west gates to one that begins at `east`.
function NexusGround.with(decks: { Schema.Slab }, north: number, aside: number, east: number): { Schema.Slab }
	local deck, a = NexusGround.deck, NexusGround.APOTHEM
	local out = table.clone(decks)
	for _, side in { -1, 1 } do
		table.insert(out, deck(0, side * (LANDING + 5), 44, 10))
		table.insert(out, deck(0, side * (a + 13), 44, 26))
		table.insert(out, deck(side * (a + 13), 0, 26, 20))
		table.insert(out, deck(side * (east + a) / 2, 0, a - east, 10))
		for _, x in if aside == 0 then { 0 } else { -aside, aside } do
			table.insert(out, deck(x, side * (north + LANDING) / 2, if aside == 0 then 10 else 8, LANDING - north))
		end
	end
	return out
end

-- An octagon so far from its middle to every side.
function NexusGround.octagon(apothem: number): { Schema.Slab }
	local out = {}
	for k = 0, 3 do
		table.insert(out, NexusGround.deck(0, 0, 2 * apothem * math.tan(math.pi / 8), 2 * apothem, 45 * k))
	end
	return out
end

NexusGround.within = {} :: { Vector3 }
for k = 0, 7 do
	table.insert(NexusGround.within, Draw.polar(22.5 + 45 * k, (NexusGround.APOTHEM - 3) / math.cos(math.pi / 8)).Position)
end

return NexusGround
