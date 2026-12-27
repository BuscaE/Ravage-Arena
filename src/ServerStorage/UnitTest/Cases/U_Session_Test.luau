-- The session on paper: who plays what, who comes and goes in every stage, and what it comes to. The course is the real
-- Endless one; bodies, arena and opponents are marks on paper.
return function(t)
	local expect = t.expect
	local Modes = game:GetService("ServerStorage").VoxelLab.Modes
	local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
	local Encounters = require(Modes.Parent.Encounters.Encounters)
	local Duel, Endless, Session, Tally = require(Modes.Duel), require(Modes.Endless), require(Modes.Session), require(Modes.Tally)
	local DT = 1 / 20

	-- W.lost: nobody finds the way to the players any more. auto: as Session.new takes it. other: makes another course. W.last: the wave after which the arena changes.
	local function world(auto, other)
		local W = { clock = 1000, people = {}, there = {}, built = true, builds = 0, cleans = 0, saved = {}, warnings = {}, choices = {}, bodies = 0, moves = 0, ground = {}, reports = {} }
		local S
		local ground = {
			next = function(wave, players)
				local comers = {}
				for i = 1, players do comers[i] = { kind = if wave % 5 == 0 and i == 1 then "Ravager" else "Raider" } end
				return { wave = wave, title = `Wave {wave}`, comers = comers, boss = wave % 5 == 0, last = wave == W.last, entrances = 1, together = 5 }
			end,
			enter = function(comer) local o = { kind = comer.kind, stands = true }; table.insert(W.there, o); return o end,
			stands = function(o) return o.stands end,
			leave = function(o) o.stands = false; local i = table.find(W.there, o); if i then table.remove(W.there, i) end end,
			mend = function() end, clean = function() end, mood = function() return if W.lost then "Lost" else "Busy" end,
			move = function() W.moves += 1 end, moved = function() return W.built end,
		}
		S = Session.new({
			now = function() return W.clock end, people = function() return W.people end,
			tell = function(state) W.state = SessionModel.read(SessionModel.write(state)) end,
			choices = function() return table.clone(W.choices) end,
			build = function(match, arena) W.builds += 1; W.arena = arena; W.match = match end, built = function() return W.built end,
			arena = function() return "Colosseum", "The Old Ring" end,
			course = function(_, io) return if other then other(io) else Endless.new(io, ground, 10) end,
			clean = function() W.cleans += 1; table.clear(W.there) end,
			record = function(_, entry, wave) table.insert(W.saved, `{entry.id}:{wave}`); return wave, true end,
			report = function(report) table.insert(W.reports, report) end,
			warn = function(text) table.insert(W.warnings, text) end,
		}, auto)
		W.session = S
		function W.join(id, loading)
			local p = { id = id, name = `P{id}`, loaded = not loading, fighter = 0, alive = false, whole = 1, fellAt = nil }
			table.insert(W.people, p)
			return p
		end
		function W.leave(p) table.remove(W.people, table.find(W.people, p)) end
		function W.fall(p, by) p.alive, p.fellAt = false, W.clock; S:fell(p, { player = p.id, by = by }) end
		function W.step()
			W.clock += DT
			S:step(DT)
			for _, p in W.people do -- as PlayerBinding does it
				if not p.loaded or not S:body(p.id) then
					p.fighter, p.alive, p.fellAt = 0, false, nil
				elseif p.fighter == 0 or (not p.alive and S:returns(p.id, W.clock - p.fellAt)) then
					W.bodies += 1
					p.fighter, p.alive, p.fellAt = W.bodies, true, nil
				end
			end
		end
		function W.run(seconds) for _ = 1, math.round(seconds / DT) do W.step() end end
		function W.till(what) for _ = 1, 4000 do if what() then return true end; W.step() end; return false end
		function W.stage(stage) return W.till(function() return W.state ~= nil and W.state.stage == stage end) end
		function W.phase(phase) return W.till(function() return W.state ~= nil and W.state.course ~= nil and W.state.course.phase == phase end) end
		-- the wave falls: every one of them by whoever is named
		function W.win(by)
			W.phase("Fight"); W.run(1)
			while W.state.course.phase == "Fight" do
				for _, o in W.there do
					if o.stands then o.stands = false; S:fell(o, { kind = o.kind, by = by }) end
				end
				W.step()
			end
		end
		function W.ask(p, ask) return S:ask(p.id, ask) end
		function W.role(p) return SessionModel.person(W.state, p.id).role end
		return W
	end

	t.test("session: the hall: everybody walks about, nobody can be hurt, and nobody loads for ever for the others", function()
		local W = world()
		W.run(1); expect.equal(W.state.stage, "Hall"); expect.equal(#W.state.people, 0)
		local a, b = W.join(1), W.join(2, true)
		W.run(1); expect.equal(a.alive, true); expect.equal(b.alive, false); expect.equal(select(2, W.session:stance(1)), true, "safe")
		expect.equal(select(2, W.ask(b, { kind = "open", mode = "Endless" })), "loading")
		expect.equal(select(2, W.session:ask(77, { kind = "open", mode = "Endless" })), "loading", "nobody of that number")
		W.fall(a); W.run(3); expect.equal(a.alive, true, "stands up again")
		expect.equal(W.ask(a, { kind = "open", mode = "Endless", open = true }), true)
		W.run(120); expect.equal(W.state.stage, "Gather", "one alone may wait as long as they like"); expect.equal(W.state.ends, 0)
		b.loaded = true; W.run(1); expect.equal(W.role(b), "Hall"); expect.equal(b.alive, true)
	end)

	t.test("session: alone: begins at once, runs, ends, and there is a result", function()
		local W = world()
		local a = W.join(1); W.run(0.2)
		expect.equal(W.ask(a, { kind = "open", mode = "Endless", difficulty = "Hard", open = false }), true); W.run(0.1)
		expect.equal(W.state.stage, "Loading"); expect.equal(a.fighter, 0, "nobody is in the arena while it is changed"); expect.equal(W.match.difficulty, "Hard")
		expect.truthy(W.stage("Match")); W.run(0.1); expect.equal(a.alive, true); expect.equal(W.state.course.phase, "Breath")
		local side, safe = W.session:stance(1); expect.equal(side, "Players"); expect.equal(safe, false)
		for _ = 1, 5 do W.win(1) end
		W.phase("Fight"); W.fall(a); expect.truthy(W.stage("Results"))
		local r = W.state.results
		expect.equal(r.why, "Fallen"); expect.equal(r.wave, 6); expect.equal(#r.lines, 1); expect.truthy(r.seconds > 50)
		local line = r.lines[1]
		expect.equal(line.kills, 5); expect.equal(line.monsters, 1); expect.equal(line.falls, 1); expect.equal(line.best, 6); expect.equal(line.record, true)
		expect.equal(table.concat(W.saved, " "), "1:6", "written down once")
		W.run(5); expect.equal(a.alive, false, "it lies there")
		-- once more: from the first wave, with nothing left of the last one
		expect.equal(W.ask(a, { kind = "again" }), true); expect.truthy(W.stage("Match")); W.run(0.1)
		expect.equal(W.state.course.wave, 1); expect.equal(a.alive, true); expect.equal(W.state.people[1].kills, 0); expect.equal(W.builds, 2)
		W.phase("Fight"); W.fall(a); W.stage("Results"); W.run(SessionModel.RESULTS + 1)
		expect.equal(W.state.stage, "Hall"); expect.equal(a.alive, true); expect.equal(W.state.results, nil); expect.equal(W.state.match, nil)
	end)

	t.test("session: friends gather: the match begins when all are ready, when the host says so, or by itself", function()
		for _, how in { "ready", "start", "wait" } do
			local W = world()
			local a, b = W.join(1), W.join(2); W.run(0.2)
			W.ask(a, { kind = "open", mode = "Endless", open = true }); W.run(5)
			expect.equal(W.ask(b, { kind = "join" }), true); W.run(0.2)
			expect.equal(W.role(b), "In"); expect.near(W.state.ends - W.clock, SessionModel.GATHER, 0.3)
			expect.equal(select(2, W.ask(b, { kind = "start" })), "host"); expect.equal(select(2, W.ask(b, { kind = "change", difficulty = "Hard" })), "host")
			if how == "ready" then
				W.ask(b, { kind = "ready", yes = true }); W.run(1); expect.equal(W.state.stage, "Gather")
				W.ask(a, { kind = "change", difficulty = "Hard" }); W.run(0.1); expect.equal(W.state.people[2].ready, false, "that was for another match")
				W.ask(b, { kind = "ready", yes = true }); W.ask(a, { kind = "ready", yes = true })
			elseif how == "start" then W.ask(a, { kind = "start" })
			else W.run(SessionModel.GATHER) end
			W.run(0.1); expect.equal(W.state.stage, "Loading", how)
		end
	end)

	t.test("session: a full one: the fifth is queued, and nobody of them can keep the arena for good", function()
		local W = world()
		local all = {}; for i = 1, 5 do all[i] = W.join(i) end
		W.run(0.2); W.ask(all[1], { kind = "open", mode = "Endless", open = true })
		for i = 2, 5 do W.ask(all[i], { kind = "join" }) end
		W.run(0.1); expect.equal(W.role(all[4]), "In"); expect.equal(W.role(all[5]), "Queue")
		W.ask(all[1], { kind = "start" }); W.phase("Fight"); expect.equal(all[5].fighter, 0, "watches")
		for i = 1, 4 do W.fall(all[i]) end
		W.stage("Results"); expect.near(W.state.ends - W.clock, Session.HURRIED, 0.3)
		expect.equal(select(2, W.ask(all[1], { kind = "again" })), "turn")
		W.stage("Hall"); W.run(0.1); expect.equal(all[5].alive, true); expect.near(W.state.ends - W.clock, SessionModel.TURN, 0.3)
		expect.equal(select(2, W.ask(all[1], { kind = "open", mode = "Endless" })), "turn")
		expect.equal(W.ask(all[5], { kind = "open", mode = "Endless", open = false }), true); W.run(0.1); expect.equal(W.state.match.host, 5)
	end)

	t.test("session: whoever is queued and does nothing loses the turn", function()
		local W = world()
		local a, b = W.join(1), W.join(2); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = false }); W.phase("Fight"); W.ask(b, { kind = "join" }); W.run(0.1); expect.equal(W.role(b), "Queue")
		W.fall(a); W.stage("Hall"); W.run(SessionModel.TURN + 0.5)
		expect.equal(W.state.ends, 0); expect.equal(W.role(b), "Hall"); expect.equal(W.ask(a, { kind = "open", mode = "Endless" }), true)
	end)

	t.test("session: somebody joins a run: never into a fight, and in the last second they are queued", function()
		local W = world()
		local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(a, { kind = "start" }); W.phase("Fight"); W.run(1)
		expect.equal(W.ask(b, { kind = "join" }), true); W.run(5); expect.equal(W.role(b), "Next"); expect.equal(b.fighter, 0)
		W.win(1); expect.equal(b.fighter, 0, "not while the end is shown"); W.phase("Breath"); W.run(0.2); expect.equal(W.role(b), "In"); expect.equal(b.alive, true)
		expect.equal(#W.there, 0); W.phase("Fight"); W.run(2); expect.equal(#W.there, 2, "for two now")
		-- the last one falls, and somebody joins in that very moment
		W.fall(a); W.fall(b); W.ask(c, { kind = "join" }); W.run(0.1); expect.equal(W.role(c), "Next")
		W.stage("Results"); expect.equal(#W.state.results.lines, 2); expect.equal(W.role(c), "Queue")
		expect.truthy(W.stage("Hall")); W.run(0.1); expect.equal(c.alive, true); expect.truthy(W.state.ends > W.clock, "their turn")
	end)

	t.test("session: one falls, is back with the next wave, and the run goes on as long as somebody stands", function()
		local W = world()
		local a, b = W.join(1), W.join(2); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(b, { kind = "join" }); W.ask(a, { kind = "start" })
		W.phase("Fight"); W.run(1); W.fall(b); W.run(20); expect.equal(b.alive, false); expect.equal(W.state.course.phase, "Fight")
		W.win(1); W.phase("Breath"); W.run(0.1); expect.equal(b.alive, true)
		-- both fall in the same moment as the last opponent: won
		W.phase("Fight"); W.run(1); for _, o in W.there do o.stands = false end; W.fall(a); W.fall(b)
		W.run(0.1); expect.equal(W.state.course.phase, "Won"); W.phase("Breath"); W.run(2); expect.equal(a.alive and b.alive, true); expect.equal(W.state.course.wave, 3)
	end)

	t.test("session: the connection is lost, in every stage: the others go on, and alone nothing is left running", function()
		for _, stage in { "Gather", "Loading", "Match", "Results" } do
			for _, others in { true, false } do
				local W = world()
				local a, b = W.join(1), if others then W.join(2) else nil
				W.run(0.2); W.ask(a, { kind = "open", mode = "Endless", open = true })
				if b then W.ask(b, { kind = "join" }) end
				if stage ~= "Gather" then W.ask(a, { kind = "start" }) end
				if stage == "Match" then W.phase("Fight"); W.run(1) end
				if stage == "Results" then W.phase("Fight"); W.fall(a); if b then W.fall(b) end end
				expect.truthy(W.stage(stage)); W.leave(a); W.run(0.2)
				if b then
					expect.equal(W.state.stage, stage); expect.equal(W.state.match.host, 2, "the host is whoever is left"); expect.equal(#W.state.people, 1)
				else
					expect.truthy(W.stage("Hall"), stage); expect.equal(#W.there, 0, "nobody stands there any more"); expect.equal(W.state.course, nil)
				end
			end
		end
	end)

	t.test("session: whoever goes back to the hall leaves the others alone, and their run is written down", function()
		local W = world()
		local a, b = W.join(1), W.join(2); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(b, { kind = "join" }); W.ask(a, { kind = "start" })
		W.phase("Fight"); W.win(1); W.phase("Fight")
		expect.equal(W.ask(a, { kind = "leave" }), true); W.run(0.2)
		expect.equal(W.state.stage, "Match"); expect.equal(W.role(a), "Hall"); expect.equal(a.fighter, 0); expect.equal(W.state.match.host, 2)
		expect.equal(table.concat(W.saved, " "), "1:2")
		-- comes back: with the next wave, and with what they had
		W.ask(a, { kind = "join" }); W.win(2); W.phase("Breath"); W.run(0.2); expect.equal(W.role(a), "In")
		local own = SessionModel.person(W.state, 1); expect.truthy(own.kills >= 1, "what was done before")
		-- the last one goes
		W.phase("Fight"); W.ask(a, { kind = "leave" }); W.ask(b, { kind = "leave" }); W.run(0.2)
		expect.truthy(W.stage("Hall")); expect.equal(#W.there, 0); expect.equal(a.alive and b.alive, true)
	end)

	t.test("session: the last one goes in the very moment in which the match begins: the arena is free again", function()
		for _, mode in { "Endless", "Duel" } do
			local W = world(nil, if mode == "Duel" then function(io) return Duel.new(io, { goal = 2, seconds = 120 }, { begin = function() end, ended = function() end, fresh = function() end }) end else nil)
			local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
			W.ask(a, { kind = "open", mode = mode, open = mode == "Duel" }); W.run(0.1)
			if mode == "Duel" then W.ask(b, { kind = "join" }); W.ask(a, { kind = "start" }) end
			expect.truthy(W.stage("Match")); expect.equal(W.ask(a, { kind = "leave" }), true); W.ask(b, { kind = "leave" })
			W.run(1); expect.equal(W.state.stage, "Hall", mode); expect.equal(W.ask(c, { kind = "open", mode = "Endless" }), true)
		end
	end)

	t.test("session: somebody loses the connection and is back a moment later: a place in the run, and the same line in the result", function()
		local W = world()
		local a, b = W.join(1), W.join(2); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(b, { kind = "join" }); W.ask(a, { kind = "start" })
		W.win(2); W.leave(b); W.run(1); b = W.join(2); W.run(0.2); W.ask(b, { kind = "join" }); W.phase("Fight"); W.run(0.5)
		expect.equal(W.role(b), "In"); W.fall(a); W.fall(b); W.stage("Results")
		expect.equal(#W.state.results.lines, 2); expect.equal(W.state.results.lines[1].id, 2, "who has felled more stands first"); expect.equal(W.state.results.lines[1].kills, 2)
	end)

	t.test("session: again: those who want to go on do, the others are in the hall; one who says nothing holds nobody up for good", function()
		local W = world()
		local a, b = W.join(1), W.join(2); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(b, { kind = "join" }); W.ask(a, { kind = "start" })
		W.phase("Fight"); W.fall(a); W.fall(b); W.stage("Results"); W.ask(b, { kind = "again" }); W.run(2); expect.equal(W.state.stage, "Results")
		W.run(SessionModel.RESULTS); expect.equal(W.state.stage, "Match"); expect.equal(W.role(a), "Hall"); expect.equal(W.role(b), "In"); expect.equal(W.state.match.host, 2)
		expect.equal(a.fighter, 0, "watches")
	end)

	t.test("session: an arena that takes its time, or never stands", function()
		local W = world()
		W.last = 1; local a = W.join(1); W.run(0.2); W.built = false
		W.ask(a, { kind = "open", mode = "Endless", open = false }); W.run(10); expect.equal(W.state.stage, "Loading"); expect.equal(#W.warnings, 0)
		W.run(Session.LIMIT); expect.equal(W.state.stage, "Match"); expect.equal(#W.warnings, 1)
		-- in the middle of a run: everybody keeps the body, whoever has fallen comes with the breath after it
		W.built = true
		W.win(1); expect.truthy(W.phase("Move")); expect.equal(a.alive, true); expect.equal(W.moves, 1); expect.truthy(W.phase("Breath")); expect.equal(W.state.course.wave, 2)
	end)

	t.test("session: the next wave comes sooner when all in the run are ready for it, and never because of one", function()
		local W = world(); local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		local ready = { kind = "ready", yes = true }
		local function left() return W.state.course.ends - W.clock end
		local function shown(p) return SessionModel.hurries(W.state, p.id, W.clock) end
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(b, { kind = "join" }); W.run(0.1); expect.equal(shown(a), false)
		W.ask(a, ready); W.ask(b, ready); W.phase("Breath"); W.run(0.2)
		expect.truthy(left() > SessionModel.HURRY + 1, "ready for the match is not ready for the wave"); expect.equal(shown(a), true); expect.equal(shown(c), false)
		W.phase("Fight"); expect.equal(shown(a), false); expect.equal(select(2, W.ask(a, ready)), "begun")
		W.win(1); W.phase("Breath"); W.run(0.2); expect.truthy(left() > 9)
		expect.equal(W.ask(a, ready), true); W.run(1); expect.truthy(left() > 8, "one is not ready"); expect.equal(shown(a), false); expect.equal(shown(b), true)
		expect.equal(select(2, W.ask(c, ready)), "outside"); W.ask(a, { kind = "ready", yes = false }); W.ask(b, ready); W.run(1); expect.truthy(left() > 7, "they have thought better of it")
		W.ask(a, ready); W.run(0.1); expect.near(left(), SessionModel.HURRY, 0.16); expect.equal(W.state.people[1].ready, true)
		W.run(SessionModel.HURRY); expect.equal(W.state.course.phase, "Fight"); expect.equal(W.state.people[1].ready, false, "every breath anew")
		-- one falls in the fight: back with the breath, and asked too
		W.fall(b); W.win(1); W.phase("Breath"); W.ask(a, ready); W.run(2); expect.equal(b.alive, true); expect.truthy(left() > 7); expect.equal(shown(b), true)
		-- the one all wait for goes
		W.ask(b, { kind = "leave" }); W.run(0.1); expect.near(left(), SessionModel.HURRY, 0.16)
		-- somebody comes in who has not said it: what has been cut short stays so
		W.ask(c, { kind = "join" }); W.run(0.5); expect.equal(W.role(c), "In"); expect.truthy(left() < SessionModel.HURRY); W.phase("Fight"); expect.equal(c.alive, true)
	end)

	t.test("session: whoever is ready once the wave is won need not say so again in the breath, nor in the next arena", function()
		local W = world(); W.last = 5; local a, b = W.join(1), W.join(2); W.run(0.2)
		local ready = { kind = "ready", yes = true }
		local function passed(from) local began = W.clock; W.phase(from); return W.clock - began end
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.ask(b, { kind = "join" }); W.run(0.1); W.ask(a, { kind = "start" })
		for wave = 1, 4 do -- an end like any other lasts as long as ever; what is said in it counts for the breath
			if wave > 1 then W.phase("Fight"); W.fall(b) end
			W.win(1); expect.equal(W.state.course.phase, "Won"); expect.equal(SessionModel.hurries(W.state, 1, W.clock), true)
			expect.equal(SessionModel.hurries(W.state, 2, W.clock), true, "whoever has fallen is asked too")
			expect.equal(W.ask(a, ready), true); expect.equal(W.ask(b, ready), true)
			expect.near(passed("Breath"), Encounters.WON, 0.16); W.run(0.1); expect.equal(W.state.people[1].ready, true)
			expect.near(passed("Fight"), SessionModel.HURRY, 0.16); expect.equal(W.state.people[1].ready, false); expect.equal(b.alive, true)
		end
		-- a great opponent has fallen, and the arena changes: 7 + 2.5 + 10 seconds if nobody says anything
		W.win(1); expect.equal(W.state.course.boss, true); W.ask(a, ready); W.run(Encounters.WON + 1); expect.equal(W.state.course.phase, "Won", "one is not ready")
		W.ask(b, ready); expect.truthy(passed("Move") < 0.16, "long enough"); W.run(0.1); expect.equal(select(2, W.ask(a, ready)), "begun")
		expect.near(passed("Breath"), Encounters.MOVE, 0.16); expect.near(passed("Fight"), SessionModel.HURRY, 0.16); expect.equal(W.state.course.wave, 6); expect.equal(W.moves, 1)
	end)

	t.test("session: a vote: the arena most want, and one of the best when they are even", function()
		local seen = {}
		for try = 1, 12 do
			local W = world(); W.clock += try
			W.choices = { { arena = "A", title = "A", votes = 0 }, { arena = "B", title = "B", votes = 0 }, { arena = "C", title = "C", votes = 0 } }
			local all = {}; for i = 1, 3 do all[i] = W.join(i) end
			W.run(0.2); W.ask(all[1], { kind = "open", mode = "Endless", open = true }); W.ask(all[2], { kind = "join" }); W.ask(all[3], { kind = "join" }); W.run(0.1)
			expect.equal(select(2, W.ask(all[1], { kind = "vote", arena = "Nowhere" })), "unknown")
			W.ask(all[1], { kind = "vote", arena = "B" }); W.ask(all[2], { kind = "vote", arena = "C" }); W.run(0.1); expect.equal(W.state.choices[2].votes, 1)
			if try == 1 then W.ask(all[3], { kind = "vote", arena = "C" }) end
			W.ask(all[1], { kind = "start" }); seen[W.arena] = true
			if try == 1 then expect.equal(W.arena, "C") else expect.truthy(W.arena == "B" or W.arena == "C") end
		end
		expect.truthy(seen.B and seen.C, "not always the same")
	end)

	t.test("invite: one asks another for a duel: a Yes begins it at once, a No costs nothing", function()
		local W = world(nil, function(io) return Duel.new(io, { goal = 2, seconds = 120 }, { begin = function() end, ended = function() end, fresh = function() end }) end)
		local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		expect.equal(select(2, W.ask(a, { kind = "invite", who = 1 })), "unknown", "oneself"); expect.equal(select(2, W.ask(a, { kind = "invite", who = 9 })), "unknown")
		expect.equal(select(2, W.ask(a, { kind = "invite" })), "unknown"); expect.equal(select(2, W.ask(a, { kind = "invite", who = 2, format = "Nine" })), "unknown")
		expect.equal(W.ask(a, { kind = "invite", who = 2, format = "Five", hazards = true }), true); W.run(0.2)
		local i = W.state.invites[1]
		expect.equal(#W.state.invites, 1); expect.equal(i.from, 1); expect.equal(i.to, 2); expect.equal(i.open, true); expect.near(i.ends - W.clock, SessionModel.INVITE, 0.3)
		expect.equal(W.state.stage, "Hall", "nothing has happened yet"); expect.equal(W.role(b), "Hall")
		expect.equal(select(2, W.ask(c, { kind = "answer", who = 1, yes = true })), "late", "it was not for them")
		expect.equal(select(2, W.ask(a, { kind = "answer", who = 2, yes = true })), "late", "nobody says yes for another")
		expect.equal(W.ask(b, { kind = "answer", who = 1, yes = false }), true); W.run(0.2)
		expect.equal(W.state.invites[1].open, false); expect.equal(W.state.stage, "Hall")
		expect.equal(select(2, W.ask(b, { kind = "answer", who = 1, yes = true })), "late", "a No is a No")
		-- and the other way round, a minute later
		W.run(SessionModel.AGAIN + 1); expect.equal(select(2, W.ask(a, { kind = "invite", who = 2 })), "again", "a No holds longer")
		W.run(SessionModel.NO); expect.equal(#W.state.invites, 0)
		expect.equal(W.ask(b, { kind = "invite", who = 1, format = "Five", hazards = true }), true); W.run(1)
		expect.equal(W.ask(a, { kind = "answer", who = 2, yes = true }), true); W.run(0.1)
		expect.equal(W.state.stage, "Loading"); expect.equal(W.match.mode, "Duel"); expect.equal(W.match.format, "Five"); expect.equal(W.match.hazards, true); expect.equal(W.match.host, 2)
		expect.equal(W.role(a), "In"); expect.equal(W.role(b), "In"); expect.equal(W.role(c), "Hall"); expect.equal(#W.state.invites, 0)
		expect.truthy(W.stage("Match")); expect.equal(W.builds, 1)
	end)

	t.test("invite: nobody is pestered: one at a time, not the same again for a while, and a rest for whoever was asked", function()
		local W = world()
		local a, b, c, d = W.join(1), W.join(2), W.join(3), W.join(4); W.run(0.2)
		expect.equal(W.ask(a, { kind = "invite", who = 2 }), true)
		expect.equal(select(2, W.ask(a, { kind = "invite", who = 3 })), "asked"); expect.equal(select(2, W.ask(c, { kind = "invite", who = 2 })), "busy", "they are looking at one")
		W.run(SessionModel.INVITE + 0.5); expect.equal(W.state.invites[1].open, false, "runs out by itself")
		expect.equal(select(2, W.ask(a, { kind = "invite", who = 2 })), "again"); expect.equal(select(2, W.ask(c, { kind = "invite", who = 2 })), "busy", "a rest")
		expect.equal(W.ask(a, { kind = "invite", who = 4 }), true, "somebody else"); expect.equal(W.ask(a, { kind = "answer", who = 4, yes = false }), true, "takes it back")
		W.run(SessionModel.QUIET); expect.equal(W.ask(c, { kind = "invite", who = 2 }), true); expect.equal(select(2, W.ask(a, { kind = "invite", who = 2 })), "again")
		expect.equal(W.ask(b, { kind = "answer", who = 3 }), true, "without a yes it is a No"); W.run(SessionModel.NO)
		-- all of them do nothing but ask for ten minutes: how often is one asked?
		local asked, was = 0, false
		for _ = 1, 600 do
			for _, p in { a, c, d } do W.ask(p, { kind = "invite", who = 2 }) end
			local is = false
			for _, i in W.state.invites do is = is or (i.open and i.to == 2) end
			asked += if is and not was then 1 else 0; was = is
			if is and asked % 2 == 0 then for _, p in { a, c, d } do W.ask(b, { kind = "answer", who = p.id, yes = false }) end end
			W.run(1)
		end
		expect.truthy(asked >= 5 and asked <= 12, `{asked} times`)
		-- whoever leaves and comes back asks no sooner for it
		W.run(SessionModel.NO + SessionModel.INVITE)
		expect.equal(W.ask(a, { kind = "invite", who = 2 }), true); W.leave(a); W.run(0.2); expect.equal(W.state.invites[1].open, false, "gone")
		local again = W.join(1); W.run(0.2); expect.equal(select(2, W.ask(again, { kind = "invite", who = 2 })), "again")
		return `asked {asked} times in ten minutes by three who do nothing else`
	end)

	t.test("invite: both ask each other: that is a Yes; out of a duel that is open; and it ends when one of them plays", function()
		local W = world()
		local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		W.ask(a, { kind = "invite", who = 2 }); expect.equal(W.ask(b, { kind = "invite", who = 1 }), true); W.run(0.1)
		expect.equal(W.state.stage, "Loading"); expect.equal(W.role(a) .. W.role(b), "InIn")
		-- one waits in a duel of their own
		W = world(); a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Duel", format = "Five" }); W.run(0.1); expect.equal(W.state.stage, "Gather")
		expect.equal(select(2, W.ask(b, { kind = "invite", who = 3 })), "running", "the arena is taken")
		expect.equal(W.ask(a, { kind = "invite", who = 2, format = "Three" }), true); W.run(0.1); expect.equal(W.state.invites[1].format, "Five", "of the one that is open")
		expect.equal(W.ask(b, { kind = "answer", who = 1, yes = true }), true); W.run(0.1); expect.equal(W.state.stage, "Loading"); expect.equal(W.match.format, "Five")
		-- the place is taken by somebody else before the answer
		W = world(); a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Duel" }); W.ask(a, { kind = "invite", who = 2 }); W.ask(c, { kind = "join" })
		expect.equal(select(2, W.ask(b, { kind = "answer", who = 1, yes = true })), "running"); W.run(0.1); expect.equal(W.state.invites[1].open, false)
		-- somebody begins a run while one is still thinking
		W = world(); a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		W.ask(a, { kind = "invite", who = 2 }); W.ask(c, { kind = "open", mode = "Endless", open = false }); W.run(0.1)
		expect.equal(W.state.invites[1].open, false); expect.equal(select(2, W.ask(b, { kind = "answer", who = 1, yes = true })), "late")
		expect.equal(select(2, W.ask(a, { kind = "invite", who = 3 })), "running"); expect.equal(W.role(a) .. W.role(b), "HallHall")
	end)

	t.test("session: without a menu it runs by itself: begins, takes in who comes, begins again, and stops when nobody is there", function()
		local W = world({ kind = "open", mode = "Endless", difficulty = "Easy" })
		W.run(3); expect.equal(W.state.stage, "Hall")
		local a, late = W.join(1), W.join(9, true)
		expect.truthy(W.stage("Match")); expect.equal(W.state.match.difficulty, "Easy")
		W.phase("Fight"); local b = W.join(2); W.run(0.2); expect.equal(W.role(b), "Next"); expect.equal(W.role(late), "Hall", "its game still loads")
		W.fall(a); W.stage("Results"); W.run(Session.AUTO + 0.2); expect.equal(W.state.stage, "Loading"); W.stage("Match"); W.run(1); expect.equal(a.alive and b.alive, true)
		W.leave(a); W.leave(b); W.leave(late); W.run(1); expect.equal(W.state.stage, "Hall")
		W.join(3); expect.truthy(W.stage("Match"), "and for the next one again")
	end)

	t.test("session: whatever is asked and whoever comes and goes, it never stands still with somebody in it", function()
		local random = Random.new(11)
		local stages = {}
		for _ = 1, 5 do
			local W = world()
			local kinds = { "open", "change", "start", "ready", "vote", "join", "leave", "again", "invite", "answer" }
			for _ = 1, 300 do
				local n = random:NextInteger(1, 12)
				if n == 1 and #W.people < 7 then W.join(random:NextInteger(1, 1e6), random:NextInteger(1, 4) == 1)
				elseif n == 2 and #W.people > 0 then W.leave(W.people[random:NextInteger(1, #W.people)])
				elseif n == 3 then for _, p in W.people do if p.alive and random:NextInteger(1, 2) == 1 then W.fall(p, 1) end end
				elseif n == 4 then for _, o in W.there do o.stands = false end
				elseif #W.people > 0 then
					W.ask(W.people[random:NextInteger(1, #W.people)], { kind = kinds[random:NextInteger(1, #kinds)], mode = "Endless", open = random:NextInteger(1, 2) == 1, yes = true })
				end
				W.run(random:NextNumber(0.05, 4))
				stages[W.state.stage] = (stages[W.state.stage] or 0) + 1
				local inside = SessionModel.count(W.state, "In")
				if W.state.stage == "Hall" then expect.equal(inside, 0); expect.equal(#W.there, 0)
				elseif inside == 0 then W.run(1.6); expect.truthy(SessionModel.count(W.state, "In") > 0 or W.state.stage == "Hall", `{W.state.stage} of nobody`) end
				expect.truthy(inside <= 4)
			end
			-- everybody goes: the hall, and nothing left over
			table.clear(W.people); W.run(2); expect.equal(W.state.stage, "Hall"); expect.equal(#W.there, 0)
		end
		for _, stage in { "Hall", "Gather", "Loading", "Match", "Results" } do expect.truthy((stages[stage] or 0) > 5, stage) end
	end)

	t.test("session: nobody leaves their place in the phase before a fight against others, and the client goes by the same rule", function()
		local course = { state = { phase = "Ready", title = "", wave = 0, left = 0, kinds = {}, boss = false, returns = 0, round = 1, goal = 2, won = 0 } }
		function course:step() end
		function course:admits() return true end
		function course:stance() return nil, true end
		function course:left() end
		local W = world(nil, function() return course end)
		local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		local function still(p)
			local server, client = select(3, W.session:stance(p.id)), SessionModel.still(W.state, p.id)
			if p ~= c then expect.equal(server, client, "one rule") end
			return client
		end
		expect.equal(still(a), false, "in the hall"); W.ask(a, { kind = "open", mode = "Duel" }); W.run(0.1); W.ask(b, { kind = "join" }); W.run(0.1); expect.equal(still(a), false)
		W.ask(a, { kind = "start" }); W.stage("Match"); W.run(0.2); expect.equal(still(a), true); expect.equal(still(b), true); expect.equal(still(c), false, "watches")
		course.state.phase = "Fight"; W.run(0.2); expect.equal(still(a), false); expect.equal(still(b), false)
		course.state.phase = "Round"; W.run(0.2); expect.equal(still(a), false)
	end)

	t.test("session: a wave that ended because somebody was taken out is played on from, but is nobody's best; each line says how far that one came", function()
		local W = world()
		local a, b = W.join(1), W.join(2); W.run(0.2)
		W.ask(a, { kind = "open", mode = "Endless", open = true }); W.run(0.1); W.ask(b, { kind = "join" }); W.run(0.1); W.ask(a, { kind = "start" })
		W.win(1); W.phase("Fight"); W.lost = true
		expect.truthy(W.till(function() return W.state.course.wave == 4 end)); W.lost = false; W.phase("Fight"); W.ask(b, { kind = "leave" })
		expect.equal(table.concat(W.saved, " "), "2:2", "the second wave is as far as they came")
		W.win(1); W.phase("Fight"); W.fall(a); expect.truthy(W.stage("Results"))
		expect.equal(table.concat(W.saved, " "), "2:2 1:3"); local r = W.state.results; expect.equal(r.wave, 5)
		for _, line in r.lines do expect.equal(line.wave, if line.id == 1 then 5 else 4); expect.equal(line.best, if line.id == 1 then 3 else 2) end
	end)

	t.test("report: every wave says who has done what in it, how long they were there, and who has only stood there", function()
		local W = world(); W.last = 2
		local a, b, c = W.join(1), W.join(2), W.join(3); W.run(0.2)
		local S, foe = W.session, {}
		W.ask(a, { kind = "open", mode = "Endless", difficulty = "Hard", open = true }); W.ask(b, { kind = "join" }); W.run(0.1); W.ask(a, { kind = "start" }); W.phase("Breath")
		S:struck(1); W.phase("Fight"); local began = W.clock; expect.equal(#W.reports, 0)
		S:struck(1); S:struck(1); S:struck(3); S:wounded(foe, 1); S:wounded(foe, 1); S:maimed(1, 2); S:parried(1); W.run(1); W.ask(c, { kind = "join" }); W.win(1)
		local r = W.reports[1]; expect.equal(#W.reports, 1); expect.equal(r.kind, "Wave"); expect.equal(r.mode, "Endless"); expect.equal(r.difficulty, "Hard")
		expect.equal(r.wave, 1); expect.equal(r.won, true); expect.equal(r.earned, true); expect.equal(r.lost, 0); expect.equal(r.total, 2, "one for each player"); expect.equal(r.counted, 1); expect.equal(r.boss, false); expect.equal(r.winner, nil); expect.equal(r.match, 1)
		expect.near(r.seconds, W.clock - began, 0.11); expect.equal(#r.shares, 2, "whoever has only just come has no share")
		local one, two = r.shares[1], r.shares[2]
		expect.equal(one.id, 1); expect.equal(one.blows, 2, "those of the breath do not count"); expect.equal(one.hits, 2); expect.equal(one.limbs, 2); expect.equal(one.parries, 1); expect.equal(one.felled, 2)
		for _, share in r.shares do expect.near(share.present, r.seconds, 1e-6); expect.near(share.stood, r.seconds, 1e-6); expect.equal(share.alive, true); expect.equal(share.left, false) end
		for _, name in { "felled", "monsters", "helped", "falls", "limbs", "parries", "rounds", "blows", "hits" } do expect.equal(two[name], 0, `stood there: {name}`) end
		-- the second: nothing of the first is in it. One falls, one goes, one of the opponents is felled together
		W.phase("Fight"); W.run(1); W.fall(b); S:wounded(W.there[1], 3); W.run(2); W.ask(a, { kind = "leave" }); W.run(1); W.win(2)
		r = W.reports[2]; expect.equal(#W.reports, 2); expect.equal(r.wave, 2); expect.equal(r.match, 1); expect.equal(#r.shares, 3)
		one, two = r.shares[1], r.shares[2]; local three = r.shares[3]
		expect.equal(one.felled + one.blows + one.hits + one.limbs + one.parries, 0); expect.equal(one.left, true); expect.equal(one.alive, false); expect.near(one.present, 3, 0.11)
		expect.equal(two.falls, 1); expect.near(two.stood, 1, 0.11); expect.near(two.present, r.seconds, 1e-6); expect.equal(two.alive, false); expect.equal(two.left, false)
		expect.equal(three.id, 3); expect.equal(three.helped, 1); expect.equal(three.alive, true)
		-- in the next arena: nobody finds them, and the wave is not earned; in the one after it they fall
		W.phase("Fight"); W.lost = true; expect.truthy(W.till(function() return #W.reports == 3 end)); W.lost = false
		r = W.reports[3]; expect.equal(r.wave, 3); expect.equal(r.won, true); expect.equal(r.earned, false); expect.equal(r.lost, 2); expect.equal(r.total, 2); expect.equal(r.counted, 3)
		W.phase("Breath"); W.phase("Fight"); S:maimed(3, 1); W.run(1); W.fall(b); W.fall(c); expect.truthy(W.stage("Results"))
		r = W.reports[4]; expect.equal(#W.reports, 4); expect.equal(r.wave, 4); expect.equal(r.won, false); expect.equal(r.earned, true); expect.equal(r.lost, 0); expect.equal(r.counted, 3); expect.equal(r.shares[2].limbs, 1)
		-- once more, and the last one leaves in the middle of a fight; and once more, and the server goes down
		W.ask(b, { kind = "again" }); W.ask(c, { kind = "again" }); W.phase("Fight"); W.run(1); W.ask(b, { kind = "leave" }); W.ask(c, { kind = "leave" }); W.run(0.2)
		r = W.reports[5]; expect.equal(#W.reports, 5); expect.equal(r.match, 2); expect.equal(r.wave, 1); expect.equal(r.won, false); expect.equal(r.shares[1].left and r.shares[2].left, true)
		W.stage("Hall"); W.ask(b, { kind = "open", mode = "Endless", open = false }); W.phase("Fight"); W.run(1); S:close()
		r = W.reports[6]; expect.equal(#W.reports, 6); expect.equal(r.match, 3); expect.equal(r.won, false); expect.equal(#r.shares, 1); W.run(1); expect.equal(r.shares[1].present < 1.2, true, "a report does not change any more")
	end)

	t.test("report: a match against each other is told as a whole, when it is decided", function()
		local W
		W = world(nil, function(io)
			return Duel.new(io, SessionModel.format(W.match), { begin = function() end, ended = function() end, fresh = function() for _, p in W.people do p.fighter = 0 end end })
		end)
		local a, b = W.join(1), W.join(2); W.run(0.2); local S = W.session
		local function open() W.ask(a, { kind = "open", mode = "Duel", format = "Three", open = true }); W.run(0.1); W.ask(b, { kind = "join" }); W.run(0.1); W.ask(a, { kind = "start" }) end
		open()
		for round = 1, 3 do -- the second one goes to the other
			expect.truthy(W.phase("Fight")); expect.equal(#W.reports, 0, "not after a round")
			local winner, loser = if round == 2 then b else a, if round == 2 then a else b
			S:struck(winner.id); S:wounded(loser, winner.id, loser.id); W.run(3); W.fall(loser, winner.id); W.run(0.2)
		end
		expect.truthy(W.stage("Results")); expect.equal(#W.reports, 1)
		local r = W.reports[1]; expect.equal(r.kind, "Match"); expect.equal(r.mode, "Duel"); expect.equal(r.format, "Three"); expect.equal(r.won, true); expect.equal(r.why, "Goal"); expect.equal(r.winner, 1)
		expect.equal(r.wave, nil); expect.near(r.seconds, 9, 0.4)
		local one, two = r.shares[1], r.shares[2]
		expect.equal(one.felled, 2); expect.equal(one.rounds, 2); expect.equal(one.victims[2], 2); expect.equal(one.wounded[2], true); expect.equal(one.falls, 1); expect.equal(one.blows, 2)
		expect.equal(two.felled, 1); expect.equal(two.rounds, 1); expect.equal(two.victims[1], 1); expect.equal(two.wounded[1], true); expect.near(two.present, r.seconds, 1e-6); expect.equal(two.wounded[2], nil)
		one.victims[2] = 99; expect.equal(W.session.tally.entries[1].victims[2], 2, "it belongs to whoever gets it")
		-- one goes in the middle
		W.run(SessionModel.RESULTS + 1); W.stage("Hall"); open(); expect.truthy(W.phase("Fight")); W.run(1); W.ask(b, { kind = "leave" }); expect.truthy(W.stage("Results"))
		r = W.reports[2]; expect.equal(#W.reports, 2); expect.equal(r.match, 2); expect.equal(r.why, "Left"); expect.equal(r.winner, 1); expect.equal(r.shares[2].left, true); expect.equal(r.shares[1].left, false)
		expect.equal(next(r.shares[1].wounded), nil)
	end)

	t.test("tally: who fells, who helps, who falls; a monster is one, and nobody gains by their own fall", function()
		local tally = Tally.new()
		for i = 1, 3 do tally:enter(i, `P{i}`) end
		local foe, beast = {}, {}
		tally:wounded(foe, 1); tally:wounded(foe, 2); tally:wounded(foe, 2); tally:fell(foe, nil, "Raider", 1)
		tally:wounded(beast, 1); tally:fell(beast, nil, "Colossus", 3)
		tally:maimed(1, 2); tally:maimed(1, 0); tally:maimed(1, 1); tally:maimed(99, 1); tally:parried(2); tally:parried(99)
		expect.equal(tally.entries[1].limbs, 3); expect.equal(tally.entries[2].parries, 1); expect.equal(tally.entries[1].parries, 0)
		tally:fell({}, 1, nil, 1); tally:fell({}, 2, nil, nil); tally:fell({}, nil, "Raider", 99)
		local e = tally.entries
		expect.equal(e[1].kills, 1); expect.equal(e[1].monsters, 0); expect.equal(e[1].helped, 1); expect.equal(e[1].falls, 1)
		expect.equal(e[2].kills, 0); expect.equal(e[2].helped, 1); expect.equal(e[2].falls, 1); expect.equal(e[3].monsters, 1)
		expect.equal(tally:enter(1, "P1").kills, 1, "the same as before")
	end)
end
