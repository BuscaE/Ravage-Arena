-- Free For All and Duel on paper: when they end and who has won, who comes back when, and the ugly cases.
return function(t)
	local expect = t.expect
	local Modes = game:GetService("ServerStorage").VoxelLab.Modes
	local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
	local Course, Duel, FreeForAll, Tally = require(Modes.Course), require(Modes.Duel), require(Modes.FreeForAll), require(Modes.Tally)
	local DT = 1 / 20

	-- count players in a match of this mode and format, with bodies as PlayerBinding gives them.
	local function match(mode, format, count)
		local W = { clock = 0, players = {}, told = 0, awake = false, wakes = 0, fresh = 0, bodies = 0 }
		local tally = Tally.new()
		W.tally = tally
		local function embody(p) W.bodies += 1; p.fighter, p.alive, p.whole, p.fellAt = W.bodies, true, 1, nil end
		local io = { tally = tally, told = function() W.told += 1 end, players = function() return table.clone(W.players) end }
		local ground = {
			begin = function() W.awake = true; W.wakes += 1 end, ended = function() W.awake = false end,
			fresh = function() W.fresh += 1; for _, p in W.players do embody(p) end end,
		}
		W.course = (if mode == "Duel" then Duel else FreeForAll).new(io, SessionModel.format({ mode = mode, format = format }), ground)
		function W.join(id)
			local p = { id = id, alive = false, fighter = 0, whole = 1 }
			tally:enter(id, `P{id}`); table.insert(W.players, p)
			return p
		end
		for i = 1, count do W.join(i) end
		function W.leave(id) for i, p in W.players do if p.id == id then table.remove(W.players, i); W.course:left(id); break end end end
		-- id falls, by whoever is named
		function W.fall(id, by)
			for _, p in W.players do
				if p.id == id then
					expect.equal(select(2, W.course:stance(id)), false, `{id} can be hurt`)
					p.alive, p.fellAt = false, W.clock; tally:fell(p, id, nil, by); W.course:fell({ player = id, by = by })
				end
			end
		end
		function W.step()
			W.clock += DT
			W.course:step(DT)
			for _, p in W.players do
				if p.fighter == 0 or (not p.alive and W.course:admits(p.id, W.clock - p.fellAt)) then embody(p) end
			end
		end
		function W.run(seconds) for _ = 1, math.round(seconds / DT) do W.step() end end
		function W.phase(phase) for _ = 1, 20000 do if W.course.state.phase == phase then return true end; W.step() end; return false end
		function W.finish() for _ = 1, 20000 do if W.course.outcome then return W.course.outcome end; W.step() end; return nil end
		function W.safe(id) return select(2, W.course:stance(id)) end
		return W
	end

	t.test("spread: of eight in any layout no two begin nearer than twenty studs, on ground from which one gets everywhere", function()
		local Lab = Modes.Parent
		local Configure, Grid, Spread, Within = require(Lab.Arenas.Configure), require(Lab.Arenas.Grid), require(Modes.Spread), require(Lab.Arenas.Within)
		local least, few = math.huge, math.huge
		for _, definition in require(Modes.Venue).ARENAS do
			for _, layout in definition.layouts do
				local c = Configure.of(definition, layout.name)
				local grid = Grid.new(c)
				local spots = Spread.spots(c, grid)
				few = math.min(few, #spots)
				for _, spot in spots do
					expect.truthy(Within.has(c.within, spot), layout.name)
				end
				for seed = 1, 20 do
					local random, taken = Random.new(seed), {}
					for _ = 1, 8 do
						local spot = Spread.choose(spots, taken, random)
						for _, other in taken do
							local away = ((spot - other) * Vector3.new(1, 0, 1)).Magnitude
							least = math.min(least, away); expect.truthy(away >= 19.5, `{layout.name}: {away} studs`)
						end
						table.insert(taken, spot)
					end
				end
			end
		end
		-- the same place is not taken every time, so nobody can wait there for the next one
		local spots, seen, n = {}, {}, 0
		for i = 1, 100 do spots[i] = Vector3.new(i, 0, 0) end
		for seed = 1, 50 do local at = Spread.choose(spots, { Vector3.zero }, Random.new(seed)).X; expect.truthy(at >= 85); n += if seen[at] then 0 else 1; seen[at] = true end
		expect.truthy(n >= 8, `{n} different ones`); expect.equal(Spread.choose({}, {}, Random.new(1)), nil)
		return string.format("%.0f studs, %d spots at least", least, few)
	end)

	t.test("free for all: a look round, then everybody against everybody, first to ten", function()
		local W = match("FreeForAll", "Kills", 3)
		W.run(1); expect.equal(W.course.state.phase, "Ready"); expect.equal(W.safe(1), true); expect.equal(W.awake, false); expect.equal(W.course.state.goal, 10)
		W.phase("Fight"); expect.equal(W.awake, true); expect.equal(W.safe(1), false); expect.equal((W.course:stance(1)), nil, "nobody's friend")
		for i = 1, 9 do W.fall(2, 1); W.run(6); expect.equal(W.course.state.phase, "Fight", `{i}`) end
		W.fall(3, 1); W.run(0.1); expect.equal(W.course.state.phase, "Over"); expect.equal(W.safe(1), true); expect.equal(W.awake, false)
		expect.equal(W.course:admits(3, 99), false)
		local o = W.finish(); expect.equal(o.why, "Goal"); expect.equal(o.winner, 1)
	end)

	t.test("free for all: back after four seconds, and safe for a moment unless they strike", function()
		local W = match("FreeForAll", "Time", 2)
		W.phase("Fight"); W.run(2); W.fall(1, 2)
		W.run(FreeForAll.RETURN - 0.2); expect.equal(W.players[1].alive, false); expect.equal(W.safe(1), true, "the next body is safe from the first moment")
		W.run(0.3); expect.equal(W.players[1].alive, true); expect.equal(W.safe(1), true)
		W.run(FreeForAll.SHIELD - 0.3); expect.equal(W.safe(1), true); W.run(0.4); expect.equal(W.safe(1), false)
		W.fall(1, 2); W.run(FreeForAll.RETURN + 0.2); expect.equal(W.safe(1), true); W.course:struck(1); expect.equal(W.safe(1), false, "who strikes can be struck")
		W.course:struck(77); expect.equal(W.safe(2), false)
	end)

	t.test("free for all: the time is over: most kills win; even: the next kill decides; and nobody, if there is none", function()
		local W = match("FreeForAll", "Time", 3)
		W.phase("Fight"); W.run(2); W.fall(1, 3); local o = W.finish(); expect.equal(o.why, "Time"); expect.equal(o.winner, 3); expect.near(W.clock, 5 + 300 + 4, 0.5)
		W = match("FreeForAll", "Time", 3)
		W.phase("Fight"); W.run(2); W.fall(1, 3); W.fall(3, 1); expect.truthy(W.phase("Overtime")); W.run(5); expect.equal(W.awake, true)
		W.run(3); W.fall(1, 2); W.run(7); expect.equal(W.course.state.phase, "Overtime", "one more who has as many"); W.fall(1, 2); W.run(0.1); expect.equal(W.course.state.phase, "Over")
		expect.equal(W.finish().winner, 2)
		W = match("FreeForAll", "Kills", 2)
		o = W.finish(); expect.equal(o.why, "Draw"); expect.equal(o.winner, 0); expect.near(W.clock, 5 + 600 + FreeForAll.OVERTIME + 4, 0.5)
	end)

	t.test("free for all: two reach the goal with the same blow: neither has won yet", function()
		local W = match("FreeForAll", "Kills", 2)
		W.phase("Fight"); W.run(2)
		for _ = 1, 10 do W.fall(1, 2); W.fall(2, 1); W.run(7) end
		expect.equal(W.course.state.phase, "Overtime"); W.fall(1, 2); expect.equal(W.finish().winner, 2)
	end)

	t.test("free for all: the last one standing: nobody comes back; all together: a draw", function()
		local W = match("FreeForAll", "Last", 3)
		W.phase("Fight"); W.run(2); expect.equal(W.course.state.left, 3); expect.equal(W.course.state.returns, 0)
		W.fall(1, nil); W.run(20); expect.equal(W.players[1].alive, false); expect.equal(W.course.state.left, 2)
		W.fall(3, nil); local o = W.finish(); expect.equal(o.why, "Last"); expect.equal(o.winner, 2)
		W = match("FreeForAll", "Last", 2)
		W.phase("Fight"); W.run(2); W.fall(1, 2); W.fall(2, 1); o = W.finish(); expect.equal(o.why, "Draw"); expect.equal(o.winner, 0)
		W = match("FreeForAll", "Last", 4) -- the time: who has felled most of those who stand; the fallen do not count
		W.phase("Fight"); W.run(2); W.fall(3, 4); W.fall(4, 1); o = W.finish(); expect.equal(o.why, "Time"); expect.equal(o.winner, 1)
	end)

	t.test("free for all: they leave: the last one has won, whoever leaves in the last second changes nothing, nobody left is no error", function()
		local W = match("FreeForAll", "Kills", 3)
		W.phase("Fight"); W.leave(1); W.run(1); expect.equal(W.course.state.phase, "Fight"); W.leave(3)
		local o = W.finish(); expect.equal(o.why, "Left"); expect.equal(o.winner, 2)
		W = match("FreeForAll", "Kills", 2); W.run(1); W.leave(1); W.leave(2); o = W.finish(); expect.equal(o.why, "Left"); expect.equal(o.winner, 0)
		W = match("FreeForAll", "Kills", 2); W.phase("Fight"); W.run(2); for _ = 1, 10 do W.fall(1, 2); W.run(6) end
		W.leave(1); W.leave(2); o = W.finish(); expect.equal(o.why, "Goal"); expect.equal(o.winner, 2)
		W = match("FreeForAll", "Kills", 2); W.phase("Fight"); local late = W.join(9); expect.equal(W.course:admits(9), true); expect.equal(W.safe(9), true); W.run(2); expect.equal(late.alive, true); expect.equal(W.safe(9), false)
		expect.equal(match("FreeForAll", "Last", 2).course:admits(9), false)
	end)

	t.test("duel: best of three: whole bodies for every round, and two rounds win it", function()
		local W = match("Duel", "Three", 2)
		W.run(1); expect.equal(W.course.state.phase, "Ready"); expect.equal(W.fresh, 1); expect.equal(W.safe(1), true); expect.equal(W.course.state.goal, 2); expect.equal(W.course.state.round, 1)
		W.phase("Fight"); expect.equal(W.safe(1), false); W.run(5); W.fall(2, 1); W.run(0.1); expect.equal(W.course.state.phase, "Round"); expect.equal(W.course.state.won, 1); expect.equal(W.safe(1), true)
		W.phase("Ready"); expect.equal(W.fresh, 2); expect.equal(W.course.state.round, 2); expect.equal(W.players[2].alive, true)
		W.phase("Fight"); W.fall(1, 2); W.run(0.1); expect.equal(W.course.state.won, 2); W.phase("Fight"); expect.equal(W.course.state.round, 3)
		W.fall(1, nil); local o = W.finish(); expect.equal(o.why, "Goal"); expect.equal(o.winner, 2); expect.equal(W.tally.entries[2].rounds, 2); expect.equal(W.tally.entries[1].rounds, 1)
		W = match("Duel", "Five", 2); for _ = 1, 2 do W.phase("Fight"); W.fall(1, 2); W.run(0.1) end; expect.equal(W.course.state.phase, "Round"); W.phase("Fight"); W.fall(1, 2); expect.equal(W.finish().winner, 2)
	end)

	t.test("nobody is in a fight against others before they see it; and nobody can hold it up for good", function()
		for mode, course in { Duel = Duel, FreeForAll = FreeForAll } do
			local W = match(mode, if mode == "Duel" then "Three" else "Kills", 2)
			W.run(1); W.players[2].blind = true; W.run(course.READY + 1); expect.equal(W.course.state.phase, "Ready", mode); expect.equal(W.safe(1), true); expect.equal(W.awake, false)
			W.players[2].blind = false; W.run(0.1); expect.equal(W.course.state.phase, "Fight", mode)
			W = match(mode, if mode == "Duel" then "Three" else "Kills", 2)
			W.run(1); W.players[1].blind = true; local began = W.clock; W.phase("Fight"); local waited = W.clock - began
			expect.truthy(waited < course.READY + Course.WAIT + 0.1 and waited > course.READY + Course.WAIT - 1.2, `{mode}: {waited} s`)
			W = match(mode, if mode == "Duel" then "Three" else "Last", 2) -- who leaves while the others wait for them
			W.run(1); W.players[2].blind = true; W.run(course.READY + 1); W.leave(2); expect.equal(W.finish().winner, 1)
		end
	end)

	t.test("duel: both fall in one step: the same round again, twice at most, then it counts for nobody and it still comes to an end", function()
		local W = match("Duel", "Three", 2)
		for try = 1, Duel.REPEATS + 1 do
			W.phase("Fight"); expect.equal(W.course.state.round, 1, `try {try}`); W.fall(1, 2); W.fall(2, 1); W.run(0.1); expect.equal(W.course.state.won, 0)
		end
		W.phase("Fight"); expect.equal(W.course.state.round, 2)
		W.fall(1, 2); W.phase("Round"); W.phase("Fight"); expect.equal(W.course.state.round, 3)
		for _ = 1, Duel.REPEATS + 1 do W.phase("Fight"); W.fall(1, 2); W.fall(2, 1); W.run(0.1) end
		local o = W.finish(); expect.equal(o.winner, 2, "one round is more than none"); expect.equal(o.why, "Goal")
		W = match("Duel", "Three", 2)
		local rounds = 0
		while not W.course.outcome and rounds < 50 do W.phase("Fight"); rounds += 1; W.fall(1, 2); W.fall(2, 1); W.run(0.1); if W.course.state.phase == "Over" then W.finish() end end
		expect.equal(rounds, 3 * (Duel.REPEATS + 1)); expect.equal(W.course.outcome.why, "Draw"); expect.equal(W.course.outcome.winner, 0)
	end)

	t.test("duel: the time of a round is over: it goes to who has kept clearly more of the body", function()
		local W = match("Duel", "Three", 2)
		W.phase("Fight"); W.players[1].whole, W.players[2].whole = 0.6, 0.9; W.run(121); expect.equal(W.course.state.won, 2)
		W.phase("Fight"); W.players[1].whole, W.players[2].whole = 0.8, 0.82; W.run(121); expect.equal(W.course.state.won, 0, "as good as even")
	end)

	t.test("duel: whoever leaves loses the match, also when leading and between two rounds", function()
		for _, phase in { "Ready", "Fight", "Round" } do
			local W = match("Duel", "Five", 2)
			W.phase("Fight"); W.fall(2, 1); W.run(0.1); if phase ~= "Round" then W.phase(phase) end
			W.leave(1); local o = W.finish(); expect.equal(o.why, "Left", phase); expect.equal(o.winner, 2)
		end
		local W = match("Duel", "Three", 2); W.phase("Fight"); W.leave(1); W.leave(2); expect.equal(W.finish().winner, 0)
	end)
end
