--!nocheck
-- Sessions as a client has them (SessionModel.State), for tests of the interfaces and for pictures of them. Every one went
-- over the wire and back, so nothing is in it that a server cannot say.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)

local Sessions = {}

local NAMES = { "Edda", "Marcus the Unbroken", "Ilva_77", "Bron", "xX_WWWWWWWWWWWW_Xx", "Teodora", "Gaius", "Hallgerd" }

-- change: { role =, ready = ... } on top of somebody who stands in the hall. The first one, id 1, looks at the screen.
function Sessions.person(i, change)
	local p = { id = i, name = NAMES[i], role = "Hall", loaded = true, ready = false, vote = "", fighter = i, alive = true, kills = 0, falls = 0, rounds = 0 }
	for k, v in change or {} do p[k] = v end
	return p
end
local function people(n, change, others)
	local out = {}
	for i = 1, n do out[i] = Sessions.person(i, if i == 1 then change else others) end
	return out
end

local function state(change)
	local s = { stage = "Hall", ends = 0, match = nil, since = 0, arena = "The Colosseum", layout = "The Old Ring", choices = {}, people = people(1), course = nil, results = nil }
	for k, v in change do s[k] = v end
	return SessionModel.read(SessionModel.write(s))
end
local function match(mode, change)
	local m = SessionModel.describe({ kind = "open", mode = mode }, nil, 1)
	for k, v in change or {} do m[k] = v end
	return m
end
local function course(change)
	local c = { phase = "Fight", ends = 0, title = "The Pit", wave = 7, left = 5, kinds = { "Raider", "Raider*", "Brute", "Gladiator" }, boss = false, returns = 0, round = 0, goal = 0, won = 0 }
	for k, v in change or {} do c[k] = v end
	return c
end
local CHOICES = {
	{ arena = "Colosseum", title = "The Colosseum", votes = 1 }, { arena = "Underground", title = "The Undercroft", votes = 2 },
	{ arena = "Nexus", title = "The Nexus", votes = 0 }, { arena = "Wasteland", title = "The Wasteland", votes = 0 },
}

Sessions.NOW = 1000
local NOW = Sessions.NOW
function Sessions.hall(n) return state({ people = people(n or 1) }) end
function Sessions.gather(mode, n, change)
	change = change or {}
	return state({
		stage = "Gather", ends = NOW + 23, match = match(mode, change.match), choices = CHOICES,
		people = people(n, change.me or { role = "In", vote = "Underground" }, change.others or { role = "In", ready = true }),
	})
end
function Sessions.endless(n, change)
	change = change or {}
	return state({
		stage = "Match", since = NOW - 340, match = match("Endless", { difficulty = "Hard", open = n > 1 }), course = course(change.course),
		people = people(n, change.me or { role = "In", kills = 12 }, change.others or { role = "In", kills = 9 }), arena = change.arena or "The Colosseum", layout = change.layout or "The Old Ring",
	})
end
function Sessions.free(n, change)
	change = change or {}
	local s = state({
		stage = "Match", since = NOW - 340, match = match("FreeForAll", change.match), course = course({ wave = 0, title = "", kinds = {}, left = 0, goal = 10, ends = NOW + 187, returns = 3, phase = change.phase or "Fight" }),
		people = people(n, change.me or { role = "In", kills = 6, falls = 4 }, { role = "In" }),
	})
	for i = 2, n do s.people[i].kills, s.people[i].falls = (i * 5) % 9, i end
	return s
end
function Sessions.duel(change)
	change = change or {}
	return state({
		stage = "Match", since = NOW - 140, match = match("Duel"), arena = "The Nexus", layout = "The Crossing",
		course = course({ wave = 0, title = "", kinds = {}, left = 0, goal = 2, round = 3, ends = NOW + 71, phase = change.phase or "Fight", won = change.won or 0 }),
		people = people(3, { role = change.role or "In", rounds = 1 }, { role = "In", rounds = 1 }),
	})
end
function Sessions.loading() return state({ stage = "Loading", match = match("Endless"), people = people(2, { role = "In" }, { role = "In" }), arena = "The Undercroft", layout = "Pump Hall" }) end
function Sessions.results(mode, n, change)
	change = change or {}
	local lines = {}
	for i = 1, n do
		lines[i] = { id = i, name = NAMES[i], kills = 24 - 5 * i, monsters = if i == 1 then 2 else 0, helped = 4 + i, falls = i, rounds = if i == 1 then 2 else 1, best = if i == 1 then 14 else 11, record = i == 1 and change.record ~= false }
	end
	return state({
		stage = "Results", ends = NOW + 18, match = match(mode, change.match), people = people(n, change.me or { role = "In" }, { role = "In" }),
		course = course({ phase = if mode == "Endless" then "Lost" else "Over" }),
		results = { why = change.why or (if mode == "Endless" then "Fallen" else "Goal"), wave = if mode == "Endless" then 14 else 0, seconds = 747, winner = change.winner or (if mode == "Endless" then 0 else 1), lines = lines },
	})
end

return Sessions
