--!strict
-- The Colosseum: a ring of sixteen segments, each 20 wide, with a gate on every axis and three walls between two gates.

local Draw = require(script.Parent.Draw)
local Schema = require(script.Parent.Schema)

local SEGMENTS = 16
local INSIDE = 10 / math.tan(math.pi / SEGMENTS) -- studs from the middle to the face of a wall: 50.3
local REACH = 47 -- so far from the middle opponents may go: a man's width off the walls
local BANNER = 22.6 -- studs above the ground at which a banner hangs, on the pier between a wall's two arches

-- Segment k of the ring: on the ground, looking to the middle. Z runs outwards, X to the left of whoever looks out. The gates
-- are 0, 4, 8 and 12.
local function segment(k: number): CFrame
	return CFrame.Angles(0, k * 2 * math.pi / SEGMENTS, 0) * CFrame.new(0, 0, INSIDE)
end

local walls: { Schema.Item } = {}
for k = 0, SEGMENTS - 1 do
	if k % 4 ~= 0 then
		if k % 4 ~= 2 then -- there a side door is its own wall
			table.insert(walls, { piece = "Wall", at = segment(k) })
		end
		table.insert(walls, { piece = "Banner", at = segment(k) * CFrame.new(0, BANNER, 0) })
	end
end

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
local QUARTER: { Schema.Obstacle } = {
	-- Off the diagonal, so that the four of them turn like a wheel. High and wide enough to break a line of sight, to run
	-- round and, for the Stalker, to sit on.
	{ piece = "Pillar", at = CFrame.new(24, 0, 19) },
	-- Beside the way out of the gate, its stakes towards it: whoever stands behind it is safe from a spear, but not from a
	-- hammer.
	{ piece = "Barricade", at = CFrame.new(-15, 0, 36.5) * CFrame.Angles(0, math.rad(180 + 14), 0), breaks = true },
	-- The same near the middle, two steps from where the players begin.
	{ piece = "Barricade", at = CFrame.new(-13, 0, 12.5) * CFrame.Angles(0, math.rad(180 + 42), 0), breaks = true },
	{ piece = "Brazier", at = CFrame.new(-10.5, 0, INSIDE - 5.2) },
	{ piece = "Brazier", at = CFrame.new(10.5, 0, INSIDE - 5.2) },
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
local oldRing: Schema.Layout = {
	name = "OldRing", title = "The Old Ring",
	items = { { piece = "RingFloor", at = CFrame.identity } },
	obstacles = Draw.turned(QUARTER, 4),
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
	items = walls, entrances = gates, layouts = {
		oldRing, require(script.Parent.Layouts.BrokenColosseum), require(script.Parent.Layouts.ExecutionGrounds), require(script.Parent.Layouts.FallenArena),
	},
	ground = { { at = CFrame.identity, size = Vector3.new(154, 20, 154), look = "Paving" } }, -- reaches under the chambers
	within = Draw.ring(32, REACH), edge = "Wall",
}
return definition
