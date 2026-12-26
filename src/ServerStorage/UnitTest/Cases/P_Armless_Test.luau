--!native
-- Without an arm that could hold a weapon the kick is all there is, and it is meant: who gets it, what it takes, what it does.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local Arena = require(Lab.Arena)
	local Probe = require(Lab.Net.Probe)
	local expect = t.expect

	local DT = 1 / 60
	local KICK = Weapons.get("Kick")

	local function body(gone, weapon, hand)
		local limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }
		for _, name in gone do limbs[name] = false end
		return { alive = true, limbs = limbs, weapon = weapon, hand = hand }
	end
	local function kick(caps, move)
		local m = CombatState.new()
		local ok, why = CombatState.request(m, { kind = "Attack", move = move or "Kick", pitch = 0 }, 0, caps)
		return if ok then m.action else nil, why
	end

	t.test("armless: only a body without an arm that could hold something kicks in earnest", function()
		for name, caps in {
			["with a sword"] = body({}, "Longsword", "RightArm"), ["weapon dropped"] = body({}),
			["weapon dropped, right arm gone"] = body({ "RightArm" }), ["left arm gone"] = body({ "LeftArm" }),
			["weapon dropped, one leg"] = body({ "LeftLeg" }),
		} do
			local a = kick(caps)
			expect.truthy(a, name); expect.equal(a.move, "Kick", name)
			expect.near(a.startup, 0.3, 1e-9, name); expect.near(a.duration, 0.82, 1e-9, name)
			local forced = kick(caps, "Drive")
			expect.equal(forced, nil, `{name}: nobody can ask for it`)
		end
		for _, legs in { {}, { "RightLeg" }, { "LeftLeg" } } do
			local gone = { "RightArm", "LeftArm", table.unpack(legs) }
			local a = kick(body(gone))
			expect.truthy(a); expect.equal(a.weapon, "Kick"); expect.equal(a.move, "Drive")
			expect.truthy(a.startup > 0.3, "it is shown longer")
			if legs[1] then expect.truthy(a.limb ~= legs[1], "with the leg that is left") end
		end
		expect.equal(kick(body({ "RightArm", "LeftArm", "RightLeg", "LeftLeg" })), nil)
		local boot, drive = KICK.moves.Kick.profile, KICK.moves.Drive.profile
		expect.equal(boot.maxCells, 6); expect.equal(boot.shove, 12); expect.near(boot.stagger, 0.4, 1e-9); expect.truthy(not boot.fells)
		expect.truthy(drive.maxCells > boot.maxCells and drive.shove > boot.shove and drive.unblockable)
	end)

	-- Somebody at the origin who stays there, and a kicker in front of them; armless: whether the kicker has lost both arms.
	local function stage(weapon, armless)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local s = { arena = arena, x = 0 }
		s.him = arena:spawn({ kitName = "Player", weapon = weapon, loadout = if weapon then { weapon } else {}, frame = CFrame.identity })
		s.me = arena:spawn({ kitName = "Player", loadout = {}, frame = CFrame.lookAt(Vector3.new(0, 0, -2.5), Vector3.zero) })
		s.him.character.drive = function() return CFrame.identity, 0 end
		s.me.character.drive = function() return CFrame.lookAt(Vector3.new(s.x, 0, -2.5), Vector3.new(s.x, 0, 0)), 0 end
		function s.run(seconds, each)
			for _ = 1, math.round(seconds / DT) do
				arena:step(DT)
				if each then each() end
			end
		end
		function s.disarm(f)
			Probe.cut(arena, f.id, "RightUpperArm")
			Probe.cut(arena, f.id, "LeftUpperArm")
		end
		function s.cells() return #s.him.character.structure.grid:occupied() end
		function s.kick(pitch)
			local ok, why = arena:request(s.me, { kind = "Attack", move = "Kick", pitch = pitch or 0 })
			assert(ok, why)
			return s.me.machine.action.move
		end
		function s.done() arena:clear(); folder:Destroy() end
		s.run(0.1)
		if armless then s.disarm(s.me) end
		s.run(1) -- the loss of a limb is a shock
		return s
	end

	-- In fights between two without arms the loser has taken 8 or 9 (5 to 14) in 19 s: they turn, and not every foot lands in the
	-- same place. Somebody who only stands there lasts a little longer; with the ordinary kick, for ever.
	t.test("armless: a body that stands still is gone after 7 to 15 clean kicks", function()
		local counts = {}
		for round, pitch in { -0.3, 0 } do
			local rng, s = Random.new(round), stage(nil, true)
			s.disarm(s.him); s.run(1)
			local n = 0
			while s.him.status.alive and n < 20 do
				s.x = rng:NextNumber(-0.35, 0.35)
				local before = s.cells()
				expect.equal(s.kick(pitch), "Drive")
				s.run(1.5) -- until both stand again
				n += 1
				expect.truthy(s.cells() < before, `round {round}, kick {n} took nothing`)
			end
			expect.truthy(not s.him.status.alive, `round {round}: still alive after {n}`)
			expect.truthy(n >= 7 and n <= 15, `round {round}: {n} clean kicks`)
			table.insert(counts, n)
			s.done()
		end
		return `{table.concat(counts, ", ")} clean kicks`
	end)

	t.test("armless: it throws somebody behind a guard off their feet; the ordinary kick only opens the guard", function()
		for _, armless in { true, false } do
			local s = stage("Longsword", armless)
			assert(s.arena:request(s.him, { kind = "GuardUp" })); s.run(0.4)
			local broken, met = 0, nil -- broken by the foot; what hung on that and falls off is not told here
			s.arena.listener.damaged = function(f, cells) if f == s.him then broken += #cells end end
			expect.equal(s.kick(0), if armless then "Drive" else "Kick")
			s.run(0.9, function()
				local a = s.him.machine.action
				if a and a.kind == "Stagger" and not met then met = a.move or "Hit" end
			end)
			expect.truthy(met, "the guard held")
			expect.equal(met == "Knockdown", armless, `{met}`)
			if armless then expect.truthy(broken > 6, `{broken} cells`) else expect.equal(broken, 6) end
			s.done()
		end
	end)

	t.test("armless: the client shows at once the kick that the server will choose", function()
		local Net = game:GetService("ReplicatedStorage").VoxelNet
		local ClientWorld = require(Net.ClientWorld)
		local Protocol = require(Net.Protocol)
		local Kit = require(Core.Kit)
		expect.truthy(table.find(Protocol.MOVES, "Drive"), "it has a number on the wire")
		local function own(missing, weapon)
			local folder = Instance.new("Folder")
			local world = ClientWorld.new({ parent = folder, pose = require(Core.Pose), kit = Kit.get, weapons = Weapons, baseVoxelSize = 0.3, durability = 100 })
			local grid = Kit.get("Player").build(1, 0.3, 100)
			world:receive({ type = "welcome", version = Protocol.VERSION, yourId = 1 })
			world:receive({ type = "spawn", id = 1, rev = 0, kit = "Player", resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
				supports = {}, missing = {}, alive = true, weapon = weapon, hand = if weapon then "RightArm" else nil, time = 10, startTime = 10,
				motion = { id = 1, pos = Vector3.zero, yaw = 0, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } })
			local f = world.fighters[1]
			f.state.missing = missing
			return world, f
		end
		for _, case in {
			{ {}, "Longsword", "Kick" }, { {}, nil, "Kick" }, { { RightArm = true }, nil, "Kick" }, { { RightArm = true, LeftArm = true }, nil, "Drive" },
		} :: { any } do
			local world, f = own(case[1], case[2])
			expect.truthy(world:predict("Kick", 0, 10, 1), case[3])
			local a = f.state.action
			expect.equal(a.weapon, "Kick"); expect.equal(a.move, case[3]); expect.equal(a.limb, "RightLeg")
			local limbs = {}
			for name in f.kit.limbs do limbs[name] = not case[1][name] end
			local served = kick({ alive = true, limbs = limbs, weapon = case[2], hand = f.state.hand, natural = f.kit.natural })
			for _, field in { "weapon", "move", "limb", "startup", "duration" } do
				expect.equal(a[field], served[field], `{case[3]}: {field} as the server has it`)
			end
			world:receive({ type = "action", id = 1, time = 10.1, startTime = 10.05, action = served })
			expect.equal(f.startTime, 10, "confirmation keeps the start on screen")
		end
		local world = own({ RightArm = true, LeftArm = true, LeftLeg = true }, nil)
		expect.truthy(not world:predict("Kick", 0, 10, 1), "a leap waits for the server")
		world = own({ RightArm = true, LeftArm = true }, nil)
		expect.truthy(not world:predict("Slash", 0, 10, 1), "and there is no sword")
	end)
end
