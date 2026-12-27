--!strict
-- The client's picture of the fight, built from wire messages. Bodies are rebuilt from the kit and the occupancy
-- bitmap and posed with the same Pose.solve the server hit-tests with. Nothing here decides anything.
--
-- Your own fighter is posed from your own capsule, immediately, and your own swing or roll starts when you press. Everyone
-- else is shown slightly in the past (DELAY behind the newest data), interpolated between motion packets. Whatever happens
-- to a body follows the timeline of who did it: your blow shows its result at once, everybody else's when the blade gets
-- there on this screen, also when the body is your own.

local Protocol = require(script.Parent.Protocol)
local InStep = require(script.Parent.InStep)
local Remains = require(script.Parent.Remains)
local Giant = require(script.Parent.Giant)
local Contact = require(script.Parent.Contact)
local Adorn = require(script.Parent.Adorn)
local VoxelView = require(script.Parent.Parent.VoxelCore.VoxelView)
local WeaponModel = require(script.Parent.Parent.VoxelCore.WeaponModel)
local Locomotion = require(script.Parent.Parent.VoxelCore.Locomotion)
local CombatState = require(script.Parent.Parent.VoxelCore.CombatState)
local Config = require(script.Parent.Parent.VoxelCore.Config)

local ClientWorld = {}
ClientWorld.__index = ClientWorld

ClientWorld.DELAY = 0.07 -- the server assumes this when it rewinds targets
ClientWorld.SAMPLES = 20
ClientWorld.CATCH_UP = 0.25 -- by how much of its speed the clock of the own body is changed to meet the server's, at the least
local HURRY = 0.75 -- and at the most: the farther off it is the faster, but it never stands still
ClientWorld.SIGHT = 60 -- studs: nobody puts his weapon down with somebody alive nearer than this
ClientWorld.PREDICTION_TIMEOUT = 0.6 -- what the server has neither confirmed nor refused is given up after this
-- While nothing at all is heard from it, that time does not run: a server that hangs has not refused anything, and answers later.
ClientWorld.QUIET = 0.15 -- seconds without a packet from which on that is so
ClientWorld.PATIENCE = 1.5 -- and for how long at the most, for each silence
ClientWorld.BUFFER = CombatState.BUFFER -- seconds a roll or a blow that was asked for too early waits, as on the server

export type Options = {
	parent: Instance,
	pose: any, -- VoxelCore.Pose
	kit: (name: string, skin: string?) -> any,
	weapons: any?, -- VoxelCore.Weapons, for drawing held weapons and predicting your own swing
	baseVoxelSize: number,
	durability: number,
	effects: ((Wound) -> ())?,
	impact: ((Protocol.Impact) -> ())?, -- a blow has just arrived on this screen; your own: as soon as the server says so
	shove: ((velocity: Vector3) -> ())?, -- a blow has just pushed your own body
	refused: ((reason: string) -> ())?, -- something this client had already begun to show did not happen
}
-- A blow that was just shown on a body, in the world.
export type Wound = {
	id: number, own: boolean, positions: { Vector3 }, colors: { Color3 }, velocity: Vector3,
	flesh: Color3?, -- colour of a cut surface
	power: number,
}

type Sample = {
	time: number, pos: Vector3, yaw: number, phase: number, walk: number, clock: number,
	vel: Vector3, turn: number, air: number,
}
export type Loose = { frame: CFrame, air: number } -- see ClientWorld.loose
-- The server hung, and left out `lost` seconds of the fight. It hung at `mid`; on this screen its bodies stand from `from` until `to`.
type Gap = { mid: number, from: number, to: number, lost: number }
type Prediction = {
	action: any, startTime: number, expires: number, seq: number?,
	before: { action: any, startTime: number, ownClock: boolean }, -- what was shown until then
	lowered: { at: number, duration: number }?, -- a guard that was let go again before the server answered; in action time
}
type Fighter = {
	id: number, rev: number, kit: any, grid: any, rig: any, center: CFrame,
	view: VoxelView.VoxelView?, alive: boolean, state: any,
	adorn: Adorn.Adorn?, look: string?, -- what hangs on it, and how its weapon looks
	samples: { Sample }, actions: { any }, startTime: number,
	gaps: { Gap }, -- hangs of the server that its body has not been shown to come out of
	told: number, grownAt: number, -- when the server said what the current action is, and that the weapon grew
	inStep: InStep.InStep, -- of your own body
	changes: { any }, -- body, status, equipped, grown and shove messages whose time has not come on this screen
	predicted: Prediction?,
	ownClock: boolean, -- the current action runs on this client's own start time
	elite: boolean?, -- one of the better ones of its kind
	side: string?, safe: boolean?, -- whom blows go past, see CombatState.spares
	held: { start: number, at: number, length: number, since: number, pace: number }?, -- see hold: of the action that began at `start`
	beyond: { id: number, at: number, since: number }?, -- how far your swing `id` was drawn when it turned out to have been stopped
	trace: { start: number, limb: string, render: number, from: CFrame?, to: CFrame }?, -- of its grip, see path
	freed: Protocol.Freed?, loose: Loose?, -- it has been let go of: as the server said it, and as this screen has it, until somebody asked
	hang: { off: Vector3, turn: number, since: number }?, -- your own body went into a hand: how far it was from there on this screen
	weaponId: string?, weaponLook: string?, weapon: Model?,
	off: Model?, -- the second of a pair of blades
	growth: Protocol.Growth?, scale: number, shaft: number, -- of the weapon drawn: its head, the thickness of the rest
	giant: Giant.Giant?, -- while it is larger than its own size
	guessed: { start: number, untilTime: number? }?, -- your own weapon grew with the action that began at `start`, before the
	-- server said so; what it does not confirm by untilTime is given up
	corner: CFrame, poses: any, grips: { [string]: CFrame }?, -- all three from the last solve
}
-- A roll or a blow that was asked for while the current action ran, and how long it waits.
type Wanted = { yaw: number?, move: string?, pitch: number, seq: number?, asked: number, untilTime: number }
type Fields = {
	options: Options, fighters: { [number]: Fighter }, yourId: number,
	offset: number?, motionSeq: number?, now: number?, -- now: this client's estimate of server time, when it last drew
	impacts: { Protocol.Impact }, -- not shown yet
	wanted: Wanted?,
	late: number, -- seconds by which the server began your last action later than this screen, on its own clock
	riposte: number, -- until then your next blow is a riposte: you have parried
	-- "weapon/move" -> when it may be struck again: after its whole time, even if it was stopped. By the server's beginning, as
	-- soon as that is known: late is forgotten with the action, this is not.
	ready: { [string]: number },
	remains: Remains.Remains, -- what came off, until its pieces are here
	renders: number, -- calls of render, for diagnosis
	trip: number, -- seconds from a key to the server's answer, on the average
	heard: number?, waited: number, -- when the last packet came, and for how long since then predictions have been kept for that
}
export type ClientWorld = typeof(setmetatable({} :: Fields, ClientWorld))

function ClientWorld.new(options: Options): ClientWorld
	return setmetatable({ options = options, fighters = {}, yourId = 0, offset = nil, motionSeq = nil, now = nil, impacts = {}, wanted = nil, late = 0, riposte = 0, ready = {}, remains = Remains.new(), renders = 0, trip = 0.05, heard = nil, waited = 0 } :: Fields, ClientWorld)
end

local function set(list: { string }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, name in list do
		out[name] = true
	end
	return out
end

local function inert(view: VoxelView.VoxelView)
	for _, d in view.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
		end
	end
end

local function destroyWeapon(f: Fighter)
	for _, model in { f.weapon or false, f.off or false } :: { any } do
		if model then
			model:Destroy()
		end
	end
	f.weapon, f.off, f.scale, f.shaft, f.giant = nil, nil, 1, 1, nil
end

local function sampleOf(time: number, m: any): Sample
	return { time = time, pos = m.pos, yaw = m.yaw, phase = m.phase, walk = m.walk, clock = m.time, vel = m.vel, turn = m.turn, air = m.air }
end

local function destroyBody(f: Fighter)
	if f.view then
		f.view.model:Destroy()
		f.view = nil
	end
	destroyWeapon(f)
end

function ClientWorld.remove(self: ClientWorld, id: number)
	local f = self.fighters[id]
	if f then
		destroyBody(f)
		self.fighters[id] = nil
	end
end

function ClientWorld.clear(self: ClientWorld)
	for id in table.clone(self.fighters) do
		self:remove(id)
	end
	self.remains:clear()
end

-- A swing of yours that was stopped has gone on here until the word of it came. It is thrown back from where it was drawn to
-- where it really ended: the recoil begins at the first, and the difference goes in so many seconds, unseen in it.
local THROWN = 0.2
local function shownState(self: ClientWorld, f: Fighter): any
	local s, b = f.state, f.beyond
	if not b then
		return s
	end
	local a, now = s.action, self.now or 0
	local swing = if a and a.kind == "Attack" then a elseif a then a.from else nil
	local left = 1 - (now - b.since) / THROWN
	if not swing or swing.id ~= b.id or not swing.stopAt or left <= 0 then
		f.beyond = nil
		return s
	end
	local drawn = table.clone(swing)
	drawn.stopAt = math.max(swing.stopAt, swing.stopAt + (b.at - swing.stopAt) * left)
	local out, shown = table.clone(s), drawn
	if swing ~= a then
		shown = table.clone(a)
		shown.from = drawn
	end
	out.action = shown
	return out
end

local function solve(self: ClientWorld, f: Fighter)
	f.corner, f.poses, f.grips = self.options.pose.solve(f.kit, f.rig, f.center, shownState(self, f))
end

local function spawn(self: ClientWorld, m: any)
	self:remove(m.id)
	local options = self.options
	local kit = options.kit(m.kit, m.skin)
	local grid, rig = kit.build(m.resolution, options.baseVoxelSize, options.durability)
	Contact.measure(kit, grid)
	if not Protocol.applyOccupancy(grid, m.occupancy) then
		warn(`fighter {m.id}: occupancy does not fit kit {m.kit}; is the client out of date?`)
		return
	end
	Protocol.applyCracks(grid, m.cracks)
	grid:markWounds(grid:gone())
	local mo = m.motion
	local f: Fighter = {
		id = m.id, rev = m.rev, kit = kit, grid = grid, rig = rig,
		center = options.pose.center(grid.sx, grid.sz, grid.voxelSize),
		view = nil, alive = m.alive,
		state = {
			frame = CFrame.new(mo.pos) * CFrame.Angles(0, mo.yaw, 0), time = mo.time, phase = mo.phase, walk = mo.walk,
			vel = mo.vel, turn = mo.turn, air = mo.air, rise = 0, landed = options.pose.SETTLED, flinch = nil,
			action = m.action, actionT = math.max(0, m.time - m.startTime),
			weapon = m.weapon, hand = m.hand, missing = set(m.missing), supports = m.supports, grown = nil, held = m.held,
		},
		samples = { sampleOf(m.time, mo) }, inStep = InStep.new(), gaps = {}, told = m.time, grownAt = m.time,
		actions = {}, changes = {}, startTime = m.startTime, predicted = nil, ownClock = false, weaponId = nil, weapon = nil,
		off = nil, growth = m.grown, scale = 1, shaft = 1, giant = nil,
		corner = CFrame.identity, poses = {}, side = m.side, safe = m.safe, elite = m.elite, look = m.look,
	}
	self.fighters[m.id] = f
	if not f.alive then
		return -- its corpse is ordinary replicated physics
	end
	solve(self, f)
	local view = VoxelView.new(`Fighter_{m.id}`, f.corner, "Drawn", true, nil, f.poses)
	view:cover(grid, grid:occupied())
	inert(view)
	f.adorn = Adorn.body(kit.dress, grid, view)
	view.model.Parent = options.parent
	f.view = view
end

local function body(self: ClientWorld, m: any)
	local f = self.fighters[m.id]
	if not f or not Protocol.newer(m.rev, f.rev) then
		return
	end
	f.rev = m.rev
	f.state.supports = m.supports
	if m.flinch then
		-- Your own body runs on this client's clock, everyone else's on the one their motion arrives with.
		local at = if m.id == self.yourId or m.by == self.yourId then f.state.time else m.flinch.at
		f.state.flinch = { at = at, yaw = m.flinch.yaw, power = m.flinch.power }
	end
	-- World positions of destroyed cells, in the pose on screen.
	local positions: { Vector3 }, colors: { Color3 } = {}, {}
	for _, idx in m.destroyed do
		if idx < f.grid.cells and f.grid:isOccupied(idx) then
			local pose = f.poses[buffer.readu8(f.grid.bone, idx)] or CFrame.identity
			table.insert(positions, f.corner * pose * f.grid:center(idx))
			table.insert(colors, VoxelView.cellColor(f.grid, idx))
		end
	end
	local changed: { number } = Protocol.applyOccupancy(f.grid, m.occupancy) or {}
	local limbs: { view: VoxelView.VoxelView, cells: { number } }? = nil
	if f.view and m.pieces and m.fates then
		local whole = Protocol.inPieces(changed, m.fates)
		if #whole > 0 then
			limbs = { cells = whole, view = self.remains:cells(m.id, m.stamp, m.pieces, f, whole, self.options.parent, self.now or 0) }
		end
	end
	for _, list in { f.grid:markWounds(changed), Protocol.applyCracks(f.grid, m.cracks) } do
		table.move(list, 1, #list, #changed + 1, changed)
	end
	if #changed > 0 and f.view then
		f.view:refresh(f.grid, changed)
		inert(f.view)
		if f.adorn then
			f.adorn:struck(f.grid, changed, m.velocity, self.options.parent, limbs)
		end
	end
	if #positions > 0 and self.options.effects then
		local look = f.grid.look
		self.options.effects({
			id = m.id, own = m.id == self.yourId, positions = positions, colors = colors, velocity = m.velocity,
			flesh = if look then look.palette[look.flesh].color else nil, power = if m.flinch then m.flinch.power else 0.5,
		})
	end
end

-- The weapon stays in the air until the one that falls is here.
local function leaveWeapon(self: ClientWorld, f: Fighter, stamp: number)
	if f.weapon then
		self.remains:keep(f.id, stamp, "Weapon", 1, { f.weapon }, self.now or 0)
		f.weapon = nil
		destroyWeapon(f)
	end
end

local function angle(a: number, b: number, t: number): number
	return a + ((b - a + math.pi) % (2 * math.pi) - math.pi) * t
end

local LOST = 0.03 -- seconds that its body's clock is behind after a packet: from there on the server has hung
local function interpolate(f: Fighter, at: number)
	local samples = f.samples
	local newest = samples[#samples]
	local a, b = newest, newest
	for i = #samples - 1, 1, -1 do
		if samples[i].time <= at then
			a, b = samples[i], samples[i + 1]
			break
		end
		a, b = samples[i], samples[i]
	end
	-- What a body did in a hang of the server it did at the end of it, at its own pace: not spread over the whole of it.
	local lived = math.max(0, b.clock - a.clock)
	local from = if b.time - a.time - lived > LOST then b.time - lived else a.time
	-- Past the newest packet the body holds still rather than guessing.
	local t = if b.time > from then math.clamp((at - from) / (b.time - from), 0, 1) elseif at >= b.time then 1 else 0
	local s = f.state
	s.frame = CFrame.new(a.pos:Lerp(b.pos, t)) * CFrame.Angles(0, angle(a.yaw, b.yaw, t), 0)
	s.phase = angle(a.phase, b.phase, t)
	s.walk = a.walk + (b.walk - a.walk) * t
	s.vel = a.vel:Lerp(b.vel, t)
	s.turn = a.turn + (b.turn - a.turn) * t
	s.air = a.air + (b.air - a.air) * t
	s.rise = if b.time > from then (b.air - a.air) / (b.time - from) else 0
	local time = a.clock + (b.clock - a.clock) * t
	s.landed = if s.air > 0 then 0 else s.landed + math.max(0, time - s.time)
	s.time = time
end

-- The frame of a body as the server had it then.
local function seenAt(f: Fighter, at: number): CFrame
	local kept = table.clone(f.state)
	interpolate(f, at)
	local frame = f.state.frame
	f.state = kept
	return frame
end

-- A body, status, equipped, grown, held or shove message, now.
local function change(self: ClientWorld, f: Fighter, m: any)
	if m.type == "body" then
		body(self, m)
	elseif m.type == "status" then
		f.state.missing = set(m.missing)
		f.alive = m.alive
		if not f.alive then
			local view = f.view
			if f.adorn then
				f.adorn:leave()
			end
			if view and m.pieces then
				self.remains:keep(m.id, m.stamp, "Piece", m.pieces, { view.model }, self.now or 0)
				f.view = nil
			end
			leaveWeapon(self, f, m.stamp)
			destroyBody(f)
		end
	elseif m.type == "equipped" then
		if not m.weapon then
			leaveWeapon(self, f, m.stamp) -- let go, not put away: that names the next one
		end
		f.state.weapon, f.state.hand, f.look = m.weapon, m.hand, m.look
	elseif m.type == "grown" then
		f.growth, f.grownAt = m.growth, Protocol.unstamp(m.stamp, self.now or 0)
		if f.guessed then
			f.guessed.untilTime = nil
		end
	elseif m.type == "held" then
		local held = m.held
		f.state.held = held
		f.hang, f.freed = nil, if f.id == self.yourId then m.from else nil
		if held and f.id == self.yourId and self.now then
			f.state.held = { by = held.by, limb = held.limb, at = f.state.time } -- its clock is not that of the others
			local here, there = f.state.frame, seenAt(f, (self.now :: number) + (self.offset or 0) - ClientWorld.DELAY)
			f.hang = { off = here.Position - there.Position, turn = Locomotion.yawOf(here.LookVector, 0) - Locomotion.yawOf(there.LookVector, 0), since = self.now :: number }
		end
	elseif self.options.shove and m.type == "shove" then
		self.options.shove(m.velocity)
	end
end

-- Seconds until something the server stamped is due on this screen. More than a second is no delay but a clock that is wrong.
local function ahead(self: ClientWorld, stamp: number, now: number): number
	local wait = Protocol.unstamp(stamp, now) - (now + (self.offset or 0) - ClientWorld.DELAY)
	return if wait < 1 then math.max(0, wait) else 0
end

-- Whether what happened to fighter `id` through a blow of `by` belongs to what you did, which is shown without delay.
local function yours(self: ClientWorld, id: number?, by: number?): boolean
	return self.yourId ~= 0 and (by or id) == self.yourId
end

-- The same for things that do not come as messages, like severed pieces: how long to keep them out of sight.
function ClientWorld.wait(self: ClientWorld, stamp: number, id: number?, by: number?, now: number): number
	return if yours(self, id, by) then 0 else ahead(self, stamp, now)
end

-- What happened to a fighter, in the order in which it happened. now = nil: all of it, whatever its time.
local function catchUp(self: ClientWorld, f: Fighter, now: number?)
	while f.changes[1] and not (now and ahead(self, f.changes[1].stamp, now) > 0) do
		change(self, f, table.remove(f.changes, 1))
	end
end

local function applyAction(f: Fighter, action: any, startTime: number)
	f.state.action = action
	f.startTime = startTime
end

-- What somebody else's blow makes of your own body: it begins when the blow is seen, not when it is heard of. A swing of
-- yours that was parried or stopped is your own affair and shows at once.
local OWN_AFFAIR = { Feint = true, Draw = true, Parried = true }
local function suffered(a: any): boolean
	return a ~= nil and a.kind == "Stagger" and not OWN_AFFAIR[a.move or ""]
end

-- A blow or a guard of yours that the server refuses is not wiped off the screen but drawn back, like a feint. It exists only
-- here: id FREE, and nothing has to wait for its end; or ENDING, when what it came out of is not over yet for the server, but
-- will be `over` seconds after this began.
local TAKE_BACK, FREE, ENDING = 0.15, 0, -1 -- seconds; ids that no server gives
local EARLY, MOST_LATE = -0.1, 0.2 -- seconds
local function takenBack(a: any): boolean
	return a ~= nil and a.id <= FREE and a.kind == "Stagger" and a.move == "Feint"
end
local function free(a: any, t: number): boolean
	return a == nil or (takenBack(a) and (a.id == FREE or t >= a.over))
end

-- What the server says your body does since `start`, and from when it is shown. It cannot know of what it never let begin: if
-- that is on screen, the body comes out of it, and from the beginning, or it would jump. It is over at the same time. Not a fall:
-- its time is the way the body flies, and that is the server's.
local function outOf(f: Fighter, a: any, start: number, now: number): (any, number)
	local shown = f.state.action
	if not a or a.kind ~= "Stagger" or Locomotion.airborne(a) or not shown or not (f.predicted or takenBack(shown)) then
		return a, start
	end
	a = table.clone(a)
	a.from, a.fromT = shown, f.state.actionT
	a.duration = math.max(a.duration - math.max(0, now - start), 0.05)
	return a, math.max(start, now)
end

-- Something your body does on the server, heard of when it is `t` seconds old and shown at `from` of its time until now, does not
-- jump there: it runs faster until it has caught up, within the windup if it can. hold and shownTime do the rest.
local CATCH_UP, HASTE = 1.5, 4 -- times its own pace: at least, and at most
local function catching(f: Fighter, a: any, from: number, t: number, now: number)
	if t - from > 1e-3 then
		f.held = { start = f.startTime, at = from, length = t - from, since = now, pace = math.clamp((a.startup - from) / math.max(a.startup - t, 1e-3), CATCH_UP, HASTE) }
	end
end

local TRIP = 0.3 -- weight of the newest round trip in their mean
local function actionChange(self: ClientWorld, m: any)
	local f = self.fighters[m.id]
	if not f then
		return
	end
	if m.id ~= self.yourId or suffered(m.action) or #f.actions > 0 then
		table.insert(f.actions, m) -- applied when the displayed time reaches it
		return
	end
	local p = f.predicted
	local a: any = m.action
	local was = f.state.action
	local swing = if a and a.kind == "Attack" then a elseif a then a.from else nil
	if was and was.kind == "Attack" and not was.stopAt and swing and swing.stopAt and (swing.id == was.id or (p and p.action.move == swing.move)) then
		f.beyond = { id = swing.id, at = f.state.actionT, since = self.now or m.time }
	end
	if not a and (p or takenBack(was)) then
		return -- the previous action ending; the swing just started on screen stays
	end
	if p and a and a.kind == p.action.kind and a.move == p.action.move then
		local now = self.now or m.time
		self.trip = self.trip + TRIP * (now - p.startTime - self.trip)
		self.late = math.clamp(m.startTime - p.startTime, EARLY, MOST_LATE)
		if a.kind == "Attack" and self.options.weapons then
			local key, move = `{a.weapon}/{a.move}`, self.options.weapons.all[a.weapon].moves[a.move]
			self.ready[key] = p.startTime + self.late + a.startup + move.active + move.recovery + move.cooldown
		end
		local own: any, before: any = table.clone(a), p.action
		own.from, own.fromT = before.from, before.fromT -- what was on screen, a little older or younger than there
		if p.lowered and not own.releasedAt then
			own.releasedAt, own.duration = p.lowered.at, p.lowered.duration
		end
		-- The swing already on screen keeps its own start, so confirmation does not make it jump.
		applyAction(f, own, p.startTime)
		f.ownClock = true
		local t = now - p.startTime
		if own.startup < before.startup and t < before.startup and t > 0 then -- a riposte: it is wound up faster
			catching(f, own, t * own.startup / before.startup, t, now)
		end
	elseif p and a and a.kind == "Guard" and p.action.kind == "Guard" and not p.lowered then
		-- The server saw another blow coming: from the line shown so far the blade goes over to that one.
		local over, now = table.clone(a), self.now or m.startTime
		over.from, over.fromT = p.action, math.max(0, now - p.startTime)
		applyAction(f, over, now)
		f.ownClock = true
	elseif f.ownClock and a and f.state.action and a.id == f.state.action.id then
		local state: any = f.state
		state.action = a -- the same swing, stopped or released
	else
		local now, t = self.now or m.startTime, f.state.actionT
		local new = a ~= nil and not (was and was.id == a.id)
		self.late, self.wanted = 0, if new then nil else self.wanted
		local fresh = new and (a.kind == "Attack" or a.kind == "Guard") and not a.stopAt and not a.releasedAt
		if fresh and now > m.startTime then
			a = table.clone(a)
			a.from, a.fromT = was, if was then t else nil
		end
		applyAction(f, a, m.startTime)
		f.ownClock = false
		if new and a.move == "Feint" and a.from then
			self.ready[`{a.weapon}/{a.from.move}`] = m.startTime + a.duration -- given up: it is free again when that is over
		end
		if fresh then
			catching(f, a, 0, now - m.startTime, now)
		end
	end
	f.predicted = nil
end

-- Shows again what was there before a prediction that did not come true.
local function undo(self: ClientWorld, f: Fighter)
	local p = f.predicted
	if not p then
		return
	end
	f.predicted = nil
	local now, before, shown = self.now or p.startTime, p.before.action, f.state.action -- nothing shown: a guard that is down again
	-- a guard out of a windup, a blow out of a guard: the server never gave that up, so it is still there and has to be seen
	local goesOn = before ~= nil and ((before.kind == "Attack" and p.startTime - p.before.startTime < before.startup)
		or (before.kind == "Guard" and not before.releasedAt))
	self.ready[`{p.action.weapon}/{p.action.move}`] = nil -- it never was
	if shown and p.action.kind ~= "Roll" and not goesOn and now > p.startTime then
		local since = now - p.before.startTime
		local left = if free(before, since) then 0 else (before.over or before.duration) - since
		applyAction(f, {
			id = if left > 0 then ENDING else FREE, kind = "Stagger", move = "Feint", weapon = p.action.weapon, limb = p.action.limb,
			pitch = p.action.pitch, startup = 0, duration = math.max(TAKE_BACK, left), over = left, from = shown, fromT = now - p.startTime,
		}, now)
		f.ownClock, f.state.actionT = true, 0
	else
		applyAction(f, p.before.action, p.before.startTime)
		f.ownClock = p.before.ownClock
	end
end

local function refused(self: ClientWorld, m: any)
	local f = self.fighters[self.yourId]
	local wanted = self.wanted
	if wanted and wanted.seq == m.seq then
		self.wanted = nil -- nothing was shown yet
	elseif f and f.predicted and f.predicted.seq == m.seq then
		undo(self, f)
	else
		return
	end
	if self.options.refused then
		self.options.refused(m.reason)
	end
end

function ClientWorld.receive(self: ClientWorld, message: any)
	local kind = message.type
	if kind == "welcome" then
		self.yourId = message.yourId
	elseif kind == "impact" then
		table.insert(self.impacts, message)
		if message.kind == "Parried" and message.on == self.yourId and self.yourId ~= 0 then
			self.riposte = Protocol.unstamp(message.stamp, self.now or 0) + CombatState.RIPOSTE
		end
	elseif kind == "refused" then
		refused(self, message)
	elseif kind == "spawn" then
		spawn(self, message)
	elseif kind == "body" or kind == "status" or kind == "equipped" or kind == "shove" or kind == "grown" or kind == "held" then
		local id = if kind == "shove" then self.yourId else message.id
		local f = self.fighters[id]
		if f then
			table.insert(f.changes, message)
			if kind ~= "shove" and yours(self, id, message.by) then
				catchUp(self, f, nil)
			end
		end
	elseif kind == "stance" then
		local f = self.fighters[message.id]
		if f then
			f.side, f.safe, f.elite = message.side, message.safe, message.elite
		end
	elseif kind == "action" then
		actionChange(self, message)
	elseif kind == "removed" then
		self:remove(message.id)
	end
end

-- A server that hangs leaves out that time (Config.MaxStep), so its blows strike later by as much. What somebody else does stands
-- still here meanwhile, as far along as the server gets in the long frame, and goes on from there: what is seen and what strikes
-- stay the same. That it hangs shows in packets that do not come; how much was left out, in the body's clock of the next one.
local STEP = Config.MaxStep -- seconds that an action goes on after the newest packet

-- The action, and a grown weapon, of before the hang begin so much later. What the server said after it has that in it.
local function later(f: Fighter, gap: Gap)
	if f.told < gap.mid then
		local old = f.startTime
		f.startTime += gap.lost
		if f.held and f.held.start == old then
			f.held.start = f.startTime
		end
		if f.trace and f.trace.start == old then
			f.trace.start = f.startTime
		end
	end
	local growth = f.growth
	if growth and f.grownAt < gap.mid then
		f.growth = { weapon = growth.weapon, move = growth.move, startTime = growth.startTime + gap.lost }
	end
end

-- What somebody else has begun by now, and when they are shown: `shown`, or earlier as long as the server hangs.
local function acts(f: Fighter, shown: number): number
	while true do
		local m, gap = f.actions[1], f.gaps[1]
		if gap and (not m or m.time >= gap.mid) and shown >= (if m then math.min(gap.to, m.time) else gap.to) then
			later(f, table.remove(f.gaps, 1) :: Gap)
		elseif m and m.time <= shown then
			table.remove(f.actions, 1)
			applyAction(f, m.action, m.startTime)
			f.told = m.time
		else
			break
		end
	end
	return math.min(shown, if f.gaps[1] then f.gaps[1].from else f.samples[#f.samples].time + STEP)
end

-- now: this client's estimate of server time.
function ClientWorld.motion(self: ClientWorld, packet: any, now: number)
	if self.motionSeq and not Protocol.newer(packet.seq, self.motionSeq) then
		return
	end
	self.motionSeq = packet.seq
	self.heard, self.waited = now, 0
	-- How far this client's clock runs ahead of the data it receives. Follows the fastest recent packet, so jitter
	-- delays nothing and a clock error cancels out.
	local sample = packet.time - now
	self.offset = if self.offset then math.max(sample, self.offset - 0.001) else sample
	for _, record in packet.records do
		local f = self.fighters[record.id]
		if f then
			local before, new = f.samples[#f.samples], sampleOf(packet.time, record)
			local passed, lived = new.time - before.time, new.clock - before.clock
			if passed - lived > LOST and record.id ~= self.yourId then
				table.insert(f.gaps, { mid = before.time + passed / 2, from = before.time + math.max(0, lived), to = new.time, lost = passed - lived })
			end
			table.insert(f.samples, new)
			while #f.samples > ClientWorld.SAMPLES do
				table.remove(f.samples, 1)
			end
		end
	end
end

-- Your own body in somebody's hand is where the server has it, seen as late as the hand. It gets there in a moment from where it was.
local INTO = 0.15 -- seconds
local function hanging(f: Fighter, shown: number, now: number, passed: number)
	local s, hang = f.state, f.hang
	local clock = s.time
	interpolate(f, shown)
	s.time = clock + passed
	local left = if hang then 1 - math.clamp((now - hang.since) / INTO, 0, 1) else 0
	if hang and left > 0 then
		s.frame = (s.frame + hang.off * left) * CFrame.Angles(0, ((hang.turn + math.pi) % (2 * math.pi) - math.pi) * left, 0)
	end
end

-- Your own body has been let go of. It leaves from where the server had it then, looking the way it looked there: the way of a
-- throw is told from that (Action.yaw), and what this client showed last may be a tenth of a second old, half a turn before.
local function loosen(f: Fighter, from: Protocol.Freed)
	local s = f.state
	local ground, gone = CFrame.new(from.pos) * CFrame.Angles(0, from.yaw, 0), Vector3.zero
	if Locomotion.airborne(s.action) then
		local a: any = s.action
		local way = Locomotion.direction(from.yaw, a.yaw or 0)
		ground -= way * (Locomotion.carried(a, from.t))
		gone = way * (Locomotion.carried(a, s.actionT))
	end
	s.frame, s.air = ground + gone, Locomotion.lifted(s.action, s.actionT)
	f.loose = { frame = ground, air = s.air }
end

-- Where your own body has just been let go of, at the start of the fall; once.
function ClientWorld.loose(self: ClientWorld): Loose?
	local f = self.fighters[self.yourId]
	local loose = f and f.loose
	if f then
		f.loose = nil
	end
	return loose
end

-- Where your own body hangs, on the ground under it, and how high; nil: on its own feet.
function ClientWorld.hung(self: ClientWorld): (CFrame?, number)
	local f = self.fighters[self.yourId]
	if f and f.alive and f.view and f.state.held then
		return f.state.frame, f.state.air
	end
	return nil, 0
end

-- start: when it began, if that was a moment before this frame.
local function begin(self: ClientWorld, f: Fighter, action: any, now: number, seq: number?, start: number?)
	local since = start or now
	self.wanted = nil -- on the server too only the last word counts
	f.predicted = {
		action = action, startTime = since, expires = now + ClientWorld.PREDICTION_TIMEOUT, seq = seq,
		before = { action = f.state.action, startTime = f.startTime, ownClock = f.ownClock },
	}
	applyAction(f, action, since)
	f.ownClock = true
	f.state.actionT = now - since
end

-- Whether your own body could roll at all: alive, and on two legs.
function ClientWorld.canRoll(self: ClientWorld): boolean
	local f = self.fighters[self.yourId]
	if not f or not f.alive or f.state.held then
		return false
	end
	for name, limb in f.kit.limbs or {} do
		if limb.kind == "Leg" and f.state.missing[name] then
			return false
		end
	end
	return true
end

-- Starts your own roll on screen (and with it, through Mover, for real) before the server has answered: at once, or as soon
-- as the action under way lets go of the body, by the rule the server uses. yaw as Pose.Action.yaw. seq: of the intent, to
-- recognise a refusal.
-- Returns false when nothing will be shown until the server says so.
function ClientWorld.roll(self: ClientWorld, yaw: number, now: number, seq: number?): boolean
	local f = self.fighters[self.yourId]
	if not f or not self:canRoll() then
		return false
	end
	local a = f.state.action
	local t = math.max(0, now - f.startTime)
	if not free(a, t) and not CombatState.rollable(a, t) then
		local waits = if a.kind == "Attack" then a.stopAt ~= nil or t >= a.startup
			else a.kind == "Roll" or a.move == "Feint" or a.move == "Draw"
		if not waits then
			return false
		end
		self.wanted = { yaw = yaw, move = nil, pitch = 0, seq = seq, asked = now, untilTime = now + ClientWorld.BUFFER }
		return true
	end
	begin(self, f, {
		id = 0, kind = "Roll", weapon = f.state.weapon or "", move = nil, limb = f.state.hand or "", pitch = 0, startup = 0,
		duration = Locomotion.ROLL.time, yaw = yaw, from = a, fromT = if a then t else nil,
	}, now, seq)
	return true
end

-- Your guard goes up as the key goes down, on the line that meets the blow you see coming, by the rule of the server.
-- Returns false when nothing is shown until the server says so.
function ClientWorld.raise(self: ClientWorld, pitch: number, now: number, seq: number?): boolean
	local f = self.fighters[self.yourId]
	local weapons = self.options.weapons
	if not f or not f.alive or not weapons then
		return false
	end
	local s = f.state
	local a, hand = s.action, s.hand
	local weapon = if s.weapon then weapons.all[s.weapon] else nil
	local guard = weapon and weapon.guard
	local t = math.max(0, now - f.startTime)
	if self.wanted and CombatState.heavyKey(s.weapon, self.wanted.move) then
		self.wanted = nil -- as on the server: a heavy blow that waits is given up for a guard
	end
	-- Out of a windup as early as a feint. Never out of a recovery, only if that is over by the time the server hears of it:
	-- it would take the guard back.
	local struck = a ~= nil and a.kind == "Attack"
		and (if t < a.startup then CombatState.rollable(a, t) else t + self.trip / 2 >= a.duration + self.late)
	if not guard or not hand or f.predicted or s.held
		or (not free(a, t) and not (a.kind == "Guard" and a.releasedAt) and not struck) then
		return false
	end
	local arms = 0
	for _, limb in weapon.limbs do
		arms += if f.kit.limbs[limb] and not s.missing[limb] then 1 else 0
	end
	if arms < weapon.hands then
		return false
	end
	local threats: { CombatState.Threat } = {}
	for id, other in self.fighters do
		local action = other.state.action
		if id ~= self.yourId and other.alive and action and action.kind == "Attack" and not CombatState.spares(other, f) then
			local limb = other.kit.limbs and other.kit.limbs[action.limb]
			table.insert(threats, { frame = other.state.frame, action = action, t = other.state.actionT, side = if limb then limb.side else 1 })
		end
	end
	local line, height = CombatState.guardLine(s.weapon, s.frame, threats, if hand == "LeftArm" then -1 else 1)
	begin(self, f, {
		id = 0, kind = "Guard", weapon = s.weapon, move = line or guard.default, limb = hand, pitch = math.clamp(height or pitch, -0.6, 0.6),
		startup = guard.raise, duration = math.huge, from = a, fromT = if a then t else nil,
	}, now, seq)
	return true
end

-- And it comes down as the key comes up.
function ClientWorld.lower(self: ClientWorld, now: number)
	local f = self.fighters[self.yourId]
	local weapons = self.options.weapons
	local a = f and f.state.action
	if not f or not weapons or not a or a.kind ~= "Guard" or a.releasedAt then
		return
	end
	local t = math.max(0, now - f.startTime)
	local lowered = table.clone(a)
	lowered.releasedAt, lowered.duration = t, t + weapons.all[a.weapon].guard.lower
	f.state.action, f.ownClock = lowered, true
	if f.predicted then
		f.predicted.lowered = { at = t, duration = lowered.duration }
	end
end

-- How long the server keeps a blow that is asked for now, while `a` still runs; nil if it would not take it.
local function waits(self: ClientWorld, f: Fighter, a: any, now: number, move: string): number?
	local t = now - f.startTime
	if a.kind == "Attack" then
		-- the request is there half a round trip later: then the blade may be on its way that is still raised here
		return if a.stopAt or t + self.trip / 2 >= a.startup then CombatState.kept(a, t, f.state.weapon, move) else nil
	elseif a.kind == "Roll" then
		return CombatState.ROLL_BUFFER
	end
	return if a.kind == "Stagger" and (a.move == "Feint" or a.move == "Draw") then CombatState.BUFFER else nil
end

-- Shows your own blow if it may begin now, by the rule of the server; false: not yet, or not at all. asked: when the key went down.
local function strike(self: ClientWorld, f: Fighter, moveName: string, pitch: number, now: number, seq: number?, asked: number): boolean
	local back = f.state.action
	local weaponId = f.state.weapon
	local limbs: { [string]: boolean }, legs = {}, 0
	for name, limb in f.kit.limbs or {} do
		limbs[name] = not f.state.missing[name]
		legs += if limb.kind == "Leg" and limbs[name] then 1 else 0
	end
	local running = not free(back, 0)
	local waitedFor = if running and back.over then table.clone(back) else back -- not for the picture, for what the server does
	if running and back.over then
		waitedFor.duration = back.over
	end
	-- whether the meter is full the server will say itself
	local weapon, move, limb, chained, at = CombatState.follows(if running then waitedFor else nil, if running then now - f.startTime - self.late else 0, moveName,
		{ alive = true, limbs = limbs, weapon = weaponId, hand = f.state.hand, natural = f.kit.natural, charged = true })
	if not weapon or not move or (weapon.hands == 0 and legs < 2) then
		return false -- a kick on the only leg is a leap, and that begins with the server's word
	end
	local growth = f.growth -- the server corrects the aim of a grown weapon's blows
	local held = growth and growth.weapon == weapon.id and weapon.moves[growth.move]
	local grow = held and held.ultimate
	-- as on the server: as soon as it may, which was a moment ago, but not before the key; and out of the pose of that moment
	local key = `{weapon.id}/{move.id}`
	local ready = self.ready[key] or 0
	if now < ready then
		return false
	end
	local start = math.clamp(math.max(f.startTime + self.late + at, ready), asked, now)
	local startup = CombatState.windup(weapon, move, chained)
	if not chained then
		startup *= if now + self.trip / 2 <= self.riposte then CombatState.RIPOSTE_WINDUP else 1 -- if it is there in time
		self.riposte = 0
	end
	local action = {
		id = 0, kind = "Attack", weapon = weapon.id, move = move.id, limb = limb,
		pitch = math.clamp(pitch + (if grow and grow.kind == "Grow" then grow.aim else 0), move.arc.pitchMin, move.arc.pitchMax),
		startup = startup, duration = startup + move.active + move.recovery,
		from = back, fromT = if back then math.max(0, f.state.actionT - (now - start)) else nil,
	}
	begin(self, f, action, now, seq, start)
	self.ready[key] = start + action.duration + move.cooldown
	return true
end

-- Starts your own swing on screen before the server has answered: at once, or as soon as what the body does now lets it (render).
-- Returns false if nothing is shown yet.
function ClientWorld.predict(self: ClientWorld, moveName: string, pitch: number, now: number, seq: number?): boolean
	local f = self.fighters[self.yourId]
	if not f or not f.alive or not self.options.weapons then
		return false
	end
	local a = f.state.action
	if free(a, now - f.startTime - self.late) or a.kind == "Guard" then
		return strike(self, f, moveName, pitch, now, seq, now)
	end
	local kept = waits(self, f, a, now, moveName)
	if kept then
		self.wanted = { yaw = nil, move = moveName, pitch = pitch, seq = seq, asked = now, untilTime = now + kept }
	end
	return false
end

-- frame: on the ground under your own capsule; air: how far your feet are above it.
function ClientWorld.moveOwn(self: ClientWorld, frame: CFrame, dt: number, air: number?)
	local f = self.fighters[self.yourId]
	if f and dt > 0 and not f.state.held then
		f.state = self.options.pose.advance(f.state, f.kit, frame, dt, air)
	end
end

-- Where a limb of a fighter holds what it holds, in the pose on screen; -Z runs along the weapon.
function ClientWorld.gripOf(self: ClientWorld, f: Fighter, name: string): CFrame
	local limb = f.kit.limbs[name]
	local tip = CFrame.new(limb.tip * (f.kit.unit or self.options.baseVoxelSize))
	local strap = self.options.weapons and self.options.weapons.strap(f.state.action, name)
	local bone = if strap then limb.lower else limb.tail or limb.lower
	return f.corner * (f.poses[bone] or CFrame.identity) * tip * (strap or (f.grips :: { [string]: CFrame })[name])
end

local function ultimateOf(self: ClientWorld, weapon: string, move: string): any
	local weapons = self.options.weapons
	local w = weapons and weapons.all[weapon]
	local m = w and w.moves[move]
	return m and m.ultimate
end

-- Draws what a fighter holds: a weapon in its hand, a pair of blades in every hand that is left.
local function placeWeapon(self: ClientWorld, f: Fighter)
	local weapons = self.options.weapons
	local s = f.state
	-- A kick or a claw has no object; its boxes are the limb itself.
	local weapon = if weapons and s.weapon then weapons.all[s.weapon] else nil
	local limbs, grips, hand = f.kit.limbs, f.grips, s.hand
	if not weapon or not limbs or not grips or not hand or not limbs[hand] or not grips[hand] or weapon.hands == 0 then
		destroyWeapon(f)
		f.weaponId = nil
		return
	end
	if f.weaponId ~= s.weapon or f.weaponLook ~= f.look then
		destroyWeapon(f)
		f.weaponId, f.weaponLook = s.weapon, f.look
	end
	local other: string? = nil
	if weapon.dual then
		for _, limb in weapon.limbs do
			other = if limb ~= hand and limbs[limb] and grips[limb] and not s.missing[limb] then limb else other
		end
	end
	if not other and f.off then
		f.off:Destroy()
		f.off = nil
	end
	local what = if s.grown and f.growth then ultimateOf(self, f.growth.weapon, f.growth.move) else nil
	local scale = if what then weapons.scale(what, s.grown) else 1
	local rescale = math.abs(scale - f.scale) > 0.01 or (scale == 1 and f.scale ~= 1) -- not for every hair's breadth
	if rescale then
		f.scale, f.shaft = scale, if what then weapons.shaft(what, s.grown) else 1
	end
	local function place(model: Model?, limb: string): Model
		local placed = model or WeaponModel.build(s.weapon, nil, f.look)
		if not model then
			placed.Parent = self.options.parent
		end
		local handle = placed.PrimaryPart
		if handle then
			handle.CFrame = self:gripOf(f, limb)
		end
		return placed
	end
	f.weapon = place(f.weapon, hand)
	if rescale then
		local giant = f.giant or Giant.new(f.weapon :: Model, s.weapon)
		giant:set(f.scale, f.shaft)
		f.giant = if scale == 1 then nil else giant
	end
	if other then
		f.off = place(f.off, other)
	end
end

local GIANT = 2 -- times its own size from which on a weapon is larger than what it strikes

-- Lets a fighter's weapon hang where it is for a moment and then catch up. On screen only.
local RECOIL = 1.2 -- times its own pace: what was thrown back does not hurry, or it would be thrown harder
local function caught(f: Fighter): boolean
	local h = f.held
	return h ~= nil and h.start == f.startTime and f.state.actionT <= h.at
end
function ClientWorld.hold(self: ClientWorld, id: number, seconds: number)
	local f = self.fighters[id]
	if not f or not f.state.action then
		return
	end
	local h, now = f.held, self.now or 0
	if h and caught(f) then
		h.length = math.max(h.length, now - h.since + seconds)
	else
		f.held = { start = f.startTime, at = f.state.actionT, length = seconds, since = now, pace = CATCH_UP }
	end
end

-- A weapon that still hangs does so for this long altogether, counted from when it began to; at once over if that is past.
function ClientWorld.settle(self: ClientWorld, id: number, seconds: number): boolean
	local f = self.fighters[id]
	local h = f and f.held
	if not f or not h or not caught(f) then
		return false
	end
	h.length = math.max(seconds, (self.now or h.since) - h.since)
	h.pace = if f.state.action.stopAt then RECOIL else CATCH_UP
	return true
end

local function shownTime(f: Fighter, t: number): number
	local h = f.held
	if not h then
		return t
	end
	local since = t - h.at
	if h.start ~= f.startTime or since < 0 or since >= h.length * h.pace / (h.pace - 1) then
		f.held = nil
		return t
	end
	return h.at + math.max(0, since - h.length) * h.pace
end

-- A body gives way under a blow that took nothing off it: on a guard, on iron. On screen only; what the server says about a
-- body that was really hurt is stronger and stays.
local AGAIN = 0.15 -- seconds in which a second one adds nothing
function ClientWorld.sway(self: ClientWorld, id: number, direction: Vector3, power: number)
	local f = self.fighters[id]
	if not f or not f.view or power <= 0 then
		return
	end
	local s, before = f.state, f.state.flinch
	if before and s.time - before.at < AGAIN and before.power >= power then
		return
	end
	local v = s.frame:VectorToObjectSpace(direction)
	if (v * Vector3.new(1, 0, 1)).Magnitude > 1e-3 then
		s.flinch = { at = s.time, yaw = math.atan2(-v.X, v.Z), power = power }
	end
end

-- Where a grip has gone since the frame before, within one action.
local function path(self: ClientWorld, f: Fighter, limb: string): Contact.Path
	local to = self:gripOf(f, limb)
	local t = f.trace
	if t and t.render == self.renders and t.limb == limb then
		return { from = t.from, to = to }
	end
	local from = if t and t.start == f.startTime and t.limb == limb and t.render == self.renders - 1 then t.to else nil
	f.trace = { start = f.startTime, limb = limb, render = self.renders, from = from, to = to }
	return { from = from, to = to }
end

-- What the weapon a fighter is swinging meets in this frame, see Contact. skip: ids of fighters that do not count any more.
-- Ask in every frame of the swing: it goes on from where the weapon was when it was last asked.
function ClientWorld.contact(self: ClientWorld, f: Fighter, skip: { [number]: any }?): Contact.Meeting?
	local a = f.state.action
	local weapon = a and self.options.weapons and self.options.weapons.all[a.weapon]
	if not weapon or not f.grips or not f.grips[a.limb] then
		return nil
	end
	if f.scale > GIANT then
		return Contact.overrun(f, self.fighters, self:gripOf(f, a.limb), Giant.boxes(weapon.boxes, f.scale, f.shaft), skip)
	end
	-- When your blow is judged, the others are further than you see them: by what they are shown late, and by the way there and
	-- back without the start the server gives your swing.
	local ahead = if f.id == self.yourId then ClientWorld.DELAY + self.trip - math.min(self.trip / 2, Config.MaxAdvance) else 0
	return Contact.find(f, self.fighters, function(other: Fighter, limb: string): Contact.Path
		return path(self, other, limb)
	end, skip, ahead)
end

-- The size of a weapon now. Your own grows as your blow lands on the ground, without waiting for the server's word.
local function growing(self: ClientWorld, f: Fighter, id: number, at: number)
	local s, weapons = f.state, self.options.weapons
	local a = s.action
	if id == self.yourId and weapons and a and a.kind == "Attack" and not a.stopAt and at - f.startTime >= a.startup then
		local what = ultimateOf(self, a.weapon, a.move)
		local startTime = f.startTime + a.startup
		-- once for each blow: a hammer that was struck out of its size does not grow again
		if what and what.kind == "Grow" and not (f.guessed and f.guessed.start == f.startTime) then
			if not f.growth or f.growth.startTime < startTime - 1 then
				f.growth = { weapon = a.weapon, move = a.move, startTime = startTime }
				f.guessed = { start = f.startTime, untilTime = at + ClientWorld.PREDICTION_TIMEOUT }
			end
		end
	end
	local untilTime = f.guessed and f.guessed.untilTime
	if f.guessed and untilTime and at > untilTime then
		f.growth, f.guessed.untilTime = nil, nil
	end
	local growth = f.growth
	local since = if growth then at - growth.startTime else -1
	local what = if growth and s.weapon == growth.weapon then ultimateOf(self, growth.weapon, growth.move) else nil
	s.grown = if what and since >= 0 then weapons.grown(what, since) else nil
end

-- Whether a fighter may put his weapon down: he stands about, and nobody else is alive within SIGHT.
local function calmly(self: ClientWorld, id: number, f: Fighter): boolean
	local s = f.state
	if not f.alive or s.action or s.walk > 0.02 or s.air ~= 0 or math.abs(s.turn) > 0.1 then
		return false
	end
	for other, o in self.fighters do
		if other ~= id and o.alive and (o.state.frame.Position - s.frame.Position).Magnitude < ClientWorld.SIGHT then
			return false
		end
	end
	return true
end

function ClientWorld.render(self: ClientWorld, now: number)
	self.renders += 1
	local passed = math.max(0, now - (self.now or now))
	self.now = now
	local shown = now + (self.offset or 0) - ClientWorld.DELAY
	local kept = if self.heard and now - self.heard > ClientWorld.QUIET then math.min(passed, ClientWorld.PATIENCE - self.waited) else 0
	self.waited += kept
	for id, f in self.fighters do
		catchUp(self, f, now)
		if not f.view then
			continue
		end
		local s, at = f.state, now
		if id == self.yourId then
			local freed = f.freed -- the fall came with it; the time of the one is rounded, that of the other is not
			while f.actions[1] and f.actions[1].time <= shown + (if freed then 0.002 else 0) do
				local m = table.remove(f.actions, 1) :: any
				local action, start = outOf(f, m.action, m.startTime + now - shown, now) -- it lasts as long here as it does there
				f.predicted, f.ownClock = nil, false
				self.wanted = nil
				applyAction(f, action, start)
			end
			local p = f.predicted
			if p then
				p.expires += kept
				if now > p.expires then
					undo(self, f)
				end
			end
			if f.guessed and f.guessed.untilTime then
				f.guessed.untilTime += kept
			end
			s.actionT = math.max(0, now - f.startTime)
			local a = s.action
			if a and f.ownClock and s.actionT > a.duration then
				applyAction(f, nil, f.startTime + a.duration)
				f.ownClock = false
			end
			local wanted = self.wanted
			if wanted and now > wanted.untilTime + (if wanted.move then self.late else 0) then -- as it is known by now
				self.wanted = nil
			elseif wanted and wanted.yaw and CombatState.rollable(s.action, s.actionT) then
				self.wanted = nil
				self:roll(wanted.yaw, now, wanted.seq)
			end
			s.actionT = shownTime(f, s.actionT)
			if wanted and wanted.move and self.wanted and f.alive and (s.action or now - f.startTime >= self.late) then
				strike(self, f, wanted.move, wanted.pitch, now, wanted.seq, wanted.asked)
			end
			if s.held then
				hanging(f, shown, now, passed)
			elseif freed then
				f.freed = nil
				loosen(f, freed)
			end
			-- A server that hangs drops time (Config.MaxStep), this client does not: without this the body would breathe apart
			-- from the one that blows are judged with, by more after every hitch.
			local last = f.samples[#f.samples]
			if last then
				local off = last.clock + math.max(0, now + (self.offset or 0) - last.time) - s.time
				local most = math.clamp(math.abs(off), ClientWorld.CATCH_UP, HURRY) * passed
				s.time += math.clamp(off, -most, most)
				if not s.held then
					local look = s.frame.LookVector
					s.phase = InStep.step(f.inStep, s.phase, s.walk, s.frame.Position, math.atan2(-look.X, -look.Z), last, now + (self.offset or 0))
				end
			end
		else
			at = acts(f, shown)
			interpolate(f, shown)
			s.actionT = shownTime(f, math.max(0, at - f.startTime))
		end
		growing(self, f, id, at)
		s.rested = self.options.pose.rested(s, passed, calmly(self, id, f))
		solve(self, f)
		f.view:setPoses(f.corner, f.poses)
		placeWeapon(self, f)
	end
	self.remains:frame(now)
	-- After the bodies, so that a hit-stop holds what the blow has made of them.
	if #self.impacts > 0 then
		local waiting = self.impacts
		self.impacts = {}
		for _, m in waiting do
			if self:wait(m.stamp, nil, m.by, now) > 0 then
				table.insert(self.impacts, m)
			elseif self.options.impact then
				self.options.impact(m)
			end
		end
	end
end

return ClientWorld
