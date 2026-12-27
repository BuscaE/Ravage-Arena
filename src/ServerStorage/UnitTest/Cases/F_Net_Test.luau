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
		return { id = id, pos = Vector3.new(70.5, 0.25, -30), yaw = 1.5, phase = 7, walk = 0.5, time = 12.5, vel = Vector3.new(-6.5, 0, 12), turn = -3.2, air = 0.75 }
	end
	-- The server is there and does not hang: it is a packet about fighter 2, whose motion(2) was at 10.
	local function heard(world, seq, now)
		local record = motion(2)
		record.time += now - 10
		world:motion({ seq = seq, time = now, records = { record } }, now)
	end
	-- false in `changes` stands for nil
	local function impact(changes)
		local m = { type = "impact", kind = "Parried", stamp = 1234, point = Vector3.new(12.5, 21.25, 120.125), direction = Vector3.new(0.6, 0, -0.8), power = 1, by = 3, on = 4, swing = 200, weapon = "Katana" }
		for k, v in changes or {} do m[k] = v or nil end
		return m
	end
	local function messages()
		local occupancy = buffer.create(75)
		buffer.fill(occupancy, 0, 0xAB)
		local supports = { { bone = 10, point = Vector3.new(1, 0, 0.5) } }
		local cracks = buffer.create(75)
		buffer.fill(cracks, 0, 0x11)
		return {
			{ type = "welcome", version = 1, yourId = 40000 },
			{ type = "spawn", id = 7, rev = 3, kit = "Humanoid", resolution = 1, occupancy = occupancy, cracks = cracks, supports = supports,
				missing = { "LeftArm" }, alive = true, weapon = "Sword", hand = "RightArm", motion = motion(7),
				time = 1000.25, startTime = 999.5, action = action(2, action(1)), grown = { startTime = 998.125, weapon = "Hammer", move = "Titan" }, side = "Players", safe = true, elite = false, held = { by = 9, limb = "RightArm", at = 1000.125 } },
			{ type = "body", id = 7, stamp = 100, by = 3, rev = 4, occupancy = occupancy, cracks = buffer.create(0), supports = supports, destroyed = { 1, 2, 65535 }, velocity = Vector3.new(1, 2, 3), pieces = 3, fates = cracks },
			{ type = "body", id = 7, stamp = 65535, rev = 5, occupancy = occupancy, cracks = cracks, supports = supports, destroyed = {}, velocity = Vector3.zero, flinch = { at = 12.25, yaw = -1.5, power = 0.5 } },
			{ type = "action", id = 7, time = 7, startTime = 7, action = { id = 4, kind = "Death", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0, duration = 0.75, yaw = 0.5 } },
			{ type = "action", id = 7, time = 5, startTime = 4.5, action = { id = 3, kind = "Guard", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0.1, duration = math.huge, releasedAt = 0.5 } },
			{ type = "action", id = 7, time = 6, startTime = 6 },
			{ type = "status", id = 7, stamp = 100, by = 3, alive = false, missing = { "Head" }, pieces = 2 },
			{ type = "equipped", id = 7, stamp = 100 },
			{ type = "removed", id = 7 },
			{ type = "shove", stamp = 9, velocity = Vector3.new(0, 0, -20) },
			{ type = "action", id = 7, time = 5, startTime = 4.5, action = { id = 5, kind = "Roll", weapon = "", limb = "", pitch = 0, startup = 0, duration = 0.5, yaw = -0.5, from = action(4), fromT = 0.25 } },
			{ type = "action", id = 7, time = 5, startTime = 4.5, action = { id = 6, kind = "Stagger", move = "Thrown", weapon = "", limb = "", pitch = 0, startup = 0, duration = 0.7, yaw = 1 } },
			{ type = "held", id = 7, stamp = 12, by = 9, held = { by = 9, limb = "LeftArm", at = 77.5 } }, { type = "held", id = 7, stamp = 13, by = 9, from = { pos = Vector3.new(1.5, 0, -2.25), yaw = -2.5, air = 4.75, t = 0.125 } },
			impact(),
			impact({ by = false, on = false, weapon = false, kind = "Quake", power = 0, point = Vector3.new(-9000.5, 1200, 0.25) }),
			{ type = "vitals", stamp = 77, stamina = 40, rest = 0.7, meters = { Katana = 1, Hammer = 0.5, Longsword = 0 } },
			{ type = "vitals", stamp = 77, stamina = 0, rest = 0, meters = {} },
			{ type = "refused", seq = 65535, reason = "stamina" },
			{ type = "refused", seq = 3, reason = "some reason nobody listed" },
			{ type = "grown", stamp = 901, id = 7, growth = { startTime = 100.5, weapon = "Hammer", move = "Titan" } },
			{ type = "grown", stamp = 902, id = 7 },
			{ type = "loadout", places = { "Katana", "Longsword", "Hammer" } }, { type = "loadout", places = {} },
			{ type = "stance", id = 7, side = "Players", safe = false, elite = true }, { type = "stance", id = 7, safe = true, elite = false },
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
		expect.equal(spawn.side, "Players"); expect.equal(spawn.safe, true); expect.equal(spawn.elite, false); expect.equal(spawn.held.by, 9); expect.equal(spawn.held.at, 1000.125)
		expect.near(spawn.motion.phase, 7 - 2 * math.pi, 1e-3, "phase is sent modulo a turn")
		local guard = Protocol.decode(Protocol.encode(messages()[6]))
		expect.equal(guard.action.duration, math.huge); expect.equal(guard.action.move, nil)
		local hit = Protocol.decode(Protocol.encode(messages()[4]))
		expect.equal(hit.flinch.at, 12.25); expect.equal(hit.flinch.yaw, -1.5); expect.equal(hit.flinch.power, 0.5)
		expect.equal(Protocol.decode(Protocol.encode(messages()[3])).flinch, nil)
		expect.equal(Protocol.decode(Protocol.encode(messages()[5])).action.yaw, 0.5)
		local rolled = Protocol.decode(Protocol.encode(messages()[12])).action
		expect.equal(rolled.kind, "Roll"); expect.equal(rolled.yaw, -0.5); expect.equal(rolled.weapon, ""); expect.equal(rolled.from.id, 4); expect.equal(rolled.fromT, 0.25); expect.equal(rolled.by, nil)
		expect.equal(Protocol.decode(Protocol.encode(messages()[13])).action.move, "Thrown")
		local seized = Protocol.decode(Protocol.encode(messages()[14]))
		expect.equal(seized.held.by, 9); expect.equal(seized.held.limb, "LeftArm"); expect.equal(seized.held.at, 77.5)
		local freed = Protocol.decode(Protocol.encode(messages()[15])); expect.equal(freed.by, 9); expect.equal(freed.held, nil)
		expect.equal(freed.from.pos, Vector3.new(1.5, 0, -2.25)); expect.equal(freed.from.yaw, -2.5); expect.equal(freed.from.air, 4.75); expect.equal(freed.from.t, 0.125)
		expect.equal(spawn.grown.move, "Titan"); expect.equal(spawn.grown.startTime, 998.125)
		return `an action is {buffer.len(Protocol.encode(messages()[5]))} B, one that blends out of another {buffer.len(Protocol.encode(messages()[12]))} B`
	end)

	t.test("protocol: a blow's message keeps its place, direction and the swing it belongs to, in 24 bytes", function()
		local m = Protocol.decode(Protocol.encode(impact()))
		expect.equal(buffer.len(Protocol.encode(impact())), 24)
		expect.near((m.point - Vector3.new(12.5, 21.25, 120.125)).Magnitude, 0, 1e-5); expect.near((m.direction - Vector3.new(0.6, 0, -0.8)).Magnitude, 0, 1e-3)
		expect.equal(m.kind, "Parried"); expect.equal(m.by, 3); expect.equal(m.on, 4); expect.equal(m.swing, 200); expect.equal(m.weapon, "Katana")
		m = Protocol.decode(Protocol.encode(impact({ by = false, on = false, weapon = false, swing = 1280 })))
		expect.equal(m.by, nil); expect.equal(m.on, nil); expect.equal(m.weapon, nil); expect.equal(m.swing, 0)
		for _, kind in Protocol.IMPACTS do
			for _, direction in { Vector3.yAxis, -Vector3.yAxis, Vector3.zero, Vector3.new(3, -4, 5) } do
				local back = Protocol.decode(Protocol.encode(impact({ kind = kind, direction = direction })))
				expect.equal(back.kind, kind)
				local want = if direction == Vector3.zero then Vector3.yAxis else direction.Unit
				expect.near((back.direction - want).Magnitude, 0, 1e-3, `direction {direction}`)
			end
		end
		-- what a client could not use never leaves the decoder
		local payload = Protocol.encode(impact())
		for _, bad in { 0, #Protocol.IMPACTS + 1, 255 } do
			local b = buffer.fromstring(buffer.tostring(payload))
			buffer.writeu8(b, 1, bad)
			expect.equal(Protocol.decode(b), nil, `impact kind {bad}`)
		end
		local b = buffer.fromstring(buffer.tostring(payload))
		buffer.writeu8(b, 23, #Protocol.WORDS + 1)
		expect.equal(Protocol.decode(b), nil, "a word nobody knows")
		for _, near in { 0, 65.5, 1766000000.123, 1766000032 } do
			for _, off in { 0, 0.07, -3, 20, -30 } do
				expect.near(Protocol.unstamp(Protocol.stamp(near + off), near), near + off, 0.0011, "time from two bytes")
			end
		end
	end)

	t.test("protocol: vitals say `ready` only when a meter is full, and stay within their ranges", function()
		local function trip(stamina, rest, meters) return Protocol.decode(Protocol.encode({ type = "vitals", stamp = 77, stamina = stamina, rest = rest, meters = meters })) end
		local v = trip(33.4, 0.7, { Longsword = 0.999, Katana = 1, Hammer = 0 })
		expect.near(v.stamina, 33.4, 0.002); expect.near(v.rest, 0.7, 1e-6)
		expect.truthy(v.meters.Longsword < 1 and v.meters.Longsword > 0.98, "nearly full is not full"); expect.equal(v.meters.Katana, 1); expect.equal(v.meters.Hammer, 0)
		v = trip(180, 9, { Longsword = 7, Katana = -1 })
		expect.equal(v.stamina, 100); expect.near(v.rest, 2.55, 1e-6); expect.equal(v.meters.Longsword, 1); expect.equal(v.meters.Katana, 0)
		local payload = Protocol.encode({ type = "vitals", stamp = 77, stamina = 50, rest = 0, meters = { Katana = 1, Hammer = 1, Longsword = 1 } })
		expect.equal(buffer.len(payload), 13); expect.equal(v.stamp, 77)
		buffer.writeu8(payload, 9, buffer.readu8(payload, 7))
		expect.equal(Protocol.decode(payload), nil, "the same meter twice")
		expect.equal(buffer.len(Protocol.encode({ type = "refused", seq = 9, reason = "stamina" })), 4)
	end)

	t.test("protocol: a name is one byte when it is known and travels as itself when it is not", function()
		local seen = {}
		for _, word in Protocol.WORDS do
			expect.truthy(not seen[word], `{word} is listed twice`)
			seen[word] = true
			expect.equal(Protocol.decode(Protocol.encode({ type = "equipped", id = 1, stamp = 0, weapon = word, hand = word })).weapon, word)
		end
		local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
		for id, w in Weapons.all do
			expect.truthy(seen[id], `weapon {id} is not in Protocol.WORDS`)
			for name in w.moves do
				expect.truthy(seen[name], `move {name} is not in Protocol.WORDS`)
				expect.truthy(table.find(Protocol.MOVES, name), `move {name} is not in Protocol.MOVES: nobody can ask for it`)
			end
		end
		for _, name in { "Zweihander", "x", string.rep("y", 32) } do
			local m = Protocol.decode(Protocol.encode({ type = "status", id = 1, stamp = 0, alive = true, missing = { name, "Head" } }))
			expect.equal(m.missing[1], name); expect.equal(m.missing[2], "Head")
		end
		-- one thing has one spelling
		local plain = buffer.tostring(Protocol.encode({ type = "equipped", id = 1, stamp = 0, weapon = "Sword" }))
		local spelled = buffer.fromstring(string.sub(plain, 1, 7) .. "\255\5Sword\0")
		expect.equal(Protocol.decode(spelled), nil, "a known word spelled out")
		for i, name in { "Slash", "Backslash", "Chop", "Kick", "Kesa", "Rise", "Crosscut", "Swing", "Smash", "AirSlash", "FlashDash", "Titan" } do
			expect.equal(Protocol.MOVES[i], name, "MOVES is append only")
		end
	end)

	t.test("protocol: a roll carries its direction, the facing and nothing else", function()
		for i = -16, 16 do
			local yaw = i / 16 * math.pi
			local payload = Protocol.encodeIntent({ seq = 5, kind = "Roll", move = 0, pitch = 0, yaw = yaw, facing = -yaw / 2 })
			expect.equal(buffer.len(payload), 5)
			local back = Protocol.decodeIntent(payload)
			expect.equal(back.kind, "Roll"); expect.equal(back.move, 0)
			local off = (back.yaw - yaw + math.pi) % (2 * math.pi) - math.pi
			expect.truthy(math.abs(off) <= math.rad(0.71), `{math.deg(off)} degrees off`)
			expect.truthy(back.yaw >= -math.pi and back.yaw <= math.pi)
			expect.near(back.facing, -yaw / 2, math.rad(0.71)); expect.equal(back.pitch, 0)
		end
		expect.equal(Protocol.decodeIntent(Protocol.encodeIntent({ seq = 5, kind = "Attack", move = 1, pitch = 0 })).facing, nil)
		expect.equal(Protocol.decodeIntent(Protocol.encodeIntent({ seq = 5, kind = "Feint", move = 0, pitch = 0 })).yaw, nil)
	end)

	t.test("protocol: intent and motion round trip, sizes as documented", function()
		local payload = Protocol.encodeIntent({ seq = 70000, kind = "Attack", move = 2, pitch = -33.4 })
		expect.equal(buffer.len(payload), 5)
		local i = Protocol.decodeIntent(payload)
		expect.equal(i.seq, 70000 % 65536); expect.equal(i.kind, "Attack"); expect.equal(i.move, 2); expect.equal(i.pitch, -33)
		expect.equal(Protocol.decodeIntent(Protocol.encodeIntent({ seq = 1, kind = "Equip", move = 3, pitch = 0 })).move, 3)
		for _, place in { 0, Protocol.MAX_LOADOUT + 1 } do
			expect.equal(Protocol.decodeIntent(Protocol.encodeIntent({ seq = 1, kind = "Equip", move = place, pitch = 0 })), nil, "no such place in a loadout")
		end
		expect.equal(Protocol.decodeIntent(Protocol.encodeIntent({ seq = 1, kind = "GuardUp", move = 1, pitch = 0 })), nil, "a guard names no move")
		local records = {}
		for k = 1, Protocol.MAX_MOTION do records[k] = motion(k) end
		local packet = Protocol.encodeMotion(9, 123.5, records)
		expect.truthy(buffer.len(packet) <= 1000, "fits an unreliable event")
		local back = Protocol.decodeMotion(packet)
		expect.equal(#back.records, Protocol.MAX_MOTION); expect.equal(back.time, 123.5)
		expect.near(back.records[1].yaw, 1.5, 1e-3); expect.near(back.records[1].walk, 0.5, 0.01)
		expect.equal(back.records[1].vel, Vector3.new(-6.5, 0, 12)); expect.near(back.records[1].turn, -3.2, 0.01); expect.equal(back.records[1].air, 0.75)
		for _, air in { -0.3, 0, 12.5, 200 } do -- a leg that gives, and a monster in mid leap
			local m = motion(1)
			m.air = air
			expect.near(Protocol.decodeMotion(Protocol.encodeMotion(1, 1, { m })).records[1].air, air, 0.004)
		end
		return `{Protocol.MAX_MOTION} records = {buffer.len(packet)} B`
	end)

	t.test("protocol: malformed input decodes to nil and never errors", function()
		local decoders = { Protocol.decode, Protocol.decodeIntent, Protocol.decodeMotion, Protocol.decodeHello, Protocol.decodeSeen }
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
		local nan = Protocol.encode({ type = "shove", stamp = 9, velocity = Vector3.zero })
		buffer.writef32(nan, 3, 0 / 0)
		expect.equal(Protocol.decode(nan), nil, "NaN")
	end)

	t.test("occupancy: one bit per voxel of the model, applying it removes exactly the missing cells, twice is harmless", function()
		local server, client = Mannequin.build(1, 0.3, 1), Mannequin.build(1, 0.3, 1)
		expect.equal(buffer.len(Protocol.packOccupancy(server)), math.ceil(server.count / 8))
		local gone = { server:index(3, 0, 0), server:index(5, 14, 1), server:index(10, 6, 2) }
		table.sort(gone)
		for _, idx in gone do server:damage(idx, 1) end
		local bits = Protocol.packOccupancy(server)
		local removed = Protocol.applyOccupancy(client, bits)
		expect.equal(table.concat(removed, ","), table.concat(gone, ","))
		expect.equal(client.count, server.count)
		expect.equal(#Protocol.applyOccupancy(client, bits), 0)
		expect.equal(Protocol.applyOccupancy(client, buffer.create(10)), nil, "wrong size")
		expect.equal(Protocol.applyOccupancy(client, buffer.create(75)), nil, "too long")
		expect.equal(client.count, server.count, "a bitmap that does not fit changes nothing")
	end)

	t.test("cracks: only damaged living voxels are marked, nothing is sent for an unhurt body", function()
		local server, client = Mannequin.build(1, 0.3, 100), Mannequin.build(1, 0.3, 100)
		expect.equal(buffer.len(Protocol.packCracks(server)), 0)
		local hurt, dead = server:index(3, 0, 0), server:index(5, 14, 1)
		server:damage(hurt, 40); server:damage(dead, 100)
		local bits = Protocol.packCracks(server)
		local fresh = Protocol.applyCracks(client, bits)
		expect.equal(#fresh, 1); expect.equal(fresh[1], hurt)
		expect.equal(#Protocol.applyCracks(client, bits), 0, "twice is harmless")
		expect.equal(client.count, 342, "a crack removes nothing")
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
		a.character.now.missing = { LeftArm = true }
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

	t.test("replicator: vitals and refusals reach the owner alone, blows reach everybody, growth is told once", function()
		local r, log, types = harness()
		local a, b = fighter(1), fighter(2)
		a.vitals = { stamina = 70, rest = 0.7, meters = { Katana = 0.5 } }
		b.vitals = { stamina = 100, rest = 0, meters = {} }
		r:spawned(a); r:spawned(b); r:assign("p", 1); r:assign("q", 2)
		r:vitals(a); r:flush()
		r:refused("p", 4, "stamina")
		expect.equal(#log, 0, "nobody is listening yet")
		r:ready("p")
		expect.equal(log[3].message.type, "vitals"); expect.near(log[3].message.stamina, 70, 0.01); expect.near(log[3].message.meters.Katana, 0.5, 0.005)
		expect.equal(types("p"), "welcome spawn vitals spawn", "a joiner learns where it stands")
		r:ready("q"); table.clear(log)
		r:flush()
		expect.equal(#log, 0, "nothing was spent")
		a.vitals.stamina = 40
		r:flush()
		expect.equal(#log, 0, "regeneration is the client's to work out")
		r:vitals(a); r:vitals(a); r:flush()
		expect.equal(#log, 1, "once for one step, and to its owner"); expect.equal(log[1].client, "p"); expect.near(log[1].message.stamina, 40, 0.01)
		table.clear(log)
		a.loadout = { "Katana", nil, "Hammer" }
		r:flush(); r:flush()
		expect.equal(#log, 1, "told once"); expect.equal(log[1].client, "p"); expect.equal(log[1].message.type, "loadout")
		expect.equal(log[1].message.places[1], "Katana"); expect.equal(log[1].message.places[2], nil); expect.equal(log[1].message.places[3], "Hammer")
		a.loadout[1] = nil
		r:flush(); expect.equal(log[2].message.places[1], nil, "dropped"); table.clear(log)
		r:refused("q", 9, "busy"); expect.equal(#log, 1); expect.equal(log[1].client, "q"); expect.equal(log[1].message.reason, "busy")
		table.clear(log)
		a.character.now.action = { id = 517, kind = "Attack", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0.2, duration = 0.7 }
		r:impact({ kind = "Flesh", point = Vector3.new(1, 2, 3), direction = Vector3.xAxis, power = 0.5, by = 1, on = 2, weapon = "Sword" })
		expect.equal(#log, 2, "both see it"); expect.equal(log[1].message.swing, 517 % 256, "the swing the attacker is making")
		expect.near(Protocol.unstamp(log[1].message.stamp, 101), 100, 0.002)
		r:impact({ kind = "Flesh", swing = 516, point = Vector3.zero, direction = Vector3.xAxis, power = 0.5, by = 1, weapon = "Sword" })
		expect.equal(log[3].message.swing, 516 % 256, "or the one the arena names")
		r:flush(); table.clear(log)
		b.growth = { weapon = "Hammer", move = "Titan", since = 5, t = 0 }
		r:flush(); r:flush()
		expect.equal(types("p"), "grown")
		r:ready("late")
		local spawn
		for _, e in log do if e.message.type == "spawn" and e.message.id == 2 then spawn = e.message end end
		expect.equal(spawn.grown.move, "Titan"); expect.equal(spawn.grown.startTime, 100)
		table.clear(log)
		b.growth = nil
		r:flush()
		expect.equal(log[1].message.growth, nil); expect.equal(types("p"), "grown")
	end)

	t.test("replicator: whom blows go past is told at once, once, and to whoever comes late", function()
		local r, log, types = harness()
		local a = fighter(1)
		a.side, a.safe = "Players", true
		r:spawned(a); r:ready("p")
		expect.equal(log[2].message.side, "Players"); expect.equal(log[2].message.safe, true); expect.equal(log[2].message.elite, false)
		table.clear(log)
		r:flush(); expect.equal(#log, 0, "nothing has changed")
		a.safe = nil
		r:flush(); r:flush()
		expect.equal(#log, 1, "told once"); expect.equal(log[1].message.type, "stance")
		expect.equal(log[1].message.safe, false); expect.equal(log[1].message.side, "Players")
		a.side = nil
		r:flush(); expect.equal(#log, 2); expect.equal(log[2].message.side, nil)
	end)

	t.test("request guard: move indices and pitch become a simulation request", function()
		local function to(kind, move) return RequestGuard.toRequest({ seq = 1, kind = kind, move = move, pitch = -45 }) end
		expect.equal(to("Attack", 2).move, "Backslash")
		expect.near(to("Attack", 2).pitch, -math.pi / 4, 1e-9)
		expect.equal(to("Attack", 4).move, "Kick")
		expect.equal(to("Feint", 0).move, nil)
		expect.equal(to("Equip", 3).place, 3); expect.equal(to("Equip", 3).move, nil, "a place, not a move")
		expect.equal(RequestGuard.toRequest({ seq = 1, kind = "Roll", move = 0, pitch = 0, yaw = 1.5 }).yaw, 1.5); expect.equal(to("Roll", 0).move, nil)
		for _, bad in { { "Attack", 0 }, { "Attack", #Protocol.MOVES + 1 }, { "Feint", 1 } } do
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
			return { type = "spawn", id = id, rev = 0, kit = "Humanoid", resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
				supports = {}, missing = {}, alive = true, weapon = "Sword", hand = "RightArm", motion = motion(id), time = 10, startTime = 10 }
		end
		world:receive({ type = "welcome", version = Protocol.VERSION, yourId = 1 })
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
		heard(world, 2, 10.5); world:render(10.5)
		expect.equal(world.fighters[2].state.action, served)
		-- a hit hangs for a moment, never runs backwards and is caught up with
		local two = world.fighters[2]
		local shown, last = two.state.actionT, two.state.actionT
		world:hold(2, 0.1)
		for i = 1, 60 do
			if i % 5 == 0 then heard(world, 2 + i, 10.5 + i / 100) end
			world:render(10.5 + i / 100)
			local t = two.state.actionT
			expect.truthy(t >= last - 1e-9, "never backwards"); last = t
			if i == 9 then expect.near(t, shown, 1e-6, "hangs") end
			if i == 31 then expect.near(t, shown + 0.31, 1e-6, "caught up") end
		end
		grid:damage(grid:index(3, 0, 0), 1)
		world:receive({ type = "body", id = 2, stamp = Protocol.stamp(11.1), by = 1, rev = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid), supports = {}, destroyed = { grid:index(3, 0, 0) }, velocity = Vector3.zero })
		expect.equal(world.fighters[2].grid.count, grid.count, "your own cut, at once")
		for _, d in world.fighters[2].view.model:GetDescendants() do
			if d:IsA("BasePart") then expect.equal(d.CanCollide, false) end
		end
		world:receive({ type = "status", id = 2, stamp = Protocol.stamp(11.2), alive = false, missing = {} })
		world:render(11.25)
		expect.truthy(world.fighters[2].view, "it has not died on this screen yet")
		world:render(11.28)
		expect.equal(world.fighters[2].view, nil, "the corpse is the server's")
		world:clear()
		expect.equal(#folder:GetChildren(), 0)
	end)

	-- A client that sees two bodies, itself (1) and another (2), without a server.
	local function watcher(options)
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local Humanoid = require(ReplicatedStorage.VoxelCore.Humanoid)
		local grid = Humanoid.build(1, 0.3, 1)
		local o = {
			parent = Instance.new("Folder"), pose = require(ReplicatedStorage.VoxelCore.Pose), kit = function() return Humanoid end,
			weapons = require(ReplicatedStorage.VoxelCore.Weapons), baseVoxelSize = 0.3, durability = 1,
		}
		for k, v in options or {} do o[k] = v end
		local world = ClientWorld.new(o)
		world:receive({ type = "welcome", version = Protocol.VERSION, yourId = 1 })
		for id = 1, 2 do
			world:receive({ type = "spawn", id = id, rev = 0, kit = "Humanoid", resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
				supports = {}, missing = {}, alive = true, weapon = "Sword", hand = "RightArm", motion = motion(id), time = 10, startTime = 10 })
		end
		world:motion({ seq = 1, time = 10, records = { motion(1), motion(2) } }, 10)
		return world, world.fighters[1]
	end
	local ROLL = require(ReplicatedStorage.VoxelCore.Locomotion).ROLL
	local function rolled(id, yaw) return { id = id, kind = "Roll", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0, duration = ROLL.time, yaw = yaw } end

	t.test("client world: your roll starts when you press, is confirmed without a jump, and is undone when it is refused", function()
		local refusals = {}
		local world, own = watcher({ refused = function(reason) table.insert(refusals, reason) end })
		world:render(10)
		expect.truthy(world:roll(0.5, 10, 7), "shown at once")
		expect.equal(own.state.action.kind, "Roll"); expect.equal(own.state.actionT, 0)
		world:render(10.1)
		world:receive({ type = "action", id = 1, time = 10.08, startTime = 10.05, action = rolled(9, 0.5) })
		expect.equal(own.state.action.id, 9); expect.equal(own.startTime, 10, "it keeps its own start")
		world:receive({ type = "refused", seq = 7, reason = "late" })
		expect.equal(own.state.action.id, 9, "a refusal of something already confirmed changes nothing")
		world:render(10 + ROLL.time + 0.01)
		expect.equal(own.state.action, nil, "and it ends")
		-- the end of the server's roll must not cut anything that came after
		expect.truthy(world:roll(0, 11, 8))
		world:receive({ type = "action", id = 1, time = 10.9, startTime = 10.9 })
		expect.equal(own.state.action.kind, "Roll", "the end of an earlier action")
		world:receive({ type = "refused", seq = 8, reason = "stamina" })
		expect.equal(own.state.action, nil, "undone at once"); expect.equal(refusals[1], "stamina"); expect.equal(#refusals, 1)
		-- out of a raised guard, which comes back when the server says no
		local guard = { id = 11, kind = "Guard", weapon = "Sword", move = "Left", limb = "RightArm", pitch = 0, startup = 0.12, duration = math.huge }
		world:receive({ type = "action", id = 1, time = 12, startTime = 12, action = guard })
		world:render(12.2)
		expect.truthy(world:roll(0, 12.2, 9)); expect.equal(own.state.action.from, guard, "it blends out of the guard")
		world:receive({ type = "refused", seq = 9, reason = "busy" })
		expect.equal(own.state.action, guard); expect.equal(own.startTime, 12)
		-- nobody answers
		world:roll(0, 13, 10)
		world:render(13.2); expect.equal(own.state.action.kind, "Roll")
		world:render(13.7); expect.truthy(own.state.action == nil or own.state.action.kind ~= "Roll", "given up")
	end)

	t.test("client world: what was begun is not given up while nothing at all is heard from the server, but not for ever either", function()
		-- until: when the last packet comes before the silence, back: when they come again. Returns when it was given up.
		local function given(silent, back)
			local world = watcher()
			local seq, gone = 0, nil
			for frame = 0, 60 * 4 do
				local now = 20 + frame / 60
				if (now < silent or now >= back) and frame % 3 == 0 then seq += 1; world:motion({ seq = seq, time = now, records = {} }, now) end
				if frame == 30 then world:render(now); expect.truthy(world:roll(0, now, 1)) end
				world:render(now)
				if frame > 30 and not gone and not world.fighters[1].predicted then gone = now - 20.5 end
			end
			return gone
		end
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local usual = given(math.huge, math.huge)
		expect.near(usual, ClientWorld.PREDICTION_TIMEOUT, 0.02, "heard, and not answered")
		expect.near(given(20.55, 20.62), usual, 1e-6, "a packet or two that are lost change nothing")
		expect.near(given(20.55, 21.45), usual + 0.9 - ClientWorld.QUIET, 0.08, "0.9 s of silence do not count")
		expect.near(given(20.55, math.huge), usual + ClientWorld.PATIENCE, 0.05, "a server that is gone")
	end)

	-- A server that hangs `length` seconds from `from` on, and somebody (2) who strikes there; the screen gets what it sends 30 ms
	-- later. o: seed, loss, jitter (of the motion packets), stop = after so many steps from the hang on the blow is stopped, grow =
	-- the weapon grows, first = "motion" or "action": which of the two is there first, each(world, now) after every frame.
	-- Returns the frames: when they were shown, by the server's time, how far along the action was there and here, and its beginning.
	local function hanging(from, length, o)
		o = o or {}
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local world = watcher()
		local other, random = world.fighters[2], Random.new(o.seed or 1)
		local mail, there, frames, begins = {}, { { at = 10, t = nil } }, {}, from - (o.before or 1.5) -- with a blow
		local now, server, clock, seq, since, action, t, id, grew = begins, begins, begins + 2.5, 1, 0, nil, 0, 20, nil
		local steps, slow = 0, nil
		local function post(at, list, m) table.insert(mail, { at = at, list = list, m = m }) end
		local function run(dt)
			local lived = math.min(dt, 0.1)
			clock += lived; t += lived; since += dt
			local lane = if o.first == "motion" then 0.001 else 0
			local function tell() post(server + 0.03 + lane, "receive", { type = "action", id = 2, time = server, startTime = server - t, action = action }) end
			if not action or t >= action.duration then
				id += 1; t = 0
				action = { id = id, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = 0, startup = 0.4, duration = 0.9 }
				tell()
				if o.grow then
					grew = server
					post(server + 0.03 + lane, "receive", { type = "grown", stamp = Protocol.stamp(server), id = 2, growth = { startTime = server, weapon = "Hammer", move = "Titan" } })
				end
			end
			if slow then
				steps += 1
				if steps == o.stop then action = table.clone(action); action.stopAt = t; action.duration = t + 0.3; tell() end
			end
			if since >= 1 / 30 - 1e-6 then
				since = math.min(since - 1 / 30, 1 / 30); seq += 1
				local at = server + 0.0004 -- a moment after the changes
				local record = motion(2); record.time = clock
				if random:NextNumber() >= (o.loss or 0) then
					post(at + 0.03 + (if o.first == "action" then 0.001 else 0) + random:NextNumber(0, o.jitter or 0), "motion", { seq = seq, time = at, records = { record } })
				end
			end
			table.insert(there, { at = server, t = t, id = action.id, strikes = action.startup })
		end
		for _ = 1, (from - begins + length + 0.7) * 60 do
			now += 1 / 60
			if now > from and now < from + length then
				slow = true
			else
				local dt = now - server; server = now
				run(dt)
			end
			table.sort(mail, function(a, b) return a.at < b.at end)
			while mail[1] and mail[1].at <= now do
				local one = table.remove(mail, 1)
				if one.list == "motion" then world:motion(one.m, now) else world:receive(one.m) end
			end
			world:render(now)
			local shown = now + world.offset - ClientWorld.DELAY
			local real = there[1]
			for i = #there, 1, -1 do if there[i].at <= shown + 1e-9 then real = there[i] break end end
			local a = other.state.action
			table.insert(frames, { shown = shown, here = other.state.actionT, id = a and a.id, stop = a and a.stopAt, start = other.startTime, there = real, grown = other.growth and shown - other.growth.startTime, grew = grew })
			if o.each then o.each(world, now, other) end
		end
		return frames
	end

	t.test("client world: without a hang of the server nothing about the blows of others is different, whatever the line", function()
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local stood, all = {}, 0
		for seed = 1, 6 do
			for k, line in { {}, { jitter = 0.02 }, { jitter = 0.05, loss = 0.05 }, { jitter = 0.03, loss = 0.15 } } do
				local o = table.clone(line); o.seed = seed
				-- a machine that takes 60 ms for a frame, once, does not hang either
				for _, length in { 0, 0.06 } do
					o.each = function(_, _, other) expect.equal(#other.gaps, 0) end
					for _, f in hanging(12, length, o) do
						stood[k], all = (stood[k] or 0) + (if f.id and f.here ~= math.max(0, f.shown - f.start) then 1 else 0), all + 1
					end
				end
			end
		end
		expect.equal(stood[1] + stood[2] + stood[3], 0, "not one frame")
		-- a line that loses every seventh packet has holes that nobody can tell from a hang
		expect.truthy(stood[4] <= all / 4 / 200, `{stood[4]} frames`)
		return `{stood[4]} of {all / 4} frames stood still on a line that loses 15 %, in holes of more than {ClientWorld.DELAY + 0.1} s; none on the others`
	end)

	t.test("client world: a blow that falls into a hang of the server is seen to strike when it strikes, and never goes back", function()
		local told = {}
		for _, length in { 0.15, 0.4, 0.9 } do
			local worst, most, lossy = 0, 0, 0
			for _, how in { {}, { first = "motion" }, { first = "action" }, { loss = 0.3, jitter = 0.02 }, { stop = 1 }, { stop = 1, first = "motion" }, { stop = 1, first = "action" }, { stop = 2, first = "action" }, { stop = 1, loss = 0.4, jitter = 0.03 } } do
				for phase = 1, 6 do -- wherever in the blow it begins
					local from = 12
					local o = table.clone(how); o.seed, o.before = phase, phase * 0.14
					local last
					for _, f in hanging(from, length, o) do
						if last and last.id == f.id then expect.truthy(f.here >= last.here - 0.02, `{length} s, {o.before} s into the blow: from {last.here} back to {f.here}`) end
						last = f
						if f.id and f.there.id == f.id then
							local off = f.here - f.there.t
							most = math.max(most, off)
							if f.shown >= from + length + 0.02 then
								if how.loss then lossy = math.max(lossy, math.abs(off)) else worst = math.max(worst, math.abs(off)) end
							end
						end
					end
				end
			end
			expect.truthy(worst < 0.035, `{length} s: {worst} s apart after the hang`) -- two steps of the server
			expect.truthy(lossy < 0.1, `{length} s: {lossy} s apart where the packet after the hang was lost`)
			expect.truthy(most < 0.1 + 0.035, `{length} s: {most} s ahead while it hangs`)
			table.insert(told, string.format("%.2f: %.3f/%.3f/%.3f", length, worst, lossy, most))
		end
		return `seconds apart, afterwards, with losses, and in it: {table.concat(told, ", ")}`
	end)

	t.test("client world: a weapon that hangs in something, and one that has grown, go on after the hang from where they were", function()
		for _, length in { 0.2, 0.4, 0.9 } do
			for phase = 0, 5 do
				local from, held, before = 12.3 + phase * 0.07, nil, nil
				hanging(from, length, { each = function(world, now, other)
					-- it is caught in the last moment before the screen stands still
					if not held and now >= from + require(ReplicatedStorage.VoxelNet.ClientWorld).DELAY + 0.02 then world:hold(2, 0.12); held = { at = other.state.actionT, id = other.state.action.id } end
					if held and other.state.action.id == held.id then
						expect.truthy(other.state.actionT >= held.at - 1e-9, `{length}: it goes back`)
						if before then expect.truthy(other.state.actionT - before < 0.06, `{length}: it jumps by {other.state.actionT - before}`) end
						before = other.state.actionT
					end
				end })
				for _, f in hanging(from, length, { grow = true }) do
					if f.grown and f.grew and f.shown >= from + length + 0.05 and f.there.id == f.id then expect.near(f.grown, f.there.t, 0.035, `{length}: the weapon grows with the fight`) end
				end
			end
		end
	end)

	t.test("client world: a roll waits for the body to be free by the server's rule; a committed blow or one leg refuse it", function()
		local CombatState = require(ReplicatedStorage.VoxelCore.CombatState)
		local world, own = watcher()
		world:render(10)
		world:predict("Slash", 0, 10, 1)
		local swing = own.state.action
		local length = swing.duration
		world:render(10.2)
		expect.truthy(not world:roll(0, 10.2, 2), "the blow comes first")
		expect.equal(world.wanted, nil)
		-- when does the recovery let go?
		local free = swing.startup
		while not CombatState.rollable(swing, free) do free += 0.005 end
		expect.truthy(free < length - 0.05, "before the swing is over")
		local late = 10 + free - 0.1
		world:receive({ type = "action", id = 1, time = 10.1, startTime = 10.05, action = { id = 3, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = 0, startup = 0.25, duration = length } })
		world:render(late)
		expect.truthy(world:roll(0.3, late, 3))
		expect.equal(own.state.action.kind, "Attack", "the swing goes on")
		world:render(10 + free - 0.01); expect.equal(own.state.action.kind, "Attack")
		world:render(10 + free + 0.005)
		expect.equal(own.state.action.kind, "Roll"); expect.equal(own.state.action.yaw, 0.3)
		-- early in the recovery: kept for a quarter of a second, not for ever
		world, own = watcher()
		world:receive({ type = "action", id = 1, time = 10, startTime = 10, action = { id = 3, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = 0, startup = 0.25, duration = 0.75 } })
		world:render(10 + free - 0.3)
		expect.truthy(world:roll(0, 10 + free - 0.3, 4)); world:render(10 + free + 0.005)
		expect.equal(own.state.action.kind, "Attack"); expect.equal(world.wanted, nil)
		-- out of a windup that could still be feinted
		world, own = watcher()
		world:render(10); world:predict("Slash", 0, 10, 1); world:render(10.05)
		expect.truthy(world:roll(0, 10.05, 2)); expect.equal(own.state.action.kind, "Roll"); expect.equal(own.state.action.from.kind, "Attack")
		world, own = watcher()
		own.state.missing = { LeftLeg = true }
		expect.truthy(not world:canRoll() and not world:roll(0, 10, 1), "a roll takes two legs")
		world, own = watcher()
		world:receive({ type = "action", id = 1, time = 10, startTime = 10, action = { id = 3, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = 0, startup = 0.25, duration = 0.75 } })
		world:render(10.7); world:roll(0, 10.7, 5)
		world:receive({ type = "refused", seq = 5, reason = "stamina" })
		world:receive({ type = "action", id = 1, time = 10.8, startTime = 10.8 })
		world:render(10.85)
		expect.equal(own.state.action, nil, "refused before it had begun")
	end)

	t.test("client world: another's blow is told when it arrives on this screen, your own at once", function()
		local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
		local told = {}
		local world = watcher({ impact = function(m) table.insert(told, m) end })
		world:render(10)
		local function blow(by, at) return { type = "impact", kind = "Flesh", stamp = Protocol.stamp(at), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = by, on = 1, swing = 1 } end
		world:receive(blow(1, 10)); world:render(10.001); expect.equal(#told, 1, "your own, in the next frame")
		world:receive(blow(2, 10)); world:receive(blow(nil, 10))
		world:render(10 + ClientWorld.DELAY - 0.01); expect.equal(#told, 1, "the blade is not there yet")
		world:render(10 + ClientWorld.DELAY + 0.01); expect.equal(#told, 3)
		world:render(11); expect.equal(#told, 3, "once each")
		world:receive(blow(2, 31)); world:render(11.01); expect.equal(#told, 4, "a clock that is wrong swallows nothing")
	end)

	t.test("client world: a parry stops both fighters for a beat, though it starts a new action in the same instant", function()
		local world
		world = watcher({ impact = function(m) world:hold(m.by, 0.1); world:hold(m.on, 0.1) end })
		world:render(10)
		local guard = { id = 11, kind = "Guard", weapon = "Sword", move = "Left", limb = "RightArm", pitch = 0, startup = 0.12, duration = math.huge }
		world:receive({ type = "action", id = 1, time = 9.9, startTime = 9.9, action = guard })
		world:receive({ type = "action", id = 2, time = 10, startTime = 10, action = { id = 12, kind = "Stagger", move = "Parried", weapon = "Sword", limb = "RightArm", pitch = 0, startup = 0, duration = 0.6 } })
		world:receive({ type = "impact", kind = "Parried", stamp = Protocol.stamp(10), point = Vector3.zero, direction = Vector3.xAxis, power = 1, by = 2, on = 1, swing = 1 })
		world:render(10.08)
		local parried, guarding = world.fighters[2].state, world.fighters[1].state
		expect.equal(parried.action.kind, "Stagger")
		local a, b = parried.actionT, guarding.actionT
		world:render(10.16)
		expect.near(world.fighters[2].state.actionT, a, 1e-6, "the one who was parried"); expect.near(world.fighters[1].state.actionT, b, 1e-6, "the one who parried")
		heard(world, 2, 10.7); world:render(10.7)
		expect.near(world.fighters[2].state.actionT, 0.63, 1e-6, "and it is made good")
	end)

	t.test("client world: a weapon's contact names each body once and tells armour from flesh", function()
		local world, own = watcher()
		world:receive({ type = "action", id = 1, time = 10, startTime = 10, action = { id = 3, kind = "Attack", weapon = "Sword", move = "Slash", limb = "RightArm", pitch = 0, startup = 0.25, duration = 0.75 } })
		local other = world.fighters[2]
		local function found(skip)
			for i = 0, 40 do
				world:render(10.25 + i * 0.004)
				-- the other body wherever the blade is now
				local tip = world:gripOf(own, "RightArm") * CFrame.new(0, 0, -2)
				local chest = other.corner * other.poses[1] * other.grid:center(other.grid:occupied()[1])
				other.corner = other.corner + (tip.Position - chest)
				local met = world:contact(own, skip)
				if met then return met.with, met.what end
			end
			return nil, nil
		end
		local struck, iron = found(nil)
		expect.truthy(struck == other, "touched"); expect.equal(iron, "Flesh")
		expect.equal(found({ [2] = true }), nil, "already counted")
		for _, idx in other.grid:occupied() do buffer.writeu8(other.grid.tough, idx, 200) end
		local _, armoured = found(nil)
		expect.equal(armoured, "Armor")
	end)

	t.test("own vitals: stamina runs on between messages, a roll is taken off at once and exactly once", function()
		local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
		local v = OwnVitals.new({ MAX = 100, REGEN = 22, DELAY = 0.7, ROLL = 30 })
		expect.equal(v:current(0), 100); expect.equal(v:meter("Katana"), 0); expect.equal(v:meter(nil), 0)
		v:receive({ stamina = 40, rest = 0.7, meters = { Katana = 1 } }, 10)
		expect.equal(v:meter("Katana"), 1)
		expect.near(v:current(10.7), 40, 1e-6, "it rests first"); expect.near(v:current(11.7), 62, 1e-6); expect.equal(v:current(30), 100)
		-- a roll: shown at once, the server's message changes nothing on screen
		v:receive({ stamina = 100, rest = 0, meters = {} }, 40)
		v:spend(5, 30, 41); expect.near(v:current(41), 70, 1e-6)
		v:receive({ stamina = 100, rest = 0, meters = { Katana = 0.5 } }, 41.05)
		expect.near(v:current(41.05), 70, 1e-6, "a message about something else does not give it back")
		v:receive({ stamina = 70, rest = 0.7, meters = {} }, 41.1)
		expect.near(v:current(41.1), 70, 1e-6, "not taken twice")
		-- two quick ones, the first refused
		v:spend(6, 30, 41.2); v:spend(7, 30, 41.3)
		expect.near(v:current(41.3), 10, 1e-6); expect.truthy(not v:affords(30, 41.3)); expect.truthy(v:affords(11, 41.3), "a close call is the server's")
		v:refused(6); v:refused(99)
		expect.near(v:current(41.3), 40, 1e-6)
		expect.near(v:current(43), 70 + (43 - 41.8) * 22, 1e-6, "never answered, forgotten")
		expect.equal(#v.pending, 0)
	end)

	local Wire = require(game:GetService("ServerStorage").UnitTest.Wire)
	local lookOf, session, played = Wire.lookOf, Wire.session, Wire.player

	local function walking(i)
		local x, z, walked = (i % 4) * 12, (i // 4) * 12, i * 0.7
		local function frame(u)
			local phase = u % 12
			local out = phase < 6
			return CFrame.new(x + (if out then phase else 12 - phase), 0, z) * CFrame.Angles(0, if out then -math.pi / 2 else math.pi / 2, 0)
		end
		return frame(walked), function(dt) walked += dt * 6; return frame(walked) end
	end

	-- Pairs facing each other, swinging in turn and edging in and out.
	local function fighting(i)
		local pair, side = (i - 1) // 2, (i - 1) % 2
		local x, z, clock = pair * 14, 0, 0
		local base = if side == 0 then CFrame.new(x, 0, z + 1.9) else CFrame.new(x, 0, z - 1.9) * CFrame.Angles(0, math.pi, 0)
		return base, function(dt)
			clock += dt
			return base * CFrame.new(0, 0, 0.5 * math.sin(clock * 2 + i))
		end
	end
	local MOVES = { "Slash", "Backslash", "Chop" }
	local function swing(S, i, f)
		if (S.steps + i * 17) % 40 == 0 then
			local n = (S.steps // 40 + i)
			S.arena:request(f, { kind = "Attack", move = MOVES[n % 3 + 1], pitch = math.rad(({ -35, -20, -8, 5 })[n % 4 + 1]) })
		end
	end

	local LIMBS = { "LeftArm", "RightArm", "LeftLeg", "RightLeg" }

	t.test("client world: a blade is seen to touch the body it cuts, and nothing when it falls short", function()
		for _, case in { { gap = 3.2, hits = true }, { gap = 9, hits = false } } do
			local S = session(2, { place = function(i)
				return if i == 1 then CFrame.new(0, 0, 0) else CFrame.new(0, 0, -case.gap) * CFrame.Angles(0, math.pi, 0)
			end })
			S.join("a")
			local world = S.clients.a.world
			S.step()
			expect.truthy(S.arena:request(S.fighters[1], { kind = "Attack", move = "Slash", pitch = -0.1 }))
			local seen, at, cut = false, nil, false
			for _ = 1, 60 do
				S.step()
				local f = world.fighters[S.fighters[1].id]
				local action = f.state.action
				if action and f.state.actionT >= action.startup and f.state.actionT <= action.startup + 0.16 then
					local met = world:contact(f)
					if met then
						seen, at = true, at or f.state.actionT - action.startup
						expect.equal(met.with.id, S.fighters[2].id)
					end
				end
				cut = cut or S.arena.world.destroyedTotal > 0
			end
			expect.equal(cut, case.hits, "cut"); expect.equal(seen, case.hits, "seen")
			S.destroy()
		end
	end)

	t.test("client world: a wound appears with the blade that made it, on every screen and at any latency", function()
		-- Two clients per latency: one only watches, one is the victim. When does the blade first touch on screen, when is
		-- the body cut, when does the struck body react?
		for _, case in {
			{ latency = 0, weapon = "Sword", move = "Slash" }, { latency = 0.05, weapon = "Sword", move = "Slash" },
			{ latency = 0.12, weapon = "Sword", move = "Slash" }, { latency = 0.05, weapon = "Hammer", move = "Swing", staggers = true },
		} do
			local latency = case.latency
			local S = session(2, { weapon = case.weapon, place = function(i)
				return if i == 1 then CFrame.new(0, 0, 0) else CFrame.new(0, 0, -3.2) * CFrame.Angles(0, math.pi, 0)
			end })
			S.join("watcher", latency); S.join("victim", latency); S.join("attacker", latency)
			for _ = 1, 20 do S.step() end
			local striker, struck = S.fighters[1], S.fighters[2]
			S.clients.victim.world.yourId, S.clients.attacker.world.yourId = struck.id, striker.id
			local whole = struck.character.structure.grid.count
			expect.truthy(S.arena:request(striker, { kind = "Attack", move = case.move, pitch = -0.1 }))
			local cutAt, seen = nil, { watcher = {}, victim = {}, attacker = {} }
			for _ = 1, 60 do
				S.step()
				if not cutAt and struck.character.structure.grid.count < whole then cutAt = S.clock end
				for name, c in S.clients do
					local w, at = c.world, seen[name]
					local a, b = w.fighters[striker.id], w.fighters[struck.id]
					local action = a.state.action
					if not at.wound and b.grid.count < whole then at.wound = S.clock end
					if not at.touch and action and action.kind == "Attack" and a.state.actionT >= action.startup and w:contact(a) then at.touch = S.clock end
					if not at.stagger and b.state.action and b.state.action.kind == "Stagger" then at.stagger = S.clock end
				end
			end
			expect.truthy(cutAt, "the server cut")
			local label = `{case.weapon}, latency {latency}`
			for _, name in { "watcher", "victim" } do
				local at = seen[name]
				expect.truthy(at.wound and at.touch, `{label}: {name} saw it`)
				expect.truthy(at.wound >= at.touch, `{label}: {name} sees the blade first ({at.touch} then {at.wound})`)
				expect.truthy(at.wound - at.touch < 0.1, `{label}: {name} does not wait for the wound`)
				expect.near(at.wound, cutAt + 0.07 + latency, 0.034, `{label}: {name} on the timeline of the others`)
			end
			expect.equal(seen.victim.stagger ~= nil, case.staggers == true, `{label}: staggers`)
			if case.staggers then
				expect.near(seen.victim.stagger, seen.victim.wound, 0.034, `{label}: the victim staggers with the wound`)
			end
			expect.near(seen.attacker.wound, cutAt + latency, 0.02, `{label}: your own blow shows as soon as it is known`)
			-- severed pieces, which the engine brings, follow the same rule
			local stamp = Protocol.stamp(cutAt)
			local now = cutAt + latency
			expect.near(S.clients.watcher.world:wait(stamp, struck.id, striker.id, now), 0.07, 0.02, `{label}: a piece waits for the blade`)
			expect.near(S.clients.victim.world:wait(stamp, struck.id, striker.id, now), 0.07, 0.02, `{label}: also your own limb`)
			expect.equal(S.clients.attacker.world:wait(stamp, struck.id, striker.id, now), 0, `{label}: not what you cut off`)
			expect.equal(S.clients.victim.world:wait(stamp, struck.id, nil, now), 0, `{label}: nor what fell from you by itself`)
			expect.equal(S.clients.watcher.world:wait(Protocol.stamp(now + 20), struck.id, nil, now), 0, `{label}: a wrong clock hides nothing`)
			S.destroy()
		end
	end)

	t.test("client world: the server's word on a blow comes due as the blade touches, for watchers, victim and attacker", function()
		local Feedback = require(ReplicatedStorage.VoxelNet.Feedback)
		local notes = {}
		for _, case in {
			{ weapon = "Sword", move = "Slash", guess = "Flesh", latency = 0.05 }, { weapon = "Longsword", move = "Slash", guess = "Flesh", latency = 0.12 },
			{ weapon = "Hammer", move = "Swing", guess = "Crush", latency = 0.05 },
		} do
			local S = session(2, { weapon = case.weapon, place = function(i)
				return if i == 1 then CFrame.new(0, 0, 0) else CFrame.new(0, 0, -3) * CFrame.Angles(0, math.pi, 0)
			end })
			S.join("watcher", case.latency); S.join("attacker", case.latency)
			for _ = 1, 20 do S.step() end
			local striker = S.fighters[1]
			S.clients.attacker.world.yourId = striker.id
			expect.truthy(S.arena:request(striker, { kind = "Attack", move = case.move, pitch = -0.1 }))
			local touched, seen, shows, heard = {}, Feedback.seen(), 0, 0
			for _ = 1, 70 do
				S.step()
				for name, c in S.clients do
					local f = c.world.fighters[striker.id]
					local a = f.state.action
					if a and a.kind == "Attack" then
						if name == "attacker" then seen:swing(f.startTime, a.id) end
						if not touched[name] and f.state.actionT >= a.startup and c.world:contact(f) then
							touched[name] = S.clock
							if name == "attacker" and seen:guess(S.fighters[2].id, case.guess) then shows += 1 end
						end
					end
				end
				local told = S.clients.attacker.told
				while heard < #told do
					heard += 1
					local e = told[heard].e
					if seen:fact(e.swing, e.on, e.kind) ~= "Known" and e.kind == case.guess then shows += 1 end
				end
			end
			local label = `{case.weapon} at {case.latency}`
			local function first(name)
				local told = S.clients[name].told
				expect.truthy(told[1], `{label}: {name} was told`)
				return told[1]
			end
			local w, a = first("watcher"), first("attacker")
			expect.truthy(touched.watcher and touched.attacker, `{label}: both saw it touch`)
			expect.near(w.at, touched.watcher, 0.034, `{label}: a watcher hears it as the blade is seen to touch`)
			expect.equal(a.e.kind, case.guess, `{label}: the guess was right`)
			expect.equal(shows, 1, `{label}: the attacker is shown the contact once`)
			expect.truthy(touched.attacker <= a.at + 0.034, `{label}: and not later than the server's word`)
			table.insert(notes, string.format("%s: watcher %+.0f ms, attacker saw it %.0f ms before the answer", label, (w.at - touched.watcher) * 1000, (a.at - touched.attacker) * 1000))
			S.destroy()
		end
		return table.concat(notes, "; ")
	end)

	t.test("end to end: a roll starts in the frame it is asked for, goes its distance, and the server agrees at any latency", function()
		local notes = {}
		for _, latency in { 0, 0.05, 0.1, 0.15 } do
			local P = played(latency, { place = function() return CFrame.new(0, 0, 0) end })
			local label = `{latency * 1000} ms each way`
			P.run(0.5)
			local start, before = P.position, #P.frames
			expect.truthy(P.roll(0), label)
			P.run(0.05 + latency)
			expect.equal(P.frames[before + 1].kind, "Roll", `{label}: on screen in the next frame`)
			expect.truthy((P.frames[before + 3].position - start).Magnitude > 0.3, `{label}: and moving`)
			expect.near(P.vitals:current(P.S.clock), 70, 0.5, `{label}: paid at once`)
			P.run(1.2)
			-- no jump when the answer comes: the roll's own time runs on evenly until it is over
			local rolled = 0
			for i = before + 2, #P.frames do
				local a, b = P.frames[i - 1], P.frames[i]
				if a.kind == "Roll" and b.kind == "Roll" then
					expect.near(b.t - a.t, 1 / 60, 1e-6, `{label}: its time runs evenly`)
					rolled += 1
				elseif b.kind == "Roll" then
					expect.truthy(false, `{label}: it started twice`)
				end
				local step = (b.position - a.position).Magnitude
				expect.truthy(step < 0.45, `{label}: no leap, {step}`)
			end
			expect.near(rolled / 60, 0.55, 0.04, `{label}: as long as it should be`)
			local went = P.position - start
			expect.near(went.Magnitude, 7, 0.15, `{label}: distance`); expect.truthy(went.Z > 6.8, `{label}: backwards`)
			expect.equal(P.guard.rejected, 0, `{label}: the server accepted every step ({P.guard.why})`)
			expect.near((P.fighter.character.now.frame.Position - P.position).Magnitude, 0, 0.02, `{label}: both have it in the same place`)
			expect.near(P.vitals:current(P.S.clock), P.fighter.vitals.stamina, 0.5, `{label}: and the same stamina`)
			expect.equal(#P.refusals, 0)
			table.insert(notes, string.format("%.0f ms: %.2f studs", latency * 1000, went.Magnitude))
			P.S.destroy()
		end
		return table.concat(notes, ", ")
	end)

	t.test("end to end: rolls follow a walk without a stop, run out of stamina together with the server, and a refused one is taken back", function()
		local P = played(0.06, { place = function() return CFrame.new(0, 0, 0) end })
		P.wish = Vector3.new(0, 0, -1)
		P.run(0.6)
		for i = 1, 3 do
			expect.truthy(P.vitals:affords(30, P.S.clock), `roll {i}`)
			expect.truthy(P.roll(math.pi), `roll {i} is shown`)
			P.run(0.62)
		end
		expect.truthy(not P.vitals:affords(30, P.S.clock), "the client knows it is out of breath")
		expect.truthy(P.fighter.vitals.stamina < 30, "and so does the server")
		expect.equal(#P.refusals, 0); expect.equal(P.guard.rejected, 0, tostring(P.guard.why))
		-- a client that asks all the same
		local start = P.position
		P.wish = Vector3.zero
		P.run(0.3)
		start = P.position
		expect.truthy(P.fighter.vitals.stamina < 28, `too little for a roll: {P.fighter.vitals.stamina}`)
		expect.truthy(P.roll(0)); P.run(0.4)
		expect.equal(P.refusals[1], "stamina"); expect.equal(P.frames[#P.frames].kind, nil, "taken back")
		local gone = (P.position - start).Magnitude
		expect.truthy(gone < 3, `it had gone {gone} studs`)
		P.run(0.5)
		expect.near((P.fighter.character.now.frame.Position - P.position).Magnitude, 0, 0.05, "both have it in the same place again")
		P.S.destroy()
		return string.format("a refused roll had gone %.2f studs at 60 ms each way", gone)
	end)

	t.test("end to end: when a roll dodges a blow that is seen coming, and everybody is told", function()
		-- lead: how long before the blade is seen to be live the player presses.
		local function dodge(latency, lead)
			local P = played(latency, { fighters = 2, weapon = "Longsword", place = function(i)
				return if i == 1 then CFrame.new(0, 0, 0) else CFrame.new(0, 0, -3) * CFrame.Angles(0, math.pi, 0)
			end })
			P.S.join("watcher", 0.05)
			P.run(0.4)
			local me, foe = P.fighter, P.S.fighters[2]
			local whole = me.character.structure.grid.count
			expect.truthy(P.S.arena:request(foe, { kind = "Attack", move = "Slash", pitch = -0.1 }))
			for _ = 1, 60 do
				local s = P.world.fighters[foe.id].state
				if s.action and s.action.kind == "Attack" and s.actionT >= s.action.startup - lead then break end
				P.step()
			end
			P.roll(math.pi / 2); P.run(0.8)
			local evaded = { me = 0, watcher = 0 }
			for name in evaded do
				for _, told in P.S.clients[name].told do
					if told.e.kind == "Evaded" and told.e.on == me.id then evaded[name] += 1 end
				end
			end
			local unhurt = me.character.structure.grid.count == whole
			P.S.destroy()
			return unhurt, evaded
		end
		local notes = {}
		for _, latency in { 0.02, 0.08 } do
			local from, to, told = nil, nil, 0
			local row = {} -- E: evaded, o: out of its reach, +: it cut before the roll began and the rest was evaded, x: hit
			for lead = 0.4, -0.01, -0.04 do -- the windup is 0.26 s: the first few are all pressed as it is first seen
				local unhurt, evaded = dodge(latency, lead)
				if unhurt then from, to = from or lead, lead end
				table.insert(row, if unhurt then (if evaded.me > 0 then "E" else "o") elseif evaded.me > 0 then "+" else "x")
				expect.equal(evaded.me, evaded.watcher, `{latency}, {lead}: everybody is told the same`)
				expect.truthy(evaded.me <= 1, `{latency}, {lead}: once at most`)
				told += evaded.me
			end
			expect.truthy(from, `{latency}: it can be dodged`)
			-- The latest press that still saves the body, as it stands, so that it does not get worse unseen. It is NOT good:
			-- of a windup of 0.26 s it leaves 0.1 s to react in, 0.06 s on the slow connection. Nobody dodges this on sight.
			expect.truthy(to <= (if latency < 0.05 then 0.16 else 0.2) + 1e-6, `{latency}: the latest press that works is {to} s before the blade is live`)
			expect.truthy(told > 0, `{latency}: a dodge is told`)
			table.insert(notes, string.format("%.0f ms each way: %.0f to %.0f ms before the blade is live on screen (400 down to 0 in steps of 40: %s)", latency * 1000, from * 1000, to * 1000, table.concat(row)))
		end
		return table.concat(notes, "; ")
	end)

	t.test("end to end: a wave is seen to pass a body as that body is cut, by who sent it and by who watches", function()
		local Waves = require(ReplicatedStorage.VoxelNet.Waves)
		local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
		local AIR = Weapons.all.Longsword.moves.AirSlash
		local notes = {}
		for _, latency in { 0.03, 0.08 } do
			local P = played(latency, { fighters = 3, weapon = "Longsword", place = function(i)
				return if i == 1 then CFrame.new(0, 0, 0) else CFrame.new(0, 0, if i == 2 then -10 else -20) * CFrame.Angles(0, math.pi, 0)
			end })
			P.S.join("watcher", 0.05)
			P.run(0.4)
			local screens = {}
			for _, name in { "me", "watcher" } do screens[name] = { waves = Waves.new(), done = 0, passed = {}, cut = {}, most = 0 } end
			P.fighter.vitals.meters.Longsword = 1
			local seq = P.press({ kind = "Attack", move = table.find(Protocol.MOVES, "AirSlash"), pitch = 0 })
			expect.truthy(P.world:predict("AirSlash", 0, P.S.clock, seq))
			local sent = false
			for _ = 1, 100 do
				P.step()
				local own = P.world.fighters[P.fighter.id]
				local a = own.state.action
				if a and a.kind == "Attack" and not sent and P.S.clock >= own.startTime + a.startup then
					sent = true
					local from = Weapons.muzzle(own.state.frame, own.grid.sy * own.grid.voxelSize, a.pitch)
					screens.me.waves:launch(P.fighter.id, nil, from.Position, from.LookVector, own.startTime + a.startup, AIR.ultimate)
				end
				for name, screen in screens do
					local told = P.S.clients[name].told
					while screen.done < #told do
						screen.done += 1
						local e = told[screen.done].e
						screen.waves:told(e, AIR.ultimate, name == "me", P.S.clock)
						if e.kind == "Flesh" or e.kind == "Heavy" then screen.cut[e.on] = screen.cut[e.on] or P.S.clock end
					end
					screen.most = math.max(screen.most, #screen.waves.list)
					screen.waves:frame(P.S.clock, function(frame)
						for i = 2, 3 do
							local f = P.S.fighters[i]
							if frame.Position.Z <= f.character.now.frame.Position.Z then screen.passed[f.id] = screen.passed[f.id] or P.S.clock end
						end
					end)
				end
			end
			for name, screen in screens do
				expect.equal(screen.most, 1, `{name}: one wave`)
				for i = 2, 3 do
					local id = P.S.fighters[i].id
					local label = `{name}, body {i} at {latency * 1000} ms`
					expect.truthy(screen.passed[id] and screen.cut[id], label)
					local after = screen.cut[id] - screen.passed[id]
					-- others see both together; who sent it hears of the cut one way later
					expect.truthy(after > -0.05 and after < (if name == "me" then latency + 0.05 else 0.04), `{label}: cut {after} s after the wave has passed`)
					table.insert(notes, string.format("%s %+.0f", label, after * 1000))
				end
			end
			P.S.destroy()
		end
		return "ms from passing to the cut: " .. table.concat(notes, "; ")
	end)

	t.test("replicator: a severed piece is marked once with its owner, the striker and the time", function()
		local clock = 5
		local r = Replicator.new({ send = function() end, sendMotion = function() end }, function() return clock end)
		local function at(id, x)
			return { id = id, character = { now = { frame = CFrame.new(x, 0, 0) } } }
		end
		r.fighters = { { fighter = at(11, 0) }, { fighter = at(12, 4) }, { fighter = at(13, 4.5) } }
		local folder = Instance.new("Folder")
		local function piece(x)
			local m, p = Instance.new("Model"), Instance.new("Part")
			p.CFrame = CFrame.new(x, 1, 0); p.Parent = m; m.PrimaryPart = p; m.Parent = folder
			return m
		end
		local limb = piece(4.4)
		r:damaged({ id = 12 }, { 1 }, Vector3.zero, 11)
		r:mark(folder)
		expect.equal(limb:GetAttribute("Of"), 12, "the one who was struck, not the one who stands nearer")
		expect.equal(limb:GetAttribute("By"), 11); expect.equal(limb:GetAttribute("Stamp"), Protocol.stamp(5))
		clock = 6
		r:mark(folder)
		expect.equal(limb:GetAttribute("Stamp"), Protocol.stamp(5), "once")
		r.destroyed, r.by = {}, {}
		local dropped = piece(0.5)
		r:mark(folder)
		expect.equal(dropped:GetAttribute("Of"), 11); expect.equal(dropped:GetAttribute("By"), nil)
	end)

	-- A client shows every body exactly as the server had it at the moment the client is showing: not later, or the blade
	-- trails behind its wounds, and not earlier. A snapshot is never older than the moment of joining.
	local function agree(S, c, label)
		local at = math.max(S.clock + (c.world.offset or 0) - 0.07, c.joined)
		local then_ = S.history[1]
		for _, h in S.history do
			if h.time <= at + 1e-6 then then_ = h end
		end
		for _, f in S.arena.fighters do
			local shown, look = c.world.fighters[f.id], then_.looks[f.id]
			expect.truthy(shown, `{label}: fighter {f.id} known`)
			expect.equal(shown.alive, look.alive, `{label}: {f.id} alive`)
			if not look.alive then
				expect.equal(shown.view, nil, `{label}: {f.id} corpse not drawn twice`)
				continue
			end
			local now = look
			expect.truthy(buffer.tostring(Protocol.packOccupancy(shown.grid)) == look.occupancy, `{label}: {f.id} occupancy`)
			expect.equal(shown.state.weapon, now.weapon, `{label}: {f.id} weapon`)
			expect.equal(shown.state.hand, now.hand, `{label}: {f.id} hand`)
			if shown.view and now.weapon and now.hand then
				-- The client draws the weapon from the grips of its one solve: the same frame kit.grip would give.
				local limb = shown.kit.limbs[now.hand]
				if shown.weapon then
					local direct = shown.corner * shown.poses[limb.lower] * shown.kit.grip(shown.state, now.hand, 0.3)
					expect.near((shown.weapon.PrimaryPart.CFrame.Position - direct.Position).Magnitude, 0, 1e-3, `{label}: {f.id} weapon`)
				end
			end
			for _, name in LIMBS do
				expect.equal(shown.state.missing[name] == true, now.missing[name] == true, `{label}: {f.id} missing {name}`)
			end
			expect.equal(#shown.state.supports, #now.supports, `{label}: {f.id} supports`)
			for k, p in now.supports do
				local q = shown.state.supports[k]
				expect.equal(q.bone, p.bone, `{label}: support bone`)
				expect.near((q.point - p.point).Magnitude, 0, 1e-5, `{label}: support point`)
			end
		end
	end

	-- Farthest any voxel of a client's body is from where the server had it at the instant the client is showing.
	local function poseError(S, c, f)
		local shown = c.world.fighters[f.id]
		if not shown or not shown.view then return nil end
		local Pose = require(ReplicatedStorage.VoxelCore.Pose)
		local at = S.clock + (c.world.offset or 0) - 0.07
		local history = S.history
		local a, b
		for k = #history, 1, -1 do
			if history[k].time <= at then a, b = history[k], history[k + 1] or history[k]; break end
		end
		if not a or not a.states[f.id] or not b.states[f.id] then return nil end
		local state = if b.time > a.time then Pose.mix(a.states[f.id], b.states[f.id], (at - a.time) / (b.time - a.time)) else a.states[f.id]
		local corner, poses = f.character:solve(state)
		local worst = 0
		local grid = shown.grid
		for _, idx in grid:occupied() do
			local bone, p = buffer.readu8(grid.bone, idx), grid:center(idx)
			local server = corner * (poses[bone] or CFrame.identity) * p
			local client = shown.corner * (shown.poses[bone] or CFrame.identity) * p
			worst = math.max(worst, (server - client).Magnitude)
		end
		return worst, state
	end

	local function percentile(list, q)
		table.sort(list)
		return list[math.max(1, math.ceil(#list * q))] or 0
	end

	t.test("end to end: two fighters fight, every client agrees, late joiner too", function()
		local S = session(2, { place = fighting, think = swing })
		local Support = require(game:GetService("ServerStorage").UnitTest.Support)
		S.join("early")
		S.join("slow", 0.1)
		local errors = { walk = {}, act = {} }
		local function run(seconds)
			for _ = 1, math.round(seconds * 60) do
				S.step()
				for name, c in S.clients do
					if name ~= "slow" then agree(S, c, `{name} step {S.steps}`) end
				end
				for _, f in S.fighters do
					local worst, state = poseError(S, S.clients.early, f)
					if worst then table.insert(if state.action then errors.act else errors.walk, worst) end
				end
			end
		end
		run(3)
		S.join("late")
		agree(S, S.clients.late, "on joining")
		run(2)
		local a, b = S.fighters[1], S.fighters[2]
		local cutByCombat = (342 - a.character.structure.grid.count) + (342 - b.character.structure.grid.count)
		expect.truthy(cutByCombat > 0, "the fight damaged someone")
		local function sever(f, cells)
			if f.character.active then Support.cutCells(S.arena.world, f.character.structure, cells) end
		end
		sever(a, Support.slab(2, 11, 0, 2, 12, 2)) -- left arm at the shoulder
		run(1)
		sever(b, Support.slab(3, 5, 0, 4, 5, 2)) -- left leg at the hip: hopping
		run(1)
		sever(b, Support.slab(8, 11, 0, 8, 12, 2)) -- sword arm
		run(1)
		sever(a, Support.slab(4, 13, 0, 6, 13, 2)) -- neck
		run(1)
		expect.truthy(not a.status.alive, "beheaded")
		-- The delayed client converges once the fight stops and its queue drains.
		for _, f in S.fighters do f.character.drive = nil end
		local slow = S.clients.slow
		for _ = 1, 90 do
			S.arena:step(1 / 60); S.clock += 1 / 60; S.replicator:step(1 / 60)
			for _, c in S.clients do
				while c.queue[1] and c.queue[1].at <= S.clock do
					local m = table.remove(c.queue, 1)
					if m.motion then c.world:motion(Protocol.decodeMotion(m.payload), S.clock) else c.world:receive(Protocol.decode(m.payload)) end
				end
			end
		end
		agree(S, slow, "100 ms client at the end")
		S.destroy()
		return string.format("cut by swords %d voxels; voxel error walking p50 %.3f p99 %.3f max %.3f studs, during actions p50 %.3f p99 %.3f max %.3f (%d, %d samples)",
			cutByCombat, percentile(errors.walk, 0.5), percentile(errors.walk, 0.99), percentile(errors.walk, 1),
			percentile(errors.act, 0.5), percentile(errors.act, 0.99), percentile(errors.act, 1), #errors.walk, #errors.act)
	end)

	t.test("bandwidth: payload bytes per client, walking and fighting", function()
		local lines = {}
		for _, case in { { "walking", walking, nil }, { "fighting", fighting, swing } } do
			for _, count in { 2, 8, 16 } do
				local S = session(count, { place = case[2], think = case[3] })
				S.join("c")
				local c = S.clients.c
				local joined = c.bytes
				for _ = 1, 30 do S.step() end
				joined = c.bytes
				for _ = 1, 120 do S.step() end -- two seconds; the test stays inside the runner's time limit
				local damaged = 0
				for _, f in S.fighters do damaged += 342 - f.character.structure.grid.count end
				if case[3] then expect.truthy(damaged > 0, "cuts happened") end
				table.insert(lines, string.format("%s %d: %.2f KB/s (%d voxels lost)", case[1], count, (c.bytes - joined) / 2 / 1024, damaged))
				S.destroy()
			end
		end
		return table.concat(lines, "; ")
	end)

	t.test("multiplayer checks: each one fails when what it guards is broken", function()
		local Checks = require(game:GetService("ServerStorage").UnitTest.MultiplayerChecks)
		local function body(changes)
			local b = { alive = true, occupancy = "abc", missing = "LeftArm", weapon = "Sword", hand = "RightArm" }
			for k, v in changes or {} do b[k] = v end
			return b
		end
		expect.equal(#Checks.compare({ ["1"] = body() }, { ["1"] = body() }), 0, "identical")
		for _, change in { { alive = false }, { occupancy = "abd" }, { missing = "" }, { weapon = "Kick" }, { hand = "LeftArm" } } do
			expect.equal(#Checks.compare({ ["1"] = body() }, { ["1"] = body(change) }), 1, "one field off")
		end
		expect.equal(Checks.compare({ ["1"] = body() }, {})[1], "1 absent")
		expect.equal(Checks.compare({}, { ["2"] = body() })[1], "2 ghost")

		local walk, jump = {}, {}
		for i = 0, 60 do
			table.insert(walk, { t = i / 60, p = Vector3.new(12 * i / 60, 0, 0) })
			table.insert(jump, { t = i / 60, p = Vector3.new(if i == 30 then 100 else 0, 0, 0) })
		end
		expect.truthy(Checks.excess(walk, 14.4, 9.7) <= 0, "honest walking is inside the range")
		expect.truthy(Checks.excess(jump, 14.4, 9.7) > 80, "one teleported sample is caught")
		local fast = {}
		for i = 0, 180 do table.insert(fast, { t = i / 60, p = Vector3.new(36 * i / 60, 0, 0) }) end
		expect.truthy(Checks.excess(fast, 14.4, 9.7) > 0, "triple speed is caught")

		-- The real guard stays within the limit the flood check uses, and a missing guard would not.
		local RequestGuard = require(game:GetService("ServerStorage").VoxelLab.Net.RequestGuard)
		local guard, passed = RequestGuard.new(), 0
		for i = 1, 300 do
			if guard:accept("c", Protocol.encodeIntent({ seq = i, kind = "Attack", move = 1, pitch = 0 }), i / 300) then
				passed += 1
			end
		end
		local limit = Checks.allowed(1, RequestGuard.BURST, RequestGuard.RATE)
		expect.truthy(passed >= 1 and passed <= limit, "guarded flood passes")
		expect.truthy(300 > limit, "unguarded flood would fail")
	end)

	t.test("multiplayer phases: a partial run is named as one", function()
		local Checks = require(game:GetService("ServerStorage").UnitTest.MultiplayerChecks)
		local run, header, unknown = Checks.phases(nil)
		expect.equal(header, "all phases")
		expect.truthy(run.fight and run.join and run.leave and run.cheat and run.traffic and run.rides and run.leaps and #unknown == 0)
		run, header, unknown = Checks.phases({ "cheat" })
		expect.equal(header, "PARTIAL: ran cheat, NOT run rides+fight+join+leave+traffic+leaps")
		expect.truthy(run.cheat and not run.fight)
		run, header = Checks.phases(nil, 6)
		expect.equal(header, "all phases + crowd")
		run, header = Checks.phases({ "crowd" }, 6)
		expect.equal(header, "PARTIAL: ran crowd, NOT run rides+fight+join+leave+cheat+traffic+leaps")
		expect.truthy(run.crowd and not run.fight)
		run, header, unknown = Checks.phases({ "chaet" })
		expect.equal(unknown[1], "chaet")
		expect.equal(header, "PARTIAL: ran no phase, NOT run rides+fight+join+leave+cheat+traffic+leaps")
	end)

	t.test("multiplayer rides: a ride is measured by its way, its time and what it comes back", function()
		local Checks = require(game:GetService("ServerStorage").UnitTest.MultiplayerChecks)
		local samples = {}
		for i = 0, 20 do
			table.insert(samples, { t = 5 + i / 20, p = Vector3.new(math.min(i, 9), i % 3, 0) })
		end
		local far, time, back = Checks.ride(samples)
		expect.equal(far, 9); expect.near(time, 0.45, 1e-6); expect.equal(back, 0)
		table.insert(samples, { t = 7, p = Vector3.new(6, 0, 0) })
		far, time, back = Checks.ride(samples)
		expect.equal(far, 9); expect.equal(back, 3)
		expect.equal((Checks.ride({})), 0)
		-- the server goes the same way 0.1 s later, and stops half a stud short or not at all
		local shown, server = {}, {}
		for i = 0, 40 do
			table.insert(shown, { t = 0, clock = 100 + i / 20, p = Vector3.new(math.min(i, 9), 0, 0) })
			table.insert(server, { t = 0, clock = 100.1 + i / 20, p = Vector3.new(math.min(i, 8.5), 0, 0) })
		end
		local behind, rest = Checks.behind(server, shown, 1)
		expect.near(behind, 0.05, 1e-6); expect.near(rest, 0.5, 1e-6)
		server[41].p = Vector3.new(3, 0, 0)
		behind, rest = Checks.behind(server, shown, 1)
		expect.near(behind, 1.7, 1e-6); expect.near(rest, 6, 1e-6)
		expect.equal((Checks.behind({}, shown, 1)), 0)
	end)

	t.test("end to end: a held guard moved from Left to High is drawn like the server's", function()
		local function facing(i)
			return if i == 1 then CFrame.new(0, 0, 4) else CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0)
		end
		local S = session(2, { place = facing })
		S.join("early")
		local f = S.fighters[1]
		local worst, samples = 0, 0
		local function run(steps)
			for _ = 1, steps do
				S.step()
				agree(S, S.clients.early, `step {S.steps}`)
				local err = poseError(S, S.clients.early, f)
				if err then
					worst, samples = math.max(worst, err), samples + 1
				end
			end
		end
		local function guard(line)
			local ok, why = S.arena:request(f, { kind = "GuardUp", move = line, pitch = 0 })
			expect.truthy(ok, `guard {line}: {why}`)
		end
		local function shown(client)
			return S.clients[client].world.fighters[f.id].state.action
		end
		run(10)
		guard("Left")
		run(30)
		expect.equal(shown("early").move, "Left")
		guard("High")
		expect.equal(f.character.now.action.move, "High", "the server moved the line")
		run(3) -- the blade is on its way
		S.join("late")
		run(30)
		expect.equal(shown("early").move, "High")
		expect.equal(shown("late").move, "High")
		agree(S, S.clients.late, "late joiner")
		local late = poseError(S, S.clients.late, f)
		expect.truthy(samples > 50 and late, "measured")
		expect.truthy(math.max(worst, late) < 0.05, `guard drawn {math.max(worst, late)} studs from the server's`)
		S.destroy()
		return string.format("max %.4f studs over %d samples", math.max(worst, late), samples)
	end)

	-- The multiplayer leaver asked for swings for six seconds and got none. Which states could do that?
	t.test("a fighter swings again out of every state a stop can leave it in; without its sword arm it cannot", function()
		local CombatState = require(ReplicatedStorage.VoxelCore.CombatState)
		local Support = require(game:GetService("ServerStorage").UnitTest.Support)
		local S = session(1, { place = function() return CFrame.new() end })
		local f = S.fighters[1]
		local function wait(seconds)
			for _ = 1, math.round(seconds * 60) do S.step() end
		end
		local function ask(kind, move)
			return S.arena:request(f, { kind = kind, move = move, pitch = 0 }, 0.001)
		end
		local states = {
			["held guard"] = function() ask("GuardUp"); wait(1) end,
			["guard just lowered"] = function() ask("GuardUp"); wait(0.5); ask("GuardDown") end,
			["guard raised during a windup"] = function() ask("Attack", "Slash"); wait(0.05); ask("GuardUp") end,
			["swing with another buffered"] = function() ask("Attack", "Slash"); wait(0.3); ask("Attack", "Backslash") end,
			["swing stopped by a clash"] = function()
				ask("Attack", "Slash"); wait(0.3)
				CombatState.interrupt(f.machine, { kind = "Clash" }, S.arena.clock)
			end,
			["feinted"] = function() ask("Attack", "Slash"); wait(0.05); ask("Feint") end,
		}
		for name, enter in states do
			wait(2)
			enter()
			local started = false
			for n = 1, 40 do -- as the leaver does: a request every 0.15 s
				ask("Attack", if n % 2 == 0 then "Slash" else "Backslash")
				wait(0.15)
				local action = f.machine.action
				started = started or (action ~= nil and action.kind == "Attack")
			end
			expect.truthy(started, `{name}: a swing starts`)
		end
		wait(2)
		Support.cutCells(S.arena.world, f.character.structure, Support.slab(8, 11, 0, 8, 12, 2)) -- sword arm
		wait(0.5)
		local ok, why = ask("Attack", "Slash")
		expect.equal(ok, false, "no sword arm")
		expect.equal(f.character.now.weapon, nil)
		S.destroy()
		return `without the sword arm: refused "{why}"`
	end)

	t.test("client: a body that is only drawn has every box where a welded one has it, in any pose and after a cut", function()
		local VoxelView = require(ReplicatedStorage.VoxelCore.VoxelView)
		local Pose = require(ReplicatedStorage.VoxelCore.Pose)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local worst = 0
		for _, name in { "Player", "Brute" } do
			local kit = require(ReplicatedStorage.VoxelCore.Kit).get(name)
			local grid, rig = kit.build(1, 0.3, 100)
			local center = Pose.center(grid.sx, grid.sz, grid.voxelSize)
			local s = Pose.rest(CFrame.new(300, 50, 300) * CFrame.Angles(0, 1, 0), rig.supports)
			local corner, poses = Pose.solve(kit, rig, center, s)
			local welded = VoxelView.new("Welded", corner, "Greedy", true, folder, poses)
			local drawn = VoxelView.new("Drawn", corner, "Drawn", true, folder, poses)
			welded:cover(grid, grid:occupied()); drawn:cover(grid, grid:occupied())
			local function same()
				expect.equal(drawn.boxCount, welded.boxCount)
				for _, idx in grid:occupied() do
					local a, b = welded.owner[idx].part, drawn.owner[idx].part
					expect.equal(a.Size, b.Size); expect.equal(a.Color, b.Color)
					worst = math.max(worst, (a.CFrame.Position - b.CFrame.Position).Magnitude, (a.CFrame.LookVector - b.CFrame.LookVector).Magnitude)
				end
			end
			same()
			for i = 1, 3 do
				s.frame *= CFrame.new(0.3, 0, -0.5) * CFrame.Angles(0, 0.4, 0)
				s.phase += 1.3; s.walk = 1; s.vel = Vector3.new(0, 0, -8); s.time += 0.4
				corner, poses = Pose.solve(kit, rig, center, s)
				welded:setPoses(corner, poses); drawn:setPoses(corner, poses)
				same()
				if i == 1 then
					local gone = {}
					for k, idx in grid:occupied() do
						if k % 9 == 0 then grid:damage(idx, 255); table.insert(gone, idx) end
					end
					welded:refresh(grid, gone); drawn:refresh(grid, gone)
				end
			end
		end
		folder:Destroy()
		expect.truthy(worst < 2e-3, `off by {worst}`)
		return `largest difference {worst}`
	end)
end
