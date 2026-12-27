--!nocheck
-- What everybody is told of the session, and who may ask for what (VoxelNet/SessionModel).
return function(t)
	local expect = t.expect
	local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)

	local function person(id, role, more)
		local p = { id = id, name = `P{id}`, role = role, loaded = true, ready = false, vote = "", fighter = id * 10, alive = true, kills = 0, falls = 0, rounds = 0 }
		for k, v in more or {} do p[k] = v end
		return p
	end
	local function state(stage, match, people, more)
		local s = { stage = stage, ends = 0, since = 0, arena = "Colosseum", layout = "The Old Ring", match = match, choices = {}, invites = {}, people = people }
		for k, v in more or {} do s[k] = v end
		return s
	end
	local function endless(host, open) return { mode = "Endless", difficulty = "Hard", format = "", open = open ~= false, hazards = true, host = host } end
	local function same(a, b, at)
		if type(a) ~= "table" or type(b) ~= "table" then expect.equal(a, b, at); return end
		for k, v in a do same(v, b[k], `{at}.{k}`) end
		for k in b do expect.truthy(a[k] ~= nil, `{at}.{k} is too much`) end
	end

	t.test("session: what is written is what is read, whatever the names are", function()
		local full = state("Results", endless(-1), { person(-1, "In", { name = "Örk the 3rd", ready = true, vote = "Nexus", kills = 7 }), person(5123456789, "Queue", { alive = false, loaded = false, fighter = 0 }) }, {
			ends = 1234.5, since = 1000.25, choices = { { arena = "Nexus", title = "The Nexus", votes = 2 }, { arena = "Colosseum", title = "Colosseum", votes = 0 } },
			course = { phase = "Lost", ends = 1230, title = "The Pack", wave = 12, left = 3, kinds = { "Raider*", "Raider" }, boss = false, returns = 0, round = 0, goal = 0, won = 0 },
			results = { why = "Fallen", wave = 12, seconds = 431.5, winner = 0, lines = { { id = -1, name = "Örk the 3rd", kills = 7, monsters = 1, helped = 2, falls = 1, rounds = 0, best = 12, record = true, limbs = 9, parries = 4, wave = 12 } } },
		})
		local wire = SessionModel.write(full)
		for name, value in wire do expect.truthy(({ string = true, number = true, boolean = true })[type(value)], `{name} can be an attribute`) end
		same(full, SessionModel.read(wire), "state")
		local hall = state("Hall", nil, {})
		same(hall, SessionModel.read(SessionModel.write(hall)), "hall")
		expect.equal(SessionModel.read({}).stage, "Hall", "nothing has arrived yet")
		-- a name cannot make two people out of one
		local sly = SessionModel.read(SessionModel.write(state("Hall", nil, { person(1, "Hall", { name = "a\n2\tb\tIn" }) })))
		expect.equal(#sly.people, 1); expect.equal(sly.people[1].role, "Hall")
	end)

	t.test("session: only the shape of an ask counts, and nothing raises", function()
		local ask = SessionModel.ask
		for _, bad in { 1, "open", false, {}, { kind = 5 }, { kind = "win" }, { kind = "open", mode = 5 }, { kind = "open", mode = string.rep("x", 99) }, { kind = "ready", yes = "1" }, { kind = "change", open = 0 }, { kind = "invite", who = "2" }, { kind = "invite", who = 0 / 0 }, { kind = "answer", who = 1e300 } } do
			expect.equal(ask(bad), nil)
		end
		expect.equal(ask(nil), nil)
		local got = ask({ kind = "open", mode = "Endless", difficulty = "Hard", open = false, winner = 5 })
		expect.equal(got.mode, "Endless"); expect.equal(got.open, false); expect.equal(got.winner, nil, "nothing else gets through")
		got = ask({ kind = "answer", who = -2, yes = true }); expect.equal(got.who, -2); expect.equal(got.yes, true)
	end)

	t.test("session: a match is described whole, and what does not exist is none", function()
		local function describe(...) return SessionModel.describe(...) end
		local m = describe({ kind = "open", mode = "Endless" }, nil, 1)
		expect.equal(m.difficulty, "Normal"); expect.equal(m.open, true); expect.equal(m.hazards, true); expect.equal(m.host, 1)
		m = describe({ kind = "change", difficulty = "Easy" }, m, 1); expect.equal(m.difficulty, "Easy"); expect.equal(m.mode, "Endless")
		m = describe({ kind = "change", mode = "Duel" }, m, 1); expect.equal(m.format, "Three"); expect.equal(m.difficulty, ""); expect.equal(m.hazards, false, "steel, unless both want more")
		m = describe({ kind = "change", format = "Five", hazards = true, open = false }, m, 1); expect.equal(m.format, "Five"); expect.equal(m.hazards, true); expect.equal(m.open, true, "nobody fights a duel alone")
		m = describe({ kind = "change", mode = "FreeForAll", hazards = false }, m, 1); expect.equal(m.hazards, true); expect.equal(SessionModel.format(m).goal, 10)
		expect.equal(describe({ kind = "open", mode = "Campaign" }, nil, 1), nil); expect.equal(describe({ kind = "open" }, nil, 1), nil)
		expect.equal(describe({ kind = "open", mode = "Endless", difficulty = "God" }, nil, 1), nil); expect.equal(describe({ kind = "open", mode = "Duel", format = "Kills" }, nil, 1), nil)
	end)

	t.test("session: nobody ends or changes what is not theirs, and nobody has the arena for good", function()
		local function can(s, id, kind, more, now)
			local ask = { kind = kind }
			for k, v in more or {} do ask[k] = v end
			local ok, why = SessionModel.can(s, id, ask, now or 100)
			return if ok then "yes" else why
		end
		local E = { mode = "Endless" }
		local hall = state("Hall", nil, { person(1, "Hall"), person(2, "Hall", { loaded = false }) })
		expect.equal(can(hall, 1, "open", E), "yes"); expect.equal(can(hall, 2, "open", E), "loading"); expect.equal(can(hall, 3, "open", E), "loading", "not here")
		expect.equal(can(hall, 1, "open", { mode = "x" }), "unknown"); expect.equal(can(hall, 1, "join"), "nothing"); expect.equal(can(hall, 1, "start"), "outside"); expect.equal(can(hall, 1, "leave"), "outside")
		-- gathering: 1 is host, 2 has joined, 3 looks on
		local g = state("Gather", endless(1), { person(1, "In"), person(2, "In"), person(3, "Hall") }, { choices = { { arena = "Nexus", title = "", votes = 0 } } })
		for _, kind in { "change", "start" } do
			expect.equal(can(g, 1, kind), "yes"); expect.equal(can(g, 2, kind), "host"); expect.equal(can(g, 3, kind), "outside")
		end
		expect.equal(can(g, 3, "open", E), "running"); expect.equal(can(g, 3, "join"), "yes"); expect.equal(can(g, 2, "join"), "already"); expect.equal(can(g, 2, "ready", { yes = true }), "yes")
		expect.equal(can(g, 2, "vote", { arena = "Nexus" }), "yes"); expect.equal(can(g, 2, "vote", { arena = "Home" }), "unknown"); expect.equal(can(g, 1, "again"), "running")
		expect.equal(can(state("Gather", { mode = "Duel", difficulty = "", format = "Three", open = true, hazards = false, host = 1 }, { person(1, "In") }), 1, "start"), "few")
		-- it runs: whoever is in it can go, and that is all
		local m = state("Match", endless(1), { person(1, "In"), person(2, "In", { alive = false }), person(3, "Hall") })
		for id = 1, 2 do
			for _, kind in { "change", "start", "ready", "vote" } do expect.equal(can(m, id, kind), "begun") end
			expect.equal(can(m, id, "leave"), "yes"); expect.equal(can(m, id, "again"), "running")
		end
		expect.equal(can(m, 3, "leave"), "outside"); expect.equal(can(m, 3, "change"), "outside"); expect.equal(can(m, 3, "join"), "yes")
		-- between two waves whoever stands may be ready for the next
		m.course = { phase = "Breath", ends = 110 }
		expect.equal(can(m, 1, "ready"), "yes"); expect.equal(can(m, 2, "ready"), "outside"); expect.equal(can(m, 3, "ready"), "outside"); expect.equal(can(m, 1, "vote"), "begun")
		expect.equal(SessionModel.hurries(m, 1, 105), true); expect.equal(SessionModel.hurries(m, 1, 107.5), false, "it comes already"); expect.equal(SessionModel.hurries(m, 2, 105), false); expect.equal(SessionModel.hurries(m, 9, 105), false)
		m.people[1].ready = true; expect.equal(SessionModel.hurries(m, 1, 105), false); m.course.phase = "Fight"; expect.equal(can(m, 1, "ready"), "begun")
		-- once a wave is won everybody in the run may, also who has fallen in it, however short that end is
		m.course = { phase = "Won", ends = 101 }; m.people[1].ready = false; m.people[1].alive = false
		expect.equal(can(m, 1, "ready"), "yes"); expect.equal(can(m, 2, "ready"), "yes"); expect.equal(can(m, 3, "ready"), "outside")
		expect.equal(SessionModel.hurries(m, 1, 100.9), true); expect.equal(SessionModel.hurries(m, 3, 100), false); m.people[1].alive = true
		m.course = { phase = "Move", ends = 101 }; expect.equal(can(m, 1, "ready"), "begun"); expect.equal(SessionModel.hurries(m, 1, 100), false)
		-- results: again, unless others wait; then the hall is theirs for a while
		local r = state("Results", endless(1), { person(1, "In"), person(3, "Hall") })
		expect.equal(can(r, 1, "again"), "yes"); expect.equal(can(r, 3, "again"), "outside")
		r.people[2].role = "Queue"; expect.equal(can(r, 1, "again"), "turn"); expect.equal(can(r, 3, "again"), "outside")
		local after = state("Hall", nil, { person(1, "Hall"), person(3, "Queue") }, { ends = 110 })
		expect.equal(can(after, 1, "open", E, 105), "turn"); expect.equal(can(after, 3, "open", E, 105), "yes"); expect.equal(can(after, 1, "open", E, 110), "yes")
		for _, why in { "loading", "running", "turn", "host", "begun", "few", "nothing", "already", "outside", "unknown" } do expect.truthy(SessionModel.REASONS[why], why) end
	end)

	t.test("session: where somebody comes in who joins", function()
		local place = SessionModel.place
		local four = { person(1, "In"), person(2, "In"), person(3, "In"), person(4, "Hall"), person(5, "Hall") }
		expect.equal(place(state("Gather", endless(1), four), 4), "In"); expect.equal(place(state("Match", endless(1), four), 4), "Next"); expect.equal(place(state("Loading", endless(1), four), 4), "Next")
		four[4].role = "Next"; expect.equal(place(state("Match", endless(1), four), 5), "Queue", "four are enough"); four[4].role = "Hall"
		expect.equal(place(state("Match", endless(1, false), four), 4), "Queue"); expect.equal(place(state("Results", endless(1), four), 4), "Queue")
		local function other(mode, format) return { mode = mode, difficulty = "", format = format, open = true, hazards = true, host = 1 } end
		expect.equal(place(state("Match", other("FreeForAll", "Kills"), four), 4), "Next"); expect.equal(place(state("Match", other("FreeForAll", "Last"), four), 4), "Queue")
		expect.equal(place(state("Match", other("Duel", "Three"), { person(1, "In"), person(2, "Hall") }), 2), "Queue")
		expect.equal(place(state("Gather", other("Duel", "Three"), { person(1, "In"), person(2, "Hall") }), 2), "In")
	end)
end
