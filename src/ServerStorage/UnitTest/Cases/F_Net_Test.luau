-- Network layer: codec, request validation, movement validation, replication. No networking or physics needed.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Net = game:GetService("ServerStorage").VoxelLab.Net
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local Mannequin = require(ReplicatedStorage.VoxelCore.Mannequin)
	local RequestGuard = require(Net.RequestGuard)
	local MovementGuard = require(Net.MovementGuard)
	local Replicator = require(Net.Replicator)
	local expect = t.expect

	local function action(id, from)
		return {
			id = id, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = -0.25, startup = 0.25,
			duration = 0.75, from = from, fromT = if from then 0.5 else nil,
		}
	end
	local function motion(id)
		return { id = id, pos = Vector3.new(70.5, 0.25, -30), yaw = 1.5, phase = 7, walk = 0.5, time = 12.5 }
	end
	local function messages()
		local occupancy = buffer.create(75)
		buffer.fill(occupancy, 0, 0xAB)
		local supports = { { bone = 10, point = Vector3.new(1, 0, 0.5) } }
		return {
			{ type = "welcome", version = 1, yourId = 40000 },
			{ type = "spawn", id = 7, rev = 3, kit = "Humanoid", resolution = 1, occupancy = occupancy, supports = supports,
				missing = { "LeftArm" }, alive = true, weapon = "Sword", hand = "RightArm", motion = motion(7),
				time = 1000.25, startTime = 999.5, action = action(2, action(1)) },
			{ type = "body", id = 7, rev = 4, occupancy = occupancy, supports = supports, destroyed = { 1, 2, 65535 }, velocity = Vector3.new(1, 2, 3) },
			{ type = "action", id = 7, time = 5, startTime = 4.5, action = { id = 3, kind = "Guard", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0.1, duration = math.huge, releasedAt = 0.5 } },
			{ type = "action", id = 7, time = 6, startTime = 6 },
			{ type = "status", id = 7, alive = false, missing = { "Head" } },
			{ type = "equipped", id = 7 },
			{ type = "removed", id = 7 },
			{ type = "shove", velocity = Vector3.new(0, 0, -20) },
		}
	end

	t.test("protocol: every world message survives a round trip", function()
		for _, m in messages() do
			local payload = Protocol.encode(m)
			local back = Protocol.decode(payload)
			expect.truthy(back, m.type)
			expect.equal(buffer.tostring(Protocol.encode(back)), buffer.tostring(payload), m.type .. " re-encodes identically")
		end
		local spawn = Protocol.decode(Protocol.encode(messages()[2]))
		expect.equal(spawn.action.from.id, 1); expect.equal(spawn.missing[1], "LeftArm"); expect.equal(spawn.hand, "RightArm")
		expect.near(spawn.motion.phase, 7 - 2 * math.pi, 1e-3, "phase is sent modulo a turn")
		local guard = Protocol.decode(Protocol.encode(messages()[4]))
		expect.equal(guard.action.duration, math.huge); expect.equal(guard.action.move, nil)
	end)

	t.test("protocol: intent and motion round trip, sizes as documented", function()
		local payload = Protocol.encodeIntent({ seq = 70000, kind = "Attack", move = 2, pitch = -33.4 })
		expect.equal(buffer.len(payload), 5)
		local i = Protocol.decodeIntent(payload)
		expect.equal(i.seq, 70000 % 65536); expect.equal(i.kind, "Attack"); expect.equal(i.move, 2); expect.equal(i.pitch, -33)
		local records = {}
		for k = 1, Protocol.MAX_MOTION do records[k] = motion(k) end
		local packet = Protocol.encodeMotion(9, 123.5, records)
		expect.truthy(buffer.len(packet) <= 1000, "fits an unreliable event")
		local back = Protocol.decodeMotion(packet)
		expect.equal(#back.records, Protocol.MAX_MOTION); expect.equal(back.time, 123.5)
		expect.near(back.records[1].yaw, 1.5, 1e-3); expect.near(back.records[1].walk, 0.5, 0.01)
		return `{Protocol.MAX_MOTION} records = {buffer.len(packet)} B`
	end)

	t.test("protocol: malformed input decodes to nil and never errors", function()
		local decoders = { Protocol.decode, Protocol.decodeIntent, Protocol.decodeMotion, Protocol.decodeHello }
		for _, decode in decoders do
			for _, value in { nil, 0, "text", {}, true, buffer.create(0), buffer.create(3), buffer.create(2000) } :: { any } do
				expect.equal(decode(value), nil, "junk")
			end
		end
		local random = Random.new(1)
		for _ = 1, 3000 do
			local b = buffer.create(random:NextInteger(1, 80))
			for i = 0, buffer.len(b) - 1 do buffer.writeu8(b, i, random:NextInteger(0, 255)) end
			for _, decode in decoders do decode(b) end
		end
		for _, m in messages() do
			local payload = Protocol.encode(m)
			local whole = buffer.tostring(payload)
			for len = 0, #whole - 1 do
				expect.equal(Protocol.decode(buffer.fromstring(string.sub(whole, 1, len))), nil, m.type .. " truncated")
			end
			expect.equal(Protocol.decode(buffer.fromstring(whole .. "x")), nil, m.type .. " with a trailing byte")
		end
		local nan = Protocol.encode({ type = "shove", velocity = Vector3.zero })
		buffer.writef32(nan, 1, 0 / 0)
		expect.equal(Protocol.decode(nan), nil, "NaN")
	end)

	t.test("occupancy: 75 bytes, applying it removes exactly the missing cells, twice is harmless", function()
		local server, client = Mannequin.build(1, 0.3, 1), Mannequin.build(1, 0.3, 1)
		expect.equal(buffer.len(Protocol.packOccupancy(server)), 75)
		local gone = { server:index(3, 0, 0), server:index(5, 14, 1), server:index(10, 6, 2) }
		table.sort(gone)
		for _, idx in gone do server:damage(idx, 1) end
		local bits = Protocol.packOccupancy(server)
		local removed = Protocol.applyOccupancy(client, bits)
		expect.equal(table.concat(removed, ","), table.concat(gone, ","))
		expect.equal(client.count, server.count)
		expect.equal(#Protocol.applyOccupancy(client, bits), 0)
		expect.equal(Protocol.applyOccupancy(client, buffer.create(10)), nil, "wrong size")
	end)

	local function intent(seq, pitch)
		return Protocol.encodeIntent({ seq = seq, kind = "Attack", move = 1, pitch = pitch or 0 })
	end

	t.test("request guard: rate limit, replay, garbage and pitch range", function()
		local guard = RequestGuard.new()
		expect.equal(guard:accept("a", intent(1, 80), 0).pitch, RequestGuard.PITCH_MAX)
		local _, why = guard:accept("a", intent(1), 0)
		expect.equal(why, "replay")
		_, why = guard:accept("a", { kind = "Attack" }, 0)
		expect.equal(why, "shape")
		local accepted = 0
		for i = 2, 100 do
			if guard:accept("a", intent(i), 0) then accepted += 1 end
		end
		expect.equal(accepted, RequestGuard.BURST - 3, "burst, minus the three already charged")
		expect.truthy(guard:accept("b", intent(1), 0), "another client is not affected")
		expect.truthy(guard:accept("a", intent(200), 1), "refills")
		expect.truthy(guard:accept("c", intent(65535), 0) and guard:accept("c", intent(0), 0), "sequence wraps")
	end)

	local function walk(guard, speed, cap, seconds, hz, start)
		local x, now, rejected = guard.position.X, start or 0, 0
		for _ = 1, math.round(seconds * hz) do
			now += 1 / hz
			x += speed / hz
			if not guard:check(Vector3.new(x, 3, 0), now, cap).accepted then rejected += 1 end
		end
		return rejected
	end

	t.test("movement guard: walking at the cap passes, speeding does not", function()
		expect.equal(walk(MovementGuard.new(Vector3.new(0, 3, 0), 0), 12, 12, 10, 60), 0)
		local cheat = MovementGuard.new(Vector3.new(0, 3, 0), 0)
		expect.truthy(walk(cheat, 36, 12, 5, 60) > 0, "3x speed is rejected")
		expect.truthy(cheat.position.X <= 12 * MovementGuard.SLACK * 5 + 12, `progress is capped, got {cheat.position.X}`)
	end)

	t.test("movement guard: lag burst passes, teleport and climbing are put back", function()
		local guard = MovementGuard.new(Vector3.new(0, 3, 0), 0)
		walk(guard, 12, 12, 1, 60)
		local x = guard.position.X
		expect.truthy(guard:check(Vector3.new(x + 6, 3, 0), 1.5, 12).accepted, "0.5 s of travel at once")
		local v
		for i = 1, MovementGuard.STRIKES do v = guard:check(Vector3.new(x + 80, 3, 0), 1.5 + i / 60, 12) end
		expect.truthy(not v.accepted and v.correct, "teleport")
		expect.near(v.position.X, x + 6, 1e-6)
		expect.truthy(not guard:check(Vector3.new(x + 6, 30, 0), 1.6, 12).accepted, "climb")
		expect.truthy(guard:check(Vector3.new(x + 6, -30, 0), 1.7, 12).accepted, "falling is free")
		expect.truthy(not guard:check(Vector3.new(0 / 0, 3, 0), 1.8, 12).accepted, "NaN")
	end)

	t.test("movement guard: a shove is allowed once, and a lower cap applies at once", function()
		local guard = MovementGuard.new(Vector3.new(0, 3, 0), 0)
		guard:shove(40, 0)
		expect.truthy(guard:check(Vector3.new(15, 3, 0), 0.1, 6).accepted, "shoved")
		expect.truthy(not guard:check(Vector3.new(30, 3, 0), 2, 6).accepted, "the allowance expired")
		local hop = MovementGuard.new(Vector3.new(0, 3, 0), 0)
		expect.truthy(walk(hop, 12, 6, 3, 60) > 0, "a hopping fighter cannot keep walking speed")
		local frame = hop:frame(Vector3.new(1, 3, 2), Vector3.new(1, 0, 0), 0)
		expect.near(frame.Position.Y, 0, 1e-6); expect.near(frame.LookVector.X, 1, 1e-6)
	end)

	local function fighter(id)
		local grid = Mannequin.build(1, 0.3, 1)
		return {
			id = id, status = { revision = 1, alive = true },
			character = {
				resolution = 1, structure = { grid = grid },
				now = { frame = CFrame.new(id, 0, 0), time = 0, phase = 0, walk = 0, actionT = 0, missing = {}, supports = {} },
			},
		}
	end
	local function harness()
		local log = {}
		local now = 100
		local replicator = Replicator.new({
			send = function(client, payload) table.insert(log, { client = client, message = Protocol.decode(payload) }) end,
			sendMotion = function(client, payload) table.insert(log, { client = client, motion = Protocol.decodeMotion(payload) }) end,
		}, function() return now end)
		local function types(client)
			local list = {}
			for _, e in log do
				if e.client == client then table.insert(list, if e.motion then "motion" else e.message.type) end
			end
			table.clear(log)
			return table.concat(list, " ")
		end
		return replicator, log, types
	end

	t.test("replicator: nothing before Ready, then welcome and snapshots, then only changes", function()
		local r, log, types = harness()
		local a, b = fighter(1), fighter(2)
		r:spawned(a); r:spawned(b); r:assign("p", 1)
		r:step(1 / 30)
		expect.equal(#log, 0, "silent before Ready")
		r:ready("p")
		expect.equal(log[1].message.yourId, 1)
		expect.equal(types("p"), "welcome spawn spawn")
		r:step(1 / 30)
		expect.equal(types("p"), "motion")
		local grid = a.character.structure.grid
		grid:damage(grid:index(3, 0, 0), 1); grid.revision += 1
		a.status = { revision = 2, alive = true }
		a.character.now.action = { id = 1, kind = "Attack", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0.2, duration = 0.7 }
		r:damaged(a, { grid:index(3, 0, 0) })
		r:flush()
		expect.equal(log[1].message.destroyed[1], grid:index(3, 0, 0))
		expect.equal(types("p"), "body status action")
		r:flush()
		expect.equal(types("p"), "", "no change, no traffic")
		grid.revision += 1
		r:flush()
		expect.equal(types("p"), "", "a cut that removed nothing is not sent")
		r:removed(b)
		expect.equal(types("p"), "removed")
	end)

	t.test("replicator: a late joiner gets current bodies, and pending changes reach the others first", function()
		local r, log, types = harness()
		local a = fighter(1)
		r:spawned(a); r:ready("early"); types("early")
		local grid = a.character.structure.grid
		grid:damage(grid:index(3, 0, 0), 1); grid.revision += 1
		r:ready("late")
		local early, late = {}, {}
		for _, e in log do table.insert(if e.client == "early" then early else late, e.message) end
		expect.equal(early[1].type, "body")
		expect.equal(late[1].type, "welcome"); expect.equal(late[2].type, "spawn")
		expect.equal(buffer.tostring(late[2].occupancy), buffer.tostring(early[1].occupancy))
		expect.equal(late[2].rev, early[1].rev)
		table.clear(log)
		r:shove(a, Vector3.new(1, 0, 0))
		expect.equal(#log, 0, "nobody owns it")
		r:assign("late", 1); r:shove(a, Vector3.new(1, 0, 0))
		expect.equal(types("late"), "welcome shove")
		r:leave("late"); r:step(1 / 30)
		expect.equal(types("late"), "", "left")
	end)

	t.test("request guard: move indices and pitch become a simulation request", function()
		local function to(kind, move) return RequestGuard.toRequest({ seq = 1, kind = kind, move = move, pitch = -45 }) end
		expect.equal(to("Attack", 2).move, "Backslash")
		expect.near(to("Attack", 2).pitch, -math.pi / 4, 1e-9)
		expect.equal(to("Attack", 4).move, "Kick")
		expect.equal(to("Feint", 0).move, nil)
		for _, bad in { { "Attack", 0 }, { "Attack", 5 }, { "Feint", 1 } } do
			local payload = Protocol.encodeIntent({ seq = 1, kind = bad[1], move = bad[2], pitch = 0 })
			expect.equal(Protocol.decodeIntent(payload), nil, "move index")
		end
	end)

	t.test("player binding: capsule, speeds and the latency median", function()
		local PlayerBinding = require(Net.PlayerBinding)
		local model, root, humanoid = PlayerBinding.capsule("probe", CFrame.new(1, 2, 3))
		expect.equal(model.PrimaryPart, root); expect.equal(humanoid.RequiresNeck, false)
		expect.near(root.CFrame.Position.Y - humanoid.HipHeight - root.Size.Y / 2, 2, 1e-6, "feet on the frame")
		model:Destroy()
		expect.equal(PlayerBinding.speedFor({ alive = true, locomotion = "Hop" }), PlayerBinding.HOP_SPEED)
		expect.equal(PlayerBinding.speedFor({ alive = false }), 0)
		expect.equal(PlayerBinding.median({ 0.05, 2, 0.06 }), 0.06)
		expect.equal(PlayerBinding.median({}), 0)
	end)

	t.test("client world: builds a body, applies cuts, forgets the dead", function()
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local Core = ReplicatedStorage.VoxelCore
		local Pose = require(Core.Pose)
		local Humanoid = require(Core.Humanoid)
		local Weapons = require(Core.Weapons)
		-- Only the pose function is stubbed: the kit's animation is covered by the combat tests.
		local pose = setmetatable({ solve = function(_, rig, center, state) return state.frame * center, {} end }, { __index = Pose })
		local folder = Instance.new("Folder")
		local world = ClientWorld.new({
			parent = folder, pose = pose, kit = function() return Humanoid end, weapons = Weapons,
			baseVoxelSize = 0.3, durability = 1,
		})
		local grid = Humanoid.build(1, 0.3, 1)
		local function spawn(id)
			return { type = "spawn", id = id, rev = 0, kit = "Humanoid", resolution = 1, occupancy = Protocol.packOccupancy(grid),
				supports = {}, missing = {}, alive = true, weapon = "Sword", hand = "RightArm", motion = motion(id), time = 10, startTime = 10 }
		end
		world:receive({ type = "welcome", version = 1, yourId = 1 })
		world:receive(spawn(1)); world:receive(spawn(2))
		local own = world.fighters[1]
		expect.truthy(own.view and #own.view.model:GetChildren() > 1, "parts built")
		expect.truthy(world:predict("Slash", 0, 10), "own swing starts at once")
		expect.truthy(not world:predict("Slash", 0, 10), "one at a time")
		local served = { id = 5, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = 0, startup = 0.25, duration = 0.75 }
		world:receive({ type = "action", id = 1, time = 10.1, startTime = 10.05, action = served })
		expect.equal(own.startTime, 10, "confirmation keeps the start on screen")
		world:receive({ type = "action", id = 2, time = 10.1, startTime = 10.05, action = served })
		expect.equal(world.fighters[2].state.action, nil, "others wait for the displayed time")
		world:render(10.5)
		expect.equal(world.fighters[2].state.action, served)
		grid:damage(grid:index(3, 0, 0), 1)
		world:receive({ type = "body", id = 2, rev = 1, occupancy = Protocol.packOccupancy(grid), supports = {}, destroyed = { grid:index(3, 0, 0) }, velocity = Vector3.zero })
		expect.equal(world.fighters[2].grid.count, grid.count)
		for _, d in world.fighters[2].view.model:GetDescendants() do
			if d:IsA("BasePart") then expect.equal(d.CanCollide, false) end
		end
		world:receive({ type = "status", id = 2, alive = false, missing = {} })
		expect.equal(world.fighters[2].view, nil, "the corpse is the server's")
		world:clear()
		expect.equal(#folder:GetChildren(), 0)
	end)
end
