-- The course of the game: which fights there are, who comes, when they begin and end, who returns when, where they enter.
return function(t)
	local expect = t.expect
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Encounters = require(Lab.Encounters.Encounters)
	local Gates = require(Lab.Encounters.Gates)
	local Places = require(Lab.Encounters.Places)
	local DT = 1 / 30

	-- A game whose fighters are only marks on paper. fights: what comes, wave by wave: { { "Raider", ... }, boss =, last = }.
	local function paper(fights, breath)
		local G = { players = 0, alive = 0, there = {}, log = {}, mended = 0, cleaned = 0, clock = 0, reports = {}, moves = {}, asked = 0 }
		G.io = {
			next = function(wave, players)
				G.asked += 1
				local plan = fights[(wave - 1) % #fights + 1]
				local comers = {}
				for _, kind in ipairs(plan) do table.insert(comers, { kind = kind }) end
				for _ = 2, if plan.boss then 1 else players do table.insert(comers, { kind = plan[1] }) end
				return { wave = wave, title = `Wave {wave}`, comers = comers, boss = plan.boss == true, last = plan.last, entrances = 1, together = 5 }
			end,
			enter = function(comer) local o = { kind = comer.kind, stands = true, at = G.clock, mood = "Busy" }; table.insert(G.there, o); return o end,
			stands = function(o) return o.stands end,
			leave = function(o) o.stands = false; local i = table.find(G.there, o); if i then table.remove(G.there, i) end end,
			players = function() return G.players, G.alive end,
			mend = function() G.mended += 1 end, clean = function() G.cleaned += 1 end, ended = function() G.ended = G.state.phase end,
			mood = function(o) return o.mood end,
			bring = function(o) G.io.leave(o); local new = G.io.enter(o); new.brought = (o.brought or 0) + 1; new.mood = o.mood; return new end,
			report = function(o, what) table.insert(G.reports, what) end,
			tell = function(s) G.state = s; table.insert(G.log, s.phase) end,
		}
		G.game = Encounters.new(G.io, breath)
		function G.run(seconds) for _ = 1, math.round(seconds / DT) do G.clock += DT; G.game:step(DT) end end
		function G.strike(n) for _ = 1, n or 99 do for _, o in G.there do if o.stands then o.stands = false; break end end end end
		function G.untilPhase(phase) for _ = 1, 3000 do if G.game.phase == phase then return true end; G.run(DT) end; return false end
		return G
	end

	t.test("encounters: a breath, a fight, its end, the next one, for ever; a great one's end is longer", function()
		local G = paper({ { "Raider" }, { "Brute", boss = true } })
		G.run(2); expect.equal(#G.log, 0, "nobody there")
		G.players, G.alive = 1, 1
		G.run(0.1); expect.equal(G.state.phase, "Breath"); expect.equal(#G.there, 0); expect.near(G.state.seconds, Encounters.FIRST, 0.01)
		G.run(Encounters.FIRST); expect.equal(G.state.phase, "Fight"); expect.equal(#G.there, 1); expect.equal(G.there[1].kind, "Raider"); expect.equal(G.state.left, 1)
		G.run(30); expect.equal(G.state.phase, "Fight", "as long as it takes")
		expect.equal(G.ended, nil)
		G.strike(); G.run(0.1); expect.equal(G.state.phase, "Won"); expect.equal(G.ended, "Fight"); expect.equal(G.state.left, 0); expect.equal(#G.there, 1, "the body still lies there")
		local mended = G.mended
		G.run(Encounters.WON); expect.equal(G.state.phase, "Breath"); expect.equal(#G.there, 0); expect.equal(G.mended, mended + 1); expect.equal(G.state.fight.boss, true)
		expect.equal(G.state.fight.comers[1].kind, "Brute", "who comes next is known"); expect.near(G.state.seconds, Encounters.BREATH, 0.01)
		G.run(Encounters.BREATH + 0.1); expect.equal(G.there[1].kind, "Brute")
		G.strike(); G.run(Encounters.WON + 0.5); expect.equal(G.state.phase, "Won", "a great one's end is left to be seen")
		for wave = 3, 40 do
			expect.truthy(G.untilPhase("Fight")); expect.equal(G.state.fight.wave, wave); G.run(0.1); G.strike(); G.run(0.1)
			expect.equal(G.state.phase, "Won")
		end
		local quick = paper({ { "Raider" } }, 3) -- a harder one gives less rest
		quick.players, quick.alive = 1, 1
		quick.untilPhase("Fight"); quick.run(0.1); quick.strike(); quick.untilPhase("Breath"); expect.near(quick.state.seconds, 3, 0.01)
	end)

	t.test("encounters: who has fallen comes back only with a breath; when all have, it is over", function()
		local G = paper({ { "Raider" } })
		G.players, G.alive = 2, 2
		G.run(Encounters.FIRST + 3); expect.equal(#G.there, 2)
		G.alive = 1; G.run(60)
		expect.equal(G.state.phase, "Fight"); expect.equal(G.game:admits(60), false, "not in the middle of a fight"); expect.equal(G.game:admits(), false)
		G.strike(); G.run(0.1); expect.equal(G.game:admits(99), false, "not while the end is shown"); G.untilPhase("Breath")
		expect.equal(G.game:admits(99), true); expect.equal(G.game:admits(), true, "whoever is new"); expect.equal(G.game:admits(Encounters.RETURN - 0.1), false)
		G.alive = 2; G.untilPhase("Fight"); G.run(3)
		G.alive = 0; G.run(0.1); expect.equal(G.state.phase, "Lost"); expect.truthy(#G.there > 0, "they stand over them")
		expect.equal(G.game.why, nil); expect.equal(G.game:admits(99), false)
		G.run(Encounters.LOST); expect.equal(G.state.phase, "Over"); expect.equal(G.game.why, "Fallen"); expect.equal(G.game.wave, 2)
		local told = #G.log; G.run(20); expect.equal(#G.log, told, "nothing more happens")
	end)

	t.test("encounters: the last two fall together: the last blow counts, and the run goes on", function()
		local G = paper({ { "Raider" } })
		G.players, G.alive = 1, 1
		G.untilPhase("Fight"); G.run(1); G.strike(); G.alive = 0; G.run(0.1)
		expect.equal(G.state.phase, "Won"); G.untilPhase("Breath"); expect.equal(G.state.fight.wave, 2)
		G.run(30); expect.equal(G.state.phase, "Breath", "it does not begin without anybody")
		G.alive = 1; G.run(0.1); expect.equal(G.state.phase, "Fight")
	end)

	t.test("encounters: the last one leaves, in every phase: everything goes, and it is over", function()
		for _, phase in { "Breath", "Fight", "Won", "Move", "Lost" } do
			local G = paper({ { "Raider", last = true } })
			G.io.move, G.io.moved = function() end, function() return false end
			G.players, G.alive = 1, 1
			if phase == "Lost" then G.untilPhase("Fight"); G.run(1); G.alive = 0
			elseif phase ~= "Breath" and phase ~= "Fight" then G.untilPhase("Fight"); G.run(1); G.strike() end
			expect.truthy(G.untilPhase(phase), phase)
			G.players, G.alive = 0, 0; G.run(0.1)
			expect.equal(G.game.phase, "Over"); expect.equal(#G.there, 0, phase); expect.equal(G.game.why, if phase == "Lost" then "Fallen" else "Left")
		end
	end)

	t.test("encounters: no more than five stand at once, and they enter one after another", function()
		local G = paper({ { "Raider" } })
		G.players, G.alive = 6, 6
		G.run(Encounters.FIRST + 0.2)
		expect.equal(#G.there, 1); expect.equal(G.state.left, 6)
		G.run(20); expect.equal(#G.there, 5)
		for i = 2, #G.there do expect.truthy(G.there[i].at - G.there[i - 1].at > Encounters.ENTRY - 0.05) end
		G.strike(1); G.run(1.5); expect.equal(#G.there, 6); expect.equal(G.state.left, 5)
		G.strike(4); G.run(0.1); expect.equal(G.state.phase, "Fight"); G.strike(1); G.run(0.1); expect.equal(G.state.phase, "Won")
	end)

	t.test("encounters: with gates those who come are behind them before the fight, and are let out with it", function()
		local G = paper({ { "Raider" } })
		local called, begun
		G.io.call = function(fight) called = { at = G.clock, there = #G.there, count = #fight.comers } end
		G.io.begin = function() begun = G.clock end
		G.players, G.alive = 6, 6
		G.run(Encounters.FIRST - Encounters.CALL - 0.1); expect.equal(called, nil); expect.equal(#G.there, 0)
		G.run(0.3); expect.equal(called.there, 0, "called before anybody enters"); expect.equal(called.count, 6); expect.equal(#G.there, 5)
		expect.equal(G.state.phase, "Breath"); expect.equal(G.state.left, 6); expect.equal(begun, nil)
		G.run(Encounters.CALL); expect.equal(G.state.phase, "Fight"); expect.near(begun - called.at, Encounters.CALL, 0.1); expect.equal(#G.there, 5)
		G.strike(1); G.run(0.1); expect.equal(#G.there, 6, "the last one"); G.strike(); G.run(0.1); expect.equal(G.state.phase, "Won")
	end)

	t.test("encounters: how many come is settled when they are called, not when they are announced", function()
		local G = paper({ { "Raider" } })
		G.players, G.alive = 1, 1
		G.run(0.1); expect.equal(#G.state.fight.comers, 1)
		G.players, G.alive = 3, 3; G.untilPhase("Fight"); expect.equal(#G.state.fight.comers, 3); expect.equal(G.state.left, 3)
	end)

	t.test("encounters: a wave cannot hang: who is lost comes in by another way, and is taken out in the end and written down", function()
		local G = paper({ { "Raider" } })
		G.players, G.alive = 2, 2
		G.untilPhase("Fight"); G.run(2); expect.equal(#G.there, 2)
		G.there[2].mood = "Lost"
		G.run(Encounters.ASTRAY - 1); expect.equal(#G.reports, 0)
		G.run(2); expect.equal(G.there[2].brought, 1); expect.equal(#G.reports, 1)
		G.run(Encounters.ASTRAY); expect.equal(G.there[2].brought, 2)
		expect.equal(G.state.left, 2)
		G.run(Encounters.GONE - 2 * Encounters.ASTRAY); expect.equal(#G.there, 1); expect.equal(G.state.left, 1); expect.equal(#G.reports, 3)
		expect.equal(G.state.phase, "Fight"); G.strike(); G.run(0.1); expect.equal(G.state.phase, "Won")
		-- the only one: then the wave is won
		G.untilPhase("Fight"); G.run(2)
		for _, o in G.there do o.mood = "Lost" end
		G.run(Encounters.GONE + 1); expect.equal(G.game.phase, "Won")
		-- neither was earned: whoever stands and waits goes on to harder waves, and has reached none of them
		expect.equal(G.game:counted(), 1); G.untilPhase("Fight"); expect.equal(G.state.fight.wave, 3); expect.equal(G.game:counted(), 1)
		G.run(1); G.strike(); G.run(0.1); G.untilPhase("Fight"); expect.equal(G.state.fight.wave, 4); expect.equal(G.game:counted(), 2, "the third was")
	end)

	t.test("encounters: nobody gets rid of a wave by running away from it, and who fights is never taken out", function()
		local G = paper({ { "Raider" } })
		G.players, G.alive = 1, 1
		G.untilPhase("Fight"); G.run(1)
		G.there[1].mood = "Chasing"
		G.run(300); expect.equal(#G.there, 1); expect.equal(G.state.phase, "Fight"); expect.truthy(G.there[1].brought >= 10, "it comes from another side again and again")
		G.there[1].mood = "Busy"; local brought = G.there[1].brought
		G.run(300); expect.equal(G.there[1].brought, brought)
	end)

	t.test("encounters: after the last fight of an arena it changes, and the run goes on where it was", function()
		local G = paper({ { "Raider" }, { "Brute", boss = true, last = true } })
		local ready = false
		G.io.move, G.io.moved = function(wave) table.insert(G.moves, wave) end, function() return ready end
		G.players, G.alive = 1, 1
		for _ = 1, 2 do G.untilPhase("Fight"); G.run(0.1); G.strike(); G.run(0.1) end
		expect.equal(#G.moves, 0); expect.truthy(G.untilPhase("Move")); expect.equal(G.moves[1], 3); expect.equal(#G.there, 0)
		G.run(Encounters.MOVE + 5); expect.equal(G.state.phase, "Move", "it is not ready"); expect.equal(G.game:admits(99), false)
		ready = true; G.run(0.1); expect.equal(G.state.phase, "Breath"); expect.equal(G.state.fight.wave, 3); expect.equal(#G.moves, 1)
		-- it never gets ready: on in the old one
		ready = false
		for _ = 1, 2 do G.untilPhase("Fight"); G.run(0.1); G.strike(); G.run(0.1) end
		G.untilPhase("Move"); G.run(Encounters.MOVE + Encounters.STUCK + 0.1); expect.equal(G.state.phase, "Breath"); expect.equal(G.state.fight.wave, 5)
		-- it stands at once: gone over to when nobody can see it any more, once, and no longer than the name needs
		G = paper({ { "Raider", last = true } })
		local clock, asked = 0, {}
		G.io.move, G.io.moved = function() end, function() table.insert(asked, clock); return true end
		G.players, G.alive = 1, 1
		G.untilPhase("Fight"); G.run(0.1); G.strike(); G.untilPhase("Move")
		while G.state.phase == "Move" and clock < 20 do G.run(0.1); clock += 0.1 end
		expect.equal(#asked, 1); expect.near(asked[1], Encounters.COVER, 0.21); expect.near(clock, Encounters.MOVE, 0.21); expect.equal(G.state.fight.wave, 2)
	end)

	t.test("encounters: a breath nobody needs is cut short, but there is always time to turn to the gate", function()
		local G = paper({ { "Raider" } })
		local called = nil
		G.io.call = function() called = G.state.seconds end
		G.players, G.alive = 1, 1
		G.game:hurry(3); expect.truthy(G.untilPhase("Breath")); expect.equal(called, nil)
		G.game:hurry(1); expect.equal(G.state.phase, "Breath"); expect.equal(G.state.seconds, Encounters.CALL, "the gate is called before they come, whatever is asked for")
		G.game:hurry(3); G.run(Encounters.CALL - 0.2); expect.equal(G.state.phase, "Breath"); expect.truthy(called ~= nil); G.game:hurry(3); G.run(0.4); expect.equal(G.state.phase, "Fight")
		G.game:hurry(3); G.run(0.1); expect.equal(G.state.phase, "Fight"); G.strike(); G.run(0.1); G.game:hurry(0.5); expect.equal(G.state.phase, "Won"); G.run(1); expect.equal(G.state.phase, "Won", "an end is not cut short")
		-- but that of a great one is no longer than any other, if nobody wants to look at it
		for _, waits in { 0.5, Encounters.WON + 1 } do
			G = paper({ { "Brute", boss = true } }); G.players, G.alive = 1, 1
			G.untilPhase("Fight"); G.run(0.1); G.strike(); G.run(waits); G.game:hurry(3); G.game:hurry(3); expect.equal(G.state.phase, "Won")
			local more = math.max(0, Encounters.WON - waits); expect.near(G.state.seconds, more, 2 * DT + 0.01)
			if more > 0 then G.run(more - 0.2); expect.equal(G.state.phase, "Won") end
			G.run(0.3); expect.equal(G.state.phase, "Breath")
		end
	end)

	t.test("gates: one in view and not far, never behind a lone player as long as there is another, two or three later on", function()
		local frames = {}
		for i = 1, 4 do frames[i] = CFrame.Angles(0, (i - 1) * math.pi / 2, 0) * CFrame.new(0, 0, 50) end
		for x = -20, 20, 10 do for z = -20, 20, 10 do for turn = 0, 350, 10 do
			local eye = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)
			local function facing(i) return eye.LookVector:Dot((frames[i].Position - eye.Position).Unit) end
			local function away(i) return (frames[i].Position - eye.Position).Magnitude end
			local one, three = Gates.pick(frames, { eye }, 1), Gates.pick(frames, { eye }, 3)
			expect.equal(#one, 1); expect.truthy(facing(one[1]) > -0.5, `not behind them from {x} {z} {turn}`)
			for i = 1, 4 do -- none is plainly better: as well in view, and nearer to where it should be
				expect.truthy(facing(i) < facing(one[1]) + 0.05 or away(i) > 60 or away(i) < 40, `gate {i} from {x} {z} {turn}`)
			end
			expect.equal(#three, 3); expect.equal(three[1], one[1])
			for _, i in Gates.pick(frames, { eye }, 2) do expect.truthy(facing(i) > -0.51, `{i} is behind them`) end
		end end end
		-- from the edge across the whole arena, 95 studs: rather a gate at the side, 48 degrees off and 67 away
		expect.truthy(Gates.pick(frames, { CFrame.new(0, 0, 45) }, 1)[1] % 2 == 0, "not the far side")
		-- two who look apart; somebody stands in front of a gate
		local a, b = CFrame.new(), CFrame.Angles(0, math.pi / 2, 0)
		local both = Gates.pick(frames, { a, b }, 1)[1]
		expect.truthy(frames[both].Position:Dot(a.LookVector) > 1 or frames[both].Position:Dot(b.LookVector) > 1)
		expect.equal(Gates.pick(frames, { CFrame.new(0, 0, -40) * CFrame.Angles(0, math.pi / 4, 0) }, 1)[1], 4, "not in their face")
		expect.equal(Gates.pick(frames, { CFrame.new(0, 0, -40) }, 1)[1], 3, "but rather there than behind them: the chamber gives 7 studs more and the call 3 s")
		expect.equal(Gates.many(1, 0, 5), 1); expect.equal(Gates.many(2, 0, 5), 2); expect.equal(Gates.many(3, 0, 2), 2); expect.equal(Gates.many(1, 1, 5), 3); expect.equal(Gates.many(3, 0, 1), 1)

		local log, told = {}, nil
		local g = Gates.new({ frames = frames, open = function(i) table.insert(log, `+{i}`) end, close = function(i) table.insert(log, `-{i}`) end, tell = function(called) told = #called end })
		g:call(2, { a }); expect.equal(told, 2)
		local first, second, third = g:next({ a }), g:next({ a }), g:next({ a })
		expect.truthy(first ~= second); expect.equal(third, first)
		g:step({ [first] = 2, [second] = 1 }); expect.equal(#log, 0, "shut until the fight begins")
		g:begin(); g:step({ [first] = 2, [second] = 1 }); expect.equal(#log, 2)
		g:step({ [first] = 1 }); expect.equal(log[3], `-{second}`); expect.equal(told, 2)
		g:step({}); expect.equal(log[4], `-{first}`); expect.equal(told, 0, "nobody left to look for")
		-- one more in the middle of the fight, and they look the other way now
		local late = g:next({ b }); expect.equal(late, Gates.pick(frames, { b }, 1)[1]); expect.equal(told, 2)
		g:step({ [late] = 1 }); expect.equal(log[5], `+{late}`); g:shut(); expect.equal(log[6], `-{late}`); expect.equal(told, 0)
	end)

	t.test("gates: a great opponent comes through one it fits through, wherever they look; the others through any", function()
		local frames, told = {}, nil
		for i = 1, 4 do frames[i] = CFrame.Angles(0, (i - 1) * math.pi / 2, 0) * CFrame.new(0, 0, 50) end
		local function of(large) return Gates.new({ frames = frames, large = large, open = function() end, close = function() end, tell = function(called) told = table.clone(called) end }) end
		for turn = 0, 350, 10 do
			local eyes = { CFrame.Angles(0, math.rad(turn), 0) }
			for wide = 1, 4 do
				local g = of({ [wide] = true })
				for many = 1, 4 do
					g:call(many, eyes, true); expect.equal(#told, many, "no more than are called"); expect.truthy(table.find(told, wide), "they are told to look there")
					local seen = {}
					for _ = 1, many do seen[g:next(eyes)] = true end
					for i in frames do expect.equal(seen[i] == true, table.find(told, i) ~= nil, "men come through all that are called") end
					expect.equal(g:next(eyes, true), wide); expect.equal(g:next(eyes, true), wide, "a second one as well")
				end
				-- called for men, and then a great one comes all the same
				g:call(1, eyes); local first = told[1]
				expect.equal(g:next(eyes, true), wide); expect.truthy(table.find(told, wide) and table.find(told, first))
				-- in the middle of a fight, all gates shut
				g:call(1, eyes, true); g:begin(); expect.equal(g:next({ eyes[1] * CFrame.Angles(0, 2, 0) }, true), wide)
			end
			local g = of({}) -- none has room: somewhere
			g:call(2, eyes, true); expect.equal(#told, 2); expect.truthy(table.find(told, g:next(eyes, true)))
			g = of(nil); g:call(1, eyes, true); expect.equal(told[1], Gates.pick(frames, eyes, 1)[1], "all have room")
		end
	end)

	t.test("scene: in every arena a great opponent stands behind a gate it fits through, wherever the player looks", function()
		local Modes = Lab.Modes
		local Scene, Arena, Configure = require(Modes.Scene), require(Lab.Arena), require(Lab.Arenas.Configure)
		local Venue, Waves = require(Modes.Venue), require(Modes.Waves)
		local match, great, doors = { mode = "Endless", difficulty = "Normal", format = "", open = true, hazards = true, host = 1 }, 0, 0
		for _, definition in Venue.ARENAS do
			for seed = 1, 3 do
				local folder, net = Instance.new("Folder"), Instance.new("Folder"); folder.Parent, net.Parent = workspace, workspace
				local arena = Arena.new(folder, { looseCubes = false })
				local player
				local scene = Scene.new({ arena = arena, center = CFrame.new(0, 20, 0), folder = folder, net = net, light = false, isPlayer = function(f) return f == player end, awake = function() return true end })
				local source = Waves.new("Normal", seed)
				local ok, why = pcall(function()
					scene:build(Configure.pick(definition, seed, {}, Venue.wish(match, 6, source, Random.new(seed))))
					player = arena:spawn({ kitName = "Player", frame = scene.place.starts[1] * CFrame.Angles(0, seed * 2, 0), weapon = "Longsword" })
					for _, gate in scene.place.gates do
						local large = false
						for _, w in gate.entrance.waiting do large = large or w.large end
						doors += if large then 0 else 1
					end
					local fight = source(10, 1)
					scene:call(fight)
					for _, comer in fight.comers do
						if not Waves.KINDS[comer.kind].great then continue end
						local gate, fits = scene.place.gates[scene:enter(comer).entrance.gate], false
						for _, w in gate.entrance.waiting do fits = fits or w.large end
						great += 1
						expect.truthy(fits, `{scene.place.configuration.layout}, seed {seed}: the {comer.kind} stands behind {gate.entrance.id}, a door for men`)
					end
				end)
				scene:clear(); arena:clear(); folder:Destroy(); net:Destroy()
				if not ok then error(why, 0) end
			end
		end
		expect.truthy(great >= 8 and doors >= 6, `{great} great ones, {doors} doors for men`)
		return `{great} great ones, {doors} doors for men beside their gates`
	end)

	t.test("places: far from the players, apart from each other, monsters where they fit", function()
		local places = Places.ring(CFrame.new(0, 20, 100), 24, 8)
		for _, p in places do
			expect.near((p.frame.Position - Vector3.new(0, 20, 100)).Magnitude, 24, 1e-3)
			expect.truthy(p.frame.LookVector:Dot((Vector3.new(0, 20, 100) - p.frame.Position).Unit) > 0.999, "looks to the middle")
		end
		local player = Vector3.new(0, 20, 118)
		local taken = {}
		for _ = 1, 5 do
			local at = Places.choose(places, { player }, taken).Position
			expect.truthy((at - player).Magnitude > 20)
			for _, other in taken do expect.truthy((at - other).Magnitude > 6) end
			table.insert(taken, at)
		end
		for i, p in places do p.large = i == 1 end
		expect.equal(Places.choose(places, { places[1].frame.Position }, {}, true), places[1].frame)
		places[1].large = false
		expect.truthy(Places.choose(places, {}, {}, true), "somewhere, if there is no gate for it")
	end)

	t.test("places: with the arena's own circles nobody enters within 25 studs of an enemy, wherever those stand", function()
		-- as Scene sets them up on a bare floor: players on 30 studs, opponents on 24
		local players, opponents = Places.ring(CFrame.new(), 30, 12), Places.ring(CFrame.new(), 24, 8, 0.4)
		local random, nearest = Random.new(5), math.huge
		local function anywhere() return Vector3.new(random:NextNumber(-30, 30), 0, random:NextNumber(-30, 30)) end
		for _ = 1, 400 do
			local enemy = anywhere()
			nearest = math.min(nearest, (Places.choose(players, { enemy }, {}).Position - enemy).Magnitude, (Places.choose(opponents, { enemy }, {}).Position - enemy).Magnitude)
		end
		expect.truthy(nearest >= 24, `{nearest} studs`)
		-- a whole wave stands together where the fight is
		local worst = math.huge
		for _ = 1, 200 do
			local middle, group = anywhere(), {}
			for i = 1, 5 do group[i] = middle + Vector3.new(random:NextNumber(-8, 8), 0, random:NextNumber(-8, 8)) end
			local at = Places.choose(players, group, {}).Position
			for _, one in group do worst = math.min(worst, (at - one).Magnitude) end
		end
		return string.format("one enemy: never nearer than %.1f studs; five together: %.1f", nearest, worst)
	end)

	t.test("binding: opponents leave a player alone until the body has been seen for three seconds, or strikes", function()
		local PlayerBinding = require(Lab.Net.PlayerBinding)
		local player, other = { Name = "A" }, { Name = "B" }
		local binding = PlayerBinding.new({})
		local function body(who, id, bornAt)
			local b = { player = who, fighter = { id = id, status = { alive = true } }, bornAt = bornAt, awakeAt = nil, known = false }
			binding.bound[who], binding.byId[id] = b, b
			return b.fighter
		end
		local now = os.clock()
		local f = body(player, 1, now)
		expect.equal(binding:awake(f, now + 10), false, "its client is still loading")
		expect.equal(select(1, binding:count()), 0, "and no wave begins")
		binding:seen(player, 7, now + 4); expect.equal(binding:awake(f, now + 8), false, "that was another body")
		binding:seen(player, 1, now + 4)
		expect.equal(binding:awake(f, now + 4 + PlayerBinding.GRACE - 0.1), false); expect.equal(binding:awake(f, now + 4 + PlayerBinding.GRACE), true)
		binding:seen(player, 1, now + 6); expect.equal(binding:awake(f, now + 7.1), true, "saying it again does not help")
		local all, alive = binding:count(); expect.equal(all, 1); expect.equal(alive, 1)
		local g = body(other, 2, now)
		binding:seen(other, 2, now); binding:struck(other, now + 0.5); expect.equal(binding:awake(g, now + 0.5), true, "who strikes is in the fight")
		local mute = body(other, 3, now); expect.equal(binding:awake(mute, now + PlayerBinding.UNSEEN), true, "a client that never says so gains nothing")
		expect.equal(binding:awake({ id = 99 }, now), false, "nobody's body")
	end)

	t.test("binding: at the breath a wounded player is whole again on the spot, and never without a body on the screen", function()
		local PlayerBinding, MovementGuard = require(Lab.Net.PlayerBinding), require(Lab.Net.MovementGuard)
		local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)
		local Kit = require(game:GetService("ReplicatedStorage").VoxelCore.Kit)
		local LOADOUT = { "Longsword", "Katana" }
		local S = Wire.session(2, {
			kit = Kit.get, pieces = true, place = function(i) return CFrame.new(3 * i, 0, 0) end,
			spawn = function(_, frame) return { kitName = "Player", frame = frame, weapon = "Katana", loadout = LOADOUT } end,
		})
		local f = S.fighters[1]
		local root = { CFrame = f.character.now.frame + Vector3.new(0, 3, 0), Parent = true, AssemblyLinearVelocity = Vector3.zero }
		local binding = PlayerBinding.new({ arena = S.arena, replicator = S.replicator, kit = "Player", loadout = LOADOUT })
		local b = { player = "me", outfit = {}, fighter = f, model = { PrimaryPart = root }, guard = MovementGuard.new(root.CFrame.Position, 0), voxels = f.character.structure.grid.count, bornAt = 0, awakeAt = 0, known = true }
		binding.bound.me, binding.byId[f.id] = b, b
		S.replicator:assign("me", f.id)
		S.join("me", 0.05)
		for _ = 1, 10 do S.step() end
		binding:mend(); expect.equal(b.fighter, f, "whoever is whole keeps the body")
		-- the left arm goes
		local grid, index = f.character.structure.grid, f.character.rig.index
		for _, idx in grid:occupied() do
			local bone = buffer.readu8(grid.bone, idx)
			if bone == index.LeftUpperArm or bone == index.LeftForearm then grid:damage(idx, 255) end
		end
		f.vitals.meters.Katana = 0.6
		for _ = 1, 10 do S.step() end
		expect.truthy(grid.count < b.voxels)
		binding:mend()
		local g = b.fighter
		expect.truthy(g ~= f and g.id ~= f.id); expect.equal(g.character.structure.grid.count, b.voxels)
		expect.equal(g.character.now.weapon, "Katana", "what was in hand"); expect.equal(g.vitals.meters.Katana, 0.6)
		expect.truthy((g.character.now.frame.Position - f.character.now.frame.Position).Magnitude < 1e-4)
		expect.equal(binding:awake(g, 1), true); expect.equal(binding:awake(f, 1), false); expect.equal(binding.byId[f.id], nil)
		local world, without = S.clients.me.world, 0
		for _ = 1, 30 do
			S.step()
			without += if world.fighters[world.yourId] and world.fighters[world.yourId].view then 0 else 1
		end
		expect.equal(world.yourId, g.id); expect.equal(world.fighters[f.id], nil)
		expect.equal(without, 0, "frames without a body")
		expect.equal(#S.arena.fighters, 2)
		S.destroy()
	end)

	t.test("probe: whoever is to fall falls, whatever it is, and only that one", function()
		local Arena, Archetypes, Probe = require(Lab.Arena), require(Lab.AI.Archetypes), require(Lab.Net.Probe)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena, list = Arena.new(folder, { looseCubes = false }), {}
		local ok, why = pcall(function()
			for _, archetype in Archetypes do list[#list + 1] = arena:spawn({ kitName = archetype.kit, frame = CFrame.new(#list * 40, 0, 0) }) end
			expect.truthy(#list > 9, `{#list} kinds`)
			for i, f in list do
				Probe.fell(arena, f.id); arena:step(1 / 60); arena:step(1 / 60)
				for k, other in list do expect.equal(other.status.alive, k > i, `{other.kitName} after {f.kitName}`) end
			end
		end)
		folder:Destroy()
		if not ok then error(why, 0) end
		return `{#list} kinds`
	end)

	t.test("encounters: a real wave in a real arena, from the first step to a clean floor", function()
		local Arena = require(Lab.Arena)
		local Director = require(Lab.AI.Director)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local player = arena:spawn({ kitName = "Player", frame = CFrame.new(0, 0, 0), weapon = "Longsword" })
		local director = Director.new(arena, { isTarget = function(f) return f == player end, visible = function() return true end })
		local told
		local places = Places.ring(CFrame.new(), 24, 8)
		local function at(f) return f.character.now.frame.Position end
		local game_ = Encounters.new({
			next = require(Lab.Modes.Waves).new("Normal", 7),
			enter = function(comer)
				local others = {}
				for _, f in arena.fighters do if f ~= player then table.insert(others, at(f)) end end
				return director:add({ kind = comer.kind, skill = comer.skill, personality = comer.personality, frame = Places.choose(places, { at(player) }, others) })
			end,
			stands = function(o) return o.fighter ~= nil and o.fighter.status.alive end,
			leave = function(o) director:remove(o) end,
			players = function() return 1, if player.status.alive then 1 else 0 end,
			mend = function() end, clean = function() end, tell = function(s) told = s end,
		})
		local entered = 0
		for _ = 1, math.round((Encounters.FIRST + 4) * 60) do
			game_:step(1 / 60); director:step(1 / 60); arena:step(1 / 60)
			entered = math.max(entered, #arena.fighters - 1)
		end
		expect.equal(told.phase, "Fight"); expect.equal(entered, math.min(#told.fight.comers, told.fight.together))
		local foe = director.opponents[1].fighter
		expect.truthy((at(foe) - at(player)).Magnitude < 16, "it comes to the player")
		for _ = 1, #told.fight.comers * 90 do -- each is struck down, and the next comes in
			for _, o in director.opponents do if o.fighter then o.fighter.character.structure.status.alive = false end end
			if told.phase == "Fight" then game_:step(1 / 60) end
		end
		expect.equal(told.phase, "Won")
		for _ = 1, math.round((Encounters.WON + 0.5) * 60) do game_:step(1 / 60) end
		expect.equal(told.phase, "Breath"); expect.equal(#arena.fighters, 1, "its body is gone"); expect.equal(#director.opponents, 0)
		arena:clear(); folder:Destroy()
		return told.fight.comers[1].kind .. " comes next"
	end)
end
