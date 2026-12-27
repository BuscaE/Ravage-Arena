--!strict
-- The Pump Hall: three pumps stand in the hall and one never sees behind them. Everything goes in circles round the machines, and in the
-- passages between them steam blows whoever stands there out of the way, or into the spikes.

local Draw = require(script.Parent.Parent.Draw)
local Schema = require(script.Parent.Parent.Schema)

local ACROSS = CFrame.Angles(0, math.pi / 2, 0)
local obstacles: { Schema.Obstacle } = Draw.turned({
	{ piece = "Pump", at = CFrame.new(-29, 0, -7) },
	{ piece = "PipeRun", at = CFrame.new(0, 0, -13) * ACROSS },
	{ piece = "PipeRun", at = CFrame.new(-30, 0, 21) },
	{ piece = "BarrierBlock", at = CFrame.new(-14, 0, 15) * CFrame.Angles(0, math.rad(35), 0) },
	{ piece = "ConcretePillar", at = CFrame.new(-36, 0, 8) },
} :: { Schema.Obstacle }, 2)
table.insert(obstacles, { piece = "Pump", at = CFrame.identity })

local STEAM, SPIKES, RAM = Vector3.new(6, 6, 14), Vector3.new(8, 2.6, 8), Vector3.new(8, 6, 9)
local steam: { Schema.Trap } = Draw.turned({
	{ id = "Wall", kind = "Steam", at = CFrame.new(0, 0, 29), size = STEAM, turn = 0 }, -- the way round the pipes: the two take turns
	{ id = "Pump", kind = "Steam", at = CFrame.new(-16.2, 0, -7) * CFrame.Angles(0, -math.pi / 2, 0), size = STEAM, turn = 0.25 },
} :: { Schema.Trap }, 2)
steam[3].turn, steam[4].turn = 0.5, 0.75
local beds: { Schema.Trap } = Draw.turned({
	{ id = "Bed", kind = "Spikes", at = CFrame.new(-13, 0, 26), size = SPIKES, turn = 0.6 },
	{ id = "Side", kind = "Spikes", at = CFrame.new(14.6, 0, 16.6), size = SPIKES, turn = 0.1 },
} :: { Schema.Trap }, 2)
local rams: { Schema.Trap } = Draw.turned({
	{ id = "Ram", kind = "Crusher", at = CFrame.new(-26, 0, 29) , size = RAM, turn = 0.35 },
} :: { Schema.Trap }, 2)
local all = table.clone(steam)
for _, list in { beds, rams } do
	for _, trap in list do table.insert(all, trap) end
end

local layout: Schema.Layout = {
	name = "PumpHall", title = "Pump Hall",
	obstacles = obstacles,
	traps = {
		{ name = "Plain", of = { steam[1], steam[3] }, least = 2, most = 2, danger = 0.15 },
		{ name = "Pressure", of = steam, least = 3, most = 4, danger = 0.4 },
		{ name = "Blown into Iron", of = { steam[1], steam[3], beds[1], beds[2], beds[3], beds[4] }, least = 4, most = 6, danger = 0.7 },
		{ name = "Nothing Shuts Off", of = all, least = 5, most = 8, danger = 0.85 },
	},
	entrances = {
		{ "SouthDock", "NorthDock" }, { "SouthDock", "NorthDock", "WestGallery", "EastGallery" }, { "SouthDock", "NorthDock", "SouthDoor", "NorthDoor" },
		{ "SouthDock", "WestDoor", "EastGallery" }, { "NorthDock", "EastDoor", "WestGallery" },
	},
	starts = Draw.round({ CFrame.new(-9, 0, 19), CFrame.new(8, 0, 21), CFrame.new(22.5, 0, 22), CFrame.new(29, 0, 18.5) }, 2),
	duel = Draw.round({ CFrame.new(22.5, 0, 22) }, 2),
}
return layout
