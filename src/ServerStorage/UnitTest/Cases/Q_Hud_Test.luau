--!nocheck
-- What the HUD says about bodies, weapons and opponents.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
	local Kit = require(ReplicatedStorage.VoxelCore.Kit)
	local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)

	local function fighter(id, kitName, at)
		local kit = Kit.get(kitName)
		return { id = id, rev = 0, alive = true, kit = kit, grid = kit.build(1, 0.3, 1), state = { missing = {}, frame = CFrame.new(at or Vector3.zero) } }
	end
	local function part(parts, name)
		for _, p in parts do if p.name == name then return p end end
		return nil
	end

	t.test("hud: a body is told part by part: whole, wounded, gone", function()
		local model = HudModel.new()
		local f = fighter(1, "Player")
		local parts = model:parts(f)
		for _, p in parts do expect.equal(p.left, 1, p.name); expect.equal(p.lost, false); expect.equal(HudModel.hurt(p), 0) end
		for _, name in { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" } do expect.truthy(part(parts, name), name) end
		expect.truthy(model:parts(f) == parts, "not counted again while nothing changed")
		-- a quarter of the left arm goes
		local arm, gone = {}, 0
		for _, idx in f.grid:occupied() do if buffer.readu8(f.grid.region, idx) == 3 then table.insert(arm, idx) end end
		for i = 1, #arm // 4 do f.grid:damage(arm[i], 255); gone += 1 end
		f.rev = 1
		parts = model:parts(f)
		local left = part(parts, "LeftArm")
		expect.near(left.left, 1 - gone / #arm, 1e-6); expect.equal(left.lost, false)
		expect.truthy(HudModel.hurt(left) > 0.3 and HudModel.hurt(left) < 0.8); expect.equal(part(parts, "RightArm").left, 1)
		f.state.missing = { LeftArm = true }
		left = part(model:parts(f), "LeftArm")
		expect.equal(left.lost, true, "useless is gone"); expect.equal(HudModel.hurt(left), 1)
		f.alive = false
		expect.equal(part(model:parts(f), "Head").lost, true)
		model:prune({}); expect.equal(next(model.known), nil)
	end)

	t.test("hud: plates of an armoured body are parts of their own", function()
		for _, name in { "Brute", "Player" } do
			local f = fighter(1, name)
			local plates = {}
			for _, p in HudModel.new():parts(f) do if p.kind == "Plate" then table.insert(plates, p) end end
			local expected = 0
			for _, p in f.kit.body.parts do if p.kind == "Plate" then expected += 1 end end
			expect.equal(#plates, expected, name)
			for _, p in plates do expect.equal(p.left, 1); expect.equal(p.lost, false) end
		end
	end)

	t.test("hud: the line at the top belongs to the great opponent the fight is about", function()
		local model = HudModel.new()
		local champion, colossus, raider = fighter(2, "Brute", Vector3.new(20, 0, 0)), fighter(3, "Brute", Vector3.new(26, 0, 0)), fighter(4, "Raider", Vector3.new(3, 0, 0))
		local function named(f, name) f.kit = setmetatable({ name = name }, { __index = f.kit }) end
		named(champion, "Champion"); named(colossus, "Colossus")
		local all = { [2] = champion, [3] = colossus, [4] = raider }
		expect.equal(model:foeOf(all, Vector3.zero).title, "The Champion")
		colossus.state.frame = CFrame.new(12, 0, 0)
		expect.equal(model:foeOf(all, Vector3.zero).id, 2, "not from one step to the next")
		colossus.state.frame = CFrame.new(5, 0, 0)
		expect.equal(model:foeOf(all, Vector3.zero).id, 3)
		colossus.alive = false
		expect.equal(model:foeOf(all, Vector3.zero).id, 2)
		champion.state.frame = CFrame.new(200, 0, 0)
		expect.equal(model:foeOf(all, Vector3.zero), nil); expect.equal(model:foeOf(all, nil), nil)
	end)

	t.test("hud: slots show what is carried, held and charged; swapping skips empty places", function()
		local charged = { Katana = 1, Longsword = 0.4 }
		local weapons = { Katana = { ultimate = "FlashDash" }, Longsword = { ultimate = "AirSlash" }, Gladius = {} }
		local slots = HudModel.slots({ "Longsword", nil, "Katana" }, "Longsword", weapons, function(id) return charged[id] or 0 end)
		expect.equal(#slots, 3)
		expect.equal(slots[1].held, true); expect.equal(slots[1].ready, false); expect.equal(slots[1].meter, 0.4)
		expect.equal(slots[2].weapon, nil); expect.equal(slots[2].held, false)
		expect.equal(slots[3].ready, true); expect.equal(slots[3].held, false)
		expect.equal(HudModel.slots({ "Gladius" }, nil, weapons, function() return 1 end)[1].ready, false, "without an ultimate")
		expect.equal(HudModel.after({ "Longsword", nil, "Katana" }, "Longsword"), 3); expect.equal(HudModel.after({ "Longsword", nil, "Katana" }, "Katana"), 1)
		expect.equal(HudModel.after({ "Longsword" }, "Longsword"), nil); expect.equal(HudModel.after({ nil, "Katana" }, nil), 2); expect.equal(HudModel.after({}, nil), nil)
	end)

	local Sessions = require(game:GetService("ServerStorage").UnitTest.Sessions)
	local NOW = Sessions.NOW

	t.test("hud: a run in words: who comes and when, the fight, its end, and what a fallen player waits for", function()
		local model = HudModel.new()
		local function run(phase, extra, n)
			local c = { phase = phase, title = "The Pit", wave = 1, left = 2, kinds = { "Gladiator", "Raider", "Raider*", "Raider" } }
			for k, v in extra or {} do c[k] = v end
			return Sessions.endless(n or 1, { course = c })
		end
		expect.equal(model:word(nil, 1, true, NOW), nil, "a server without a session"); expect.equal(model:word(Sessions.hall(1), 1, true, NOW), nil)
		local word = model:word(run("Breath", { ends = NOW + 8 }), 1, true, NOW)
		expect.equal(word, nil, "it comes up")
		word = model:word(run("Breath", { ends = NOW + 8 }), 1, true, NOW + 1.5)
		expect.equal(word.title, "THE PIT"); expect.equal(word.below, "Gladiator, Raider x2, Elite Raider in 7"); expect.equal(word.strength, 1)
		expect.equal(model:word(run("Breath", { wave = 3 }), 1, true, NOW + 2).title, "WAVE 3", "there is no last one")
		expect.equal(model:word(run("Breath", { boss = true, kinds = { "Ravager", "Gladiator" } }), 1, true, NOW + 2).title, "THE RAVAGER")
		-- one alone, whom the title names already: what helps against them, and the seconds
		local alone = run("Breath", { ends = NOW + 8, title = "The Gladiator", kinds = { "Gladiator" }, wave = 1 })
		expect.equal(model:word(alone, 1, true, NOW + 2).title, "THE GLADIATOR"); expect.equal(model:word(alone, 1, true, NOW + 2).below, "Guard the blow, then strike back   6")
		expect.equal(model:word(run("Breath", { ends = NOW + 8, boss = true, kinds = { "Stalker" } }), 1, true, NOW + 2).below, "Takes its speed from four legs   6")
		expect.equal(model:word(run("Breath", { ends = NOW + 8, title = "One of Them", kinds = { "Raider*" }, wave = 1 }), 1, true, NOW + 2).below, "Elite Raider in 6", "the title does not name them")
		for kind in require(game:GetService("ServerStorage").VoxelLab.Modes.Waves).KINDS do expect.truthy(HudModel.HINTS[kind] ~= nil, `something to say about {kind}`) end
		model:word(run("Fight"), 1, true, NOW + 8)
		expect.equal(model:word(run("Fight"), 1, true, NOW + 9).title, "FIGHT"); expect.equal(model:word(run("Fight"), 1, true, NOW + 11), nil, "it goes again")
		-- fallen: first the own end, then that and when they are back, then the watching says so
		expect.equal(model:word(run("Fight", nil, 2), 1, false, NOW + 20), nil)
		word = model:word(run("Fight", nil, 2), 1, false, NOW + 21); expect.equal(word.title, "FALLEN"); expect.equal(word.below, "Back with the next wave"); expect.equal(word.grave, true)
		expect.equal(model:word(run("Fight", nil, 2), 1, false, NOW + 24), nil)
		expect.equal(HudModel.watch(run("Fight", nil, 2), 1, 2, nil, true, 4).below, "Back with the next wave")
		expect.equal(HudModel.watch(run("Fight", nil, 2), 1, 2, nil, true, 4).title, Sessions.person(2).name)
		expect.equal(HudModel.watch(run("Fight", nil, 2), 1, 9, "Raider", true, 4).title, "Raider", "somebody no player plays")
		expect.equal(model:word(run("Fight"), 1, true, NOW + 41), nil, "back")
		model:word(run("Won"), 1, true, NOW + 50); expect.equal(model:word(run("Won"), 1, true, NOW + 51).title, "WAVE CLEARED")
		expect.equal(model:word(run("Won", { boss = true, kinds = { "Brute" } }), 1, true, NOW + 51).title, "BRUTE HAS FALLEN")
		model:word(run("Lost"), 1, false, NOW + 60)
		word = model:word(run("Lost", { wave = 7 }), 1, false, NOW + 61); expect.equal(word.title, "DEFEATED"); expect.equal(word.grave, true); expect.equal(word.below, "Wave 7", "and nothing begins again")
		expect.equal(model:word(run("Move"), 1, true, NOW + 70), nil, "the curtain says that")
		-- before a fight against others: how long nobody may leave their place
		local ready = Sessions.duel({ phase = "Ready" }); ready.course.ends, ready.course.round = NOW + 83, 2
		model:word(ready, 1, true, NOW + 80); word = model:word(ready, 1, true, NOW + 80.4)
		expect.equal(word.title, "3"); expect.equal(word.below, "Round 2")
		expect.equal(model:word(ready, 1, true, NOW + 84).title, "1", "the server says when, not this clock")
	end)

	t.test("hud: the line at the top: waves without end, the clock of a match, the rounds of a duel", function()
		local function header(state) return HudModel.header(state, NOW) end
		expect.equal(header(nil), nil); expect.equal(header(Sessions.hall(2)), nil); expect.equal(header(Sessions.gather("Duel", 2)), nil)
		expect.equal(header(Sessions.endless(1)).line, "WAVE 7   5 LEFT")
		expect.equal(header(Sessions.endless(3, { each = { [2] = { alive = false } } })).line, "WAVE 7   5 LEFT   2 OF 3 STAND")
		expect.equal(header(Sessions.endless(1)).below, "Hard, The Colosseum: The Old Ring")
		expect.equal(header(Sessions.endless(1, { course = { phase = "Breath" } })).line, "WAVE 7"); expect.equal(header(Sessions.endless(1, { course = { phase = "Move" } })), nil)
		local free = header(Sessions.free(4)); expect.equal(free.line, "3:07"); expect.equal(free.hurry, false); expect.equal(free.sides, nil)
		expect.equal(header(Sessions.free(4, { phase = "Overtime" })).line, "OVERTIME"); expect.equal(header(Sessions.free(4, { phase = "Overtime" })).hurry, true)
		local duel = header(Sessions.duel()); expect.equal(#duel.sides, 2); expect.equal(duel.sides[1].won, 1); expect.equal(duel.goal, 2); expect.equal(duel.line, "1:11")
	end)

	t.test("hud: the results: what everybody did, and until when whoever went early was there", function()
		local MenuModel = require(game:GetService("ReplicatedStorage").VoxelNet.MenuModel)
		local r = MenuModel.results(Sessions.results("Endless", 4), 1, NOW)
		expect.equal(table.concat(r.columns, " "), "Felled Limbs Parries Helped Falls")
		expect.equal(table.concat(r.rows[1].cells, " "), "19 11 3 5 1"); expect.equal(r.rows[1].note, ""); expect.equal(r.rows[3].note, "until wave 11")
		r = MenuModel.results(Sessions.results("Duel", 2), 1, NOW)
		expect.equal(table.concat(r.columns, " "), "Rounds Limbs Parries Falls"); expect.equal(table.concat(r.rows[2].cells, " "), "1 9 6 2")
		-- whoever wins has the most and stands first, on made-up pages too; unless the one who led has gone
		for winner = 1, 2 do
			r = MenuModel.results(Sessions.results("Duel", 2, { winner = winner }), 1, NOW)
			expect.equal(`{r.rows[1].own} {r.rows[1].cells[1]} {r.rows[2].cells[1]}`, `{winner == 1} 2 1`); expect.equal(r.title, if winner == 1 then "Victory" else "Marcus the Unbroken wins"); expect.equal(r.below, "")
		end
		r = MenuModel.results(Sessions.results("Duel", 2, { why = "Left" }), 1, NOW)
		expect.equal(`{r.title}, {r.below}, {r.rows[1].cells[1]} {r.rows[2].cells[1]}`, "Victory, Marcus the Unbroken has left, 0 1")
		expect.equal(MenuModel.results(Sessions.results("FreeForAll", 5, { why = "Left" }), 1, NOW).below, "Everybody else has left")
		expect.equal(MenuModel.results(Sessions.results("Endless", 2, { why = "Left" }), 1, NOW).below, "Nobody stayed")
		-- alone there is nobody to compare with
		r = MenuModel.results(Sessions.results("Endless", 1), 1, NOW)
		expect.equal(#r.rows, 0)
		local told = {}
		for _, f in r.figures do told[f.title] = f.value end
		expect.equal(told.Limbs, "11"); expect.equal(told.Parries, "3")
	end)

	t.test("hud: the list: the others of a run, and in a free for all the best and always oneself", function()
		local rows = HudModel.rows(Sessions.endless(4, { each = { [3] = { alive = false }, [4] = { role = "Next", fighter = 0 } } }), 1)
		expect.equal(#rows, 3); expect.equal(rows[1].id, 2, "not oneself"); expect.equal(rows[2].note, "Fallen"); expect.equal(rows[3].note, "Next wave")
		expect.equal(#HudModel.rows(Sessions.duel(), 1), 0); expect.equal(#HudModel.rows(Sessions.hall(4), 1), 0); expect.equal(#HudModel.rows(nil, 1), 0)
		for n = 2, 8 do
			for mine = 0, 9 do
				local list = HudModel.rows(Sessions.free(n, { me = { role = "In", kills = mine } }), 1)
				expect.equal(#list, math.min(n, HudModel.ROWS), `{n} players`)
				local own, last = 0, math.huge
				for _, row in list do
					own += if row.own then 1 else 0
					expect.truthy(tonumber(row.note) <= last, "best first"); last = tonumber(row.note)
				end
				expect.equal(own, 1, `{n} players, {mine} kills: oneself is there once`); expect.equal(list[1].first, true)
			end
		end
	end)

	t.test("hud: who fell and by whom: the newest first, for four seconds, only in a match, and one's own go last", function()
		local model, state = HudModel.new(), { stage = "Match" }
		local function lines(now, most)
			local out = {}
			for _, k in model:kills(state, 1, now, most or HudModel.KILLS) do table.insert(out, (if k.mine then "* " elseif k.own then "- " else "") .. k.line) end
			return table.concat(out, " | ")
		end
		model:told({ name = "Gladiator", by = "Edda", byId = 1, edge = true }, 10)
		expect.equal(lines(10.1), "* Edda  over the edge  Gladiator")
		model:told({ name = "Edda", id = 1, by = "Elite Raider" }, 11)
		model:told({ name = "The Ravager", edge = true }, 12)
		expect.equal(lines(12), "The Ravager  over the edge | - Elite Raider  felled  Edda | * Edda  over the edge  Gladiator")
		model:told({ name = "Bron", id = 4 }, 12.5)
		expect.equal(lines(12.5), "Bron  fell | - Elite Raider  felled  Edda | * Edda  over the edge  Gladiator", "one's own stays")
		expect.equal(lines(12.5, 1), "- Elite Raider  felled  Edda", "where there is room for one")
		expect.near(model:kills(state, 1, 13.75, 3)[3].strength, 0.5, 1e-6, "it goes")
		expect.equal(lines(14.1), "Bron  fell | The Ravager  over the edge | - Elite Raider  felled  Edda", "and what had no room is there again")
		expect.equal(lines(16.5), "")
		model:told({ name = "Marcus the Unbroken", id = 2, by = "Þórhallur Ægisson", byId = 3 }, 20)
		expect.equal(lines(20), "Þórhallur Ægi…  felled  Marcus the Un…")
		state.stage = "Results"; expect.equal(lines(21), ""); state.stage = "Match"; expect.equal(lines(20), "", "of the match before")
	end)

	t.test("hud: coins stand below the kills, take no row and no time from them, and wait where there is no room", function()
		local state = { stage = "Match" }
		local KILL = { name = "Gladiator", by = "Edda", byId = 1, edge = true }
		-- every frame as the HUD asks: how long the kill and the coins stand, and in which rows the coins do
		local function watch(room, coinsAt, others)
			local model, kill, coins, rows, lost, both = HudModel.new(), 0, 0, {}, false, 0
			model:told(KILL, 10)
			for f = 0, 60 * 14 do
				local now = 10 + f / 60
				if f == coinsAt then model:paid("+9  Wave cleared", now) end
				for _, at in others or {} do if f == at then model:told({ name = `Raider {at}` }, now) end end
				local kills = model:kills(state, 1, now, math.min(room, HudModel.KILLS))
				local gain, row = model:gain(now, #kills, room)
				local there = false
				for _, k in kills do there = there or k.line == "Edda  over the edge  Gladiator" end
				if there then kill += 1 elseif now < 13.99 then lost = true end
				if gain then
					expect.equal(gain.line, "+9  Wave cleared"); expect.truthy(row > #kills and row <= room, `row {row} of {room} below {#kills}`)
					if rows[#rows] ~= row then table.insert(rows, row) end
					coins += 1; both += if there then 1 else 0
				end
			end
			expect.equal(lost, false, `room {room}: the kill is there all the time`); expect.near(kill / 60, 4, 0.05, "the kill's time")
			return coins / 60, table.concat(rows, ","), both / 60
		end
		for _, order in { 0, 3 } do -- in the same frame, or some later
			local stood, rows, both = watch(4, order)
			expect.near(stood, 4, 0.05); expect.equal(rows, "2", "it does not jump when the kill goes"); expect.truthy(both > 3.9)
		end
		local stood, rows = watch(4, 0, { 60, 90 }); expect.near(stood, 4, 0.05); expect.equal(rows, "2,3,4", "more kills push the coins down")
		stood, rows = watch(4, 0, { 60, 90, 100, 110 }); expect.near(stood, 4, 0.05); expect.equal(rows, "2,3,4", "and a full list leaves them their row")
		stood, rows = watch(1, 0); expect.near(stood, 4, 0.05); expect.equal(rows, "1", "room for one: after the kill")
		stood = watch(1, 0, { 200, 400, 600 }); expect.equal(stood, 0, "never while there is no room, and not when it is long past")
		local model = HudModel.new(); model:paid("+9  Wave cleared", 5); model:kills({ stage = "Results" }, 1, 5, 3); expect.equal(model:gain(5, 0, 4), nil, "of the match before")
	end)

	t.test("hud: who has no body watches the players who stand, and an opponent only when there is none", function()
		local Spectate = require(ReplicatedStorage.VoxelNet.Spectate)
		local function f(name, alive) return { alive = alive ~= false, kit = { name = name } } end
		local all = { [2] = f("Raider"), [3] = f("Player"), [4] = f("Brute"), [5] = f("Player"), [7] = f("Player", false), [9] = f("Player") }
		local function choose(...) return (Spectate.choose(all, ...)) end
		expect.equal(choose(9, nil, 0), 3); expect.equal(select(2, Spectate.choose(all, 9, nil, 0)), 2, "two to choose from")
		expect.equal(choose(9, 5, 0), 5, "stays"); expect.equal(choose(9, 3, 1), 5); expect.equal(choose(9, 5, 1), 3); expect.equal(choose(9, 3, -1), 5)
		all[5].alive = false; expect.equal(choose(9, 5, 0), 3, "that one fell too")
		all[3].alive = false; expect.equal(choose(9, 3, 0), 2); expect.equal(choose(9, 2, 1), 4)
		expect.equal(choose(0, nil, 0), 9, "somebody who never had a body")
		expect.equal((Spectate.choose({ [9] = f("Player") }, 9, nil, 0)), nil)
	end)

	t.test("hud: a mark stands over a gate in view, and at the edge on the shorter way round to any other", function()
		local screen, margin = Vector2.new(1280, 720), 56
		for degrees = -175, 175, 5 do
			local a = math.rad(degrees) -- to the right of where the camera looks
			local at, angle, over = HudModel.pointer(CFrame.new(5, 8, 5) * CFrame.Angles(0, 0.7, 0) * CFrame.Angles(math.rad(-20), 0, 0), 70, screen,
				Vector3.new(5, 21, 5) + (CFrame.Angles(0, 0.7, 0) * Vector3.new(math.sin(a), 0, -math.cos(a))) * 40, margin)
			expect.truthy(at.X >= margin - 1e-3 and at.X <= screen.X - margin + 1e-3 and at.Y >= margin - 1e-3 and at.Y <= screen.Y - margin + 1e-3, `{degrees}: on the screen`)
			if math.abs(degrees) <= 40 then
				expect.truthy(over, `{degrees} in view`); expect.equal(angle, 90)
				expect.truthy(degrees == 0 or (at.X > 640) == (degrees > 0))
			elseif math.abs(degrees) >= 60 then
				expect.truthy(not over, `{degrees} out of view`); expect.equal(angle, if degrees > 0 then 0 else 180)
			end
		end
		expect.equal(#HudModel.gates({ Gate1 = Vector3.zero, Gate2 = Vector3.xAxis, Phase = "Fight" }), 2); expect.equal(#HudModel.gates({}), 0)
	end)

	t.test("camera: over the left shoulder; a level blow stays level, and the view is moved but not turned", function()
		local Shoulder = require(game:GetService("ReplicatedStorage").VoxelNet.Shoulder)
		local open = function() return 1 end
		for turn = 0, 330, 30 do
			local stands = CFrame.new(3, 23, 7) * CFrame.Angles(0, math.rad(turn), 0)
			local camera = Shoulder.behind(stands)
			expect.equal(Shoulder.aim(camera.LookVector), 0, "who begins there strikes level")
			expect.truthy((camera.LookVector * Vector3.new(1, 0, 1)).Unit:Dot(stands.LookVector) > 0.99999, "and faces the way the body stood")
			for _, off in { 0, 50, 180 } do -- the body looks elsewhere: the side is still the camera's
				local capsule = stands * CFrame.Angles(0, math.rad(off), 0)
				local world = capsule:VectorToWorldSpace(Shoulder.step(Shoulder.new(), capsule, camera.LookVector, open, 1 / 60))
				local seen = camera:VectorToObjectSpace(world * Vector3.new(1, 0, 1))
				expect.near(seen.X, Shoulder.OFFSET.X, 1e-3); expect.near(world.Y, Shoulder.OFFSET.Y, 1e-3); expect.near(seen.Z, 0, 1e-3)
			end
		end
		local function looks(degrees) return Vector3.new(0, math.sin(math.rad(degrees)), -math.cos(math.rad(degrees))) end
		expect.equal(Shoulder.aim(looks(0)), 20); expect.equal(Shoulder.aim(looks(-75)), -55); expect.equal(Shoulder.aim(looks(-80)), -55); expect.equal(Shoulder.aim(looks(15)), 35); expect.equal(Shoulder.aim(looks(60)), 35)
		-- a wall comes near on the left, and goes again: no step larger than a tenth of a stud in a frame
		local shoulder, last, gap = Shoulder.new(), Shoulder.OFFSET.X, 4
		local function room(_, way) return math.min(1, gap / way.Magnitude) end
		for i = 1, 240 do
			gap = if i < 90 then math.max(0.3, 4 - i * 0.2) elseif i > 150 then 4 else 0.3 -- walks up to it at 12 studs/s
			local x = Shoulder.step(shoulder, CFrame.new(), Vector3.new(0, -0.3, -1), room, 1 / 60).X
			expect.truthy(math.abs(x - last) < 0.21, `a step of {math.abs(x - last)}`)
			expect.truthy(-x < gap + 0.25, `{-x} studs aside with the wall at {gap}`)
			if i == 149 then expect.near(x, 0, 0.02) elseif i == 240 then expect.near(x, Shoulder.OFFSET.X, 0.02) end
			last = x
		end
	end)

	t.test("hud: names, scale, and touch buttons that a thumb can tell apart", function()
		expect.equal(HudModel.label("LeftArm"), "L ARM"); expect.equal(HudModel.label("FrontRightLeg"), "FRONT R LEG"); expect.equal(HudModel.label("Core"), "CORE")
		expect.equal(HudModel.scale(Vector2.new(1280, 720)), 1); expect.equal(HudModel.scale(Vector2.new(667, 375)), 0.8); expect.equal(HudModel.scale(Vector2.new(3840, 2160)), 1.6)
		local list = {}
		for name, b in HudModel.TOUCH do table.insert(list, { name = name, b = b }) end
		for i, one in list do
			local a = one.b
			expect.truthy(a.size >= 48, `{one.name} is large enough`)
			expect.truthy(a.x - a.size / 2 >= 8 and a.y - a.size / 2 >= 4, `{one.name} is on the screen`)
			expect.truthy(a.x + a.size / 2 <= 245 and a.y + a.size / 2 <= 245, `{one.name} leaves room for the rest of a phone`)
			for j = i + 1, #list do
				local c = list[j].b
				local gap = math.sqrt((a.x - c.x) ^ 2 + (a.y - c.y) ^ 2) - (a.size + c.size) / 2
				expect.truthy(gap >= 4, `{one.name} and {list[j].name}: {gap}`)
			end
		end
	end)
end
