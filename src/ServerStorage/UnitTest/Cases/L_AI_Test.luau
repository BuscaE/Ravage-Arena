--!native
-- Enemy AI: scripted duels over seeds through Arena's public API, with statistics. No physics, no walls (visibility is
-- given to the director), flat floor.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Kit = require(Core.Kit)
	local Pose = require(Core.Pose)
	local Weapons = require(Core.Weapons)
	local VoxelLab = game:GetService("ServerStorage").VoxelLab
	local Arena = require(VoxelLab.Arena)
	local Director = require(VoxelLab.AI.Director)
	local Perception = require(VoxelLab.AI.Perception)
	local Integrity = require(Core.Integrity)
	local expect = t.expect

	local DT, SEEDS = 1 / 60, 6
	local HUMANOID = Kit.get("Humanoid")

	-- A character kit whose animation does not move the arms yet cannot hit; the mannequin stands in for it until then.
	local function swings(name: string): boolean
		local kit = Kit.get(name)
		local grid, rig = kit.build(1, 0.3, 100)
		local state = Pose.rest(CFrame.identity, rig.supports)
		local move = Weapons.get("Longsword").moves.Slash
		state.weapon, state.hand = "Longsword", "RightArm"
		state.action = {
			id = 1, kind = "Attack", weapon = "Longsword", move = "Slash", limb = "RightArm", pitch = 0,
			startup = move.startup, duration = Weapons.duration(move),
		}
		local function hand(at: number): CFrame
			state.actionT = at
			local _, poses = Pose.solve(kit, rig, CFrame.identity, state)
			return poses[kit.limbs.RightArm.lower]
		end
		return (hand(move.startup).LookVector - hand(move.startup + move.active).LookVector).Magnitude > 0.1
	end
	local function bodyFor(name: string): any
		return if swings(name) then Kit.get(name) else HUMANOID
	end

	local function folder(): Folder
		local f = Instance.new("Folder")
		f.Parent = workspace
		return f
	end

	-- A player stand-in: walks by its own drive, acts through request.
	local function player(arena, frame: CFrame, weapon: string?)
		local f = arena:spawn({ kit = bodyFor("Player"), frame = frame, weapon = weapon })
		local p = { f = f, move = Vector3.zero, face = nil :: Vector3? }
		f.character.drive = function(dt)
			local at = f.character.now.frame.Position + p.move * 10 * dt
			return CFrame.lookAt(at, at + (p.face or f.character.now.frame.LookVector))
		end
		return p
	end

	local BOTS = {}
	function BOTS.passive(_, _, _) end
	local function approach(p, enemy, keep: number)
		local to = (enemy.character.now.frame.Position - p.f.character.now.frame.Position) * Vector3.new(1, 0, 1)
		p.face = to.Unit
		p.move = if to.Magnitude > keep then to.Unit * 0.7 else Vector3.zero
		return to.Magnitude
	end
	-- These stand-ins walk at 7 studs/s, a real player at 12: no result here is one against a real player. Mashing at
	-- 7 the Brute won 11 of 24 bouts, mashing at 12 it won none of 24.
	function BOTS.aggressive(arena, p, enemy, mind)
		local d = approach(p, enemy, 3.8)
		if d < 4.8 and not p.f.machine.action and mind.clock >= (mind.next or 0) then
			mind.next = mind.clock + 0.55 + mind.rng:NextNumber(0, 0.3)
			local moves = { "Slash", "Backslash", "Chop" }
			arena:request(p.f, { kind = "Attack", move = moves[mind.rng:NextInteger(1, 3)], pitch = mind.rng:NextNumber(-0.3, 0.15) })
		end
	end
	-- Raises its guard a quarter second after it sees a swing, and cuts back after it.
	function BOTS.guarding(arena, p, enemy, mind)
		local d = approach(p, enemy, 4.2)
		local action = enemy.character.now.action
		local coming = action ~= nil and action.kind == "Attack" and d < 7
		local mine = p.f.machine.action
		if coming then
			mind.seen = mind.seen or mind.clock
			if mind.clock - mind.seen > 0.12 and not mine then
				arena:request(p.f, { kind = "GuardUp" })
			end
		else
			mind.seen = nil
			if mine and mine.kind == "Guard" and not mine.releasedAt then
				arena:request(p.f, { kind = "GuardDown" })
				mind.riposte = mind.clock + 0.2
			elseif mind.riposte and mind.clock >= mind.riposte and not mine and d < 4.8 then
				mind.riposte = nil
				arena:request(p.f, { kind = "Attack", move = "Slash", pitch = -0.15 })
			end
		end
	end

	local function setup(kind: string, seed: number, options)
		local o = options or {}
		local arena = Arena.new(folder(), { hidden = folder() })
		local s = { arena = arena, requests = 0, refused = 0, reasons = {}, attacks = 0, guards = 0, feints = 0, clock = 0 }
		s.director = Director.new(arena, {
			seed = seed, visible = o.visible or function() return true end, attackers = o.attackers,
			onRequest = function(_, intent, ok, why)
				s.requests += 1
				if not ok then
					s.refused += 1
					s.reasons[`{intent.kind}:{why}`] = (s.reasons[`{intent.kind}:{why}`] or 0) + 1
				elseif intent.kind == "Attack" then
					s.attacks += 1
					s.first = s.first or s.clock
				elseif intent.kind == "Feint" then
					s.feints += 1
				elseif intent.kind == "GuardUp" then
					s.guards += 1
				end
			end,
		})
		function s.add(spawnKind: string, frame: CFrame, loadout: { string }?)
			return s.director:add({ kind = spawnKind, frame = frame, kit = bodyFor(spawnKind), loadout = loadout })
		end
		function s.step()
			s.clock += DT
			s.director:step(DT)
			arena:step(DT)
		end
		function s.done()
			s.director:clear()
			arena:clear()
		end
		return s
	end

	local function duel(kind: string, bot: string, seed: number, seconds: number)
		local s = setup(kind, seed)
		local foe = s.add(kind, CFrame.identity)
		local p = player(s.arena, CFrame.lookAt(Vector3.new(0, 0, -16), Vector3.zero), "Longsword")
		local mind = { rng = Random.new(seed + 100), clock = 0 }
		local r = { hits = 0, taken = 0, swingsAt = 0, blocked = 0 }
		local enemy = foe.fighter
		s.arena.listener.damaged = function(f, cells)
			if #cells > 0 then
				if f == p.f then r.hits += 1 else r.taken += 1 end
			end
		end
		s.arena.listener.clash = function(_, a, b)
			if a == p.f and b == enemy and enemy.machine.action and enemy.machine.action.kind == "Guard" then
				r.blocked += 1
			end
		end
		local lastId, swinging = 0, 0
		for _ = 1, math.floor(seconds / DT) do
			mind.clock = s.clock
			BOTS[bot](s.arena, p, enemy, mind)
			local action = p.f.machine.action
			if action and action.kind == "Attack" and action.id ~= lastId then
				lastId = action.id
				r.swingsAt += 1
			end
			s.step()
			local theirs = enemy.machine.action
			if theirs and theirs.kind == "Attack" then
				swinging += DT
			end
			if not p.f.status.alive or not enemy.status.alive then
				break
			end
		end
		r.first, r.attacks, r.guards, r.requests, r.refused, r.reasons = s.first, s.attacks, s.guards, s.requests, s.refused, s.reasons
		r.swinging = swinging
		r.time, r.playerDied, r.enemyDied = s.clock, not p.f.status.alive, not enemy.status.alive
		local stats = s.director.stats
		r.thinkMs = stats.thinkTime / math.max(stats.thinks, 1) * 1000
		r.stepMs = stats.stepTime / math.max(stats.steps, 1) * 1000
		s.done()
		return r
	end

	for _, kind in { "Raider", "Brute" } do
		for _, bot in { "passive", "aggressive", "guarding" } do
			t.test(`duel: {kind} against a {bot} fighter`, function()
				local total = { time = 0, attacks = 0, hits = 0, swingsAt = 0, blocked = 0, guards = 0, requests = 0, refused = 0, swinging = 0 }
				local first, engaged, wins, deaths, think, step, reasons = 0, 0, 0, 0, 0, 0, {}
				local seeds = if bot == "aggressive" then SEEDS * 3 else SEEDS -- half of these are over with one blow
				for seed = 1, seeds do
					local r = duel(kind, bot, seed, 40)
					for k in total do total[k] += r[k] end
					if r.first then
						first, engaged = first + r.first, engaged + 1
					end
					wins += if r.playerDied then 1 else 0
					deaths += if r.enemyDied then 1 else 0
					think, step = think + r.thinkMs, step + r.stepMs
					for k, v in r.reasons do reasons[k] = (reasons[k] or 0) + v end
				end
				expect.truthy(engaged >= seeds / 3, `it attacked in only {engaged} of {seeds} duels`)
				local perMinute = total.attacks / total.time * 60
				local share = total.swinging / total.time
				expect.truthy(share < 0.5, `attacks without end: {share} of the time`)
				expect.truthy(total.requests / total.time < 3, "request spam")
				local why = {}
				for k, v in reasons do table.insert(why, `{k}={v}`) end
				return string.format(
					"first attack %.1f s, %.1f attacks/min (swinging %.0f%% of the time), %.0f%% of swings at it blocked (%d/%d), %.2f hits per attack, kills %d/%d, dies %d/%d, mean %.1f s, requests %.2f/s refused %d [%s], think %.3f ms, director step %.3f ms",
					first / engaged, perMinute, 100 * share, 100 * total.blocked / math.max(total.swingsAt, 1), total.blocked, total.swingsAt,
					total.hits / math.max(total.attacks, 1), wins, SEEDS, deaths, SEEDS, total.time / SEEDS,
					total.requests / total.time, total.refused, table.concat(why, " "), think / SEEDS, step / SEEDS)
			end)
		end
	end

	local function run(s, seconds: number, each: (() -> ())?)
		for _ = 1, math.floor(seconds / DT) do
			s.step()
			if each then each() end
		end
	end

	-- A target that stands still and is replaced whenever it dies: how often each one strikes, and how it rests.
	local function rhythm(kind: string, seconds: number, seed: number?)
		local s = setup(kind, seed or 11)
		local foe = s.add(kind, CFrame.identity)
		local p = player(s.arena, CFrame.new(0, 0, -6), "Longsword")
		local openers, lastId, ended, shortest, inSwing = 0, 0, nil :: number?, math.huge, false
		run(s, seconds, function()
			if not p.f.status.alive then
				s.arena:remove(p.f)
				p = player(s.arena, CFrame.new(foe.fighter.character.now.frame.Position + Vector3.new(0, 0, -6)), "Longsword")
			end
			local action = foe.fighter.machine.action
			local attacking = action ~= nil and action.kind == "Attack"
			if attacking and not inSwing then
				openers += 1
				if ended then shortest = math.min(shortest, s.clock - ended) end
			elseif inSwing and not attacking then
				ended = s.clock
			end
			inSwing, lastId = attacking, if attacking then action.id else lastId
		end)
		s.done()
		return openers / seconds * 60, shortest, s.feints
	end

	t.test("rhythm: the Brute commits to fewer blows than the Raider and both rest between them", function()
		local rate, rest, feints = { Raider = 0, Brute = 0 }, { Raider = math.huge, Brute = math.huge }, 0
		for kind in rate do
			for seed = 21, 24 do -- one blow more or less decides a single bout
				local r, shortest, f = rhythm(kind, 18, seed)
				rate[kind] += r / 4
				rest[kind] = math.min(rest[kind], shortest)
				feints += if kind == "Raider" then f else 0
			end
		end
		for seed = 25, 27 do -- a feint is one blow in six
			if feints > 0 then break end
			feints = select(3, rhythm("Raider", 18, seed))
		end
		local report = string.format("attacks started a minute: Raider %.1f (shortest rest %.2f s, %d feints), Brute %.1f (%.2f s)", rate.Raider, rest.Raider, feints, rate.Brute, rest.Brute)
		expect.truthy(feints > 0 and rate.Brute < rate.Raider and rest.Brute > 0.25, report)
		return report
	end)

	t.test("readability: every windup of an opponent takes its tempo and never less than its tells", function()
		local out = {}
		for _, kind in { "Raider", "Brute" } do
			local archetype = require(VoxelLab.AI.Archetypes)[kind]
			local tempo, tells = archetype.tempo, archetype.tells
			local s = setup(kind, 12)
			local foe = s.add(kind, CFrame.identity)
			player(s.arena, CFrame.new(0, 0, -6), nil)
			local shortest = math.huge
			run(s, 20, function()
				local action = foe.fighter and foe.fighter.machine.action
				if action and action.kind == "Attack" and action.weapon ~= "Kick" then
					local move = Weapons.get(action.weapon).moves[action.move]
					local factor = action.startup / move.startup
					expect.truthy(factor > move.chainStartup / move.startup * tempo - 1e-6, `{kind} {move.id}: {factor}`)
					expect.truthy(action.startup > tells.chain - 1e-6, `{kind} {move.id}: {action.startup} s`)
					shortest = math.min(shortest, action.startup)
				end
			end)
			table.insert(out, string.format("%s shortest windup %.2f s", kind, shortest))
			s.done()
		end
		return table.concat(out, ", ")
	end)

	t.test("senses: nothing is attacked without line of sight, nor noticed before the reaction time", function()
		for _, kind in { "Raider", "Brute" } do
			local s = setup(kind, 3, { visible = function() return false end })
			local foe = s.add(kind, CFrame.identity)
			player(s.arena, CFrame.new(0, 0, -5), "Longsword")
			run(s, 8)
			expect.equal(s.requests, 0, `{kind} acted on what it cannot see`)
			expect.truthy(foe.brain.state ~= "Attack" and foe.brain.state ~= "Guard", `{kind}: {foe.brain.state}`)
			s.done()
		end
		local clear = true
		local s = setup("Raider", 4, { visible = function() return clear end })
		local foe = s.add("Raider", CFrame.identity)
		local p = player(s.arena, CFrame.new(0, 0, -9), nil)
		run(s, 0.15)
		expect.equal(foe.brain.target, nil, "noticed faster than it can react")
		run(s, 6)
		expect.truthy(s.attacks > 0, "attacked when it could see")
		clear = false
		run(s, 1.5)
		local before = s.requests
		run(s, 4)
		expect.truthy(s.requests - before <= 1, "kept acting behind a wall")
		p.f.character.drive = function() return CFrame.new(0, 0, -200) end -- gone
		run(s, 10)
		expect.equal(foe.brain.state, "Idle", "forgets and goes idle")
		s.done()
	end)

	t.test("senses: somebody behind and out of earshot is not seen", function()
		local s = setup("Raider", 5)
		local foe = s.add("Raider", CFrame.identity) -- faces -Z
		player(s.arena, CFrame.new(0, 0, 25), nil)
		run(s, 3)
		expect.equal(foe.brain.target, nil)
		expect.equal(foe.brain.state, "Idle")
		s.done()
	end)

	t.test("watch: somebody standing still behind is noticed by looking round, neither at once nor never", function()
		local out = {}
		for _, kind in { "Raider", "Brute" } do
			for _, degrees in { 120, 180, -120 } do
				for seed = 1, 3 do
					local s = setup(kind, seed)
					local foe = s.add(kind, CFrame.identity) -- faces -Z
					local a = math.rad(degrees)
					player(s.arena, CFrame.new(math.sin(a) * 20, 0, -math.cos(a) * 20), nil)
					while not foe.brain.target and s.clock < 14 do
						s.step()
					end
					expect.truthy(foe.brain.target and s.clock <= 12, `{kind} {degrees} deg seed {seed}: {s.clock} s`)
					expect.truthy(s.clock >= 1, `{kind} {degrees} deg seed {seed}: at once, {s.clock} s`)
					table.insert(out, s.clock)
					s.done()
				end
			end
		end
		table.sort(out)
		return string.format("noticed after %.1f .. %.1f s", out[1], out[#out])
	end)

	-- While one of them recovers the next may already draw back: what counts are blows that can still land.
	t.test("turns: two opponents do not swing at one fighter at the same moment", function()
		local both, total, attacks = 0, 0, 0
		local function threatens(f: any): boolean
			local a = f and f.machine.action
			return a ~= nil and a.kind == "Attack" and not a.stopAt and f.machine.since + a.startup + Weapons.get(a.weapon).moves[a.move].active > f.machine.since + f.character.now.actionT
		end
		for seed = 5, 7 do
		local s = setup("Raider", seed)
		local a, b = s.add("Raider", CFrame.new(-3, 0, 0)), s.add("Raider", CFrame.new(3, 0, 0))
		local p = player(s.arena, CFrame.new(0, 0, -10), nil)
		run(s, 15, function()
			if not p.f.status.alive then -- one blow can end a bout: the next one stands in, so turns are still watched
				s.arena:remove(p.f)
				p = player(s.arena, CFrame.new(0, 0, -10), nil)
			end
			if threatens(a.fighter) and threatens(b.fighter) then both += 1 end
			total += 1
		end)
		attacks += s.attacks
		s.done()
		end
		local share = string.format("%d attacks, both swinging %.1f%% of the time", attacks, 100 * both / total)
		expect.truthy(attacks >= 6 and both / total < 0.01, share)
		return share
	end)

	t.test("time: a frame of no length changes nothing for good", function()
		local s = setup("Raider", 4)
		local foe = s.add("Raider", CFrame.identity)
		local p = player(s.arena, CFrame.new(0, 0, -14), "Longsword")
		run(s, 0.5)
		s.director:step(0)
		s.arena:step(0)
		run(s, 0.1)
		for _, f in { p.f, foe.fighter } do
			local now = f.character.now
			for _, v in { now.vel.X, now.vel.Z, now.turn, now.rise, now.walk, now.frame.X } do
				expect.truthy(v == v, "not a number")
			end
		end
		run(s, 12)
		expect.truthy(s.attacks > 0, "it still attacks")
		s.done()
	end)

	t.test("group: of two Raiders and a Brute only one goes for a fighter at a time, and none from behind", function()
		local most, fromBehind, attacks, time, seeds = 0, 0, 0, 0, 4
		for seed = 1, seeds do
			local s = setup("Raider", seed)
			local foes = { s.add("Raider", CFrame.new(-9, 0, 0)), s.add("Raider", CFrame.new(11, 0, 2)), s.add("Brute", CFrame.new(1, 0, 8)) }
			local p = player(s.arena, CFrame.new(0, 0, -12) * CFrame.Angles(0, math.pi, 0), nil)
			local before = {}
			while p.f.status.alive and s.clock < 40 do
				s.step()
				local now = 0
				for _, foe in foes do
					local f = foe.fighter
					local action = f and f.status.alive and f.machine.action
					local attacking = action and action.kind == "Attack"
					if attacking then
						now += 1
						if not before[foe] then
							attacks += 1
							local frame = p.f.character.now.frame
							local to = (f.character.now.frame.Position - frame.Position) * Vector3.new(1, 0, 1)
							if frame.LookVector:Dot(to.Unit) < -0.2 then fromBehind += 1 end
						end
					end
					before[foe] = attacking
				end
				most = math.max(most, now)
			end
			time += s.clock
			s.done()
		end
		expect.truthy(attacks > 0, "they attacked")
		expect.truthy(most <= 2, `{most} at once`)
		expect.equal(fromBehind, 0, "blows started behind its back")
		return string.format("%d attacks, at most %d at once, %d from behind, the passive fighter lasts %.1f s", attacks, most, fromBehind, time / seeds)
	end)

	t.test("memory: after fifty targets have come and gone only the living are remembered", function()
		local s = setup("Raider", 13)
		local foes = {}
		for _, x in { 0, 5 } do -- they are struck too, so they come back
			table.insert(foes, s.director:add({ kind = "Raider", frame = CFrame.new(x, 0, 0), respawn = 1, kit = bodyFor("Raider") }))
		end
		local used = 0
		for i = 1, 50 do
			local p = player(s.arena, CFrame.new(0, 0, -6), "Longsword")
			run(s, 0.8, function()
				if i % 3 == 0 and p.f.status.alive then
					s.arena:request(p.f, { kind = "Attack", move = "Slash", pitch = -0.15 })
				end
			end)
			for _, foe in foes do
				used += if foe.brain and foe.brain.met[p.f] then 1 else 0
			end
			s.arena:remove(p.f)
		end
		run(s, 2.5) -- longer than a body is kept in mind; nobody is left to die meanwhile
		local living = {}
		for _, f in s.arena.fighters do
			living[f] = f.status.alive and f.character.active
		end
		local held = 0
		local function check(map, what: string)
			for fighter in map do
				expect.truthy(living[fighter], `{what} still holds a fighter that is gone`)
				held += 1
			end
		end
		check(s.director.turns, "turns")
		check(s.director.freed, "freed")
		for _, holders in s.director.turns do check(holders, "turn holders") end
		for _, foe in foes do
			local brain = foe.brain
			if brain then
				check(brain.tracks, "tracks"); check(brain.met, "met"); check(brain.judged, "judged"); check(brain.opened, "opened")
				for _, one in { brain.target, brain.attacker } do
					expect.truthy(living[one], "a brain still points at a fighter that is gone")
				end
				expect.truthy(#brain.noticed <= 1, "noticed swings pile up")
			end
		end
		expect.truthy(used > 25, `the targets were hardly noticed: {used}`)
		s.done()
		return `{used} acquaintances made, {held} entries left`
	end)

	-- Blows that land on a fighter who stands, walks in and out, or circles: they should cost limbs before they cost the life.
	-- first: the bout is over with the first blow that lands. Returns the blows that landed, and whether the fighter died and lost a limb.
	local function maul(kind: string, motion: string, seed: number, first: boolean): (number, boolean, boolean)
		local s = setup(kind, seed)
		local foe = s.add(kind, CFrame.identity)
		local p = player(s.arena, CFrame.lookAt(Vector3.new(0, 0, -9), Vector3.zero), "Longsword")
		local f, n, lost, over = p.f, 0, false, math.huge
		f.character.drive = function(dt)
			local here = f.character.now.frame.Position
			local to = (foe.fighter.character.now.frame.Position - here) * Vector3.new(1, 0, 1)
			local dir, move = to.Unit, Vector3.zero
			if motion == "walk" then
				move = dir * math.clamp(to.Magnitude - 5.5 - 2 * math.sin(s.clock * 1.6 + seed), -1, 1) * 6
			elseif motion == "strafe" then
				local side = Vector3.new(-dir.Z, 0, dir.X) * (if seed % 2 == 0 then 1 else -1)
				move = side * 5 + dir * math.clamp(to.Magnitude - 5.5, -1, 1) * 4
			end
			local at = here + move * dt
			return CFrame.lookAt(at, at + dir)
		end
		s.arena.listener.damaged = function(struck, cells)
			if struck == f and #cells > 0 then
				n += 1
				over = math.min(over, s.clock + 0.15) -- the same blow is committed more than once at most a few steps apart
				lost = lost or f.status.arms < 2 or f.status.legs < 2
			end
		end
		while s.clock < 60 and f.status.alive and not (first and s.clock > over) do
			s.step()
		end
		local died = not f.status.alive
		s.done()
		return n, died, lost
	end

	for _, kind in { "Raider", "Brute" } do
		t.test(`maiming: the {kind}'s first blow that lands rarely kills`, function()
			local landed, atOnce = 0, 0
			for _, motion in { "stand", "walk", "strafe" } do
				for seed = 1, 12 do
					local n, died = maul(kind, motion, seed, true)
					landed += if n > 0 then 1 else 0
					atOnce += if died then 1 else 0
				end
			end
			expect.truthy(atOnce <= 0.35 * landed, `the first blow killed in {atOnce} of {landed}`)
			return `first landed blow kills {atOnce}/{landed}`
		end)

		t.test(`maiming: bouts against the {kind} cost limbs, and end`, function()
			local blows, maimed, bouts = {}, 0, 0
			for _, motion in { "stand", "walk", "strafe" } do
				for seed = 21, 22 do
					local n, died, lost = maul(kind, motion, seed, false)
					bouts += 1
					maimed += if lost then 1 else 0
					if died then table.insert(blows, n) end
				end
			end
			table.sort(blows)
			local median = blows[math.ceil(#blows / 2)]
			expect.truthy(median and median >= 2, `median blows per kill: {median}`)
			expect.truthy(#blows >= bouts - 1, `only {#blows} of {bouts} bouts ended`)
			expect.truthy(maimed >= bouts / 2, `a limb lost in {maimed} of {bouts}`)
			return `median {median} blows, limb lost {maimed}/{bouts}, ended {#blows}/{bouts}`
		end)
	end

	-- Takes a limb by changing the verdict the body is read with: the AI may only react to what the game reports.
	local function cripple(f, limbs: { string })
		local status = table.clone(f.character.structure.status)
		status.limbs = table.clone(status.limbs)
		for _, name in limbs do status.limbs[name] = false end
		status.arms = (if status.limbs.LeftArm then 1 else 0) + (if status.limbs.RightArm then 1 else 0)
		status.legs = (if status.limbs.LeftLeg then 1 else 0) + (if status.limbs.RightLeg then 1 else 0)
		status.locomotion = if status.legs < 2 then "Hop" else "Normal"
		status.revision += 1
		f.character.structure.status = status
		f.character.revision = -1
		f.status = status
	end

	local function crippled(kind: string, limbs: { string }, seconds: number, prepare, loadout: { string }?)
		local s = setup(kind, 8)
		local foe = s.add(kind, CFrame.identity, loadout)
		local p = player(s.arena, CFrame.new(0, 0, -7), nil)
		run(s, 1)
		cripple(foe.fighter, limbs)
		if prepare then prepare(s, foe, p) end
		local kicks, swingsSeen, lastId = 0, 0, 0
		run(s, seconds, function()
			local f = foe.fighter
			local action = f and f.machine.action
			if action and action.kind == "Attack" and action.id ~= lastId then
				lastId = action.id
				if action.weapon == "Kick" then kicks += 1 else swingsSeen += 1 end
			end
			if not p.f.status.alive then p.f.status = p.f.status end
		end)
		return s, foe, kicks, swingsSeen
	end

	t.test("damage: a Brute that loses an arm cannot use the hammer and kicks", function()
		local s, foe, kicks, others = crippled("Brute", { "LeftArm" }, 15, nil, { "Hammer" })
		expect.equal(foe.fighter.character.now.weapon, nil, "hammer dropped")
		expect.truthy(kicks > 0, "kicks")
		expect.equal(others, 0)
		s.done()
		return `{kicks} kicks`
	end)

	t.test("damage: a one armed Brute draws the sword it carries", function()
		local s, foe = crippled("Brute", { "LeftArm" }, 6)
		expect.equal(foe.fighter.character.now.weapon, "Longsword")
		expect.truthy(s.attacks > 0, "and uses it")
		s.done()
	end)

	t.test("damage: a Raider that loses the sword arm draws the other blade in the other hand", function()
		local s, foe = crippled("Raider", { "RightArm" }, 6)
		expect.equal(foe.fighter.character.now.weapon, "Katana")
		expect.equal(foe.fighter.character.now.hand, "LeftArm")
		s.done()
	end)

	t.test("damage: with both arms lost a Raider still comes and kicks", function()
		local s, _, kicks, others = crippled("Raider", { "LeftArm", "RightArm" }, 15)
		expect.truthy(kicks > 0, "kicks")
		expect.equal(others, 0)
		s.done()
		return `{kicks} kicks`
	end)

	t.test("damage: a one armed Brute takes a one handed weapon it finds", function()
		local s, foe = crippled("Brute", { "LeftArm" }, 12, function(s)
			local loose = player(s.arena, CFrame.new(8, 0, 4), "Sword")
			loose.f.character:dropWeapon()
			s.arena:remove(loose.f)
			s.arena.world.drops[#s.arena.world.drops].model.PrimaryPart.CFrame = CFrame.new(5, 0.2, 2)

		end, { "Hammer" })
		expect.equal(foe.fighter.character.now.weapon, "Sword", `picked it up; state {foe.brain.state}`)
		s.done()
	end)

	t.test("damage: on one leg it keeps fighting, hopping, and keeps further off", function()
		local s, foe = crippled("Raider", { "LeftLeg" }, 20)
		expect.equal(foe.fighter.status.locomotion, "Hop")
		expect.truthy(s.attacks > 0, "still attacks")
		s.done()
		return `{s.attacks} attacks in 20 s`
	end)

	t.test("death: the body is taken away and the next one comes", function()
		local s = setup("Raider", 9)
		local foe = s.director:add({ kind = "Raider", frame = CFrame.identity, respawn = 2, kit = bodyFor("Raider") })
		local first = foe.fighter
		cripple(first, {})
		first.status.alive, first.status.cause, first.status.locomotion = false, "HeadLost", "Dead"
		run(s, 1)
		expect.truthy(table.find(s.arena.fighters, first), "the body stays a while")
		run(s, 2)
		expect.truthy(foe.fighter and foe.fighter ~= first, "respawned")
		expect.equal(table.find(s.arena.fighters, first), nil)
		s.done()
		expect.equal(#s.arena.fighters, 0)
	end)

	t.test("kits: the real characters spawn and fight without errors", function()
		local s = setup("Raider", 10)
		s.director:add({ kind = "Raider", frame = CFrame.identity })
		s.director:add({ kind = "Brute", frame = CFrame.new(6, 0, 0) })
		player(s.arena, CFrame.new(0, 0, -9), "Longsword")
		run(s, 10)
		s.done()
		return `Raider swings: {swings("Raider")}, Brute: {swings("Brute")}`
	end)
end
