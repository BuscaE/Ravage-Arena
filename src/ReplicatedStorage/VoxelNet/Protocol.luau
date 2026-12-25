--!strict
-- Byte layouts of every remote payload. Pure: no services, no Instances. Every decoder takes an arbitrary value and
-- returns nil for anything malformed; none of them raises.
--
-- Remotes (folder ReplicatedStorage.CombatNet):
--   Intent  RemoteEvent            client -> server   5 B
--   Hello   RemoteEvent            client -> server   2 B, once: "I am listening, send snapshots"
--   World   RemoteEvent            server -> client   one message per payload, first byte = kind
--   Motion  UnreliableRemoteEvent  server -> client   header 11 B + 27 B per fighter

local Protocol = {}

Protocol.VERSION = 2
Protocol.FOLDER = "CombatNet"
-- Move names by wire index. Fixed, so it does not depend on which weapon is held; append only.
Protocol.MOVES = table.freeze({ "Slash", "Backslash", "Chop", "Kick", "Kesa", "Rise", "Crosscut", "Swing", "Smash" })
Protocol.MAX_LOADOUT = 4
Protocol.MAX_DESTROYED = 48 -- destroyed cells listed for effects
Protocol.MAX_MOTION = 36 -- records per packet; keeps it under the 1000-byte unreliable limit

export type IntentKind = "Attack" | "Feint" | "GuardUp" | "GuardDown" | "Pickup" | "Equip"
-- move: index into MOVES for an attack, place in the loadout for Equip. pitch in whole degrees
export type Intent = { seq: number, kind: IntentKind, move: number, pitch: number }
export type Motion = {
	id: number, pos: Vector3, yaw: number, phase: number, walk: number, time: number,
	vel: Vector3, turn: number, air: number, -- see Pose.State
}
export type Support = { bone: number, point: Vector3 }
export type Action = {
	id: number, kind: "Attack" | "Guard" | "Stagger" | "Death",
	weapon: string, move: string?, limb: string, pitch: number,
	startup: number, duration: number,
	stopAt: number?, releasedAt: number?, yaw: number?,
	from: Action?, fromT: number?,
}
export type Flinch = { at: number, yaw: number, power: number }

export type Welcome = { type: "welcome", version: number, yourId: number }
export type Spawn = {
	type: "spawn", id: number, rev: number, kit: string, resolution: number,
	occupancy: buffer, cracks: buffer, supports: { Support }, missing: { string }, alive: boolean,
	weapon: string?, hand: string?, motion: Motion,
	time: number, startTime: number, action: Action?,
}
export type Body = {
	type: "body", id: number, rev: number, occupancy: buffer, cracks: buffer, supports: { Support },
	destroyed: { number }, velocity: Vector3, flinch: Flinch?,
}
-- time: server time of the change; startTime: server time at which actionT was 0.
export type ActionChange = { type: "action", id: number, time: number, startTime: number, action: Action? }
-- alive: the fighter is still a posed body; false once it has been left to physics.
export type StatusChange = { type: "status", id: number, alive: boolean, missing: { string } }
export type Equipped = { type: "equipped", id: number, weapon: string?, hand: string? }
export type Removed = { type: "removed", id: number }
export type Shove = { type: "shove", velocity: Vector3 }
export type Message = Welcome | Spawn | Body | ActionChange | StatusChange | Equipped | Removed | Shove

local INTENTS: { IntentKind } = { "Attack", "Feint", "GuardUp", "GuardDown", "Pickup", "Equip" }
local ACTIONS = { "Attack", "Guard", "Stagger", "Death" }
local KINDS = { "welcome", "spawn", "body", "action", "status", "equipped", "removed", "shove" }
local MAX_STRING = 32
local MAX_SUPPORTS = 64
local MAX_MISSING = 32
local MAX_OCCUPANCY = 8192 -- bytes: 65536 cells
local TAU = math.pi * 2

local function index(list: { any }, value: any): number
	local i = table.find(list, value)
	assert(i, `unknown value {value}`)
	return i
end

-- Writer -------------------------------------------------------------------------------------------------------
type Writer = { b: buffer, n: number }

local function writer(): Writer
	return { b = buffer.create(256), n = 0 }
end
local function reserve(w: Writer, size: number): number
	local at = w.n
	w.n += size
	if w.n > buffer.len(w.b) then
		local grown = buffer.create(math.max(w.n, buffer.len(w.b) * 2))
		buffer.copy(grown, 0, w.b, 0, at)
		w.b = grown
	end
	return at
end
local function done(w: Writer): buffer
	local out = buffer.create(w.n)
	buffer.copy(out, 0, w.b, 0, w.n)
	return out
end
-- Each reserves first: reserve may replace the buffer.
local function u8(w: Writer, v: number) local at = reserve(w, 1); buffer.writeu8(w.b, at, v) end
local function i8(w: Writer, v: number) local at = reserve(w, 1); buffer.writei8(w.b, at, math.clamp(math.round(v), -127, 127)) end
local function u16(w: Writer, v: number) local at = reserve(w, 2); buffer.writeu16(w.b, at, v) end
local function u32(w: Writer, v: number) local at = reserve(w, 4); buffer.writeu32(w.b, at, v) end
local function f32(w: Writer, v: number) local at = reserve(w, 4); buffer.writef32(w.b, at, v) end
local function f64(w: Writer, v: number) local at = reserve(w, 8); buffer.writef64(w.b, at, v) end
local function vec(w: Writer, v: Vector3) f32(w, v.X); f32(w, v.Y); f32(w, v.Z) end
local function str(w: Writer, s: string?)
	local v = s or ""
	assert(#v <= MAX_STRING, "string too long for the wire")
	u8(w, #v)
	local at = reserve(w, #v)
	buffer.writestring(w.b, at, v)
end
local function blob(w: Writer, b: buffer)
	local len = buffer.len(b)
	assert(len <= MAX_OCCUPANCY, "occupancy too large for the wire")
	u16(w, len)
	local at = reserve(w, len)
	buffer.copy(w.b, at, b, 0, len)
end
local function optional(w: Writer, v: number?)
	u8(w, if v == nil then 0 else 1)
	if v ~= nil then
		f32(w, v)
	end
end

-- Reader. Any violation raises, and the public decoders turn that into nil.
type Reader = { b: buffer, n: number }

local function take(r: Reader, size: number): number
	local at = r.n
	r.n += size
	assert(r.n <= buffer.len(r.b), "truncated")
	return at
end
local function ru8(r: Reader): number return buffer.readu8(r.b, take(r, 1)) end
local function ri8(r: Reader): number return buffer.readi8(r.b, take(r, 1)) end
local function ru16(r: Reader): number return buffer.readu16(r.b, take(r, 2)) end
local function ru32(r: Reader): number return buffer.readu32(r.b, take(r, 4)) end
local function finite(v: number): number
	assert(v == v and math.abs(v) < math.huge, "not finite")
	return v
end
local function rf32(r: Reader): number return finite(buffer.readf32(r.b, take(r, 4))) end
local function rf64(r: Reader): number return finite(buffer.readf64(r.b, take(r, 8))) end
local function rvec(r: Reader): Vector3
	local x = rf32(r)
	local y = rf32(r)
	return Vector3.new(x, y, rf32(r))
end
local function rstr(r: Reader): string
	local len = ru8(r)
	assert(len <= MAX_STRING, "string too long")
	return buffer.readstring(r.b, take(r, len), len)
end
local function rname(r: Reader): string?
	local s = rstr(r)
	return if s == "" then nil else s
end
local function rblob(r: Reader): buffer
	local len = ru16(r)
	assert(len <= MAX_OCCUPANCY, "occupancy too large")
	local at = take(r, len)
	local out = buffer.create(len)
	buffer.copy(out, 0, r.b, at, len)
	return out
end
local function roptional(r: Reader): number?
	if ru8(r) == 0 then
		return nil
	end
	return rf32(r)
end

local function read<T>(value: unknown, body: (Reader) -> T): T?
	if type(value) ~= "buffer" then
		return nil
	end
	local r: Reader = { b = value, n = 0 }
	local ok, result = pcall(body, r)
	if not ok or r.n ~= buffer.len(r.b) then
		return nil
	end
	return result
end

-- Client -> server ---------------------------------------------------------------------------------------------
function Protocol.encodeIntent(i: Intent): buffer
	local b = buffer.create(5)
	buffer.writeu16(b, 0, i.seq % 65536)
	buffer.writeu8(b, 2, index(INTENTS, i.kind))
	buffer.writeu8(b, 3, i.move)
	buffer.writei8(b, 4, math.clamp(math.round(i.pitch), -90, 90))
	return b
end

function Protocol.decodeIntent(value: unknown): Intent?
	if type(value) ~= "buffer" or buffer.len(value) ~= 5 then
		return nil
	end
	local kind = INTENTS[buffer.readu8(value, 2)]
	local move, pitch = buffer.readu8(value, 3), buffer.readi8(value, 4)
	-- An attack names a move and a change of weapon a place in the loadout; nothing else names anything.
	if not kind or math.abs(pitch) > 90
		or (if kind == "Attack" then not Protocol.MOVES[move] elseif kind == "Equip" then move < 1 or move > Protocol.MAX_LOADOUT else move ~= 0) then
		return nil
	end
	return { seq = buffer.readu16(value, 0), kind = kind, move = move, pitch = pitch }
end

function Protocol.encodeHello(): buffer
	local b = buffer.create(2)
	buffer.writeu8(b, 0, 1)
	buffer.writeu8(b, 1, Protocol.VERSION)
	return b
end

-- Returns the client's protocol version.
function Protocol.decodeHello(value: unknown): number?
	if type(value) ~= "buffer" or buffer.len(value) ~= 2 or buffer.readu8(value, 0) ~= 1 then
		return nil
	end
	return buffer.readu8(value, 1)
end

-- Motion -------------------------------------------------------------------------------------------------------
local function writeMotion(w: Writer, m: Motion)
	u16(w, m.id)
	vec(w, m.pos)
	u16(w, math.floor((m.yaw % TAU) / TAU * 65536) % 65536)
	u16(w, math.floor((m.phase % TAU) / TAU * 65536) % 65536)
	u8(w, math.round(math.clamp(m.walk, 0, 1) * 255))
	f32(w, m.time)
	i8(w, m.vel.X * 8); i8(w, m.vel.Z * 8); i8(w, m.turn * 10)
	u8(w, math.round(math.clamp((m.air + 0.5) * 64, 0, 255)))
end

local function readMotion(r: Reader): Motion
	local id = ru16(r)
	local pos = rvec(r)
	local yaw = ru16(r) / 65536 * TAU
	local phase = ru16(r) / 65536 * TAU
	local walk = ru8(r) / 255
	local time = rf32(r)
	local x, z, turn = ri8(r) / 8, ri8(r) / 8, ri8(r) / 10
	return { id = id, pos = pos, yaw = yaw, phase = phase, walk = walk, time = time, vel = Vector3.new(x, 0, z), turn = turn, air = ru8(r) / 64 - 0.5 }
end

function Protocol.encodeMotion(seq: number, time: number, records: { Motion }): buffer
	assert(#records <= Protocol.MAX_MOTION, "too many motion records for one packet")
	local w = writer()
	u16(w, seq % 65536)
	f64(w, time)
	u8(w, #records)
	for _, m in records do
		writeMotion(w, m)
	end
	return done(w)
end

function Protocol.decodeMotion(value: unknown): { seq: number, time: number, records: { Motion } }?
	return read(value, function(r)
		local seq = ru16(r)
		local time = rf64(r)
		local count = ru8(r)
		assert(count <= Protocol.MAX_MOTION, "too many records")
		local records = table.create(count) :: { Motion }
		for i = 1, count do
			records[i] = readMotion(r)
		end
		return { seq = seq, time = time, records = records }
	end)
end

-- True when sequence a is later than b, allowing for wrap-around.
function Protocol.newer(a: number, b: number): boolean
	local d = (a - b) % 65536
	return d > 0 and d < 32768
end

-- World messages -----------------------------------------------------------------------------------------------
local function writeAction(w: Writer, a: Action, depth: number)
	u32(w, a.id)
	u8(w, index(ACTIONS, a.kind))
	str(w, a.weapon)
	str(w, a.move)
	str(w, a.limb)
	f32(w, a.pitch)
	f32(w, a.startup)
	-- A guard lasts until released: math.huge is sent as -1.
	f32(w, if a.duration == math.huge then -1 else a.duration)
	optional(w, a.stopAt)
	optional(w, a.releasedAt)
	optional(w, a.fromT)
	optional(w, a.yaw)
	local from = if depth < 2 then a.from else nil
	u8(w, if from then 1 else 0)
	if from then
		writeAction(w, from, depth + 1)
	end
end

local function readAction(r: Reader, depth: number): Action
	local id = ru32(r)
	local kind = ACTIONS[ru8(r)]
	assert(kind, "bad action kind")
	local weapon = rstr(r)
	local move = rname(r)
	local limb = rstr(r)
	local pitch, startup, duration = rf32(r), rf32(r), rf32(r)
	local stopAt, releasedAt, fromT, yaw = roptional(r), roptional(r), roptional(r), roptional(r)
	local from: Action? = nil
	if ru8(r) == 1 then
		assert(depth < 2, "action nesting too deep")
		from = readAction(r, depth + 1)
	end
	return {
		id = id, kind = kind :: any, weapon = weapon, move = move, limb = limb, pitch = pitch, startup = startup,
		duration = if duration < 0 then math.huge else duration,
		stopAt = stopAt, releasedAt = releasedAt, from = from, fromT = fromT, yaw = yaw,
	}
end

local function writeOptionalAction(w: Writer, a: Action?)
	u8(w, if a then 1 else 0)
	if a then
		writeAction(w, a, 0)
	end
end
local function readOptionalAction(r: Reader): Action?
	if ru8(r) == 0 then
		return nil
	end
	return readAction(r, 0)
end

local function writeSupports(w: Writer, list: { Support })
	assert(#list <= MAX_SUPPORTS, "too many supports")
	u8(w, #list)
	for _, s in list do
		u8(w, s.bone)
		vec(w, s.point)
	end
end
local function readSupports(r: Reader): { Support }
	local n = ru8(r)
	assert(n <= MAX_SUPPORTS, "too many supports")
	local list: { Support } = {}
	for i = 1, n do
		local bone = ru8(r)
		list[i] = { bone = bone, point = rvec(r) }
	end
	return list
end

local function writeNames(w: Writer, list: { string })
	assert(#list <= MAX_MISSING, "too many names")
	u8(w, #list)
	for _, name in list do
		str(w, name)
	end
end
local function readNames(r: Reader): { string }
	local n = ru8(r)
	assert(n <= MAX_MISSING, "too many names")
	local list: { string } = {}
	for i = 1, n do
		list[i] = rstr(r)
	end
	return list
end

function Protocol.encode(message: Message): buffer
	local m = message :: any
	local w = writer()
	u8(w, index(KINDS, m.type))
	if m.type == "welcome" then
		u8(w, m.version); u16(w, m.yourId)
	elseif m.type == "spawn" then
		u16(w, m.id); u16(w, m.rev % 65536); str(w, m.kit); u8(w, m.resolution)
		blob(w, m.occupancy); blob(w, m.cracks); writeSupports(w, m.supports); writeNames(w, m.missing); u8(w, if m.alive then 1 else 0)
		str(w, m.weapon); str(w, m.hand); writeMotion(w, m.motion)
		f64(w, m.time); f64(w, m.startTime); writeOptionalAction(w, m.action)
	elseif m.type == "body" then
		u16(w, m.id); u16(w, m.rev % 65536); blob(w, m.occupancy); blob(w, m.cracks); writeSupports(w, m.supports)
		local n = math.min(#m.destroyed, Protocol.MAX_DESTROYED)
		u8(w, n)
		for i = 1, n do
			u16(w, m.destroyed[i])
		end
		vec(w, m.velocity)
		local flinch = m.flinch
		u8(w, if flinch then 1 else 0)
		if flinch then
			f32(w, flinch.at); f32(w, flinch.yaw); f32(w, flinch.power)
		end
	elseif m.type == "action" then
		u16(w, m.id); f64(w, m.time); f64(w, m.startTime); writeOptionalAction(w, m.action)
	elseif m.type == "status" then
		u16(w, m.id); u8(w, if m.alive then 1 else 0); writeNames(w, m.missing)
	elseif m.type == "equipped" then
		u16(w, m.id); str(w, m.weapon); str(w, m.hand)
	elseif m.type == "removed" then
		u16(w, m.id)
	elseif m.type == "shove" then
		vec(w, m.velocity)
	end
	return done(w)
end

local readers: { [string]: (Reader) -> any } = {}
function readers.welcome(r)
	local version = ru8(r)
	return { type = "welcome", version = version, yourId = ru16(r) }
end
function readers.spawn(r)
	local id, rev, kit, resolution = ru16(r), ru16(r), rstr(r), ru8(r)
	assert(resolution >= 1 and resolution <= 8, "bad resolution")
	local occupancy = rblob(r)
	local cracks = rblob(r)
	local supports = readSupports(r)
	local missing = readNames(r)
	local alive = ru8(r) == 1
	local weapon, hand = rname(r), rname(r)
	local motion = readMotion(r)
	local time, startTime = rf64(r), rf64(r)
	return {
		type = "spawn", id = id, rev = rev, kit = kit, resolution = resolution, occupancy = occupancy, cracks = cracks,
		supports = supports, missing = missing, alive = alive, weapon = weapon, hand = hand, motion = motion,
		time = time, startTime = startTime, action = readOptionalAction(r),
	}
end
function readers.body(r)
	local id, rev = ru16(r), ru16(r)
	local occupancy = rblob(r)
	local cracks = rblob(r)
	local supports = readSupports(r)
	local n = ru8(r)
	assert(n <= Protocol.MAX_DESTROYED, "too many destroyed cells")
	local destroyed: { number } = {}
	for i = 1, n do
		destroyed[i] = ru16(r)
	end
	local velocity = rvec(r)
	local flinch: Flinch? = nil
	if ru8(r) == 1 then
		local at = rf32(r)
		local yaw = rf32(r)
		flinch = { at = at, yaw = yaw, power = rf32(r) }
	end
	return {
		type = "body", id = id, rev = rev, occupancy = occupancy, cracks = cracks, supports = supports,
		destroyed = destroyed, velocity = velocity, flinch = flinch,
	}
end
function readers.action(r)
	local id, time, startTime = ru16(r), rf64(r), rf64(r)
	return { type = "action", id = id, time = time, startTime = startTime, action = readOptionalAction(r) }
end
function readers.status(r)
	local id, alive = ru16(r), ru8(r) == 1
	return { type = "status", id = id, alive = alive, missing = readNames(r) }
end
function readers.equipped(r)
	local id = ru16(r)
	local weapon = rname(r)
	return { type = "equipped", id = id, weapon = weapon, hand = rname(r) }
end
function readers.removed(r)
	return { type = "removed", id = ru16(r) }
end
function readers.shove(r)
	return { type = "shove", velocity = rvec(r) }
end

function Protocol.decode(value: unknown): Message?
	return read(value, function(r)
		local kind = KINDS[ru8(r)]
		assert(kind, "unknown message kind")
		return readers[kind](r)
	end) :: any
end

-- Cell bitmaps -------------------------------------------------------------------------------------------------
-- One bit for each cell that the undamaged model fills, in index order: set while the cell is still part of the body
-- (occupancy) or cracked (cracks, empty when nothing is). Server and client build the same model, so they agree on the
-- order. A whole bitmap supersedes every earlier one, so applying it twice or skipping one is harmless.
type Grid = { cells: number, state: buffer, mark: buffer, damage: (any, number, number) -> boolean }

local function pack(g: Grid, set: (idx: number) -> boolean): (buffer, boolean)
	local out = buffer.create(g.cells // 8 + 1)
	local bit, any = 0, false
	for idx = 0, g.cells - 1 do
		if buffer.readu8(g.state, idx) ~= 0 then
			if set(idx) then
				any = true
				buffer.writeu8(out, bit // 8, bit32.bor(buffer.readu8(out, bit // 8), bit32.lshift(1, bit % 8)))
			end
			bit += 1
		end
	end
	local exact = buffer.create((bit + 7) // 8)
	buffer.copy(exact, 0, out, 0, buffer.len(exact))
	return exact, any
end

function Protocol.packOccupancy(grid: any): buffer
	local g = grid :: Grid
	return (pack(g, function(idx)
		return buffer.readu8(g.state, idx) == 1
	end))
end

function Protocol.packCracks(grid: any): buffer
	local g = grid :: Grid
	local bits, any = pack(g, function(idx)
		return buffer.readu8(g.state, idx) == 1 and buffer.readu8(g.mark, idx) >= 2
	end)
	return if any then bits else buffer.create(0)
end

-- Cells still there whose bit is `wanted`, ascending; nil when the bitmap belongs to another model.
local function unpackCells(g: Grid, bits: buffer, wanted: number): { number }?
	local list: { number } = {}
	local bit, bytes = 0, buffer.len(bits)
	for idx = 0, g.cells - 1 do
		local state = buffer.readu8(g.state, idx)
		if state ~= 0 then
			if bit >= bytes * 8 then
				return nil
			end
			if state == 1 and bit32.extract(buffer.readu8(bits, bit // 8), bit % 8) == wanted then
				table.insert(list, idx)
			end
			bit += 1
		end
	end
	return if (bit + 7) // 8 == bytes then list else nil
end

-- Removes from grid every cell the bitmap says is gone. Returns their grid indices, ascending, or nil when the
-- bitmap does not belong to this model.
function Protocol.applyOccupancy(grid: any, bits: buffer): { number }?
	local g = grid :: Grid
	local gone = unpackCells(g, bits, 0)
	for _, idx in gone or {} do
		g:damage(idx, 255)
	end
	return gone
end

-- Marks cracked cells. Returns those that were not marked before.
function Protocol.applyCracks(grid: any, bits: buffer): { number }
	local g = grid :: Grid
	local fresh: { number } = {}
	if buffer.len(bits) > 0 then
		for _, idx in unpackCells(g, bits, 1) or {} do
			local m = buffer.readu8(g.mark, idx)
			if m < 2 then
				buffer.writeu8(g.mark, idx, m + 2)
				table.insert(fresh, idx)
			end
		end
	end
	return fresh
end

return Protocol
