--!strict
-- Turns fighter state into wire messages. It reads fighters and never changes them.
--
-- Changes are found by comparing each fighter with what was last sent, after the simulation step, so no combat code
-- has to remember to announce them. A client is sent nothing until it says it is listening; then it gets one
-- snapshot per fighter, and from that moment the same reliable stream of changes as everyone else.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)

local Replicator = {}
Replicator.__index = Replicator

Replicator.MOTION_INTERVAL = 1 / 30

export type Transport = {
	send: (client: any, payload: buffer) -> (),
	sendMotion: (client: any, payload: buffer) -> (),
}

type Sent = {
	fighter: any, rev: number, gridRevision: number, count: number, occupancy: buffer, cracks: buffer,
	action: any, flinch: any, supports: any, missing: any, alive: boolean, weapon: string?, hand: string?, look: string?,
	growth: any, grown: Protocol.Growth?, -- the fighter's own record, and what was told of it
	vitals: boolean, -- something was spent or earned since the owner was told
	side: string?, safe: boolean, elite: boolean,
	held: Protocol.Held?,
	loadout: string?, -- what the owner was last told it carries
}
type Fields = {
	transport: Transport, clock: () -> number,
	fighters: { Sent }, clients: { any }, owner: { [number]: any }, ownId: { [any]: number },
	destroyed: { [number]: { number } }, velocity: { [number]: Vector3 }, by: { [number]: number }, -- since the last flush
	struck: { [number]: { [number]: boolean } }, -- all destroyed cells, not only those that are listed
	pieces: { [number]: number }, -- pieces that came off a fighter
	marked: number?, -- when pieces were last marked: what is told of the same blows bears the same time
	droppers: { [Instance]: number }, -- whose a dropped weapon was, until it is marked
	unbuilt: { [Instance]: boolean }, -- marked pieces that have not said yet how many parts they have
	seq: number, since: number,
}
export type Replicator = typeof(setmetatable({} :: Fields, Replicator))

function Replicator.new(transport: Transport, clock: () -> number): Replicator
	return setmetatable({
		transport = transport, clock = clock, fighters = {}, clients = {}, owner = {}, ownId = {},
		destroyed = {}, velocity = {}, by = {}, struck = {}, pieces = {}, marked = nil, droppers = {}, unbuilt = setmetatable({}, { __mode = "k" }) :: any, seq = 0, since = 0,
	} :: Fields, Replicator)
end

local function missingLimbs(f: any): { string }
	local list: { string } = {}
	for name, gone in f.character.now.missing or {} do
		if gone then
			table.insert(list, name)
		end
	end
	table.sort(list)
	return list
end

-- Whether clients still draw it as a posed body. The dead count until the world lets go of them.
local function alive(f: any): boolean
	return f.character.active ~= false and (f.status == nil or f.status.alive or f.character.structure.standing == true)
end

local function motion(f: any): Protocol.Motion
	local s = f.character.now
	local look = s.frame.LookVector
	return {
		id = f.id, pos = s.frame.Position, yaw = math.atan2(-look.X, -look.Z), phase = s.phase, walk = s.walk, time = s.time,
		vel = s.vel or Vector3.zero, turn = s.turn or 0, air = s.air or 0,
	}
end

local function broadcast(self: Replicator, message: Protocol.Message)
	if #self.clients == 0 then
		return
	end
	local payload = Protocol.encode(message)
	for _, client in self.clients do
		self.transport.send(client, payload)
	end
end

-- For the owner only: where their stamina and meters stand. What regenerates from here on the client works out itself.
local function sendVitals(self: Replicator, sent: Sent)
	local f = sent.fighter
	local client = self.owner[f.id]
	if client ~= nil and f.vitals and table.find(self.clients, client) then
		sent.vitals = false
		self.transport.send(client, Protocol.encode({ type = "vitals", stamp = Protocol.stamp(self.clock()), stamina = f.vitals.stamina, rest = f.vitals.rest, meters = f.vitals.meters }))
	end
end

-- The same for what it carries, whenever that is not what the owner was last told.
local function sendLoadout(self: Replicator, sent: Sent)
	local f = sent.fighter
	local client = self.owner[f.id]
	if client == nil or not f.loadout or not table.find(self.clients, client) then
		return
	end
	local list = ""
	for place = 1, Protocol.PLACES do
		list ..= `{f.loadout[place] or ""}/`
	end
	if list ~= sent.loadout then
		sent.loadout = list
		self.transport.send(client, Protocol.encode({ type = "loadout", places = f.loadout }))
	end
end

local function snapshot(self: Replicator, sent: Sent): Protocol.Spawn
	local f = sent.fighter
	local s = f.character.now
	local now = self.clock()
	return {
		type = "spawn", id = f.id, rev = sent.rev, kit = f.kitName or "Humanoid", resolution = f.character.resolution or 1,
		occupancy = sent.occupancy, cracks = sent.cracks, supports = s.supports or {}, missing = missingLimbs(f), alive = alive(f),
		weapon = s.weapon, hand = s.hand, motion = motion(f),
		time = now, startTime = now - (s.actionT or 0), action = s.action, grown = sent.grown,
		side = sent.side, safe = sent.safe, elite = sent.elite, held = sent.held,
		skin = f.skin, look = sent.look,
	}
end

local function find(self: Replicator, id: number): (Sent?, number?)
	for i, sent in self.fighters do
		if sent.fighter.id == id then
			return sent, i
		end
	end
	return nil, nil
end

function Replicator.spawned(self: Replicator, f: any)
	if find(self, f.id) then
		return
	end
	local s = f.character.now
	local grid = f.character.structure.grid
	local sent: Sent = {
		fighter = f, rev = 0, gridRevision = grid.revision, count = grid.count,
		occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid), action = s.action, flinch = s.flinch, supports = s.supports,
		missing = s.missing, alive = alive(f), weapon = s.weapon, hand = s.hand, look = f.character.look, growth = nil, grown = nil, vitals = true, loadout = nil,
		side = f.side, safe = f.safe == true, elite = f.elite == true, held = f.character.held,
	}
	table.insert(self.fighters, sent)
	broadcast(self, snapshot(self, sent))
end

function Replicator.removed(self: Replicator, f: any)
	local _, i = find(self, f.id)
	if not i then
		return
	end
	table.remove(self.fighters, i)
	local client = self.owner[f.id]
	if client ~= nil then
		self.ownId[client] = nil
		self.owner[f.id] = nil
	end
	self.destroyed[f.id], self.velocity[f.id], self.by[f.id], self.struck[f.id] = nil :: any, nil :: any, nil :: any, nil :: any
	broadcast(self, { type = "removed", id = f.id })
end

-- Pieces the engine replicates by itself (severed parts, corpses, dropped weapons) are marked with when they came off, whom
-- they belonged to and whose blow it was, so that clients can show them together with the wound. Call before flushing.
-- structures: those of the world, which know whose they were and what they wear. Anything else belongs to whoever was struck
-- nearest to it since the last flush, or else to the nearest fighter.
function Replicator.mark(self: Replicator, folder: Instance, structures: { any }?)
	local now = self.clock()
	self.marked = now
	local sources: { [Instance]: { of: number?, skin: string? } }? = nil
	local function sourceOf(piece: Instance): (number?, string?)
		if not sources then
			local all: { [Instance]: { of: number?, skin: string? } }, ids: { [number]: number } = {}, {}
			for _, sent in self.fighters do
				local s = sent.fighter.character.structure
				if s then
					ids[s.source] = sent.fighter.id
				end
			end
			for _, s in structures or {} do
				all[s.view.model] = { of = ids[s.source], skin = if s.grid.look then s.grid.look.skin else nil }
			end
			sources = all
		end
		local source = (sources :: { [Instance]: { of: number?, skin: string? } })[piece]
		if source then
			return source.of, source.skin
		end
		return nil, nil
	end
	-- A piece whose parts are still being made (World.build) belongs to the cut of this step all the same: it is counted and stamped now, and
	-- says how many parts it has when it comes into the world.
	local pieces: { Instance } = folder:GetChildren()
	for _, s in structures or {} do
		if s.building then
			table.insert(pieces, s.view.model)
		end
	end
	local function count(piece: Instance)
		local parts = 0
		for _, child in piece:GetChildren() do
			parts += if child:IsA("BasePart") then 1 else 0
		end
		piece:SetAttribute(Protocol.PIECE.parts, parts)
	end
	for _, piece in pieces do
		if not piece:IsA("Model") then
			continue
		elseif piece:GetAttribute(Protocol.PIECE.stamp) then
			if self.unbuilt[piece] and piece.Parent == folder then
				self.unbuilt[piece] = nil
				count(piece)
			end
			continue
		end
		local at = piece:GetPivot().Position
		local owner: number?, best = nil, math.huge
		for _, sent in self.fighters do
			local id = sent.fighter.id
			local away = (sent.fighter.character.now.frame.Position - at).Magnitude + (if self.destroyed[id] then 0 else 1000)
			if away < best then
				owner, best = id, away
			end
		end
		local known, skin = sourceOf(piece)
		piece:SetAttribute(Protocol.PIECE.skin, skin)
		if known then
			owner = known
			if piece.Parent == folder then
				count(piece)
			else
				self.unbuilt[piece] = true
			end
			self.pieces[known] = (self.pieces[known] or 0) + 1
		end
		owner = self.droppers[piece] or owner
		piece:SetAttribute(Protocol.PIECE.stamp, Protocol.stamp(now))
		piece:SetAttribute(Protocol.PIECE.of, owner)
		piece:SetAttribute(Protocol.PIECE.by, if owner then self.by[owner] else nil)
	end
	table.clear(self.droppers)
end

-- Fighter f has let go of its weapon, which lies in the world as this model.
function Replicator.dropped(self: Replicator, f: any, model: Instance)
	self.droppers[model] = f.id
end

-- Optional hint from the simulation: which cells were destroyed (not merely detached), for effects, and by whom.
function Replicator.damaged(self: Replicator, f: any, cells: { number }, velocity: Vector3?, by: number?)
	local list, struck = self.destroyed[f.id] or {}, self.struck[f.id] or {}
	for _, idx in cells do
		if #list < Protocol.MAX_DESTROYED then
			table.insert(list, idx)
		end
		struck[idx] = true
	end
	self.struck[f.id] = struck
	self.destroyed[f.id] = list
	self.velocity[f.id] = velocity or self.velocity[f.id] or Vector3.zero
	self.by[f.id] = by or self.by[f.id]
end

-- The capsule is client-owned, so a push has to be carried out by its owner.
function Replicator.shove(self: Replicator, f: any, velocity: Vector3)
	local client = self.owner[f.id]
	if client ~= nil and table.find(self.clients, client) then
		self.transport.send(client, Protocol.encode({ type = "shove", stamp = Protocol.stamp(self.clock()), velocity = velocity }))
	end
end

-- What a blow did (Listener.impact of the arena). Told at once: it is for eyes and ears, and the client shows it when the
-- blow arrives on its screen.
function Replicator.impact(self: Replicator, e: any)
	local swing = e.swing
	if not swing and e.by then
		local sent = find(self, e.by)
		local action = sent and sent.fighter.character.now.action
		swing = action and action.id
	end
	broadcast(self, {
		type = "impact", kind = e.kind, stamp = Protocol.stamp(self.clock()), point = e.point, direction = e.direction,
		power = e.power, by = e.by, on = e.on, swing = swing or 0, weapon = e.weapon,
	})
end

-- The owner's stamina or meters changed other than by regeneration.
function Replicator.vitals(self: Replicator, f: any)
	local sent = find(self, f.id)
	if sent then
		sent.vitals = true
	end
end

-- What a client asked for did not happen, so that it stops showing it.
function Replicator.refused(self: Replicator, client: any, seq: number, reason: string)
	if table.find(self.clients, client) then
		self.transport.send(client, Protocol.encode({ type = "refused", seq = seq, reason = reason }))
	end
end

-- Which fighter this client controls.
function Replicator.assign(self: Replicator, client: any, id: number)
	local previous = self.ownId[client]
	if previous then
		self.owner[previous] = nil
	end
	self.ownId[client] = id
	self.owner[id] = client
	local sent = find(self, id)
	if sent then
		sent.vitals, sent.loadout = true, nil
	end
	if table.find(self.clients, client) then
		self.transport.send(client, Protocol.encode({ type = "welcome", version = Protocol.VERSION, yourId = id }))
	end
end

-- The client is listening. Changes not yet sent are flushed to the earlier clients first, so that the snapshots and
-- the stream that follows them agree.
function Replicator.ready(self: Replicator, client: any)
	if table.find(self.clients, client) then
		return
	end
	self:flush()
	table.insert(self.clients, client)
	local own = self.ownId[client]
	self.transport.send(client, Protocol.encode({ type = "welcome", version = Protocol.VERSION, yourId = own or 0 }))
	for _, sent in self.fighters do
		self.transport.send(client, Protocol.encode(snapshot(self, sent)))
		if sent.fighter.id == own then
			sent.loadout = nil
			sendVitals(self, sent)
			sendLoadout(self, sent)
		end
	end
end

function Replicator.leave(self: Replicator, client: any)
	local i = table.find(self.clients, client)
	if i then
		table.remove(self.clients, i)
	end
	local own = self.ownId[client]
	if own then
		self.owner[own] = nil
		self.ownId[client] = nil
	end
end

-- Sends every change since the last call.
function Replicator.flush(self: Replicator)
	local now = self.clock()
	local stamp = Protocol.stamp(self.marked or now)
	self.marked = nil
	for _, sent in self.fighters do
		local f = sent.fighter
		local by = self.by[f.id]
		self.by[f.id] = nil :: any
		local s = f.character.now
		local grid = f.character.structure.grid
		local flinched = s.flinch ~= sent.flinch and s.flinch ~= nil
		local bodyChanged = flinched or sent.supports ~= s.supports
		local pieces, fates = self.pieces[f.id], nil :: buffer?
		if grid.revision ~= sent.gridRevision or grid.count ~= sent.count then
			sent.gridRevision = grid.revision
			if grid.count ~= sent.count then
				sent.count = grid.count
				if pieces then
					fates = Protocol.packFates(grid, sent.occupancy, self.struck[f.id] or {})
				end
				sent.occupancy = Protocol.packOccupancy(grid)
				bodyChanged = true
			end
			local cracks = Protocol.packCracks(grid)
			if buffer.tostring(cracks) ~= buffer.tostring(sent.cracks) then
				sent.cracks = cracks
				bodyChanged = true
			end
		end
		if bodyChanged then
			sent.supports, sent.flinch = s.supports, s.flinch
			sent.rev = (sent.rev + 1) % 65536
			broadcast(self, {
				type = "body", id = f.id, stamp = stamp, by = by, rev = sent.rev, occupancy = sent.occupancy, cracks = sent.cracks, supports = s.supports or {},
				destroyed = self.destroyed[f.id] or {}, velocity = self.velocity[f.id] or Vector3.zero,
				flinch = if flinched then s.flinch else nil, pieces = pieces, fates = fates,
			})
			self.destroyed[f.id], self.velocity[f.id] = nil :: any, nil :: any
		end
		self.struck[f.id] = nil :: any
		local isAlive = alive(f)
		if isAlive ~= sent.alive or s.missing ~= sent.missing then
			sent.alive, sent.missing = isAlive, s.missing
			broadcast(self, { type = "status", id = f.id, stamp = stamp, by = by, alive = isAlive, missing = missingLimbs(f), pieces = pieces })
		end
		if s.weapon ~= sent.weapon or s.hand ~= sent.hand or f.character.look ~= sent.look then
			sent.weapon, sent.hand, sent.look = s.weapon, s.hand, f.character.look
			broadcast(self, { type = "equipped", id = f.id, stamp = stamp, by = by, weapon = s.weapon, hand = s.hand, look = sent.look })
		end
		-- Actions are never mutated (a change is a clone), so identity is enough.
		if s.action ~= sent.action then
			sent.action = s.action
			broadcast(self, { type = "action", id = f.id, time = now, startTime = now - (s.actionT or 0), action = s.action })
		end
		-- The character knows it at once; its state only from its next step on, and with that comes the fall. The two belong
		-- together, the fall first: a client that heard "free" alone would have the body on its own legs in the air.
		local held: Protocol.Held? = f.character.held or (if isAlive then s.held else nil)
		if held ~= sent.held then
			local whose = ((held or sent.held) :: Protocol.Held).by
			sent.held = held
			broadcast(self, { type = "held", id = f.id, stamp = Protocol.stamp(now), by = whose, held = held,
				from = if held then nil else { pos = s.frame.Position, yaw = Locomotion.yawOf(s.frame.LookVector, 0), air = s.air, t = s.actionT } })
		end
		-- How large a grown weapon is at any moment follows from when it began to grow.
		if f.growth ~= sent.growth then
			sent.growth = f.growth
			sent.grown = if f.growth then { startTime = now - f.growth.t, weapon = f.growth.weapon, move = f.growth.move } else nil
			broadcast(self, { type = "grown", stamp = Protocol.stamp(now), id = f.id, growth = sent.grown })
		end
		if f.side ~= sent.side or (f.safe == true) ~= sent.safe or (f.elite == true) ~= sent.elite then
			sent.side, sent.safe, sent.elite = f.side, f.safe == true, f.elite == true
			broadcast(self, { type = "stance", id = f.id, side = sent.side, safe = sent.safe, elite = sent.elite })
		end
		if sent.vitals then
			sendVitals(self, sent)
		end
		sendLoadout(self, sent)
	end
	table.clear(self.pieces)
end

-- Call after every simulation step.
function Replicator.step(self: Replicator, dt: number)
	self:flush()
	self.since += dt
	if self.since < Replicator.MOTION_INTERVAL - 1e-6 then
		return
	end
	self.since = math.min(self.since - Replicator.MOTION_INTERVAL, Replicator.MOTION_INTERVAL)
	if #self.clients == 0 or #self.fighters == 0 then
		return
	end
	local records: { Protocol.Motion } = {}
	for _, sent in self.fighters do
		if alive(sent.fighter) then
			table.insert(records, motion(sent.fighter))
		end
	end
	local now = self.clock()
	for first = 1, #records, Protocol.MAX_MOTION do
		local part = table.move(records, first, math.min(first + Protocol.MAX_MOTION - 1, #records), 1, {})
		self.seq = (self.seq + 1) % 65536
		local payload = Protocol.encodeMotion(self.seq, now, part)
		for _, client in self.clients do
			self.transport.sendMotion(client, payload)
		end
	end
end

return Replicator
