-- The course of the game: which fights there are, who comes, when they begin and end, who returns when, where they enter.
return function(t)
	local expect = t.expect
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Acts = require(Lab.Encounters.Acts)
	local Encounters = require(Lab.Encounters.Encounters)
	local Places = require(Lab.Encounters.Places)
	local DT = 1 / 30

	local function only(...)
		local there = {}
		for _, kind in { ... } do there[kind] = true end
		return function(kind) return there[kind] == true end
	end
	local function named(fights)
		local out = {}
		for _, f in fights do table.insert(out, table.concat(f.kinds, "+") .. (if f.boss then "!" else "")) end
		return table.concat(out, " ")
	end

	t.test("acts: what does not exist yet is left out, and the waves grow with what does", function()
		expect.equal(#Acts.fights(Acts.LIST, only()), 0)
		expect.equal(named(Acts.fights(Acts.LIST, only("Raider"))), "Raider Raider", "the second act has none")
		local two = Acts.fights(Acts.LIST, only("Raider", "Brute"))
		expect.equal(named({ two[1], two[2] }), "Raider Brute!")
		-- the first set
		local first = {}
		for _, f in Acts.fights(Acts.LIST, only("Gladiator", "Raider", "Assassin", "Brute")) do if f.act == 1 then table.insert(first, f) end end
		expect.equal(named(first), "Gladiator Raider Gladiator+Raider Assassin Raider+Assassin Brute!")
		for i, f in first do expect.equal(f.wave, i); expect.equal(f.waves, 6) end
		-- all of them: every act ends with its monster, nothing is left out
		local all = Acts.fights(Acts.LIST, function() return true end)
		local bosses = {}
		for _, f in all do if f.boss then table.insert(bosses, f.kinds[1]) end end
		expect.equal(table.concat(bosses, " "), "Ravager Stalker Colossus")
		expect.equal(#all, 17)
		-- never the same twice running within an act, whatever is missing
		local kinds = Acts.kinds(Acts.LIST)
		for mask = 0, 2 ^ #kinds - 1 do
			local fights = Acts.fights(Acts.LIST, function(kind) return bit32.extract(mask, (table.find(kinds, kind) :: number) - 1) == 1 end)
			for i, f in fights do
				local before = fights[i - 1]
				if #f.kinds == 0 or (before and before.act == f.act and table.concat(before.kinds) == table.concat(f.kinds)) then error(`mask {mask}: {named(fights)}`) end
			end
		end
	end)

	t.test("acts: more players meet more opponents, but never two of a great one", function()
		local fights = Acts.fights(Acts.LIST, function() return true end)
		local counts, great = {}, {}
		for players = 1, 6 do
			counts[players] = #Acts.muster(fights[1], players, 0)
			local monsters, all = 0, Acts.muster(fights[6], players, 0)
			for _, kind in all do if kind == "Ravager" then monsters += 1 end end
			expect.equal(monsters, 1); expect.equal(all[1], "Ravager")
			great[players] = #all
			if players > 1 then expect.truthy(counts[players] >= counts[players - 1] and great[players] >= great[players - 1]) end
		end
		expect.equal(counts[1], 1); expect.equal(counts[2], 2); expect.equal(counts[6], 5); expect.equal(great[2], 1); expect.equal(great[6], 2)
		expect.equal(#Acts.muster(fights[3], 1, 0), 2); expect.equal(#Acts.muster(fights[3], 1, 1), 3); expect.equal(#Acts.muster(fights[3], 1, 99), 2 + Acts.ROUNDS)
		return `players 1 to 6: {table.concat(counts, " ")} opponents in a wave of one, {table.concat(great, " ")} with a monster`
	end)

	-- A game whose fighters are only marks on paper.
	local function paper(kinds)
		local G = { players = 0, alive = 0, there = {}, log = {}, mended = 0, cleaned = 0, clock = 0 }
		G.game = Encounters.new({
			exists = only(unpack(kinds)),
			enter = function(kind) local o = { kind = kind, stands = true, at = G.clock }; table.insert(G.there, o); return o end,
			stands = function(o) return o.stands end,
			leave = function(o) o.stands = false; local i = table.find(G.there, o); if i then table.remove(G.there, i) end end,
			players = function() return G.players, G.alive end,
			mend = function() G.mended += 1 end, clean = function() G.cleaned += 1 end,
			tell = function(s) G.state = s; table.insert(G.log, s.phase) end,
		})
		function G.run(seconds) for _ = 1, math.round(seconds / DT) do G.clock += DT; G.game:step(DT) end end
		function G.strike(n) for _ = 1, n or 99 do for _, o in G.there do if o.stands then o.stands = false; break end end end end
		return G
	end

	t.test("encounters: a breath, a fight, its end, the next one; the act's end is longer and the acts begin again harder", function()
		local G = paper({ "Raider", "Brute" })
		G.run(2); expect.equal(#G.log, 0, "nobody there")
		G.players, G.alive = 1, 1
		G.run(0.1); expect.equal(G.state.phase, "Breath"); expect.equal(#G.there, 0); expect.near(G.state.seconds, Encounters.FIRST, 0.01)
		G.run(Encounters.FIRST); expect.equal(G.state.phase, "Fight"); expect.equal(#G.there, 1); expect.equal(G.there[1].kind, "Raider"); expect.equal(G.state.left, 1)
		G.run(30); expect.equal(G.state.phase, "Fight", "as long as it takes")
		G.strike(); G.run(0.1); expect.equal(G.state.phase, "Won"); expect.equal(G.state.left, 0); expect.equal(#G.there, 1, "the body still lies there")
		local mended = G.mended
		G.run(Encounters.WON); expect.equal(G.state.phase, "Breath"); expect.equal(#G.there, 0); expect.equal(G.mended, mended + 1); expect.equal(G.state.fight.boss, true)
		expect.equal(table.concat(G.state.kinds), "Brute", "who comes next is known")
		G.run(Encounters.BREATH + 0.1); expect.equal(G.there[1].kind, "Brute")
		G.strike(); G.run(Encounters.WON + 0.5); expect.equal(G.state.phase, "Won", "a great one's end is left to be seen")
		G.run(Encounters.ACT)
		local seen = 0
		while G.state.round == 0 and seen < 20 do
			seen += 1
			G.run(Encounters.BREATH + 0.2); G.strike(); G.run(Encounters.ACT + 0.5)
		end
		expect.equal(G.state.round, 1); expect.equal(G.state.fight.act, 1); expect.equal(G.state.fight.wave, 1)
		G.run(Encounters.BREATH + 2); expect.equal(#G.there, 2, "one more than the first time")
	end)

	t.test("encounters: who falls comes back at the next breath or after a while; when all fall the same fight begins again", function()
		local G = paper({ "Gladiator", "Raider", "Brute" })
		G.players, G.alive = 2, 2
		G.run(Encounters.FIRST + 3); expect.equal(#G.there, 2)
		G.alive = 1; G.run(1)
		expect.equal(G.state.phase, "Fight"); expect.equal(G.game:returns(5), false); expect.equal(G.game:returns(Encounters.RETURN), true)
		G.strike(); G.run(0.1); expect.equal(G.game:returns(99), false, "not while the end is shown"); G.run(Encounters.WON); expect.equal(G.game:returns(2), true)
		G.alive = 2; G.run(Encounters.BREATH + 3)
		local wave = G.state.fight.wave
		expect.equal(wave, 2)
		G.alive = 0; G.run(0.1); expect.equal(G.state.phase, "Lost"); expect.truthy(#G.there > 0, "they stand over them")
		G.run(Encounters.LOST); expect.equal(G.state.phase, "Breath"); expect.equal(#G.there, 0); expect.equal(G.state.fight.wave, wave)
		G.run(Encounters.BREATH + 5); expect.equal(G.state.phase, "Breath", "it does not begin without anybody")
		G.alive = 1; G.run(0.1); expect.equal(G.state.phase, "Fight")
		-- the last two fall together
		G.run(3); G.strike(); G.alive = 0; G.run(0.1); expect.equal(G.state.phase, "Won")
		-- all leave, somebody comes: from the start
		G.players = 0; G.run(1); expect.equal(G.state.phase, "Empty"); expect.equal(#G.there, 0)
		G.players, G.alive = 1, 1; G.run(0.1); expect.equal(G.state.fight.wave, 1); expect.equal(G.state.phase, "Breath")
	end)

	t.test("encounters: with six players no more than five stand at once, and they enter one after another", function()
		local G = paper({ "Gladiator", "Raider", "Assassin", "Brute" })
		G.players, G.alive = 6, 6
		G.game.at = 3 -- a pair, and four more
		G.run(Encounters.FIRST + 0.2)
		expect.equal(#G.there, 1); expect.equal(G.state.left, 6)
		G.run(20); expect.equal(#G.there, Encounters.TOGETHER)
		for i = 2, #G.there do expect.truthy(G.there[i].at - G.there[i - 1].at > Encounters.ENTRY - 0.05) end
		G.strike(1); G.run(1.5); expect.equal(#G.there, 6); expect.equal(G.state.left, 5)
		G.strike(4); G.run(0.1); expect.equal(G.state.phase, "Fight"); G.strike(1); G.run(0.1); expect.equal(G.state.phase, "Won")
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
		-- as CombatServer sets them up: players on 30 studs, opponents on 24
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
		local b = { player = "me", fighter = f, model = { PrimaryPart = root }, guard = MovementGuard.new(root.CFrame.Position, 0), voxels = f.character.structure.grid.count, bornAt = 0, awakeAt = 0, known = true }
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

	t.test("encounters: a real wave in a real arena, from the first step to a clean floor", function()
		local Arena = require(Lab.Arena)
		local Director = require(Lab.AI.Director)
		local Archetypes = require(Lab.AI.Archetypes)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local player = arena:spawn({ kitName = "Player", frame = CFrame.new(0, 0, 0), weapon = "Longsword" })
		local director = Director.new(arena, { isTarget = function(f) return f == player end, visible = function() return true end })
		local told
		local places = Places.ring(CFrame.new(), 24, 8)
		local function at(f) return f.character.now.frame.Position end
		local game_ = Encounters.new({
			exists = function(kind) return Archetypes[kind] ~= nil end,
			enter = function(kind)
				local others = {}
				for _, f in arena.fighters do if f ~= player then table.insert(others, at(f)) end end
				return director:add({ kind = kind, frame = Places.choose(places, { at(player) }, others) })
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
		expect.equal(told.phase, "Fight"); expect.equal(entered, #told.kinds)
		local foe = director.opponents[1].fighter
		expect.truthy((at(foe) - at(player)).Magnitude < 16, "it comes to the player")
		foe.character.structure.status.alive = false -- struck down
		for _ = 1, 10 do game_:step(1 / 60) end
		expect.equal(told.phase, "Won")
		for _ = 1, math.round((Encounters.WON + 0.5) * 60) do game_:step(1 / 60) end
		expect.equal(told.phase, "Breath"); expect.equal(#arena.fighters, 1, "its body is gone"); expect.equal(#director.opponents, 0)
		arena:clear(); folder:Destroy()
		return table.concat(told.kinds, "+") .. " comes next"
	end)
end
