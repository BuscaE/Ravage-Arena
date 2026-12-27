--!strict
-- The Execution Grounds: the fight is in the middle and the middle is small. There stands the scaffold, two low steps up, with the block on
-- it, and over it hangs the great wheel. Four pits lie round it, and between them four lanes, 12
-- wide, lead out to a ring of posts, low walls and barricades. Whoever holds the middle can be come at from four sides; whoever
-- leaves it has to choose a lane, and a lane can be closed.

local ColosseumRing = require(script.Parent.Parent.ColosseumRing)
local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local polar, at_ = Draw.polar, Draw.at

-- As seen towards one gate; four times.
local QUARTER: { Schema.Obstacle } = {
	{ piece = "Gibbet", at = polar(69, 29) },
	{ piece = "Brazier", at = polar(-14, 45) },
}
-- The scaffold, the lanes and the gibbets are always there. Whether whoever leaves a lane finds cover, is another matter every time.
local plots: { Schema.Plot } = {
	-- behind each pit, before the side door
	{ name = "Pit", at = polar(45, 32), sides = 4, of = {
		{ name = "Wall", of = { { piece = "LowWall", at = CFrame.identity } } },
		{ name = "Pillar", of = { { piece = "Pillar", at = at_(0, 1.5, 0) } } },
		{ name = "Barricade", of = { { piece = "Barricade", at = at_(0, 1, 180), breaks = true } } },
		{ name = "Rubble", of = { { piece = "Rubble", at = at_(0, 0, 35) } }, mirror = true },
	} },
	-- where a lane ends
	{ name = "Post", at = polar(21, 29), sides = 4, of = {
		{ name = "Post", of = { { piece = "ExecutionPost", at = CFrame.identity } } },
		{ name = "Row", of = { { piece = "ExecutionPost", at = at_(-1.5, 2) }, { piece = "ExecutionPost", at = at_(3, 2) } } },
		{ name = "Stump", of = { { piece = "Stump", at = at_(1, 1, 30) } } },
		{ name = "Free", of = {} },
	} },
	-- beside the gate
	{ name = "Gate", at = polar(22, 40), sides = 4, of = {
		{ name = "Barricade", of = { { piece = "Barricade", at = at_(0, 0, 158), breaks = true } } },
		{ name = "Column", of = { { piece = "LyingColumn", at = at_(2.5, 0, -8) } } },
		{ name = "Wall", of = { { piece = "LowWall", at = at_(1, 0, 25) } } },
		{ name = "Free", of = {} },
	} },
}

local PIT, SPIKES, GRILLE = Vector3.new(12, 7, 9), Vector3.new(8, 2.6, 8), Vector3.new(16, 8, 1.6)
local RING = 19 -- studs from the middle to the middle of a pit

-- The ground with four holes in it, laid askew because the pits lie on the diagonals. Seven courses, from the south-east on.
local askew = CFrame.Angles(0, math.rad(45), 0)
local ground: { Schema.Slab } = {}
local HALF, NEAR, FAR, WIDE = 72, RING - PIT.Z / 2, RING + PIT.Z / 2, PIT.X / 2
local function tile(x0: number, x1: number, z0: number, z1: number)
	table.insert(ground, { at = askew * CFrame.new((x0 + x1) / 2, 0, (z0 + z1) / 2), size = Vector3.new(x1 - x0, 12, z1 - z0), look = "Sand" })
end
for _, side in { -1, 1 } do
	local function course(near: number, far: number, x0: number, x1: number)
		tile(x0, x1, math.min(near * side, far * side), math.max(near * side, far * side))
	end
	course(FAR, HALF, -HALF, HALF)
	course(NEAR, FAR, -HALF, -WIDE)
	course(NEAR, FAR, WIDE, HALF)
	course(WIDE, NEAR, -HALF, HALF)
	tile(math.min(FAR * side, HALF * side), math.max(FAR * side, HALF * side), -WIDE, WIDE)
end
tile(-NEAR, NEAR, -WIDE, WIDE)
for i = 0, 3 do -- and a bottom to each of them
	table.insert(ground, { at = polar(45 + 90 * i, RING) * CFrame.new(0, -PIT.Y, 0), size = Vector3.new(PIT.X + 1, 2, PIT.Z + 1), look = "Paving" })
end

local pits: { Schema.Trap }, lanes: { Schema.Trap }, gates: { Schema.Trap } = {}, {}, {}
for i = 0, 3 do
	local at = polar(45 + 90 * i, RING)
	pits[i + 1] = {
		id = `Pit{i + 1}`, kind = "SpikePit", at = at, size = PIT, turn = i % 2 * 0.5,
		plug = { at = at, size = Vector3.new(PIT.X, 6, PIT.Z), look = "Sand" },
	}
	lanes[i + 1] = { id = `Lane{i + 1}`, kind = "Spikes", at = polar(90 * i, 27), size = SPIKES, turn = i * 0.25 }
	gates[i + 1] = { id = `Grille{i + 1}`, kind = "RingGate", at = polar(90 * i, 35), size = GRILLE, turn = (i * 0.25 + 0.5) % 1 }
end
local function both(a: { Schema.Trap }, b: { Schema.Trap }): { Schema.Trap }
	return table.move(b, 1, #b, #a + 1, table.clone(a))
end

local items = ColosseumRing.items(nil, { [2] = false, [6] = false, [10] = false, [14] = false }) -- the wheel is what one looks up to
table.insert(items, { piece = "ExecutionFloor", at = CFrame.identity })
table.insert(items, { piece = "GreatWheel", at = CFrame.identity })
table.insert(items, { piece = "Scaffold", at = CFrame.identity })
table.insert(ground, { at = CFrame.new(0, 1.3, 0), size = Vector3.new(15, 2, 15), look = "Stone" })
table.insert(ground, { at = CFrame.new(0, 2.6, 0), size = Vector3.new(10, 2, 10), look = "Stone" })
local obstacles = Draw.turned(QUARTER, 4)
table.insert(obstacles, { piece = "HeadsmanBlock", at = CFrame.new(0, 2.6, 0) })

local layout: Schema.Layout = {
	name = "ExecutionGrounds", title = "The Execution Grounds",
	items = items,
	obstacles = obstacles, plots = plots, ground = ground,
	traps = {
		{ name = "Plain", of = { lanes[1], lanes[3] }, least = 2, most = 2, danger = 0.25 },
		{ name = "Four Pits", of = pits, least = 2, most = 4, danger = 0.6 },
		{ name = "Closed Lanes", of = both(gates, lanes), least = 3, most = 4, danger = 0.55 },
		{ name = "The Sentence", of = both(pits, lanes), least = 4, most = 6, danger = 0.9 },
	},
	entrances = {
		{ "South", "East", "North", "West" }, { "South", "North", "NorthEast", "SouthWest" }, { "East", "West", "SouthEast", "NorthWest" },
		{ "South", "NorthEast", "NorthWest" }, { "North", "SouthEast", "SouthWest" },
	},
	starts = Draw.round({ CFrame.new(-3, 0, 10.4) * CFrame.Angles(0, math.pi, 0), CFrame.new(3, 0, 10.4) * CFrame.Angles(0, math.pi, 0) }, 4),
	duel = Draw.round({ polar(0, 12) }, 2),
}
return layout
