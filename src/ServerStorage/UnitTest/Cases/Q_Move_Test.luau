--!nocheck
-- The player's own Mover and the opponents' Legs against walls and bodies, outside Studio only: the walls are boxes a test
-- puts up (t.here.walls), and the capsule goes exactly where Mover sends it. What the engine's physics makes of the same
-- velocities, and slopes and steps, is for Studio.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local Players = game:GetService("Players")
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
	local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
	local Legs = require(ServerStorage.VoxelLab.Legs)
	local Wire = require(ServerStorage.UnitTest.Wire)
	local Mover = require(game:GetService("StarterPlayer").StarterPlayerScripts.Mover)
	local FLOOR = { CFrame = CFrame.new(0, -0.5, 0), Size = Vector3.new(200, 1, 200) }
	local FACING = CFrame.Angles(0, math.pi, 0)

	-- A player whose capsule is moved by the real Mover, `latency` away from the server. others: where dummies stand.
	-- rough: as in the engine, the physics of a frame does not run exactly as long as the frame was said to be (this gives the
	-- share), and a capsule handed back to the Humanoid is not stopped but braked.
	local BRAKES = 290 -- studs/s^2; with this a capsule let go in a dash slides the 4.3 studs that were seen
	-- uneven: seconds by which the clock is behind or ahead of what the physics is told, frame by frame.
	local function mover(latency, others, weapon, rough, uneven)
		table.insert(here.walls, FLOOR)
		workspace.Gravity = 196.2
		local P = Wire.player(latency, { fighters = 1 + #others, weapon = weapon or "Longsword", place = function(i)
			return if i == 1 then CFrame.new(0, 0, 0) else CFrame.new(others[i - 1]) * FACING
		end })
		-- the runner's parts do not know Position
		local root = setmetatable({ CFrame = CFrame.new(0, 3, 0), Parent = Instance.new("Model"), CollisionGroup = "Default", AssemblyLinearVelocity = Vector3.zero },
			{ __index = function(r, key) return if key == "Position" then r.CFrame.Position else nil end })
		local walked = Vector3.zero
		local humanoid = { MoveDirection = Vector3.zero, WalkSpeed = 0, Move = function(_, way) walked = way end }
		Players.LocalPlayer = { Character = {
			FindFirstChild = function() return root end, FindFirstChildOfClass = function() return humanoid end,
		} }
		workspace.CurrentCamera.CFrame = CFrame.new(0, 5, 10)
		local own = nil
		local M = Mover.new(function() return own end, {}, function()
			local at, gaps = {}, {}
			for id, f in P.world.fighters do
				if id ~= P.fighter.id and f.alive then
					table.insert(at, f.state.frame.Position); table.insert(gaps, 2 * Locomotion.RADIUS)
				end
			end
			return at, gaps
		end)
		P.humanoid = humanoid
		P.travel = function(dt, action, actionT)
			local before = root.Position
			own = { kit = "Humanoid", missing = {}, action = action, actionT = math.max(0, actionT + (if uneven then uneven() else 0)) }
			if not rough then root.AssemblyLinearVelocity = Vector3.zero end
			here.steps.Mover(dt)
			local walking = not M.direct
			here.steps.PreSimulation(dt)
			if rough then
				local real = dt * rough()
				if not M.direct then
					local v = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
					local to = walked * humanoid.WalkSpeed - v
					v += if to.Magnitude > BRAKES * real then to.Unit * BRAKES * real else to
					root.AssemblyLinearVelocity = v
					root.CFrame += v * real
				else
					root.CFrame = CFrame.new(Vector3.new(root.Position.X, 3, root.Position.Z) + root.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * real) * root.CFrame.Rotation
				end
			elseif walking and not M.direct then
				root.CFrame += walked * humanoid.WalkSpeed * dt
			else
				root.CFrame += (root.AssemblyLinearVelocity - Vector3.yAxis * workspace.Gravity * (dt + 1 / 240) / 2) * dt -- 240 steps a second
			end
			expect.near(root.Position.Y, 3, 0.02, "it stays on the ground")
			return (root.Position - before) * Vector3.new(1, 0, 1)
		end
		function P.agree(label)
			expect.equal(P.guard.rejected, 0, `{label}: the server accepted every step ({P.guard.why})`)
			expect.near((P.fighter.character.now.frame.Position - P.position).Magnitude, 0, 0.03, `{label}: both have it in the same place`)
		end
		return P
	end
	-- The walls stop only what Mover drives itself; a walk is stopped by the capsule's own collision, which there is none of here,
	-- so the last centimetres of a roll that has become a walk again go a little nearer.
	local function wall(at, size, turn) table.insert(here.walls, { CFrame = CFrame.new(at) * CFrame.Angles(0, turn or 0, 0), Size = size }) end

	-- As much of a body as legs need.
	local function stub(at)
		return { kit = { name = "Player" }, now = { frame = CFrame.new(at), action = nil, actionT = 0 }, push = Vector3.zero, structure = {}, active = true }
	end

	t.test("mover: a roll goes its distance, stops at a wall, slides along one, and the server agrees", function()
		local notes = {}
		for _, latency in { 0.02, 0.05, 0.1 } do
			for _, case in {
				{ name = "open", ends = function(p) return math.abs(p.Z - 7) < 0.2 and math.abs(p.X) < 0.01 end },
				{ name = "wall behind", wall = { Vector3.new(0, 4, 4.5), Vector3.new(20, 8, 1) }, ends = function(p) return p.Z > 2.7 and p.Z <= 2.95 end },
				{ name = "slanted", wall = { Vector3.new(0, 4, 5), Vector3.new(30, 8, 1), math.rad(35) }, ends = function(p) return math.abs(p.X) > 1.5 and p.Magnitude < 7 end },
			} do
				table.clear(here.walls)
				if case.wall then wall(unpack(case.wall)) end
				local P = mover(latency, {})
				P.run(0.3)
				local label = `{case.name} at {latency * 1000} ms`
				expect.truthy(P.roll(0), label)
				P.run(1.2)
				expect.truthy(case.ends(P.position), `{label}: ends at {P.position}`)
				P.agree(label)
				-- it does not glide on
				local stood = P.position
				P.run(0.3)
				expect.near((P.position - stood).Magnitude, 0, 1e-3, `{label}: stands`)
				table.insert(notes, string.format("%s %.0f ms: (%.2f, %.2f)", case.name, latency * 1000, P.position.X, P.position.Z))
				P.S.destroy()
			end
		end
		return table.concat(notes, "; ")
	end)

	t.test("mover: a roll goes round a body and not through it, and a walk goes on out of a roll", function()
		local P = mover(0.05, { Vector3.new(0.4, 0, 4) })
		P.run(0.3); expect.truthy(P.roll(0))
		local nearest = math.huge
		for _ = 1, 70 do
			P.step()
			nearest = math.min(nearest, (P.position - Vector3.new(0.4, 0, 4)).Magnitude)
		end
		expect.truthy(nearest > 2 * Locomotion.RADIUS - 0.05, `it kept {nearest} studs away`)
		P.agree("round a body")
		P.humanoid.MoveDirection = Vector3.new(0, 0, -1)
		P.run(0.4)
		local before = P.position
		expect.truthy(P.roll(math.pi))
		local slowest = math.huge
		for i = 1, 50 do
			local from = P.position
			P.step()
			if i > 2 then slowest = math.min(slowest, (P.position - from).Magnitude * 60) end
		end
		local went = (P.position - before).Magnitude
		-- a roll eases down to 3 studs/s as the body comes up, there the feet take over
		expect.truthy(slowest > 2.2, `it never comes to a stop: {slowest} studs/s at its slowest, {went} studs in 50 frames`)
		P.humanoid.MoveDirection = Vector3.zero
		P.run(0.5)
		P.agree("walking on")
		P.S.destroy()
		return string.format("%.1f studs in 50 frames, %.1f studs/s at its slowest", went, slowest)
	end)

	local function dash(P)
		P.fighter.vitals.meters.Katana = 1
		local seq = P.press({ kind = "Attack", move = table.find(Protocol.MOVES, "FlashDash"), pitch = 0 })
		expect.truthy(P.world:predict("FlashDash", 0, P.S.clock, seq))
	end

	t.test("mover: a flash dash is stopped by a wall and by nobody else", function()
		local DISTANCE = Weapons.all.Katana.moves.FlashDash.ultimate.distance
		for _, latency in { 0.02, 0.05, 0.1 } do
			local label = `{latency * 1000} ms`
			local P = mover(latency, { Vector3.new(0, 0, -5) }, "Katana")
			local victim = P.S.fighters[2]
			local whole = victim.character.structure.grid.count
			P.run(0.3); dash(P); P.run(1.4)
			expect.near(P.position.Z, -DISTANCE, 0.25, `{label}: through the body`)
			expect.truthy(victim.character.structure.grid.count < whole, `{label}: and through its flesh`)
			P.agree(label)
			P.S.destroy()

			table.clear(here.walls); wall(Vector3.new(0, 4, -4.5), Vector3.new(20, 8, 1))
			P = mover(latency, { Vector3.new(0, 0, -7) }, "Katana")
			victim = P.S.fighters[2]
			P.run(0.3); dash(P); P.run(1.4)
			expect.truthy(P.position.Z <= -2.7 and P.position.Z >= -2.95, `{label}: held by the wall at {P.position}`)
			P.agree(label .. " wall")
			P.S.destroy()
			table.clear(here.walls)
		end
	end)

	t.test("mover: a ride goes its distance and no farther on a busy machine, and stops there", function()
		local random, notes = Random.new(7), {}
		local kinds = {
			{ "even frames", function() return 1 end },
			{ "physics runs 0.4 to 1.7 times the frame", function() return random:NextNumber(0.4, 1.7) end },
			{ "a third of the frames without physics", function() return if random:NextNumber() < 1 / 3 then 0 else 1.5 end },
			{ "frames of uneven length", function() return 1 end, function() return random:NextNumber(-0.025, 0.025) end },
		}
		for _, kind in kinds do
			for _, what in { "FlashDash", "Roll" } do
				local far, near, slid = 0, math.huge, 0
				for _ = 1, 4 do
					local P = mover(0.05, {}, "Katana", kind[2], kind[3])
					P.run(0.3)
					if what == "Roll" then expect.truthy(P.roll(math.pi)) else dash(P) end
					local over = if what == "Roll" then Locomotion.ROLL.time else Weapons.all.Katana.moves.FlashDash.startup + Weapons.all.Katana.moves.FlashDash.active
					P.run(over + 0.1)
					local at = P.position.Magnitude
					P.run(0.8)
					far, near, slid = math.max(far, P.position.Magnitude), math.min(near, P.position.Magnitude), math.max(slid, P.position.Magnitude - at)
					P.S.destroy()
				end
				local want = if what == "Roll" then Locomotion.ROLL.distance else Weapons.all.Katana.moves.FlashDash.ultimate.distance
				table.insert(notes, string.format("%s, %s: %.1f to %.1f of %d, slid %.2f", what, kind[1], near, far, want, slid))
				expect.truthy(far < want + 0.3 and near > want - 0.3 and slid < 0.1, notes[#notes])
			end
		end
		return table.concat(notes, "; ")
	end)

	-- One frame takes far longer than the others (something is loaded or built), at every place within the ride. The physics then
	-- runs as long as that frame took, with gravity: a capsule that is lifted by it must not sail on.
	t.test("mover: one long frame anywhere in a ride does not make it longer", function()
		local FlashDash = Weapons.all.Katana.moves.FlashDash
		local told = {}
		for _, case in { { "FlashDash", { id = 1, kind = "Attack", move = "FlashDash", weapon = "Katana", limb = "RightArm", pitch = 0, startup = FlashDash.startup, duration = 1.2 }, FlashDash.ultimate.distance, FlashDash.startup + FlashDash.active },
			{ "Roll", { id = 1, kind = "Roll", weapon = "Katana", limb = "RightArm", pitch = 0, startup = 0, duration = Locomotion.ROLL.time, yaw = math.pi }, Locomotion.ROLL.distance, Locomotion.ROLL.time } } do
			local name, action, want, over = unpack(case)
			local least, most, highest = math.huge, 0, 0
			for _, long in { 0.06, 0.134, 0.25 } do for at = 0, math.ceil(over * 60) + 4 do
				table.clear(here.walls); table.insert(here.walls, FLOOR)
				workspace.Gravity = 196.2
				local root = setmetatable({ CFrame = CFrame.new(0, 3, 0), Parent = Instance.new("Model"), CollisionGroup = "Default", AssemblyLinearVelocity = Vector3.zero },
					{ __index = function(r, key) return if key == "Position" then r.CFrame.Position else nil end })
				local walked = Vector3.zero
				local humanoid = { MoveDirection = Vector3.zero, WalkSpeed = 0, Move = function(_, way) walked = way end }
				Players.LocalPlayer = { Character = { FindFirstChild = function() return root end, FindFirstChildOfClass = function() return humanoid end } }
				workspace.CurrentCamera.CFrame = CFrame.new(0, 5, 10)
				local clock, last = -0.1, 1 / 60
				local M = Mover.new(function() return { kit = "Player", missing = {}, action = if clock >= 0 and clock < action.duration then action else nil, actionT = math.max(0, clock) } end, {}, function() return {}, {} end)
				for i = -6, 90 do
					local length = if i == at then long else 1 / 60
					here.steps.Mover(last)
					clock += length * 0.8 -- the work of the frame, then its physics
					here.steps.PreSimulation(last)
					local v, p = root.AssemblyLinearVelocity, root.CFrame.Position
					if not M.direct then
						local to = walked * humanoid.WalkSpeed - v * Vector3.new(1, 0, 1)
						v = v * Vector3.new(1, 0, 1) + (if to.Magnitude > BRAKES * last then to.Unit * BRAKES * last else to) + Vector3.yAxis * v.Y
					end
					local y = p.Y + v.Y * last - workspace.Gravity * last * (last + 1 / 240) / 2
					v -= Vector3.yAxis * workspace.Gravity * last
					if y <= 3 then y, v = 3, v * Vector3.new(1, 0, 1) end
					root.CFrame = CFrame.new(p.X + v.X * last, y, p.Z + v.Z * last) * root.CFrame.Rotation
					root.AssemblyLinearVelocity = v
					highest = math.max(highest, y - 3)
					clock += length * 0.2; last = length
				end
				local far = (root.Position * Vector3.new(1, 0, 1)).Magnitude
				least, most = math.min(least, far), math.max(most, far)
				if far > want + 0.3 or far < want - 0.3 then table.insert(told, string.format("[%s %.0f ms at %d: %.1f]", name, long * 1000, at, far)) end
			end end
			table.insert(told, 1, string.format("%s %.1f to %.1f of %d, lifted %.2f", name, least, most, want, highest))
			expect.truthy(most < want + 0.3 and least > want - 0.3, table.concat(told, " "))
		end
		return table.concat(told, "; ")
	end)

	t.test("legs: along a slanted wall it goes on at a good pace and keeps off it, and into a corner it does not squeeze", function()
		for _, turn in { 0, 20, 45, 70 } do
			table.clear(here.walls); table.insert(here.walls, FLOOR)
			wall(Vector3.new(0, 4, -5), Vector3.new(60, 8, 1), math.rad(turn))
			local P = Legs.new(stub(Vector3.zero), {})
			P:steer(Vector3.new(0, 0, -1), 0)
			local c = P.character
			local normal, middle = CFrame.Angles(0, math.rad(turn), 0) * Vector3.zAxis, Vector3.new(0, 0, -5)
			local touched, travelled, last = nil, 0, Vector3.zero
			for i = 1, 150 do
				local frame = c.drive(1 / 60)
				c.now.frame = frame
				local gap = (frame.Position - middle):Dot(normal) - 0.5
				expect.truthy(gap > 0.6, `{turn} degrees: {gap} studs from the wall`)
				if gap < 1.4 then touched = touched or i end
				if touched and i > touched + 30 then travelled += (frame.Position - last).Magnitude * 60 / (150 - touched - 30) end
				last = frame.Position
			end
			if turn == 0 then expect.truthy(travelled < 0.1) else
				expect.truthy(travelled > 12 * math.sin(math.rad(turn)) * 0.75, `{turn} degrees: {travelled} studs/s along it`)
			end
		end
		table.clear(here.walls); table.insert(here.walls, FLOOR)
		wall(Vector3.new(0, 4, -5), Vector3.new(60, 8, 1), math.rad(40)); wall(Vector3.new(0, 4, -5), Vector3.new(60, 8, 1), math.rad(-40))
		local P = Legs.new(stub(Vector3.zero), {})
		P:steer(Vector3.new(0, 0, -1), 0)
		for _ = 1, 120 do P.character.now.frame = P.character.drive(1 / 60) end
		local at = P.character.now.frame.Position
		expect.truthy(at.Z > -4 and at.Z < -1.5, `in the corner at {at}`)
	end)

	t.test("legs: it finds its way round a pillar, a barricade and two of them, and past the same side", function()
		local told = {}
		for name, boxes in {
			pillar = { { Vector3.new(0, 4, -12), Vector3.new(5, 8, 5), 0.3 } },
			barricade = { { Vector3.new(0, 4, -12), Vector3.new(9.6, 8, 1.6), 0.2 } },
			askew = { { Vector3.new(2, 4, -12), Vector3.new(9.6, 8, 1.6), 0.9 } },
			both = { { Vector3.new(-1, 4, -8), Vector3.new(9.6, 8, 1.6), 0 }, { Vector3.new(2, 4, -17), Vector3.new(5, 8, 5), 0.6 } },
		} do
			table.clear(here.walls); table.insert(here.walls, FLOOR)
			for _, b in boxes do wall(unpack(b)) end
			local P = Legs.new(stub(Vector3.zero), {})
			local goal, c, still, longest, steps, last = Vector3.new(0, 0, -26), P.character, 0, 0, 0, Vector3.zero
			while (goal - c.now.frame.Position).Magnitude > 2 and steps < 600 do
				steps += 1
				local to = goal - c.now.frame.Position
				P:steer(to.Unit, 0, to.Magnitude)
				c.now.frame = c.drive(1 / 60)
				still = if (c.now.frame.Position - last).Magnitude * 60 < 2 then still + 1 / 60 else 0
				if steps > 20 then longest = math.max(longest, still) end
				last = c.now.frame.Position
			end
			table.insert(told, string.format("%s %.1f s", name, steps / 60))
			expect.truthy(steps < 60 * 4.5, `{name}: {steps / 60} s for 26 studs`)
			expect.truthy(longest < 0.3, `{name}: stands for {longest} s`)
		end
		return table.concat(told, ", ")
	end)

	t.test("legs: an opponent's roll and dash end at a wall; the dash goes through a body, the roll does not", function()
		local Arena = require(ServerStorage.VoxelLab.Arena)
		local function run(weapon, request, other, walled)
			table.clear(here.walls); table.insert(here.walls, FLOOR)
			if walled then wall(Vector3.new(0, 4, -4.5), Vector3.new(20, 8, 1)) end
			local folder = Instance.new("Folder")
			local arena = Arena.new(folder, { looseCubes = false })
			local f = arena:spawn({ kitName = "Player", frame = CFrame.new(0, 0, 0), weapon = weapon, loadout = { weapon } })
			local list = { f.character }
			if other then table.insert(list, arena:spawn({ kitName = "Player", frame = CFrame.new(other) * FACING, weapon = "Longsword" }).character) end
			Legs.new(f.character, { others = function() return list end })
			f.vitals.meters.Katana = 1
			assert(arena:request(f, request))
			local nearest = math.huge
			for _ = 1, 90 do
				arena:step(1 / 60)
				if other then nearest = math.min(nearest, (f.character.now.frame.Position - other).Magnitude) end
			end
			local at = f.character.now.frame.Position
			arena:clear(); folder:Destroy()
			return at, nearest
		end
		local FORWARD, DASH = { kind = "Roll", yaw = math.pi }, { kind = "Attack", move = "FlashDash", pitch = 0 }
		expect.near(run("Katana", FORWARD).Z, -7, 0.2); expect.near(run("Katana", DASH).Z, -9, 0.2)
		local rolled, dashed = run("Katana", FORWARD, nil, true), run("Katana", DASH, nil, true)
		expect.truthy(rolled.Z > -2.95 and rolled.Z < -2, `a roll stops at {rolled}`); expect.truthy(dashed.Z > -2.95 and dashed.Z < -2, `a dash stops at {dashed}`)
		local through, close = run("Katana", DASH, Vector3.new(0, 0, -5))
		expect.near(through.Z, -9, 0.2); expect.truthy(close < 0.5, "through the body")
		local _, kept = run("Katana", FORWARD, Vector3.new(0.4, 0, -4.5))
		expect.truthy(kept > 2.1, `the roll kept {kept} studs away`)
		return string.format("roll to %.2f, dash to %.2f in front of a wall at -4", rolled.Z, dashed.Z)
	end)

	t.test("move: before the fight begins the feet stay, on the screen as well: it turns and guards, and neither walks, rolls nor strikes", function()
		local Game = require(ServerStorage.UnitTest.Game)
		local P = Game.new(here, { up = 0.05, down = 0.05 })
		P.place()
		local net, SessionModel = P.game.net, require(ReplicatedStorage.VoxelNet.SessionModel)
		for name, value in SessionModel.write(require(ServerStorage.UnitTest.Sessions).free(2, { phase = "Ready" })) do net:SetAttribute(name, value) end
		P.bound().still = true
		P.run(0.2)
		expect.equal(SessionModel.still(SessionModel.read(net:GetAttributes()), 1), true, "the rule holds for this player")
		local own, me = P.fighter(), P.own()
		local from, shown = own.character.now.frame.Position, me.state.frame.Position
		local worst, walked, did = 0, 0, {}
		local function look()
			worst = math.max(worst, (own.character.now.frame.Position - from).Magnitude, (P.own().state.frame.Position - shown).Magnitude)
			walked = math.max(walked, P.own().state.walk)
			for _, a in { P.own().state.action or false, own.machine.action or false } do if a then did[a.kind] = true end end
			return false
		end
		P.puts, P.wish, P.yaw = 0, Vector3.new(0, 0, -1), math.rad(120)
		P.run(0.6, look)
		walked = 0 -- it stepped round; from here on it stands
		for _, key in { "Roll", "Attack1", "Attack3", "Pickup" } do P.client.press(key); P.run(0.3, look) end
		expect.truthy(worst < 0.05, `{worst} studs from its place`); expect.truthy(walked < 0.02, `walks on the spot: {walked}`)
		expect.equal(next(did), nil, `does nothing of it: {next(did)}`); expect.equal(P.puts, 0, P.bound().guard.why)
		expect.near(math.deg(math.atan2(-own.character.now.frame.LookVector.X, -own.character.now.frame.LookVector.Z)), 120, 2, "it turns")
		P.client.press("Guard"); P.run(0.5, look)
		expect.equal(own.machine.action and own.machine.action.kind, "Guard"); expect.equal(P.own().state.action and P.own().state.action.kind, "Guard")
		P.client.release("Guard"); P.run(0.5)
		-- and off it goes, with the key still down
		P.bound().still = false; net:SetAttribute("Phase", "Fight")
		P.run(1.2)
		expect.truthy((own.character.now.frame.Position - from).Magnitude > 4, `free: {(own.character.now.frame.Position - from).Magnitude} studs in 1.2 s`); expect.equal(P.puts, 0, P.bound().guard.why)
		P.stop()
		return string.format("%.3f studs at most", worst)
	end)
end
