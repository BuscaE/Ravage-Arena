--!native
-- Blows go past friends and past whoever is safe, and into everybody else as before; and whoever struck, shoved or parried
-- a body answers for what happens to it a moment later.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Weapons = require(Core.Weapons)
	local Locomotion = require(Core.Locomotion)
	local CombatState = require(Core.CombatState)
	local Arena = require(Lab.Arena)
	local expect = t.expect

	local DT = 1 / 60
	local TEAM = "Players"
	-- Who the other one is to somebody of the TEAM, and whether blows find them.
	local OTHERS = {
		{ name = "a friend", side = TEAM, found = false }, { name = "somebody safe", safe = true, found = false },
		{ name = "another side", side = "Others", found = true }, { name = "nobody's friend", found = true },
	}

	-- places: { x, z, weapon?, who (of OTHERS)? }; the first fighter stands at the origin, looks along -Z and is on `side`.
	local function stage(weapon, side, places)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, f = {}, told = {}, lost = {}, shoved = {}, died = {} }
		s.f[1] = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = weapon, side = side })
		for _, p in places do
			local who = p[4] or {}
			table.insert(s.f, arena:spawn({
				kitName = "Player", frame = CFrame.lookAt(Vector3.new(p[1], 0, p[2]), Vector3.zero), weapon = p[3], side = who.side, safe = who.safe,
			}))
		end
		arena.listener = {
			impact = function(e) table.insert(s.told, e) end,
			damaged = function(f, cells) s.lost[f] = (s.lost[f] or 0) + #cells end,
			shove = function(f) s.shoved[f] = true end,
			died = function(f, _, by)
				expect.truthy(s.lost[f], "the blow is told before the death")
				s.died[f] = by or "nobody"
			end,
		}
		function s.run(seconds, each)
			for _ = 1, math.round(seconds / DT) do
				arena:step(DT)
				if each then each() end
			end
		end
		function s.ask(i, kind, move)
			assert(arena:request(s.f[i], { kind = kind, move = move, pitch = 0 }))
		end
		function s.count(kind, on)
			local n = 0
			for _, e in s.told do if e.kind == kind and (on == nil or e.on == on.id) then n += 1 end end
			return n
		end
		-- whether anything at all has happened to a fighter
		function s.felt(f)
			for _, e in s.told do if e.on == f.id then return true end end
			return s.lost[f] ~= nil or s.shoved[f] ~= nil or f.wronged ~= nil or not f.status.alive
		end
		function s.done() arena:clear(); folder:Destroy() end
		s.run(0.1)
		return s
	end
	-- Runs until the time is up; whether the fighter was ever thrown off balance.
	local function shaken(s, f, seconds)
		local was = false
		s.run(seconds, function()
			local a = f.character.now.action
			was = was or (a ~= nil and a.kind == "Stagger")
		end)
		return was
	end

	t.test("sides: every weapon goes past a friend and past whoever is safe, and into anybody else", function()
		for _, case in { { "Longsword", "Slash", -3 }, { "Katana", nil, -3 }, { "Hammer", "Smash", -4 }, { "Longsword", "Kick", -2.4 }, { "Spear", "Thrust", -4.5 }, { "Cleaver", "Reap", -4 } } do
			local weapon, move, z = case[1], case[2] or Weapons.get(case[1]).slots.Primary, case[3]
			for _, who in OTHERS do
				local s = stage(weapon, TEAM, { { 0, z, nil, who } })
				s.ask(1, "Attack", move)
				local fell = shaken(s, s.f[2], 1.6)
				expect.equal(s.felt(s.f[2]), who.found, `{weapon} {move} against {who.name}`)
				if not who.found then expect.truthy(not fell, `{weapon} {move} shook {who.name}`) end
				s.done()
			end
		end
	end)

	t.test("sides: a hammer goes past a friend and strikes the one behind as if nobody stood between", function()
		local alone = stage("Hammer", TEAM, { { 0, -4.6 } })
		alone.ask(1, "Attack", "Smash"); alone.run(1.6)
		local s = stage("Hammer", TEAM, { { 0, -4.6 }, { 0, -2.4, nil, OTHERS[1] } })
		s.ask(1, "Attack", "Smash"); s.run(1.6)
		expect.truthy((s.lost[s.f[2]] or 0) > 0, "the enemy"); expect.equal(s.lost[s.f[2]], alone.lost[alone.f[2]])
		expect.truthy(not s.felt(s.f[3]), "the friend")
		alone.done(); s.done()
	end)

	t.test("sides: a guard neither meets a blow that goes past its owner nor turns to it", function()
		for _, who in OTHERS do
			for kind, wait in { Blocked = 0.6, Parried = 0.18 } do
				local s = stage("Longsword", TEAM, { { 0, -3, "Longsword", who } })
				if kind == "Blocked" then s.ask(2, "GuardUp", "Left"); s.run(wait); s.ask(1, "Attack", "Slash")
				else s.ask(1, "Attack", "Slash"); s.run(wait); s.ask(2, "GuardUp", "Left") end
				local thrown = shaken(s, s.f[1], 1)
				expect.equal(s.count(kind), if who.found then 1 else 0, `{kind} by {who.name}`)
				if kind == "Parried" then expect.equal(thrown, who.found, `parried by {who.name}: the striker is thrown back`) end
				s.done()
			end
			-- a guard that the arena aims: it goes to the side a blow comes from
			local s = stage("Longsword", TEAM, { { 0, -6, "Longsword", who } })
			assert(s.arena:request(s.f[2], { kind = "GuardUp" })); s.run(0.3)
			local before, turned = s.f[2].character.now.action.move, false
			for _, move in { "Slash", "Backslash", "Chop" } do
				s.ask(1, "Attack", move)
				s.run(1.4, function()
					local a = s.f[2].character.now.action
					turned = turned or (a ~= nil and a.move ~= before)
				end)
			end
			expect.equal(turned, who.found, `the guard of {who.name} follows`)
			s.done()
		end
	end)

	t.test("sides: friends' blades pass each other; whoever is safe still meets a blade with a blow", function()
		for _, who in OTHERS do
			local s = stage("Longsword", TEAM, { { 0, -4.2, "Longsword", who } })
			s.ask(1, "Attack", "Slash"); s.run(0.05); s.ask(2, "Attack", "Backslash"); s.run(1.2)
			expect.equal(s.count("Clash") > 0, who.side ~= TEAM, `clash with {who.name}`)
			s.done()
		end
		-- safe, not harmless
		local s = stage("Longsword", TEAM, { { 0, -3, "Longsword", OTHERS[2] } })
		s.ask(2, "Attack", "Slash"); s.run(1.2)
		expect.truthy((s.lost[s.f[1]] or 0) > 0)
		s.done()
	end)

	t.test("sides: no ultimate and no quake finds a friend or somebody safe", function()
		for _, who in OTHERS do
			-- the wave
			local s = stage("Longsword", TEAM, { { 0, -7, nil, who }, { 0, -11 } })
			s.f[1].vitals.meters.Longsword = 1
			s.ask(1, "Attack", "AirSlash"); s.run(1.6)
			expect.equal(s.felt(s.f[2]), who.found, `wave, {who.name}`); expect.truthy(s.felt(s.f[3]), "the enemy behind")
			s.done()
			-- the dash
			s = stage("Katana", TEAM, { { 0, -3.5, nil, who } })
			local f, far = s.f[1], 0
			f.character.drive = function(dt)
				local now = f.character.now
				far = math.max(far, (Locomotion.carried(now.action, now.actionT + dt)))
				return CFrame.new(0, 0, -far), 0
			end
			f.vitals.meters.Katana = 1
			s.ask(1, "Attack", "FlashDash"); s.run(1.5)
			expect.equal(s.felt(s.f[2]), who.found, `dash, {who.name}`)
			s.done()
			-- the giant hammer, and the ground it shakes
			s = stage("Hammer", TEAM, { { 0, -8, nil, who }, { 5, -4, nil, who } })
			s.f[1].vitals.meters.Hammer = 1
			s.ask(1, "Attack", "Titan")
			local fell = shaken(s, s.f[3], 1.6)
			s.ask(1, "Attack", "Smash"); s.run(1.8)
			expect.truthy(s.count("Quake") > 0, "the ground shook")
			expect.equal(s.felt(s.f[2]), who.found, `giant, {who.name}`)
			expect.equal(fell or s.felt(s.f[3]), who.found, `quake, {who.name}`)
			s.done()
		end
	end)

	t.test("sides: they can change between two steps", function()
		local s = stage("Longsword", TEAM, { { 0, -3, nil, OTHERS[1] } })
		local a, b = s.f[1], s.f[2]
		s.ask(1, "Attack", "Slash"); s.run(1)
		expect.truthy(not s.felt(b)); expect.truthy(CombatState.spares(a, b) and CombatState.spares(b, a)); expect.truthy(not CombatState.spares(a, a))
		a.side, b.side, b.safe = nil, nil, true -- Free For All, and just back
		expect.truthy(CombatState.spares(a, b) and not CombatState.spares(b, a), "safe is one way")
		s.ask(1, "Attack", "Slash"); s.run(1)
		expect.truthy(not s.felt(b))
		b.safe = nil
		expect.truthy(not CombatState.spares(a, b), "two without a side are no friends")
		s.ask(1, "Attack", "Slash"); s.run(1)
		expect.truthy((s.lost[b] or 0) > 0, "now it cuts")
		s.done()
	end)

	t.test("culprit: whoever struck, parried or shook a body answers for it for three seconds", function()
		local s = stage("Longsword", nil, { { 0, -2.4 } })
		expect.equal(s.arena:culprit(s.f[2]), nil, "nobody yet")
		s.ask(1, "Attack", "Kick"); s.run(1)
		expect.equal(s.arena:culprit(s.f[2]), s.f[1], "a kick"); expect.equal(s.arena:culprit(s.f[1]), nil)
		s.run(3.1)
		expect.equal(s.arena:culprit(s.f[2]), nil, "forgotten")
		s.done()

		s = stage("Longsword", nil, { { 0, -3, "Longsword" } })
		s.ask(1, "Attack", "Slash"); s.run(0.18); s.ask(2, "GuardUp", "Left"); s.run(0.6)
		expect.equal(s.count("Parried"), 1); expect.equal(s.arena:culprit(s.f[1]), s.f[2], "the one who parried")
		s.arena:remove(s.f[2])
		expect.equal(s.arena:culprit(s.f[1]), nil, "who has left answers for nothing")
		s.done()

		-- the ground shakes: nobody has touched the one who falls
		s = stage("Hammer", nil, { { 5, -4 } })
		s.f[1].vitals.meters.Hammer = 1
		s.ask(1, "Attack", "Titan"); s.run(1.6)
		expect.equal(s.lost[s.f[2]], nil); expect.equal(s.arena:culprit(s.f[2]), s.f[1], "a quake")
		s.done()
	end)

	t.test("culprit: a blow counts even if a danger harms the same body in the same step", function()
		local s = stage("Longsword", nil, { { 0, -2.4 } })
		local pebble = { id = "Pebble", kind = "Cut", damage = 130, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0, maxCells = 1 }
		s.ask(1, "Attack", "Kick")
		local both = 0
		for _ = 1, 50 do -- one that lasts a step, in every step, through the chest
			s.arena:strike({ what = "Pebble", profile = pebble, time = DT, boxes = { { size = Vector3.one * 0.4, offset = CFrame.identity } }, at = function(t)
				return CFrame.new(-1.5 + 180 * t, 3.4, -2.4)
			end })
			for _, r in s.arena:step(DT) do both += if #r.attacks > 1 then 1 else 0 end
		end
		expect.truthy(both > 0, "both in one step"); expect.equal(s.arena:culprit(s.f[2]), s.f[1])
		s.done()
	end)

	t.test("culprit: a death is told after the blow, and with whose it is", function()
		local s = stage("Cleaver", nil, { { 0, -4 } })
		s.ask(1, "Attack", "Reap"); s.run(1.5)
		expect.truthy(not s.f[2].status.alive, "dead"); expect.equal(s.died[s.f[2]], s.f[1])
		s.done()
	end)
end
