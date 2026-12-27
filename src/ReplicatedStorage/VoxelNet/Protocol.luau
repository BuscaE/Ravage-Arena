--!strict
-- Byte layouts of every remote payload. Pure: no services, no Instances. Every decoder takes an arbitrary value and
-- returns nil for anything malformed; none of them raises.
--
-- Remotes (folder ReplicatedStorage.CombatNet):
--   Intent  RemoteEvent            client -> server   5 B
--   Hello   RemoteEvent            client -> server   2 B, once: "I am listening, send snapshots"
--   World   RemoteEvent            server -> client   one message per payload, first byte = kind
--   Motion  UnreliableRemoteEvent  server -> client   header 11 B + 28 B per fighter
--
-- To one client only: welcome, shove, vitals (about 13 B), loadout (6 B), refused (4 B). To everybody: the rest; an impact is 24 B.

local Protocol = {}

Protocol.VERSION = 8
Protocol.FOLDER = "CombatNet"
-- How the game stands is written in attributes of the folder (SessionModel), and Gate1 to Gate4: where the gates are that are called.
Protocol.PIECES = { "Combat", "Structures" } -- where in workspace severed parts, corpses and dropped weapons lie
Protocol.PIECE = table.freeze({ stamp = "Stamp", of = "Of", by = "By", parts = "Parts", skin = "Skin" }) -- attributes of each, see Replicator.mark
-- Move names by wire index. Fixed, so it does not depend on which weapon is held; append only.
Protocol.MOVES = table.freeze({
	"Slash", "Backslash", "Chop", "Kick", "Kesa", "Rise", "Crosscut", "Swing", "Smash",
	"AirSlash", "FlashDash", "Titan", -- ultimates
	"Cut", "Cleave", "Stab", "LeftCut", "RightCut", "Cross", "Dart", "Thrust", "Sweep", "Bash", "Execute", "Reap",
	"Maul", "Slam", "Seize", "Ram", "Claw", "Bite", "Pounce", "Drop", "Crush", "Stomp", "Strike", "Throw", "Drive",
})
-- What a blow did, in the order of the wire; append only. See the plan, "Impact events".
Protocol.IMPACTS = table.freeze({
	"Flesh", "Heavy", "Crush", "Armor", "ArmorBreak", "Shield", "Blocked", "Parried", "Clash", "Wall", "Sever", "Evaded",
	"Quake", "Grab", "Ultimate", "Stuck",
})
-- Names that travel as one byte. Any other name still travels, as itself, so a new weapon or limb works before it is
-- listed here. Append only.
local WORDS = {
	-- weapons
	"Sword", "Greatsword", "Kick", "Longsword", "Katana", "Hammer", "Gladius", "TwinBlades", "Spear", "Shield", "Cleaver",
	"RavagerFists", "StalkerClaws", "ColossusFists",
	-- limbs
	"RightArm", "LeftArm", "RightLeg", "LeftLeg", "Head", "Torso", "FrontLeftLeg", "FrontRightLeg", "BackLeftLeg",
	"BackRightLeg", "Jaw",
	-- lines of a guard
	"Left", "Right", "High", "Diagonal", "LeftOff", "RightOff", "HighOff", "DiagonalOff",
	-- causes of a stagger
	"LimbLost", "WeaponLost", "Feint", "Draw", "Held", "Parried", "Knockdown", "ArmorBreak",
	-- kits
	"Humanoid", "Player", "Raider", "Brute", "Gladiator", "Assassin", "Sentinel", "Executioner", "Champion", "Ravager",
	"Stalker", "Colossus",
	-- why an intent was refused
	"stamina", "busy", "staggered", "cooldown", "dead", "unarmed", "too late", "meter",
	-- moves
	"Slash", "Backslash", "Chop", "Kesa", "Rise", "Crosscut", "Swing", "Smash", "AirSlash", "FlashDash", "Titan", "Cut",
	"Cleave", "Stab", "LeftCut", "RightCut", "Cross", "Dart", "Thrust", "Sweep", "Bash", "Execute", "Reap", "Maul", "Slam",
	"Seize", "Ram", "Claw", "Bite", "Pounce", "Drop", "Crush", "Stomp", "Strike",
	-- dangers of an arena, where an impact has a weapon; Sweep is there already
	"Spikes", "SpikePit", "FallingPillar", "FallingStone", "RingGate", "Press", "Crusher", "Bulkhead", "Steam", "ElectricFloor",
	"Barrier", "FireVent", "CrumblingGround", "Drum", "Ruin", "Abyss",
	-- sides
	"Players", "Opponents",
	-- somebody in a hand
	"Throw", "Thrown", "Dropped", "held",
	-- the kick of a body without arms
	"Drive",
	-- no ground under it, and the ground again
	"Falling", "Landing",
	-- dangers that came later
	"HighPress", "HurledStone",
}
Protocol.WORDS = table.freeze(WORDS)
Protocol.MAX_LOADOUT = 4
Protocol.MAX_DESTROYED = 48 -- destroyed cells listed for effects
Protocol.MAX_MOTION = 35 -- records per packet; keeps it under the 1000-byte unreliable limit
Protocol.MAX_METERS = 8 -- weapons with a meter in a vitals message
Protocol.PLACES = 4 -- weapons a fighter can carry
Protocol.STAMINA = 100 -- the most a vitals message can say

export type IntentKind = "Attack" | "Feint" | "GuardUp" | "GuardDown" | "Pickup" | "Equip" | "Roll"
-- move: index into MOVES for an attack, place in the loadout for Equip, else 0. pitch in whole degrees. yaw: Roll only,
-- radians, where to as the body sees it (Pose.Action.yaw), and facing: the way the body looks then, which the server
-- otherwise hears of too late to roll the same way. It takes the byte of the pitch.
export type Intent = { seq: number, kind: IntentKind, move: number, pitch: number, yaw: number?, facing: number? }
export type Motion = {
	id: number, pos: Vector3, yaw: number, phase: number, walk: number, time: number,
	vel: Vector3, turn: number, air: number, -- see Pose.State
}
export type Support = { bone: number, point: Vector3 }
export type Action = {
	id: number, kind: "Attack" | "Guard" | "Stagger" | "Death" | "Roll",
	weapon: string, move: string?, limb: string, pitch: number,
	startup: number, duration: number,
	stopAt: number?, releasedAt: number?, yaw: number?,
	from: Action?, fromT: number?,
}
export type Flinch = { at: number, yaw: number, power: number }
-- Whose hand holds it, and what State.time it was when that closed (Pose.State.held). Told of whoever is held.
export type Held = { by: number, limb: string, at: number }
-- The weapon in hand has been made larger by `move` since startTime (server time). Weapons says how much at any moment.
export type Growth = { startTime: number, weapon: string, move: string }

export type Welcome = { type: "welcome", version: number, yourId: number }
export type Spawn = {
	type: "spawn", id: number, rev: number, kit: string, resolution: number,
	occupancy: buffer, cracks: buffer, supports: { Support }, missing: { string }, alive: boolean,
	weapon: string?, hand: string?, motion: Motion,
	time: number, startTime: number, action: Action?, grown: Growth?,
	side: string?, safe: boolean, elite: boolean, held: Held?,
	skin: string?, look: string?, -- what it wears (Kit.get), and how the weapon in its hand looks (WeaponModel.build)
}
-- stamp: when it happened, see Protocol.stamp. by: the fighter whose blow it follows from. A client shows such a change when
-- that blow arrives on its screen.
export type Body = {
	type: "body", id: number, stamp: number, by: number?, rev: number, occupancy: buffer, cracks: buffer, supports: { Support },
	destroyed: { number }, velocity: Vector3, flinch: Flinch?,
	-- so many pieces came off that the engine will bring, and which of the cells that went are in them (packFates)
	pieces: number?, fates: buffer?,
}
-- time: server time of the change; startTime: server time at which actionT was 0.
export type ActionChange = { type: "action", id: number, time: number, startTime: number, action: Action? }
-- alive: the fighter is still a posed body; false once it has been left to physics.
export type StatusChange = { type: "status", id: number, stamp: number, by: number?, alive: boolean, missing: { string }, pieces: number? }
export type Equipped = { type: "equipped", id: number, stamp: number, by: number?, weapon: string?, hand: string?, look: string? }
-- Whom blows go past (CombatState.spares), and whether it is one of the better ones of its kind. Told the moment it changes.
export type Stance = { type: "stance", id: number, side: string?, safe: boolean, elite: boolean }
-- held: nil: it is free again, and `from` says where: how it stood in the air `t` seconds into the fall that comes with it (the
-- action sent just before). In a hand a body turns half round in a tenth of a second, so nobody can tell that from what they saw last.
export type Freed = { pos: Vector3, yaw: number, air: number, t: number }
-- by: who has it, or had it.
export type Grasp = { type: "held", id: number, stamp: number, by: number, held: Held?, from: Freed? }
export type Removed = { type: "removed", id: number }
export type Shove = { type: "shove", stamp: number, velocity: Vector3 }
-- What a blow did. by, on: fighters. swing: low byte of the id of the attacker's action,
-- so that a client recognises the swing whose contact it has already shown.
export type Impact = {
	type: "impact", kind: string, stamp: number, point: Vector3, direction: Vector3, power: number,
	by: number?, on: number?, swing: number, weapon: string?,
}
-- Your own stamina and meters. rest: seconds until stamina starts to come back. The client goes on from here by itself.
-- meters: weapon -> 0..1; exactly 1 means that its ultimate is ready.
export type Loadout = { type: "loadout", places: { [number]: string } } -- place -> weapon, the one in hand included
export type Vitals = { type: "vitals", stamp: number, stamina: number, rest: number, meters: { [string]: number } }
-- What you asked for with this sequence number did not happen.
export type Refused = { type: "refused", seq: number, reason: string }
export type Grown = { type: "grown", stamp: number, id: number, growth: Growth? } -- nil: back to its own size
export type Message = Welcome | Spawn | Body | ActionChange | StatusChange | Equipped | Removed | Shove | Impact | Vitals | Refused | Grown | Loadout | Stance | Grasp

local INTENTS: { IntentKind } = { "Attack", "Feint", "GuardUp", "GuardDown", "Pickup", "Equip", "Roll" }
local ACTIONS = { "Attack", "Guard", "Stagger", "Death", "Roll" }
local KINDS = { "welcome", "spawn", "body", "action", "status", "equipped", "removed", "shove", "impact", "vitals", "refused", "grown", "loadout", "stance", "held" }
local MAX_STRING = 32
local MAX_SUPPORTS = 64
local MAX_MISSING = 32
local MAX_OCCUPANCY = 8192 -- bytes: 65536 cells
local TAU = math.pi * 2
local SPELLED = 255 -- instead of the number of a word: the name itself follows
local POINT = 256 -- steps per stud of a point; three bytes reach 32768 studs

local wordIndex: { [string]: number } = {}
for i, word in WORDS do
	wordIndex[word] = i
end
assert(#WORDS < SPELLED, "too many words for one byte")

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
local function str(w: Writer, s: string)
	assert(#s <= MAX_STRING, "string too long for the wire")
	u8(w, #s)
	local at = reserve(w, #s)
	buffer.writestring(w.b, at, s)
end
local function blob(w: Writer, b: buffer)
	local len = buffer.len(b)
	assert(len <= MAX_OCCUPANCY, "occupancy too large for the wire")
	u16(w, len)
	local at = reserve(w, len)
	buffer.copy(w.b, at, b, 0, len)
end
-- A name, or none: one byte when it is a known word.
local function word(w: Writer, s: string?)
	local known = if s == nil or s == "" then 0 else wordIndex[s]
	u8(w, known or SPELLED)
	if not known then
		str(w, s :: string)
	end
end
local function i24(w: Writer, v: number)
	local n = math.clamp(math.round(v), -8388608, 8388607) % 16777216
	u8(w, n % 256); u16(w, n // 256)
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
local function rblob(r: Reader): buffer
	local len = ru16(r)
	assert(len <= MAX_OCCUPANCY, "occupancy too large")
	local at = take(r, len)
	local out = buffer.create(len)
	buffer.copy(out, 0, r.b, at, len)
	return out
end
local function rword(r: Reader): string?
	local i = ru8(r)
	if i == 0 then
		return nil
	elseif i == SPELLED then
		local s = rstr(r)
		assert(s ~= "" and not wordIndex[s], "a known word spelled out")
		return s
	end
	return assert(WORDS[i], "unknown word")
end
local function ri24(r: Reader): number
	local low = ru8(r)
	local n = low + ru16(r) * 256
	return if n >= 8388608 then n - 16777216 else n
end
-- Bits above `most` are not in use.
local function rflags(r: Reader, most: number): number
	local flags = ru8(r)
	assert(flags <= most, "unknown flags")
	return flags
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
-- A roll has no move: its direction travels in that byte, in steps of 1.4 degrees.
local function turn8(yaw: number): number
	return math.round(yaw / TAU * 256) % 256
end
local function yaw8(turned: number): number
	local yaw = turned / 256 * TAU
	return if yaw > math.pi then yaw - TAU else yaw
end

function Protocol.encodeIntent(i: Intent): buffer
	local b = buffer.create(5)
	buffer.writeu16(b, 0, i.seq % 65536)
	buffer.writeu8(b, 2, index(INTENTS, i.kind))
	if i.kind == "Roll" then
		buffer.writeu8(b, 3, turn8(i.yaw or 0))
		buffer.writeu8(b, 4, turn8(i.facing or 0))
	else
		buffer.writeu8(b, 3, i.move)
		buffer.writei8(b, 4, math.clamp(math.round(i.pitch), -90, 90))
	end
	return b
end

function Protocol.decodeIntent(value: unknown): Intent?
	if type(value) ~= "buffer" or buffer.len(value) ~= 5 then
		return nil
	end
	local kind = INTENTS[buffer.readu8(value, 2)]
	local move, pitch = buffer.readu8(value, 3), buffer.readi8(value, 4)
	if kind == "Roll" then
		return { seq = buffer.readu16(value, 0), kind = kind, move = 0, pitch = 0, yaw = yaw8(move), facing = yaw8(buffer.readu8(value, 4)) }
	end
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

-- "This body is on my screen now": told once for each body a player gets. Goes the way of the hello.
function Protocol.encodeSeen(id: number): buffer
	local b = buffer.create(3)
	buffer.writeu8(b, 0, 2)
	buffer.writeu16(b, 1, id)
	return b
end

function Protocol.decodeSeen(value: unknown): number?
	if type(value) ~= "buffer" or buffer.len(value) ~= 3 or buffer.readu8(value, 0) ~= 2 then
		return nil
	end
	return buffer.readu16(value, 1)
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
	u16(w, math.round(math.clamp((m.air + 1) * 128, 0, 65535)))
end

local function readMotion(r: Reader): Motion
	local id = ru16(r)
	local pos = rvec(r)
	local yaw = ru16(r) / 65536 * TAU
	local phase = ru16(r) / 65536 * TAU
	local walk = ru8(r) / 255
	local time = rf32(r)
	local x, z, turn = ri8(r) / 8, ri8(r) / 8, ri8(r) / 10
	return { id = id, pos = pos, yaw = yaw, phase = phase, walk = walk, time = time, vel = Vector3.new(x, 0, z), turn = turn, air = ru16(r) / 128 - 1 }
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
	word(w, a.weapon)
	word(w, a.move)
	word(w, a.limb)
	f32(w, a.pitch)
	f32(w, a.startup)
	-- A guard lasts until released: math.huge is sent as -1.
	f32(w, if a.duration == math.huge then -1 else a.duration)
	local from = if depth < 2 then a.from else nil
	-- one bit for each value that is there
	u8(w, (if a.stopAt then 1 else 0) + (if a.releasedAt then 2 else 0) + (if a.fromT then 4 else 0) + (if a.yaw then 8 else 0)
		+ (if from then 16 else 0))
	for _, v in { a.stopAt or false, a.releasedAt or false, a.fromT or false, a.yaw or false } :: { any } do
		if v then
			f32(w, v)
		end
	end
	if from then
		writeAction(w, from, depth + 1)
	end
end

local function readAction(r: Reader, depth: number): Action
	local id = ru32(r)
	local kind = ACTIONS[ru8(r)]
	assert(kind, "bad action kind")
	local weapon = rword(r) or ""
	local move = rword(r)
	local limb = rword(r) or ""
	local pitch, startup, duration = rf32(r), rf32(r), rf32(r)
	local flags = rflags(r, 31)
	local function has(bit: number): boolean
		return bit32.btest(flags, bit)
	end
	local stopAt = if has(1) then rf32(r) else nil
	local releasedAt = if has(2) then rf32(r) else nil
	local fromT = if has(4) then rf32(r) else nil
	local yaw = if has(8) then rf32(r) else nil
	local from: Action? = nil
	if has(16) then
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
		word(w, name)
	end
end
local function readNames(r: Reader): { string }
	local n = ru8(r)
	assert(n <= MAX_MISSING, "too many names")
	local list: { string } = {}
	for i = 1, n do
		list[i] = assert(rword(r), "a name is missing")
	end
	return list
end

local function writeGrowth(w: Writer, g: Growth?)
	word(w, if g then g.weapon else nil)
	if g then
		word(w, g.move); f64(w, g.startTime)
	end
end
local function readGrowth(r: Reader): Growth?
	local weapon = rword(r)
	if not weapon then
		return nil
	end
	local move = assert(rword(r), "grown by nothing")
	return { weapon = weapon, move = move, startTime = rf64(r) }
end

local function writeStance(w: Writer, m: any)
	word(w, m.side); u8(w, (if m.safe then 1 else 0) + (if m.elite then 2 else 0))
end
local function readStance(r: Reader): (string?, boolean, boolean)
	local side = rword(r)
	local flags = rflags(r, 3)
	return side, bit32.btest(flags, 1), bit32.btest(flags, 2)
end

local function writeHeld(w: Writer, held: Held?)
	word(w, if held then held.limb else nil)
	if held then
		u16(w, held.by); f64(w, held.at)
	end
end
local function readHeld(r: Reader): Held?
	local limb = rword(r)
	if not limb then
		return nil
	end
	local by = ru16(r)
	return { by = by, limb = limb, at = rf64(r) }
end

-- Server time as two bytes: milliseconds, which wrap round every 65 seconds. unstamp gives the moment nearest to `near`.
function Protocol.stamp(time: number): number
	return math.floor(time * 1000 + 0.5) % 65536
end
function Protocol.unstamp(stamp: number, near: number): number
	local d = (stamp - Protocol.stamp(near)) % 65536
	return near + (if d >= 32768 then d - 65536 else d) / 1000
end

function Protocol.encode(message: Message): buffer
	local m = message :: any
	local w = writer()
	u8(w, index(KINDS, m.type))
	if m.type == "welcome" then
		u8(w, m.version); u16(w, m.yourId)
	elseif m.type == "spawn" then
		u16(w, m.id); u16(w, m.rev % 65536); word(w, m.kit); u8(w, m.resolution)
		blob(w, m.occupancy); blob(w, m.cracks); writeSupports(w, m.supports); writeNames(w, m.missing); u8(w, if m.alive then 1 else 0)
		word(w, m.weapon); word(w, m.hand); writeMotion(w, m.motion)
		f64(w, m.time); f64(w, m.startTime); writeOptionalAction(w, m.action); writeGrowth(w, m.grown); writeStance(w, m); writeHeld(w, m.held)
		word(w, m.skin); word(w, m.look)
	elseif m.type == "stance" then
		u16(w, m.id); writeStance(w, m)
	elseif m.type == "held" then
		u16(w, m.id); u16(w, m.stamp); u16(w, m.by); writeHeld(w, m.held)
		if not m.held then
			vec(w, m.from.pos); f32(w, m.from.yaw); f32(w, m.from.air); f32(w, m.from.t)
		end
	elseif m.type == "body" then
		u16(w, m.id); u16(w, m.stamp); u16(w, m.by or 0); u16(w, m.rev % 65536)
		blob(w, m.occupancy); blob(w, m.cracks); writeSupports(w, m.supports)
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
		local pieces = if m.fates then math.min(m.pieces or 0, 255) else 0
		u8(w, pieces)
		if m.fates and pieces > 0 then
			blob(w, m.fates)
		end
	elseif m.type == "action" then
		u16(w, m.id); f64(w, m.time); f64(w, m.startTime); writeOptionalAction(w, m.action)
	elseif m.type == "status" then
		u16(w, m.id); u16(w, m.stamp); u16(w, m.by or 0); u8(w, if m.alive then 1 else 0); writeNames(w, m.missing); u8(w, math.min(m.pieces or 0, 255))
	elseif m.type == "equipped" then
		u16(w, m.id); u16(w, m.stamp); u16(w, m.by or 0); word(w, m.weapon); word(w, m.hand); word(w, m.look)
	elseif m.type == "removed" then
		u16(w, m.id)
	elseif m.type == "shove" then
		u16(w, m.stamp); vec(w, m.velocity)
	elseif m.type == "impact" then
		u8(w, index(Protocol.IMPACTS, m.kind)); u16(w, m.stamp)
		i24(w, m.point.X * POINT); i24(w, m.point.Y * POINT); i24(w, m.point.Z * POINT)
		local d = if m.direction.Magnitude > 1e-6 then m.direction.Unit else Vector3.yAxis
		u16(w, math.round(math.atan2(-d.X, -d.Z) % TAU / TAU * 65536) % 65536)
		u16(w, math.round((math.asin(math.clamp(d.Y, -1, 1)) / math.pi + 0.5) * 65535))
		u8(w, math.round(math.clamp(m.power, 0, 1) * 255))
		u16(w, m.by or 0); u16(w, m.on or 0); u8(w, m.swing % 256); word(w, m.weapon)
	elseif m.type == "loadout" then
		for place = 1, Protocol.PLACES do
			word(w, m.places[place])
		end
	elseif m.type == "vitals" then
		u16(w, m.stamp)
		u16(w, math.round(math.clamp(m.stamina, 0, Protocol.STAMINA) / Protocol.STAMINA * 65535))
		u8(w, math.round(math.clamp(m.rest, 0, 2.55) * 100))
		local names: { string } = {}
		for name in m.meters do
			table.insert(names, name)
		end
		assert(#names <= Protocol.MAX_METERS, "too many meters")
		table.sort(names)
		u8(w, #names)
		for _, name in names do
			local full = m.meters[name]
			word(w, name)
			u8(w, if full >= 1 then 255 else math.clamp(math.floor(full * 255), 0, 254)) -- only a full one may read as full
		end
	elseif m.type == "refused" then
		u16(w, m.seq % 65536); word(w, m.reason)
	elseif m.type == "grown" then
		u16(w, m.stamp); u16(w, m.id); writeGrowth(w, m.growth)
	end
	return done(w)
end

local readers: { [string]: (Reader) -> any } = {}
function readers.welcome(r)
	local version = ru8(r)
	return { type = "welcome", version = version, yourId = ru16(r) }
end
function readers.spawn(r)
	local id, rev, kit, resolution = ru16(r), ru16(r), assert(rword(r), "no kit"), ru8(r)
	assert(resolution >= 1 and resolution <= 8, "bad resolution")
	local occupancy = rblob(r)
	local cracks = rblob(r)
	local supports = readSupports(r)
	local missing = readNames(r)
	local alive = ru8(r) == 1
	local weapon, hand = rword(r), rword(r)
	local motion = readMotion(r)
	local time, startTime = rf64(r), rf64(r)
	local action = readOptionalAction(r)
	local grown = readGrowth(r)
	local side, safe, elite = readStance(r)
	local held = readHeld(r)
	local skin = rword(r)
	return {
		type = "spawn", id = id, rev = rev, kit = kit, resolution = resolution, occupancy = occupancy, cracks = cracks,
		supports = supports, missing = missing, alive = alive, weapon = weapon, hand = hand, motion = motion,
		time = time, startTime = startTime, action = action, grown = grown, side = side, safe = safe, elite = elite, held = held,
		skin = skin, look = rword(r),
	}
end
-- The id of a fighter, 0 for none.
local function rfighter(r: Reader): number?
	local id = ru16(r)
	return if id > 0 then id else nil
end
function readers.body(r)
	local id, stamp, by, rev = ru16(r), ru16(r), rfighter(r), ru16(r)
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
	local pieces = ru8(r)
	local fates = if pieces > 0 then rblob(r) else nil
	return {
		type = "body", id = id, stamp = stamp, by = by, rev = rev, occupancy = occupancy, cracks = cracks, supports = supports,
		destroyed = destroyed, velocity = velocity, flinch = flinch, pieces = if pieces > 0 then pieces else nil, fates = fates,
	}
end
function readers.action(r)
	local id, time, startTime = ru16(r), rf64(r), rf64(r)
	return { type = "action", id = id, time = time, startTime = startTime, action = readOptionalAction(r) }
end
function readers.status(r)
	local id, stamp, by = ru16(r), ru16(r), rfighter(r)
	local alive = ru8(r) == 1
	local missing = readNames(r)
	local pieces = ru8(r)
	return { type = "status", id = id, stamp = stamp, by = by, alive = alive, missing = missing, pieces = if pieces > 0 then pieces else nil }
end
function readers.equipped(r)
	local id, stamp, by = ru16(r), ru16(r), rfighter(r)
	local weapon, hand = rword(r), rword(r)
	return { type = "equipped", id = id, stamp = stamp, by = by, weapon = weapon, hand = hand, look = rword(r) }
end
function readers.stance(r)
	local id = ru16(r)
	local side, safe, elite = readStance(r)
	return { type = "stance", id = id, side = side, safe = safe, elite = elite }
end
function readers.held(r)
	local id, stamp, by = ru16(r), ru16(r), ru16(r)
	local held = readHeld(r)
	if held then
		return { type = "held", id = id, stamp = stamp, by = by, held = held }
	end
	local pos = rvec(r)
	local yaw, air = rf32(r), rf32(r)
	return { type = "held", id = id, stamp = stamp, by = by, from = { pos = pos, yaw = yaw, air = air, t = rf32(r) } }
end
function readers.removed(r)
	return { type = "removed", id = ru16(r) }
end
function readers.shove(r)
	return { type = "shove", stamp = ru16(r), velocity = rvec(r) }
end
function readers.impact(r)
	local kind = assert(Protocol.IMPACTS[ru8(r)], "unknown impact")
	local stamp = ru16(r)
	local x, y = ri24(r) / POINT, ri24(r) / POINT
	local point = Vector3.new(x, y, ri24(r) / POINT)
	local yaw = ru16(r) / 65536 * TAU
	local pitch = (ru16(r) / 65535 - 0.5) * math.pi
	local flat = math.cos(pitch)
	local power, by, on, swing = ru8(r) / 255, rfighter(r), rfighter(r), ru8(r)
	return {
		type = "impact", kind = kind, stamp = stamp, point = point,
		direction = Vector3.new(-math.sin(yaw) * flat, math.sin(pitch), -math.cos(yaw) * flat),
		power = power, by = by, on = on, swing = swing, weapon = rword(r),
	}
end
function readers.loadout(r)
	local places: { [number]: string } = {}
	for place = 1, Protocol.PLACES do
		places[place] = rword(r) :: any -- nil: nothing there
	end
	return { type = "loadout", places = places }
end
function readers.vitals(r)
	local stamp = ru16(r)
	local stamina = ru16(r) / 65535 * Protocol.STAMINA
	local rest = ru8(r) / 100
	local n = ru8(r)
	assert(n <= Protocol.MAX_METERS, "too many meters")
	local meters: { [string]: number } = {}
	for _ = 1, n do
		local name = assert(rword(r), "a meter of nothing")
		assert(not meters[name], "a meter twice")
		meters[name] = ru8(r) / 255
	end
	return { type = "vitals", stamp = stamp, stamina = stamina, rest = rest, meters = meters }
end
function readers.refused(r)
	local seq = ru16(r)
	return { type = "refused", seq = seq, reason = rword(r) or "" }
end
function readers.grown(r)
	return { type = "grown", stamp = ru16(r), id = ru16(r), growth = readGrowth(r) }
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

-- Of the cells that have gone since the occupancy was `before`, ascending: one bit each, set if it was not destroyed but is
-- in a piece.
function Protocol.packFates(grid: any, before: buffer, destroyed: { [number]: boolean }): buffer
	local g = grid :: Grid
	local bits = buffer.create(g.cells // 8 + 1)
	local bit, gone = 0, 0
	for idx = 0, g.cells - 1 do
		local state = buffer.readu8(g.state, idx)
		if state ~= 0 then
			if state ~= 1 and bit32.extract(buffer.readu8(before, bit // 8), bit % 8) == 1 then
				if not destroyed[idx] then
					buffer.writeu8(bits, gone // 8, bit32.bor(buffer.readu8(bits, gone // 8), bit32.lshift(1, gone % 8)))
				end
				gone += 1
			end
			bit += 1
		end
	end
	local out = buffer.create((gone + 7) // 8)
	buffer.copy(out, 0, bits, 0, buffer.len(out))
	return out
end

-- Those of the cells that have gone (applyOccupancy) that are in a piece.
function Protocol.inPieces(gone: { number }, fates: buffer): { number }
	local out: { number } = {}
	if (#gone + 7) // 8 == buffer.len(fates) then
		for i, idx in gone do
			if bit32.extract(buffer.readu8(fates, (i - 1) // 8), (i - 1) % 8) == 1 then
				table.insert(out, idx)
			end
		end
	end
	return out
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
