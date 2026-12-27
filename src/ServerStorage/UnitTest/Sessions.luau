--!nocheck
-- Sessions as a client has them (SessionModel.State), for tests of the interfaces and for pictures of them. Every one went
-- over the wire and back, so nothing is in it that a server cannot say. Also what the HUD is given besides.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local Vitals = require(ReplicatedStorage.VoxelCore.Vitals)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)

local Sessions = {}

local NAMES = { "Edda", "Marcus the Unbroken", "Ilva_77", "Bron", "xX_WWWWWWWWWWWW_Xx", "Teodora", "Gaius", "Hallgerd" }

-- change: { role =, ready = ... } on top of somebody who stands in the hall. The first one, id 1, looks at the screen.
function Sessions.person(i, change)
	local p = { id = i, name = NAMES[i], role = "Hall", loaded = true, ready = false, vote = "", fighter = i, alive = true, kills = 0, falls = 0, rounds = 0 }
	for k, v in change or {} do p[k] = v end
	return p
end
local function people(n, change, others, each)
	local out = {}
	for i = 1, n do
		out[i] = Sessions.person(i, if i == 1 then change else others)
		for k, v in (each or {})[i] or {} do out[i][k] = v end
	end
	return out
end

local function state(change)
	local s = { stage = "Hall", ends = 0, match = nil, since = 0, arena = "Colosseum", layout = "The Old Ring", choices = {}, invites = {}, people = people(1), course = nil, results = nil }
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
	{ arena = "Colosseum", title = "The Colosseum", votes = 1 }, { arena = "Underground", title = "The Underground", votes = 2 },
	{ arena = "Nexus", title = "The Nexus", votes = 0 }, { arena = "Wasteland", title = "The Wasteland", votes = 0 },
}

Sessions.NOW = 1000
local NOW = Sessions.NOW
function Sessions.hall(n, change)
	local s = { people = people(n or 1) }
	for k, v in change or {} do s[k] = v end
	return state(s)
end
-- A duel that one has offered another, 14 s before it runs out. rest: it is over, by a No.
function Sessions.invite(from, to, change)
	local i = { from = from, to = to, open = true, ends = NOW + 14, rest = 0, format = "Three", hazards = false }
	for k, v in change or {} do i[k] = v end
	return i
end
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
		people = people(n, change.me or { role = "In", kills = 12 }, change.others or { role = "In", kills = 9 }, change.each), arena = change.arena or "Colosseum", layout = change.layout or "The Old Ring",
	})
end
function Sessions.free(n, change)
	change = change or {}
	local s = state({
		stage = "Match", since = NOW - 340, match = match("FreeForAll", change.match), course = course({ wave = 0, title = "", kinds = {}, left = 0, goal = 10, ends = NOW + 187, returns = 3, phase = change.phase or "Fight" }),
		people = people(n, change.me or { role = "In", kills = 6, falls = 4 }, { role = "In" }),
	})
	for i = 2, n do s.people[i].kills, s.people[i].falls, s.people[i].alive = (i * 5) % 9, i, i ~= 4 end
	return s
end
function Sessions.duel(change)
	change = change or {}
	return state({
		stage = "Match", since = NOW - 140, match = match("Duel"), arena = "Nexus", layout = "The Crossing",
		course = course({ wave = 0, title = "", kinds = {}, left = 0, goal = 2, round = 3, ends = NOW + 71, phase = change.phase or "Fight", won = change.won or 0 }),
		people = people(3, { role = change.role or "In", rounds = 1 }, { role = "In", rounds = 1 }),
	})
end
function Sessions.loading() return state({ stage = "Loading", match = match("Endless"), people = people(2, { role = "In" }, { role = "In" }), arena = "Underground", layout = "Pump Hall" }) end
function Sessions.results(mode, n, change)
	change = change or {}
	local lines, winner = {}, change.winner or (if mode == "Endless" then 0 else 1)
	local left = change.why == "Left" -- whoever led is the one who went
	for i = 1, n do
		-- who has won comes first and has the most, as in a real one (Session.linesOf)
		local id = if winner > 1 and i <= winner then (if i == 1 then winner else i - 1) else i
		lines[i] = { id = id, name = NAMES[id], kills = math.max(0, 24 - 5 * i), monsters = if i == 1 then 2 else 0, helped = 4 + i, falls = i, rounds = if mode ~= "Duel" then 0 elseif left then i - 1 elseif i == 1 then 2 else 1, best = if i == 1 then 14 else 11, record = i == 1 and change.record ~= false, limbs = math.max(0, 13 - 2 * i), parries = 3 * i, wave = if i == 3 then 11 else 14 }
	end
	return state({
		stage = "Results", ends = NOW + 18, match = match(mode, change.match), people = people(n, change.me or { role = "In" }, { role = "In" }),
		course = course({ phase = if mode == "Endless" then "Lost" else "Over" }),
		results = { why = change.why or (if mode == "Endless" then "Fallen" else "Goal"), wave = if mode == "Endless" then 14 else 0, seconds = 747, winner = winner, lines = lines },
	})
end

-- What the till says after a wave or a match (CounterModel.Reward). parts: { what, coins }...
local function reward(kind, why, ...)
	local r = { kind = kind, coins = 0, lines = {}, why = why }
	for _, part in { ... } do
		r.coins += part[2]
		table.insert(r.lines, { what = part[1], coins = part[2] })
	end
	return r
end
-- Pages of results with all that belongs to them, by name: for the pictures (Pages) and for a look in Studio (Net.Probe, "page").
Sessions.PAGES = {
	alone = { mode = "Endless", n = 1, rewards = { reward("Wave", nil, { "wave", 940 }, { "great", 144 }), reward("Match", nil, { "mark", 100 }, { "tasks", 100 }) } },
	run = { mode = "Endless", n = 4, rewards = { reward("Wave", nil, { "wave", 184 }) } },
	free = { mode = "FreeForAll", n = 8, rewards = { reward("Match", "day") } },
	nothing = { mode = "Endless", n = 1, rewards = { reward("Match", "idle") } },
	-- the longest line, for one alone and beside a table
	lost = { mode = "Endless", n = 1, rewards = { reward("Wave", "lost", { "wave", 1284 }) } },
	["run-lost"] = { mode = "Endless", n = 4, rewards = { reward("Wave", "lost", { "wave", 1284 }) } },
	["free-outside"] = { mode = "FreeForAll", n = 5, change = { me = { role = "Hall" }, winner = 2 }, rewards = {} },
	duel = { mode = "Duel", n = 2, change = { winner = 2 }, rewards = {} },
	["duel-left"] = { mode = "Duel", n = 2, change = { why = "Left" }, rewards = {} },
	["duel-again"] = { mode = "Duel", n = 2, rewards = { reward("Match", "again", { "match", 9 }, { "won", 6 }) } },
}
-- A great opponent, a mark never reached before and a task, all with one wave: more than that cannot come together.
Sessions.GREAT = reward("Wave", nil, { "wave", 56 }, { "great", 20 }, { "mark", 100 }, { "tasks", 100 })
-- And what stands in the fight's list. me: the player who looks.
function Sessions.news(me, name)
	return {
		rewards = { Sessions.GREAT },
		fell = { { name = "Marcus the Unbroken", id = -2, by = "Elite Raider" }, { name = "Gladiator", by = name, byId = me, edge = true } },
	}
end

-- A fighter as ClientWorld keeps it. lost: limbs that are gone; hurt: share of the voxels that are, everywhere.
local bodies = {}
function Sessions.fighter(id, kitName, change)
	change = change or {}
	local kit = Kit.get(kitName or "Player")
	local key = `{kitName} {change.hurt and id} {change.hurt}`
	local grid = bodies[key] or kit.build(1, 0.3, 1)
	if change.hurt and not bodies[key] then
		local random = Random.new(id)
		for idx = 0, grid.cells - 1 do
			if buffer.readu8(grid.state, idx) == 1 and random:NextNumber() < change.hurt then buffer.writeu8(grid.state, idx, 2) end
		end
	end
	bodies[key] = grid
	local missing = {}
	for _, name in change.lost or {} do missing[name] = true end
	return {
		id = id, rev = 0, alive = change.alive ~= false, kit = kit, grid = grid, view = {},
		state = { missing = missing, frame = CFrame.new(change.at or Vector3.new(6 * id, 0, 0)), weapon = change.weapon or "Longsword" },
	}
end

-- What CombatHud.frame is given: players 1 to 4 have bodies, the own one is the first.
function Sessions.input(state, change)
	change = change or {}
	local vitals = OwnVitals.new(Vitals)
	vitals:receive({ stamina = change.stamina or 72, rest = 5, meters = { Longsword = change.meter or 0.6, Katana = 1 } }, Sessions.NOW)
	local fighters = {
		Sessions.fighter(1, "Player", { hurt = 0.12 }), Sessions.fighter(2, "Player", { hurt = 0.3, lost = { "LeftArm" } }),
		Sessions.fighter(3, "Player", { hurt = 0.02 }), Sessions.fighter(4, "Player", { alive = false }),
	}
	if change.foe then fighters[9] = Sessions.fighter(9, change.foe, { hurt = 0.2, at = Vector3.new(0, 0, -12) }) end
	local out = {
		own = fighters[1], fighters = fighters, vitals = vitals, cost = Vitals.ROLL, loadout = { "Longsword", "Katana", "Hammer" }, weapons = Weapons.all, now = Sessions.NOW,
		state = state, me = 1, watched = nil, several = false, fell = nil, strip = nil, covered = false, gates = {}, eye = CFrame.new(0, 8, 14), fov = 70,
	}
	for k, v in change.input or {} do out[k] = v end
	if change.without then out.own = nil; fighters[1] = nil end
	return out
end

return Sessions
