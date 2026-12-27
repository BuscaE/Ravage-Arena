-- Fighters behind a simulated connection: the real arena, replicator, codec, client world and movement guard, with latency
-- instead of remotes. For tests and benches. No physics.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = game:GetService("ServerStorage").VoxelLab.Net
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Replicator = require(Net.Replicator)

local Wire = {}

-- What of a fighter is told by messages and must be the same on every screen.
function Wire.lookOf(f)
	local now = f.character.now
	return {
		alive = f.status.alive and f.character.active, occupancy = buffer.tostring(Protocol.packOccupancy(f.character.structure.grid)),
		weapon = now.weapon, hand = now.hand, missing = now.missing, supports = now.supports,
	}
end

-- The whole server path without sockets: a real Arena, the real Replicator, its bytes decoded by real ClientWorlds.
-- options: place(i) -> frame, drive?; weapon; think(S, i, fighter) every step; spawn(i, frame) -> Arena.SpawnOptions and
-- kit(name) for bodies other than the plain one; hidden: keep the bodies' parts apart from the loose ones.
function Wire.session(count, options)
	local Core = ReplicatedStorage.VoxelCore
	local Pose = require(Core.Pose)
	local Humanoid = require(Core.Humanoid)
	local Weapons = require(Core.Weapons)
	local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
	local Arena = require(game:GetService("ServerStorage").VoxelLab.Arena)
	local folder = Instance.new("Folder")
	folder.Parent = workspace
	-- options.pieces: as in the game, only what came off lies in the folder, and is marked
	local arena = Arena.new(folder, { looseCubes = false, hidden = if options.pieces then Instance.new("Camera") else nil, spread = options.spread })
	local S = { arena = arena, clock = 100, clients = {}, fighters = {}, history = {}, steps = 0 }
	local function deliver(client, payload, motionPacket)
		local c = S.clients[client]
		c.bytes += buffer.len(payload)
		table.insert(c.queue, { at = S.clock + c.latency, payload = payload, motion = motionPacket })
	end
	local replicator = Replicator.new({
		send = function(client, payload) deliver(client, payload, false) end,
		sendMotion = function(client, payload) deliver(client, payload, true) end,
	}, function() return S.clock end)
	S.replicator = replicator
	arena.listener = {
		spawned = function(f) replicator:spawned(f) end,
		removed = function(f) replicator:removed(f) end,
		damaged = function(f, cells, velocity, by) replicator:damaged(f, cells, velocity, by) end,
		impact = function(e) replicator:impact(e) end,
		vitals = function(f) replicator:vitals(f) end,
		dropped = function(f, model) replicator:dropped(f, model) end,
	}
	S.folder = folder
	local function receive(c)
		while c.queue[1] and c.queue[1].at <= S.clock + 1e-9 do
			local m = table.remove(c.queue, 1)
			if m.motion then
				local packet = Protocol.decodeMotion(m.payload)
				assert(packet, "motion decodes")
				c.world:motion(packet, S.clock)
			else
				local message = Protocol.decode(m.payload)
				assert(message, "message decodes")
				c.world:receive(message)
			end
		end
	end
	function S.join(name, latency)
		local view = Instance.new("Folder")
		local told = {} -- blows as they came due on this screen
		S.clients[name] = {
			told = told, latency = latency or 0, queue = {}, bytes = 0, view = view,
			world = ClientWorld.new({
				parent = view, pose = Pose, weapons = Weapons, kit = options.kit or function() return Humanoid end,
				baseVoxelSize = 0.3, durability = 1, impact = function(e) table.insert(told, { at = S.clock, e = e }) end,
			}),
		}
		replicator:ready(name)
		S.clients[name].joined = S.clock
		receive(S.clients[name]) -- with no latency the snapshots are there at once
	end
	function S.step(dt)
		dt = dt or 1 / 60
		for i, f in S.fighters do
			if options.think then options.think(S, i, f) end
		end
		S.clock += dt
		arena:step(dt)
		if options.pieces then replicator:mark(folder, arena.world.structures) end
		replicator:step(dt)
		local states, looks = {}, {}
		for _, f in S.fighters do states[f.id], looks[f.id] = f.character.now, Wire.lookOf(f) end
		table.insert(S.history, { time = S.clock, states = states, looks = looks })
		S.steps += 1
		for _, c in S.clients do
			receive(c)
			c.world:render(S.clock)
		end
	end
	for i = 1, count do
		local frame, drive = options.place(i)
		local f = arena:spawn(if options.spawn then options.spawn(i, frame) else { kit = Humanoid, frame = frame, weapon = options.weapon or "Sword" })
		if drive then f.character.drive = drive end
		S.fighters[i] = f
	end
	function S.destroy()
		arena:clear()
		folder:Destroy()
	end
	return S
end

-- One player with a connection: keys go up and messages come down with this latency, the capsule is moved by the client
-- as Mover does and accepted by the server as PlayerBinding does. P.travel(dt, action, actionT): how far it goes, in place of that. options.pinned: a roll does not carry the body.
function Wire.player(latency, options)
	local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
	local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
	local Vitals = require(ReplicatedStorage.VoxelCore.Vitals)
	local MovementGuard, PlayerBinding, RequestGuard = require(Net.MovementGuard), require(Net.PlayerBinding), require(Net.RequestGuard)
	local S = Wire.session(options.fighters or 1, options)
	local f = S.fighters[1]
	local root = { CFrame = f.character.now.frame + Vector3.new(0, MovementGuard.ROOT_HEIGHT, 0), AssemblyLinearVelocity = Vector3.zero }
	local guard = MovementGuard.new(root.CFrame.Position, 0)
	local clock, up, P = 0, {}, { S = S, fighter = f, guard = guard, refusals = {}, wish = Vector3.zero, position = f.character.now.frame.Position, frames = {}, seq = 0 }
	local follow = PlayerBinding.follow(S.arena, f, guard)
	f.character.drive = function(dt)
		clock += dt
		local state = f.character.now
		-- options.drawn: the capsule arrives as over a real connection, drawn out to this many studs/s at the most
		local arrived = P.arrived
		if arrived then
			local to = arrived.Position - root.CFrame.Position
			root.CFrame = arrived.Rotation + root.CFrame.Position + (if to.Magnitude > options.drawn * dt then to.Unit * options.drawn * dt else to)
		end
		local studs, seconds = PlayerBinding.ride(state.action)
		if studs > 0 then guard:grant(state.action.id, studs, seconds, clock) end
		if options.old then return guard:step(root, clock, PlayerBinding.speedFor(f.status, state.action, state.actionT), nil, false) end
		return follow:step(dt, { root = root, now = clock, speedCap = PlayerBinding.speedFor(f.status, state.action, state.actionT), hop = false, advance = f.machine.advance })
	end
	S.replicator:assign("me", f.id)
	S.join("me", latency)
	local c = S.clients.me
	P.client, P.world, P.vitals = c, c.world, OwnVitals.new(Vitals)
	local receive = c.world.receive
	c.world.receive = function(self, m)
		if m.type == "vitals" then P.vitals:receive(m, Protocol.unstamp(m.stamp, S.clock)); P.told = m; return end
		if m.type == "refused" then P.vitals:refused(m.seq); table.insert(P.refusals, m.reason) end
		receive(self, m)
	end
	local face = Locomotion.yawOf(f.character.now.frame.LookVector, 0)
	local legs = Locomotion.new(face)
	function P.press(intent)
		P.seq += 1
		intent.seq = P.seq
		local payload = Protocol.encodeIntent(intent)
		table.insert(up, { at = S.clock + latency, run = function()
			local heard = Protocol.decodeIntent(payload)
			if heard.facing then follow.facing = { yaw = heard.facing, at = clock } end
			local ok, why = S.arena:request(f, RequestGuard.toRequest(heard), 2 * latency)
			if not ok then S.replicator:refused("me", heard.seq, why or "") end
		end })
		return P.seq
	end
	function P.roll(yaw)
		local seq = P.press({ kind = "Roll", move = 0, pitch = 0, yaw = yaw, facing = face })
		local shown = c.world:roll(yaw, S.clock, seq)
		if shown then P.vitals:spend(seq, Vitals.ROLL, S.clock) end
		return shown
	end
	function P.step()
		local dt = 1 / 60
		local own = c.world.fighters[f.id]
		if own then
			local action, t = own.state.action, S.clock - own.startTime
			local moved = if P.travel then P.travel(dt, action, math.max(0, t)) else Locomotion.step(legs, Locomotion.params("Humanoid"), { wish = P.wish, face = face, mode = "Normal", action = action, actionT = math.max(0, t) + dt }, dt)
			P.position += if options.pinned then Vector3.zero else moved
			face = P.face or face -- a test may turn it
			c.world:moveOwn(CFrame.new(P.position) * CFrame.Angles(0, face, 0), dt, 0)
		end
		local at = CFrame.new(P.position + Vector3.new(0, MovementGuard.ROOT_HEIGHT, 0)) * CFrame.Angles(0, face, 0)
		table.insert(up, { at = S.clock + latency + (options.behind or 0), run = function()
			if options.drawn then P.arrived = at else root.CFrame = at end
		end })
		table.sort(up, function(a, b) return a.at < b.at end)
		while up[1] and up[1].at <= S.clock + 1e-9 do table.remove(up, 1).run() end
		S.step(dt)
		local drawn = c.world.fighters[f.id]
		local s = if drawn then drawn.state else {}
		table.insert(P.frames, { clock = S.clock, kind = s.action and s.action.kind, t = s.actionT, position = P.position })
	end
	function P.run(seconds) for _ = 1, math.round(seconds * 60) do P.step() end end
	return P
end

return Wire
