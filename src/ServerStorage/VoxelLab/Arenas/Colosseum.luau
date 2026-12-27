--!strict
-- The Colosseum: a ring of sixteen segments, each 20 wide, with a gate on every axis and three walls between two gates.

local ColosseumRing = require(script.Parent.ColosseumRing)
local Draw = require(script.Parent.Draw)
local Schema = require(script.Parent.Schema)

local segment, INSIDE = ColosseumRing.segment, ColosseumRing.INSIDE
local REACH = 47 -- so far from the middle opponents may go: a man's width off the walls

-- Behind each gate, as seen from it: four men or one monster.
local WAITING = {
	{ at = CFrame.new(-3.6, 0, 11.5), large = false }, { at = CFrame.new(3.6, 0, 11.5), large = false },
	{ at = CFrame.new(-3.6, 0, 19.5), large = false }, { at = CFrame.new(3.6, 0, 19.5), large = false },
	{ at = CFrame.new(0, 0, 14.5), large = true },
}
local gates: { Schema.Entrance } = {}
for i, id in { "South", "East", "North", "West" } do
	gates[i] = {
		id = id, kind = "Gate", at = segment((i - 1) * 4), width = 15, height = 19,
		piece = "Gate", room = "Chamber", behind = Vector3.new(17, 20, 25), waiting = WAITING,
	}
end

-- On the diagonals doors for men. What is too large for them comes through a gate.
for i, id in { "SouthEast", "NorthEast", "NorthWest", "SouthWest" } do
	gates[i + 4] = {
		id = id, kind = "Door", at = segment((i - 1) * 4 + 2), width = 6, height = 9,
		piece = "SideDoor", room = "Cell", behind = Vector3.new(8, 10, 18),
		waiting = {
			{ at = CFrame.new(0, 0, 8.5), large = false }, { at = CFrame.new(-2, 0, 13), large = false }, { at = CFrame.new(2, 0, 13), large = false },
		},
	}
end

-- The Old Ring. Everything is given once, as seen from one gate, and stands four times, so no gate is better than another. The axes
-- stay clear for the Colossus (17 high, 13.5 wide), and it gets round behind every pillar too: nobody is out of its reach for good.
-- The fires at the gates and at least two of the four pillars are the ring; what has become of the others, and what cover stands between
-- them, is another matter every time.
local QUARTER: { Schema.Obstacle } = {
	{ piece = "Brazier", at = CFrame.new(-10.5, 0, INSIDE - 5.2) },
	{ piece = "Brazier", at = CFrame.new(10.5, 0, INSIDE - 5.2) },
}
local PLOTS: { Schema.Plot } = {
	-- Off the diagonal, so that the four of them turn like a wheel. High and wide enough to break a line of sight, to run round and, for
	-- the Stalker, to sit on. Only one lies at a time: a ring full of fallen stone is the Broken Colosseum.
	{ name = "Pillar", at = CFrame.new(24, 0, 19), sides = 4, keeps = 2, of = {
		{ name = "Whole", of = { { piece = "Pillar", at = CFrame.identity } } },
		{ name = "Stump", of = { { piece = "Stump", at = Draw.at(0, 0, 15) }, { piece = "Rubble", at = Draw.at(-5.5, 2, 50) } } },
		{ name = "Fallen", of = { { piece = "LyingColumn", at = Draw.at(0, 0, 52) } }, most = 1 },
	} },
	-- Beside the way out of the gate. The barricade has its stakes towards it: whoever stands behind it is safe from a spear, but not
	-- from a hammer.
	{ name = "Gate", at = CFrame.new(-15, 0, 36.5), sides = 4, of = {
		{ name = "Barricade", of = { { piece = "Barricade", at = Draw.at(0, 0, 194), breaks = true } } },
		{ name = "Rubble", of = { { piece = "Rubble", at = Draw.at(0, 0, 25) } }, mirror = true },
		{ name = "Wall", of = { { piece = "LowWall", at = Draw.at(-1, 0, 20) } } },
		{ name = "Free", of = {} },
	} },
	-- Near the middle, two steps from where the players begin.
	{ name = "Middle", at = CFrame.new(-13, 0, 12.5), sides = 4, of = {
		{ name = "Barricade", of = { { piece = "Barricade", at = Draw.at(0, 0, 222), breaks = true } } },
		{ name = "Wall", of = { { piece = "LowWall", at = Draw.at(-1, 1, -45) } } },
		{ name = "Stump", of = { { piece = "Stump", at = Draw.at(-1, 1, 20) } } },
		{ name = "Free", of = {} },
	} },
	-- Out by the wall, on the other side of the gate.
	{ name = "Wall", at = CFrame.new(17, 0, 38.5), sides = 4, of = {
		{ name = "Free", of = {} },
		{ name = "Rubble", of = { { piece = "Rubble", at = Draw.at(0, 0, -20) } }, mirror = true },
		{ name = "Barricade", of = { { piece = "Barricade", at = Draw.at(0, 0, 160), breaks = true } } },
	} },
}
-- Beds of spikes on the ways from the gates to the middle and beside them; around every one there is room to go.
local TEETH = Vector3.new(8, 2.6, 8)
local ways: { Schema.Trap } = Draw.turned({ { id = "Way", kind = "Spikes", at = CFrame.new(0, 0, 26), size = TEETH } } :: { Schema.Trap }, 4)
local asides: { Schema.Trap } = Draw.turned({ { id = "Aside", kind = "Spikes", at = CFrame.new(12.5, 0, 29.5), size = TEETH } } :: { Schema.Trap }, 4)
local teeth: { Schema.Trap } = {}
for i = 1, 4 do
	ways[i].turn, asides[i].turn = (i - 1) / 4, (i * 0.25 + 0.375) % 1 -- they go round the ring, and never two neighbours at once
	table.insert(teeth, ways[i])
	table.insert(teeth, asides[i])
end
local AWAY = CFrame.Angles(0, math.pi, 0)
local ring = ColosseumRing.items()
table.insert(ring, { piece = "RingFloor", at = CFrame.identity })
local oldRing: Schema.Layout = {
	name = "OldRing", title = "The Old Ring",
	items = ring,
	obstacles = Draw.turned(QUARTER, 4), plots = PLOTS,
	traps = {
		{ name = "Plain", of = {}, least = 0, most = 0, danger = 0 },
		{ name = "Teeth in the Ways", of = ways, least = 2, most = 4, danger = 0.35 },
		{ name = "Old Iron", of = teeth, least = 4, most = 6, danger = 0.6 },
	},
	entrances = {
		{ "South", "East", "North", "West" }, { "South", "North" }, { "East", "West" }, { "South", "East", "West" }, { "North", "East", "West" },
	},
	-- Two places for every gate, looking at it: 40 studs from it and 7 or more from each other.
	starts = Draw.round({ CFrame.new(-4, 0, 10) * AWAY, CFrame.new(4, 0, 10) * AWAY }, 4),
	duel = Draw.round({ CFrame.new(0, 0, 14) }, 2),
}

local definition: Schema.Definition = {
	name = "Colosseum", title = "The Colosseum", light = "Afternoon",
	items = {}, -- the ring is the layouts' own: it stands, or has suffered
	entrances = gates, layouts = {
		oldRing, require(script.Parent.Layouts.BrokenColosseum), require(script.Parent.Layouts.ExecutionGrounds), require(script.Parent.Layouts.FallenArena),
	},
	ground = { { at = CFrame.identity, size = Vector3.new(154, 20, 154), look = "Paving" } }, -- reaches under the chambers
	within = Draw.ring(32, REACH), edge = "Wall",
}
return definition
