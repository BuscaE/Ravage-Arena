-- Acceptance: the whole fight through Arena's public API, written from the contract in docs/combat-architecture.md.
-- "studio:" cases need the real engine. Trials are deterministic: the same parameters give the same result.
return function(t)
	local ServerStorage = game:GetService("ServerStorage")
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Config = require(Core.Config)
	local Humanoid = require(Core.Humanoid)
	local Weapons = require(Core.Weapons)
	local Plan = require(Core.HumanoidBody)
	local Arena = require(ServerStorage.VoxelLab.Arena)
	local World = require(ServerStorage.VoxelLab.World)
	local Support = require(ServerStorage.UnitTest.Support)
	local expect = t.expect
	local ORIGIN = CFrame.new(-400, 0, -400)
	local DT = 1 / 30
	local rad = math.rad

	-- Scene ------------------------------------------------------------------------------------------------------
	local function scene()
		local folder = Instance.new("Folder"); folder.Name = "Acceptance"; folder.Parent = workspace
		local hidden = Instance.new("Folder"); hidden.Name = "AcceptanceHidden"; hidden.Parent = workspace
		local arena = Arena.new(folder, { hidden = hidden })
		local sc = { arena = arena, folder = folder, hidden = hidden, spawned = 0, initial = {}, events = { died = {}, dropped = {}, clash = 0, removed = 0 } }
		arena.listener = {
			died = function(f, cause) table.insert(sc.events.died, { f, cause }) end,
			dropped = function(f) table.insert(sc.events.dropped, f) end,
			clash = function() sc.events.clash += 1 end,
			removed = function() sc.events.removed += 1 end,
		}
		return sc
	end
	local function destroyScene(sc)
		sc.arena:clear()
		sc.folder:Destroy()
		sc.hidden:Destroy()
	end
	local function spawn(sc, frame: CFrame, weapon: string?)
		local f = sc.arena:spawn({ kit = Humanoid, frame = frame, weapon = weapon })
		local s = f.character.structure
		sc.spawned += s.grid.count
		sc.initial[f] = { regions = World.regionCounts(s.grid), ids = Support.gridIds(s.grid), source = s.source }
		return f
	end
	local function remove(sc, f)
		local s = f.character.structure
		local leaves, count = s.standing, s.grid.count
		sc.arena:remove(f)
		-- a fallen body stays behind as an ordinary structure; only a standing one leaves with its fighter
		if leaves then sc.spawned -= count end
	end
	local function attack(sc, f, move: string, pitch: number?)
		return sc.arena:request(f, { kind = "Attack", move = move, pitch = pitch or 0 })
	end
	local function busy(f): boolean
		local a = f.character.now.action
		return a ~= nil and a.kind == "Attack"
	end
	local function step(sc, dt: number?)
		return sc.arena:step(dt or DT)
	end
	-- Until nobody in `who` is attacking. each(reports) sees every step.
	local function finish(sc, who, dts: (() -> number)?, each)
		for i = 1, 2000 do
			local any = false
			for _, f in who do any = any or busy(f) end
			if not any then return end
			local reports = step(sc, if dts then dts() else DT)
			if each then each(reports, i) end
			if i % 64 == 0 then task.wait() end
		end
		error("the attack never ended")
	end
	local function live(sc, f)
		return Support.liveIds(sc.arena.world, sc.initial[f].source)
	end
	local function lost(sc, f)
		return Support.minus(sc.initial[f].ids, live(sc, f))
	end

	-- What the contract says about any status, checked against the fighter's own voxels.
	local function consistent(sc, f)
		local st, s = f.status, f.character.structure
		local arms = (st.limbs.LeftArm and 1 or 0) + (st.limbs.RightArm and 1 or 0)
		local legs = (st.limbs.LeftLeg and 1 or 0) + (st.limbs.RightLeg and 1 or 0)
		expect.equal(st.arms, arms, "arms"); expect.equal(st.legs, legs, "legs")
		expect.equal(st.alive, st.cause == nil, "cause given exactly when dead")
		expect.equal(st.canKick, st.alive, "canKick")
		expect.equal(st.locomotion, if not st.alive then "Dead" elseif legs == 2 then "Normal" else "Hop", "locomotion")
		if not st.alive or s.view.model.Parent == nil then return end
		expect.truthy(legs >= 1, "alive with no leg")
		expect.truthy(st.limbs.Head and st.limbs.Torso, "alive without head or torso")
		local now = World.regionCounts(s.grid)
		for _, part in Plan.parts do
			local share = (now[part.region] or 0) / sc.initial[f].regions[part.region]
			if share < part.keep then expect.equal(st.limbs[part.name], false, `{part.name} at {share} of its voxels`) end
		end
		if f.character.now.weapon then
			expect.truthy(arms >= 1 and f.character.now.hand, "holds a weapon without a working hand")
			if f.character.now.weapon == "Greatsword" then expect.equal(arms, 2, "two-handed weapon") end
		end
	end

	-- Every voxel a blade has been recorded touching must end up destroyed, whatever else happens in between. Contacts
	-- of swings still in flight are pending, not lost. A capped profile (a kick breaks at most maxCells) is left out.
	local function recorder(sc)
		local seen = {}
		local function pending()
			local out = {}
			for attack, perStructure in sc.arena.world.contacts do
				if attack.profile.maxCells then continue end
				for s, hits in perStructure do
					if table.find(sc.arena.world.structures, s) then
						for _, idx in hits.order do
							if s.grid:isOccupied(idx) then out[`{s.source}:{s.grid:voxelId(idx)}`] = true end
						end
					end
				end
			end
			return out
		end
		local function look()
			for key in pending() do seen[key] = true end
		end
		-- final: every swing has ended, so nothing may still be pending either
		local function verify(final: boolean?)
			local waiting = if final then {} else pending()
			local kept = {}
			for _, s in sc.arena.world.structures do
				for id in Support.gridIds(s.grid) do
					local key = `{s.source}:{id}`
					if seen[key] and not waiting[key] then table.insert(kept, key) end
				end
			end
			expect.equal(#kept, 0, `recorded contacts that survived (first {kept[1]})`)
		end
		local n = function() return Support.count(seen) end
		return look, verify, n
	end

	-- Finding real sword cuts ------------------------------------------------------------------------------------
	-- A trial is one attack on the victim from a fresh attacker at a given place.
	type Trial = { dist: number, yaw: number, side: number, move: string, pitch: number }
	local TRIALS: { Trial } = {}
	for _, dist in { 3.2, 4.2, 2.4 } do
		for _, move in { "Slash", "Chop", "Backslash" } do
			for _, pitch in { 0, -0.55, 0.3, -0.95, -0.25, 0.55, -0.75 } do
				for _, side in { 0, 0.9, -0.9 } do
					for _, yaw in { math.pi, math.pi / 2, -math.pi / 2, 0 } do
						table.insert(TRIALS, { dist = dist, yaw = yaw, side = side, move = move, pitch = pitch })
					end
				end
			end
		end
	end
	local function attackerFrame(victimAt: CFrame, trial: Trial): CFrame
		-- the attacker stands `dist` in front of the victim's position and faces -Z; the victim is turned by yaw
		return victimAt * CFrame.new(-trial.side, 0, trial.dist)
	end
	local function strike(sc, victim, trial: Trial)
		local at = victim.character.now.frame.Position
		local a = spawn(sc, attackerFrame(CFrame.new(at), trial), "Sword")
		local ok, why = attack(sc, a, trial.move, trial.pitch)
		expect.truthy(ok, `attack refused: {why}`)
		finish(sc, { a })
		remove(sc, a)
	end
	local function replay(sc, weapon: string?, cuts: { Trial })
		local victim = spawn(sc, ORIGIN * CFrame.Angles(0, cuts[1].yaw, 0), weapon)
		step(sc)
		for _, trial in cuts do
			-- the victim is turned to suit each cut
			local at = CFrame.new(victim.character.now.frame.Position)
			victim.character.drive = function() return at * CFrame.Angles(0, trial.yaw, 0) end
			step(sc)
			strike(sc, victim, trial)
		end
		victim.character.drive = nil
		return victim
	end
	local cache = {}
	-- First list of cuts (the given ones plus one more) after which want(status) holds.
	local function placed(move: string, pitch: number, yaw: number): Trial
		return { dist = 3.2, yaw = yaw, side = 0, move = move, pitch = pitch }
	end
	local LAST: { [string]: Trial } = {
		head = placed("Slash", 0.3, math.pi), torso = placed("Slash", 0, math.pi), legs = placed("Slash", -0.55, math.pi),
		["right arm"] = placed("Chop", 0, 0), ["left arm"] = placed("Slash", -0.75, math.pi / 2),
		["greatsword one arm"] = placed("Slash", -0.75, math.pi / 2), ["both arms"] = placed("Slash", -0.75, math.pi / 2),
		["one leg"] = placed("Slash", -0.75, math.pi / 2),
	}
	local function find(key: string, want, weapon: string?, before: { Trial }?): { Trial }
		if cache[key] then return cache[key] end
		local order = table.clone(TRIALS)
		if LAST[key] then table.insert(order, 1, LAST[key]) end
		for i, trial in order do
			local cuts = table.clone(before or {})
			table.insert(cuts, trial)
			local sc = scene()
			local ok, victim = pcall(replay, sc, weapon, cuts)
			local found = ok and want(victim.status)
			destroyScene(sc)
			if not ok then error(victim, 0) end
			if found then
				cache[key] = cuts
				return cuts
			end
			if i % 4 == 0 then task.wait() end
		end
		error(`no sword attack in {#TRIALS} trials produces: {key}`)
	end
	local function with(name, fn)
		t.test(name, function()
			local sc = scene()
			local ok, r = pcall(fn, sc)
			destroyScene(sc)
			if not ok then error(r, 0) end
			return r
		end)
	end
	local function describe(cuts: { Trial }): string
		local out = {}
		for _, c in cuts do table.insert(out, `{c.move} pitch {c.pitch} dist {c.dist} side {c.side} yaw {math.round(math.deg(c.yaw))}`) end
		return table.concat(out, " then ")
	end

	-- Survival through real cuts -----------------------------------------------------------------------------------
	local function deadCase(name: string, key: string, want, cause: string)
		with(`survival: {name}`, function(sc)
			local cuts = find(key, want)
			local v = replay(sc, "Sword", cuts)
			consistent(sc, v)
			expect.equal(v.status.alive, false); expect.equal(v.status.cause, cause, "cause")
			expect.equal(#sc.events.died, 1, "died reported once"); expect.equal(sc.events.died[1][1], v)
			expect.equal(attack(sc, v, "Slash"), false, "the dead do not attack")
			expect.equal(sc.arena:request(v, { kind = "GuardUp" }), false, "or guard")
			expect.equal(attack(sc, v, "Kick"), false, "or kick")
			-- corpses are ordinary structures: still cuttable, never alive again
			local before = Support.count(live(sc, v))
			for _, trial in cuts do strike(sc, v, trial) end
			expect.equal(v.status.alive, false, "stays dead"); expect.equal(#sc.events.died, 1, "died once")
			expect.truthy(Support.count(live(sc, v)) <= before, "no voxel returns")
			Support.check(sc.arena.world, sc.spawned)
			return describe(cuts)
		end)
	end
	deadCase("head lost kills", "head", function(s) return s.cause == "HeadLost" end, "HeadLost")
	deadCase("torso split kills", "torso", function(s) return s.cause == "TorsoSplit" end, "TorsoSplit")
	deadCase("both legs lost kills", "legs", function(s) return s.cause == "LegsLost" end, "LegsLost")

	local function rightGone(s) return s.alive and not s.limbs.RightArm and s.limbs.LeftArm end
	with("survival: losing the sword arm drops the sword, and no new attack is accepted without one", function(sc)
		local cuts = find("right arm", rightGone, "Sword")
		local v = replay(sc, "Sword", cuts)
		consistent(sc, v)
		expect.equal(v.status.arms, 1); expect.equal(v.character.now.weapon, nil, "weapon")
		expect.equal(#sc.events.dropped, 1, "dropped once"); expect.equal(#sc.arena.world.drops, 1, "one weapon in the world")
		expect.equal(attack(sc, v, "Slash"), false, "no weapon")
		expect.truthy(attack(sc, v, "Kick"), "can still kick")
		Support.check(sc.arena.world, sc.spawned)
		return describe(cuts)
	end)
	with("survival: losing the other arm keeps the sword and the ability to swing it", function(sc)
		local cuts = find("left arm", function(s) return s.alive and not s.limbs.LeftArm and s.limbs.RightArm end, "Sword")
		local v = replay(sc, "Sword", cuts)
		consistent(sc, v)
		expect.equal(v.status.arms, 1); expect.equal(v.character.now.weapon, "Sword"); expect.equal(#sc.events.dropped, 0)
		expect.equal(select(2, attack(sc, v, "Slash")), "staggered", "not in the moment of the loss")
		for _ = 1, 15 do step(sc) end
		expect.truthy(attack(sc, v, "Slash"), "one-handed sword still works")
		return describe(cuts)
	end)
	with("survival: a two-handed weapon is dropped when either arm is lost", function(sc)
		local cuts = find("greatsword one arm", function(s) return s.alive and s.arms == 1 end, "Greatsword")
		local v = replay(sc, "Greatsword", cuts)
		consistent(sc, v)
		expect.equal(v.character.now.weapon, nil); expect.equal(#sc.events.dropped, 1)
		expect.equal(attack(sc, v, "Slash"), false)
		return describe(cuts)
	end)
	with("survival: with both arms lost the fighter lives and can kick someone", function(sc)
		local first = find("right arm", rightGone, "Sword")
		local cuts = find("both arms", function(s) return s.alive and s.arms == 0 end, "Sword", first)
		local v = replay(sc, "Sword", cuts)
		consistent(sc, v)
		expect.equal(v.character.now.weapon, nil); expect.equal(attack(sc, v, "Slash"), false)
		local at = v.character.now.frame
		local hit = false
		for _, dist in { 1.6, 2.2, 2.8 } do
			local target = spawn(sc, at * CFrame.new(0, 0, -dist) * CFrame.Angles(0, math.pi, 0))
			expect.truthy(attack(sc, v, "Kick"), "kick accepted")
			finish(sc, { v })
			for _ = 1, 30 do step(sc) end
			if Support.count(lost(sc, target)) > 0 then hit = true; break end
			remove(sc, target)
		end
		expect.truthy(hit, "a kick from 1.6 to 2.8 studs breaks voxels")
		return describe(cuts)
	end)
	with("survival: one leg lost means alive and hopping, still able to move and fight", function(sc)
		local cuts = find("one leg", function(s) return s.alive and s.legs == 1 end, "Sword")
		local v = replay(sc, "Sword", cuts)
		consistent(sc, v)
		expect.equal(v.status.locomotion, "Hop")
		local start = v.character.now.frame.Position
		v.character.speed = 4
		local lowestSeen, highest = math.huge, -math.huge
		for i = 1, 90 do
			step(sc)
			local y = Support.lowest(v.character.structure)
			lowestSeen, highest = math.min(lowestSeen, y), math.max(highest, y)
			if i % 30 == 0 then consistent(sc, v); Support.check(sc.arena.world, sc.spawned, 0.03) end
		end
		expect.truthy((v.character.now.frame.Position - start).Magnitude > 1, "moves")
		expect.truthy(lowestSeen > -0.06, `never below the ground ({lowestSeen})`)
		expect.truthy(lowestSeen < 0.1, `comes back down ({lowestSeen})`)
		expect.truthy(highest > 0.1, `hops: leaves the ground ({highest})`)
		if v.character.now.weapon then expect.truthy(attack(sc, v, "Slash"), "can attack") end
		return describe(cuts)
	end)

	-- Simultaneous and repeated attacks ----------------------------------------------------------------------------
	local HIGH: Trial = { dist = 3.2, yaw = math.pi, side = 0, move = "Slash", pitch = 0.1 }
	local LOW: Trial = { dist = 3.2, yaw = math.pi, side = 0, move = "Slash", pitch = -0.75 }
	-- Victim at the origin facing +Z, attacker A in front of it, attacker B behind it.
	local function duel(order: { string }, shuffled: boolean, delayB: number)
		local sc = scene()
		local who = {}
		for _, name in order do
			if name == "V" then who.V = spawn(sc, ORIGIN * CFrame.Angles(0, math.pi, 0))
			elseif name == "A" then who.A = spawn(sc, ORIGIN * CFrame.new(0, 0, 3.2), "Sword")
			else who.B = spawn(sc, ORIGIN * CFrame.new(0, 0, -3.2) * CFrame.Angles(0, math.pi, 0), "Sword") end
		end
		if shuffled then
			local list = sc.arena.fighters
			for i = 1, #list // 2 do list[i], list[#list + 1 - i] = list[#list + 1 - i], list[i] end
		end
		local look, verify, recorded = recorder(sc)
		step(sc)
		local overlapped = false
		if order.only ~= "B" then expect.truthy(attack(sc, who.A, HIGH.move, HIGH.pitch), "A attacks") end
		local n = 0
		local function startB()
			if order.only ~= "A" then expect.truthy(attack(sc, who.B, LOW.move, LOW.pitch), "B attacks") end
		end
		if delayB == 0 then startB() end
		for _ = 1, 200 do
			n += 1
			if n == delayB then startB() end
			local reports = step(sc)
			look()
			local attacks = 0
			for _ in sc.arena.world.contacts do attacks += 1 end
			if #reports > 0 and attacks > 0 then overlapped = true end
			if n > delayB and not busy(who.A) and not busy(who.B) then break end
		end
		verify(true)
		Support.check(sc.arena.world, sc.spawned)
		local result = { lost = lost(sc, who.V), live = live(sc, who.V), recorded = recorded(), overlapped = overlapped, clash = sc.events.clash, alive = who.V.status.alive, cause = who.V.status.cause }
		destroyScene(sc)
		return result
	end
	t.test("simultaneous: two attackers on one target give the same voxels in every order", function()
		local a = duel({ "V", "A", "B", only = "A" }, false, 0)
		local b = duel({ "V", "A", "B", only = "B" }, false, 0)
		expect.truthy(Support.count(a.lost) > 0, "A alone cuts"); expect.truthy(Support.count(b.lost) > 0, "B alone cuts")
		local reference = duel({ "V", "A", "B" }, false, 0)
		expect.equal(reference.clash, 0, "the two blades never meet")
		for id in a.lost do expect.truthy(reference.lost[id], `A's voxel {id} lost when B attacks too`) end
		for id in b.lost do expect.truthy(reference.lost[id], `B's voxel {id} lost when A attacks too`) end
		for _, order in { { "V", "B", "A" }, { "A", "V", "B" }, { "B", "A", "V" } } do
			for _, shuffled in { false, true } do
				local r = duel(order, shuffled, 0)
				Support.sameIds(r.lost, reference.lost, `order {table.concat(order, "")} shuffled {shuffled}`)
				expect.equal(r.alive, reference.alive); expect.equal(r.cause, reference.cause)
				task.wait()
			end
		end
		return `A {Support.count(a.lost)}, B {Support.count(b.lost)}, together {Support.count(reference.lost)} voxels`
	end)
	t.test("simultaneous: cuts recorded before another attack splits the target are not lost", function()
		local seen, out = false, {}
		for _, delay in { 2, 3, 4, 5, 6, 8 } do
			local r = duel({ "V", "A", "B" }, false, delay) -- duel() verifies every recorded contact
			seen = seen or r.overlapped
			local other = duel({ "V", "B", "A" }, true, delay)
			Support.sameIds(other.lost, r.lost, `delay {delay}`)
			table.insert(out, `{delay}:{Support.count(r.lost)}`)
			task.wait()
		end
		expect.truthy(seen, "at least one commit happened while the other swing held contacts")
		return table.concat(out, " ")
	end)
	with("several attackers: four on one target, repeatedly, lose nothing and agree with the voxels", function(sc)
		local v = spawn(sc, ORIGIN)
		local around = {}
		for i = 1, 4 do
			local yaw = (i - 1) * math.pi / 2
			around[i] = spawn(sc, ORIGIN * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, 3.4), "Sword")
		end
		local look, verify, recorded = recorder(sc)
		local rng = Random.new(21)
		local gone = 0
		for i = 1, 240 do
			for _, a in around do
				if not busy(a) and rng:NextNumber() < 0.08 then
					attack(sc, a, ({ "Slash", "Backslash", "Chop" })[rng:NextInteger(1, 3)], rng:NextNumber(-0.9, 0.5))
				end
			end
			step(sc)
			look()
			if i % 8 == 0 then
				local now = Support.count(lost(sc, v))
				expect.truthy(now >= gone, "no voxel returns"); gone = now
				consistent(sc, v)
				for _, a in around do consistent(sc, a) end
				Support.check(sc.arena.world, sc.spawned)
				verify()
				task.wait()
			end
		end
		finish(sc, around, nil, look)
		verify(true)
		expect.truthy(recorded() > 20, `the target and attackers were hit ({recorded()})`)
		return `{recorded()} contacts, {gone} target voxels gone, {sc.events.clash} clashes, {#sc.arena.world.structures} structures`
	end)

	-- Determinism ----------------------------------------------------------------------------------------------------
	local function timed(dts: () -> number, speed: number)
		local sc = scene()
		local v = spawn(sc, ORIGIN * CFrame.Angles(0, math.pi / 2, 0))
		local a = spawn(sc, ORIGIN * CFrame.new(0, 0, 3.0), "Sword")
		v.character.speed = speed
		expect.truthy(attack(sc, a, "Slash", -0.2), "attack")
		finish(sc, { a }, dts)
		local result = lost(sc, v)
		destroyScene(sc)
		return result
	end
	local function fixed(dt) return function() return dt end end
	for _, speed in { 0, 3 } do
		t.test(`determinism: same voxels at any frame rate, with jitter and a 1 s hitch (target speed {speed})`, function()
			local reference = timed(fixed(1 / 240), speed)
			expect.truthy(Support.count(reference) > 0, "the swing cuts")
			for _, fps in { 144, 60, 30, 15, 10 } do
				Support.sameIds(timed(fixed(1 / fps), speed), reference, `{fps} fps`)
				task.wait()
			end
			for seed = 1, 4 do
				local rng = Random.new(seed)
				Support.sameIds(timed(function() return rng:NextNumber(1 / 144, 1 / 12) end, speed), reference, `jitter seed {seed}`)
				task.wait()
			end
			for _, at in { 1, 9, 17, 22 } do
				local n = 0
				Support.sameIds(timed(function() n += 1; return if n == at then 1 else 1 / 60 end, speed), reference, `1 s hitch at step {at}`)
				task.wait()
			end
			return `{Support.count(reference)} voxels`
		end)
	end

	-- How many others ask for poses in the same step must not matter: poses are pure, however they are cached.
	local function crowdedDuel(bystanders: number, speed: number, rtt: number?, first: boolean)
		local sc = scene()
		local others = {}
		local function crowd()
			-- pairs facing each other far from the duel, so that their sweeps pose real bodies too
			for i = 1, bystanders do
				local pair, side = (i - 1) // 2, (i - 1) % 2
				local base = ORIGIN * CFrame.new(60 + pair * 20, 0, 60)
				others[i] = spawn(sc, if side == 0 then base * CFrame.new(0, 0, 3.2) else base * CFrame.Angles(0, math.pi, 0) * CFrame.new(0, 0, 0), "Sword")
			end
		end
		if first then crowd() end
		local v = spawn(sc, ORIGIN * CFrame.Angles(0, math.pi, 0))
		local a = spawn(sc, ORIGIN * CFrame.new(0, 0, 3.2), "Sword")
		local b = spawn(sc, ORIGIN * CFrame.new(0, 0, -3.2) * CFrame.Angles(0, math.pi, 0), "Sword")
		if not first then crowd() end
		v.character.speed = speed
		local function swings()
			for i, f in others do
				if f.status.alive and not busy(f) then
					attack(sc, f, if i % 3 == 0 then "Chop" else "Slash", -0.1 * (i % 4))
				end
			end
		end
		local crowdCuts = 0
		for _ = 1, 8 do swings(); step(sc) end
		expect.truthy(sc.arena:request(a, { kind = "Attack", move = HIGH.move, pitch = HIGH.pitch }, rtt), "A attacks")
		for i = 1, 200 do
			if i == 4 then expect.truthy(sc.arena:request(b, { kind = "Attack", move = LOW.move, pitch = LOW.pitch }, rtt), "B attacks") end
			swings()
			step(sc)
			if i > 4 and not busy(a) and not busy(b) then break end
			if i % 32 == 0 then task.wait() end
		end
		for _, f in others do
			if Support.count(lost(sc, f)) > 0 then crowdCuts += 1 end
		end
		local result = lost(sc, v)
		destroyScene(sc)
		return result, crowdCuts
	end
	t.test("determinism: a duel gives the same cells with 0 or 6 other fighters swinging in the same steps", function()
		local out = {}
		for _, case in { { 0, nil }, { 3, nil }, { 0, 0.2 }, { 3, 0.2 } } do
			local speed, rtt = case[1], case[2]
			local alone = crowdedDuel(0, speed, rtt, false)
			expect.truthy(Support.count(alone) > 0, "the duel cuts")
			for _, first in { false, true } do
				local result, crowdCuts = crowdedDuel(6, speed, rtt, first)
				expect.truthy(crowdCuts > 0, "the others really were sweeping bodies")
				Support.sameIds(result, alone, `speed {speed} rtt {tostring(rtt)} crowd first {first}`)
				task.wait()
			end
			table.insert(out, `speed {speed} rtt {tostring(rtt)}: {Support.count(alone)}`)
		end
		return table.concat(out, "; ")
	end)

	-- Guard, walls ---------------------------------------------------------------------------------------------------
	local function frontal(sc, guard: boolean, weapon: string?)
		local v = spawn(sc, ORIGIN * CFrame.Angles(0, math.pi, 0), weapon)
		local a = spawn(sc, ORIGIN * CFrame.new(0, 0, 3.4), "Sword")
		if guard then
			expect.truthy(sc.arena:request(v, { kind = "GuardUp" }), "guard accepted")
			for _ = 1, 12 do step(sc) end
		end
		expect.truthy(attack(sc, a, "Slash", 0), "attack")
		finish(sc, { a })
		return v, a
	end
	-- One swing at an armed defender. guard: false = none, true = GuardUp without a line (the server picks and follows),
	-- or a line name. behind: the defender has its back to the attacker. off: degrees the attacker stands away from the
	-- front (or back) of the defender, facing it. Returns the defender's lost voxels.
	local function guarded(move: string, dist: number, behind: boolean, guard: boolean | string, feint: string?, off: number?, pitch: number?)
		local sc = scene()
		local v = spawn(sc, ORIGIN * CFrame.Angles(0, if behind then 0 else math.pi, 0), "Sword")
		local a = spawn(sc, ORIGIN * CFrame.Angles(0, math.rad(off or 0), 0) * CFrame.new(0, 0, dist), "Sword")
		step(sc)
		if guard then
			local ok, why = sc.arena:request(v, { kind = "GuardUp", move = if guard == true then nil else guard })
			expect.truthy(ok, `guard {tostring(guard)} accepted: {why}`)
		end
		for _ = 1, 12 do step(sc) end
		expect.truthy(attack(sc, a, move, pitch), "attack")
		local followed = true
		if feint then
			for _ = 1, 3 do step(sc) end
			followed = sc.arena:request(a, { kind = "Feint" })
			if followed then
				for _ = 1, 3 do step(sc) end
				followed = attack(sc, a, feint, 0)
			end
		end
		finish(sc, { a })
		local result = lost(sc, v)
		local clashes = sc.events.clash
		destroyScene(sc)
		return result, clashes, followed
	end
	-- Share of the voxels the same swing cuts without a guard that the guard saved.
	local function saved(open, held): number
		return 1 - (Support.count(open) - Support.count(Support.minus(open, held))) / Support.count(open)
	end
	local DISTANCES = { 2.5, 3.5, 4.5 }
	local function percent(x: number): string
		return `{math.floor(x * 100 + 0.5)}%`
	end
	-- Runs every combination before judging, so that a failure shows the whole picture.
	local function judge(move: string, behind: boolean, passes: (number) -> boolean)
		local out, failed, measured = {}, {}, 0
		for _, dist in DISTANCES do
			local open = guarded(move, dist, behind, false)
			if Support.count(open) == 0 then
				table.insert(out, `{dist}: swing cuts nothing`)
				continue
			end
			measured += 1
			local share = saved(open, (guarded(move, dist, behind, true)))
			local line = `{dist}: {percent(share)} of {Support.count(open)}`
			table.insert(out, line)
			if not passes(share) then table.insert(failed, line) end
			task.wait()
		end
		return table.concat(out, ", "), failed, measured
	end
	for _, move in { "Slash", "Backslash", "Chop" } do
		t.test(`guard: from the front, a one-key guard saves at least 80% against a {move} at pitch -0.5, 0 and 0.3`, function()
			local out, failed = {}, {}
			local total, through = 0, 0
			for _, pitch in { -0.5, 0, 0.3 } do
				local measured = 0
				for _, dist in DISTANCES do
					local open = guarded(move, dist, false, false, nil, nil, pitch)
					local count = Support.count(open)
					if count == 0 then
						table.insert(out, `pitch {pitch} {dist}: swing cuts nothing`)
						continue
					end
					measured += 1
					local share = saved(open, (guarded(move, dist, false, true, nil, nil, pitch)))
					local passed = math.floor((1 - share) * count + 0.5)
					total += count
					through += passed
					local line = `pitch {pitch} {dist}: {percent(share)} of {count}`
					table.insert(out, line)
					if not (share >= 0.8) then table.insert(failed, line) end
					task.wait()
				end
				expect.truthy(measured >= 2, `the unguarded swing cuts at pitch {pitch} ({table.concat(out, ", ")})`)
			end
			local report = `let through {through} of {total}; {table.concat(out, ", ")}`
			expect.equal(#failed, 0, `below 80%: {table.concat(failed, "; ")} ({report}) failures`)
			return report
		end)
		t.test(`guard: from behind, it saves less than 10% against a {move}`, function()
			local report, failed, measured = judge(move, true, function(share) return share < 0.1 end)
			expect.truthy(measured >= 2, `the unguarded swing cuts ({report})`)
			expect.equal(#failed, 0, `protects the back ({report}) failures`)
			return report
		end)
		-- "clearly worse": at least 30 percentage points less than the line that meets the swing
		t.test(`guard: a wrongly named line is clearly worse than the right one against a {move}`, function()
			local sword = Weapons.all.Sword.guard
			local right = sword.blocks[move]
			local out, failed = {}, {}
			for _, dist in DISTANCES do
				local open = guarded(move, dist, false, false)
				if Support.count(open) == 0 then continue end
				local good = saved(open, (guarded(move, dist, false, right)))
				for line in sword.lines do
					if line == right then continue end
					local bad = saved(open, (guarded(move, dist, false, line)))
					local text = `{dist}: {right} {percent(good)}, {line} {percent(bad)}`
					table.insert(out, text)
					if not (bad <= good - 0.3) then table.insert(failed, text) end
					task.wait()
				end
			end
			expect.truthy(#out > 0, "something was measured")
			expect.equal(#failed, 0, `not clearly worse: {table.concat(failed, "; ")} failures`)
			return table.concat(out, "; ")
		end)
	end
	t.test("guard: it blocks an attacker 80 degrees off the defender's facing and not one 100 degrees off", function()
		local out, failed, blocked = {}, {}, 0
		for _, off in { 80, -80, 100, -100 } do
			for _, move in { "Slash", "Backslash", "Chop" } do
				for _, dist in DISTANCES do
					local open = guarded(move, dist, false, false, nil, off)
					if Support.count(open) == 0 then
						table.insert(out, `{off} {move} {dist}: cuts nothing`)
						continue
					end
					local held, clashes = guarded(move, dist, false, true, nil, off)
					local share = saved(open, held)
					local line = `{off} {move} {dist}: saved {percent(share)} of {Support.count(open)}, clashes {clashes}`
					table.insert(out, line)
					-- A raised arm is body in another place, so the cut differs a little even where nothing is blocked.
					if math.abs(off) > 90 then
						if clashes ~= 0 or share >= 0.5 then table.insert(failed, line) end
					elseif clashes > 0 then
						blocked += 1
					end
					task.wait()
				end
			end
		end
		expect.equal(#failed, 0, `braced from behind the side: {table.concat(failed, "; ")} failures`)
		expect.truthy(blocked > 0, `nothing is blocked at 80 degrees ({table.concat(out, "; ")})`)
		return table.concat(out, "; ")
	end)
	-- Report only: whether a feint should beat a held guard is a design choice.
	t.test("guard: report - a Slash feinted into a Chop against a held guard", function()
		local out = {}
		for _, dist in DISTANCES do
			local open = guarded("Chop", dist, false, false)
			local held, clashes, followed = guarded("Slash", dist, false, true, "Chop")
			if not followed then
				table.insert(out, `{dist}: feint or follow-up refused`)
			elseif Support.count(open) == 0 then
				table.insert(out, `{dist}: a Chop cuts nothing`)
			else
				table.insert(out, `{dist}: saved {percent(saved(open, held))} of {Support.count(open)}, clashes {clashes}`)
			end
			task.wait()
		end
		return table.concat(out, ", ")
	end)

	local function wall(sc, z: number)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size = "Wall", true, Vector3.new(12, 10, 0.05)
		p.CFrame = ORIGIN * CFrame.new(0, 5, z)
		p.Parent = sc.folder.Parent
		return p
	end
	-- Carried weapons ----------------------------------------------------------------------------------------------
	local function cutBone(sc, f, bone: string)
		local s = f.character.structure
		local cells = {}
		for _, idx in s.grid:occupied() do
			if buffer.readu8(s.grid.bone, idx) == f.character.rig.index[bone] then table.insert(cells, { s.grid:coords(idx) }) end
		end
		Support.cutCells(sc.arena.world, s, cells)
	end

	t.test("loadout: weapons are drawn by place, take their time, and a lost arm takes the one it held along", function()
		local sc = scene()
		local f = sc.arena:spawn({ kitName = "Player", frame = ORIGIN, weapon = "Longsword", loadout = { "Longsword", "Katana", "Hammer" } })
		local function draw(place) return sc.arena:request(f, { kind = "Equip", place = place }) end
		local function wait(seconds) for _ = 1, math.ceil(seconds / DT) do step(sc) end end
		local function why(...) return select(2, ...) end
		step(sc)
		expect.equal(why(draw(4)), "nothing there"); expect.equal(why(draw(nil)), "nothing there")
		expect.equal(why(draw(1)), "already in hand")
		expect.truthy(draw(3), "the hammer")
		expect.equal(f.character.now.weapon, "Hammer")
		expect.equal(f.character.now.action.move, "Draw")
		expect.equal(why(draw(2)), "busy", "one at a time")
		wait(0.6)
		expect.equal(f.character.now.action, nil, "drawn")
		expect.truthy(attack(sc, f, "Swing"), "and used")
		expect.equal(why(draw(2)), "busy", "not in the middle of a swing")
		wait(1.7)

		-- The left arm goes: the hammer needs both.
		cutBone(sc, f, "LeftUpperArm")
		step(sc)
		expect.truthy(f.status.alive); expect.equal(f.character.now.weapon, nil, "it fell")
		expect.equal(#sc.arena.world.drops, 1)
		expect.equal(f.loadout[3], nil, "and is no longer carried")
		wait(1)
		expect.equal(why(draw(3)), "nothing there")
		expect.equal(why(sc.arena:request(f, { kind = "Pickup" })), "nothing in reach", "one arm cannot take it up")
		expect.truthy(draw(2), "the katana works with one")
		wait(0.5)
		expect.truthy(attack(sc, f, "Kesa"))
		wait(1)

		-- The sword arm goes as well: only kicks are left.
		cutBone(sc, f, "RightUpperArm")
		step(sc)
		expect.truthy(f.status.alive, "alive without arms")
		expect.equal(f.loadout[2], nil); expect.equal(f.loadout[1], "Longsword")
		wait(1)
		expect.equal(why(draw(1)), "no arm left")
		expect.truthy(attack(sc, f, "Kick"), "still kicks")
		destroyScene(sc)
	end)

	t.test("reaction: another cut does not interrupt the reaction to a lost arm", function()
		local sc = scene()
		local f = sc.arena:spawn({ kitName = "Player", frame = ORIGIN, weapon = "Longsword" })
		step(sc)
		cutBone(sc, f, "LeftUpperArm")
		step(sc)
		local action = f.character.now.action
		expect.equal(action.move, "LimbLost"); expect.equal(action.limb, "LeftArm")
		local s = f.character.structure
		local before = s.grid.revision
		Support.cutCells(sc.arena.world, s, { { s.grid:coords(s.grid:occupied()[1]) } })
		expect.truthy(f.status.alive and s.grid.revision > before, "a scratch")
		f.character:refresh()
		expect.equal(f.character.now.action, action)
		destroyScene(sc)
	end)

	t.test("loadout: a weapon taken from the ground is carried from then on", function()
		local sc = scene()
		local f = sc.arena:spawn({ kitName = "Player", frame = ORIGIN, loadout = {} })
		step(sc)
		local model = require(Core.WeaponModel).build("Katana")
		model.PrimaryPart.CFrame = ORIGIN * CFrame.new(1, 0, 0)
		sc.arena.world:drop(model, "Katana")
		expect.truthy(sc.arena:request(f, { kind = "Pickup" }))
		expect.equal(f.character.now.weapon, "Katana"); expect.equal(f.loadout[1], "Katana")
		expect.equal(#sc.arena.world.drops, 0)
		destroyScene(sc)
	end)

	t.test("studio: a thin wall between stops the blade, a wall behind changes nothing", function()
		local results = {}
		for i, z in { false, 1.6, -3 } do
			local sc = scene()
			local p = if z then wall(sc, z) else nil
			local ok, r = pcall(function()
				local v = frontal(sc, false)
				return lost(sc, v)
			end)
			if p then p:Destroy() end
			destroyScene(sc)
			if not ok then error(r, 0) end
			results[i] = r
		end
		expect.truthy(Support.count(results[1]) > 0, "control")
		expect.equal(Support.count(results[2]), 0, "through the wall")
		Support.sameIds(results[3], results[1], "wall behind the target")
	end)

	-- Server validation ------------------------------------------------------------------------------------------------
	with("validation: bad and illegitimate requests are refused without error or effect", function(sc)
		local v = spawn(sc, ORIGIN * CFrame.Angles(0, math.pi, 0))
		local a = spawn(sc, ORIGIN * CFrame.new(0, 0, 3.4), "Sword")
		local function refused(f, intent, what)
			local ok, accepted = pcall(sc.arena.request, sc.arena, f, intent)
			expect.truthy(ok, `{what}: request raised {accepted}`)
			expect.equal(accepted, false, what)
		end
		refused(v, { kind = "Attack", move = "Slash" }, "unarmed sword attack")
		refused(v, { kind = "GuardUp" }, "unarmed guard")
		refused(a, { kind = "Attack", move = "Explode" }, "unknown move")
		refused(a, { kind = "Attack", move = 7 }, "move of the wrong type")
		refused(a, { kind = "Attack" }, "no move")
		refused(a, { kind = "Delete" }, "unknown kind")
		refused(a, {}, "empty intent")
		refused(a, nil, "nil intent")
		refused(a, "Attack", "string intent")
		refused(a, { kind = "Feint" }, "feint with nothing to feint")
		expect.equal(a.character.now.action, nil, "nothing started")
		-- hostile numbers must never poison the pose; extra fields are ignored
		for _, pitch in { 0 / 0, math.huge, -math.huge, 1e9, "up" } do
			local ok, err = pcall(sc.arena.request, sc.arena, a, { kind = "Attack", move = "Slash", pitch = pitch, target = v.id, voxels = { 1, 2 } })
			expect.truthy(ok, `pitch {tostring(pitch)} raised {err}`)
			finish(sc, { a })
			for _ = 1, 30 do step(sc) end
			local p = World.cellPosition(a.character.structure, a.character.structure.grid:occupied()[1])
			expect.truthy(p == p and p.Magnitude < 1e5, `pose stays finite after pitch {tostring(pitch)}`)
		end
		for _, rtt in { 0 / 0, -5, 1e9, math.huge } do
			local before = Support.count(live(sc, v))
			local ok, err = pcall(sc.arena.request, sc.arena, a, { kind = "Attack", move = "Slash" }, rtt)
			expect.truthy(ok, `rtt {tostring(rtt)} raised {err}`)
			step(sc, 1 / 240)
			expect.equal(Support.count(live(sc, v)), before, `rtt {tostring(rtt)} must not skip the windup`)
			finish(sc, { a })
			for _ = 1, 30 do step(sc) end
		end
		Support.check(sc.arena.world, sc.spawned)
	end)
	with("validation: one attack at a time, and attack ids never repeat", function(sc)
		local a = spawn(sc, ORIGIN, "Sword")
		local ids = {}
		for i = 1, 8 do
			expect.truthy(attack(sc, a, "Slash"), `attack {i}`)
			step(sc)
			local id = a.character.now.action.id
			expect.truthy(not ids[id], `attack id {id} repeated`); ids[id] = true
			local accepted = 0
			for _ = 1, 20 do
				if attack(sc, a, "Slash") then accepted += 1 end
			end
			expect.truthy(accepted <= 1, `spam queued at most one follow-up ({accepted})`)
			finish(sc, { a })
			for _ = 1, 45 do step(sc) end
			expect.truthy(not busy(a), "no unbounded queue")
		end
	end)

	-- Cleanup and budgets ------------------------------------------------------------------------------------------------
	local function noLeaks(sc)
		local world = sc.arena.world
		expect.equal(#world.structures, 0, "structures")
		expect.equal(next(world.contacts), nil, "contacts")
		expect.equal(#world.drops, 0, "drops")
		expect.equal(#sc.arena.fighters, 0, "fighters")
		for _, root in { sc.folder, sc.hidden } do
			for _, d in root:GetDescendants() do
				expect.truthy(d.Name == "LooseCubes" and #d:GetChildren() == 0, `left behind: {d.Name}`)
			end
		end
	end
	with("cleanup: clear() after disarms, fragments and a swing in flight leaves nothing", function(sc)
		local cuts = find("right arm", rightGone, "Sword")
		replay(sc, "Sword", cuts)
		local a = spawn(sc, ORIGIN * CFrame.new(20, 0, 0), "Sword")
		attack(sc, a, "Slash")
		for _ = 1, 9 do step(sc) end
		expect.truthy(#sc.arena.world.drops > 0, "a weapon lies in the world")
		sc.arena:clear()
		noLeaks(sc)
	end)
	with("cleanup: removing an attacker mid swing discards the swing and everything it held", function(sc)
		local function setup()
			local v = spawn(sc, ORIGIN * CFrame.Angles(0, math.pi, 0))
			local a = spawn(sc, ORIGIN * CFrame.new(0, 0, 3.4), "Sword")
			attack(sc, a, "Slash")
			for _ = 1, 200 do
				step(sc)
				if next(sc.arena.world.contacts) then break end
			end
			expect.truthy(next(sc.arena.world.contacts), "the blade has touched the target")
			return v, a
		end
		local v, a = setup()
		remove(sc, a)
		expect.equal(next(sc.arena.world.contacts), nil, "contacts")
		for _ = 1, 40 do step(sc) end
		expect.equal(Support.count(lost(sc, v)), 0, "the removed attacker's swing applies nothing")
		expect.equal(#sc.arena.fighters, 1); expect.equal(#sc.arena.world.structures, 1); expect.equal(#sc.arena.world.drops, 0)
		Support.check(sc.arena.world, sc.spawned)
		remove(sc, v)
		noLeaks(sc)
	end)
	with("budget: fragments stay bounded, a new piece is never culled, every voxel is accounted for", function(sc)
		local cuts = find("head", function(s) return s.cause == "HeadLost" end)
		local most, made, row = 0, 0, 0
		while made < Config.MaxFragments + 8 do
			row += 1
			expect.truthy(row < 80, `enough pieces are being produced ({made})`)
			local at = ORIGIN * CFrame.new((row % 8) * 14, 0, (row // 8) * 14)
			local v = spawn(sc, at * CFrame.Angles(0, cuts[1].yaw, 0))
			local a = spawn(sc, attackerFrame(at, cuts[1]), "Sword")
			attack(sc, a, cuts[1].move, cuts[1].pitch)
			finish(sc, { a }, nil, function(reports)
				local new = 0
				for _, r in reports do new += r.detached end
				made += new
				local world = sc.arena.world
				local fragments = 0
				for _, s in world.structures do if s.isFragment then fragments += 1 end end
				most = math.max(most, fragments)
				local cut = false
				for _, r in reports do cut = cut or r.destroyed > 0 end
				if cut then expect.truthy(fragments <= Config.MaxFragments + new + #reports, `{fragments} fragments`) end
				for i = 0, new - 1 do
					expect.truthy(world.structures[#world.structures - i].isFragment, "this batch's pieces are all present")
				end
				if #reports > 0 then Support.check(world, sc.spawned) end
			end)
			remove(sc, a)
			remove(sc, v)
			task.wait()
		end
		expect.truthy(sc.arena.world.culled > 0 and sc.arena.world.culledVoxels > 0, "the budget was really exercised")
		return `{made} pieces, {sc.arena.world.culled} culled, {sc.arena.world.culledVoxels} voxels culled`
	end)

	-- Random fights -----------------------------------------------------------------------------------------------------
	for batch = 1, 5 do
		with(`random: attacks {(batch - 1) * 100 + 1} to {batch * 100} keep every invariant`, function(sc)
			local rng = Random.new(100 + batch)
			local look, verify, recorded = recorder(sc)
			local fighters = {}
			local function place(i)
				local yaw = (i - 1) * math.pi / 2 + rng:NextNumber(-0.3, 0.3)
				fighters[i] = spawn(sc, ORIGIN * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, rng:NextNumber(1.6, 2.4)), "Sword")
			end
			for i = 1, 4 do place(i) end
			local attacks, cuts, deaths, frame = 0, 0, 0, 0
			while attacks < 100 do
				frame += 1
				expect.truthy(frame < 6000, `attacks keep being accepted ({attacks})`)
				for i, f in fighters do
					local st = f.status
					if not st.alive or (st.arms == 0 and not busy(f)) then
						deaths += 1
						remove(sc, f); place(i)
					elseif not busy(f) and attacks < 100 and rng:NextNumber() < 0.2 then
						local move = if f.character.now.weapon then ({ "Slash", "Backslash", "Chop" })[rng:NextInteger(1, 3)] else "Kick"
						f.character.turn = rng:NextNumber(-2, 2)
						f.character.speed = rng:NextNumber(-1, 1)
						if attack(sc, f, move, rng:NextNumber(-0.9, 0.5)) then attacks += 1 end
					end
				end
				local reports = step(sc, rng:NextNumber(1 / 40, 1 / 20))
				look()
				cuts += #reports
				if #reports > 0 then
					Support.check(sc.arena.world, sc.spawned)
					verify()
					for _, f in fighters do consistent(sc, f) end
				end
				if frame % 16 == 0 then task.wait() end
			end
			finish(sc, fighters)
			Support.check(sc.arena.world, sc.spawned)
			verify(true)
			expect.truthy(cuts >= 15, `the fight really cut things ({cuts} reports)`)
			return `{attacks} attacks, {cuts} cut reports, {recorded()} contacts, {deaths} replaced, {sc.arena.world.culled} culled`
		end)
	end
end
