--!strict
-- What one fighter is doing, and what they may do next. Pure: times are seconds on any clock the caller likes.
-- It produces Pose.Action values, which are never mutated. The action time of m.action is now - m.since.

local Weapons = require(script.Parent.Weapons)
local Pose = require(script.Parent.Pose)
local Falling = require(script.Parent.Falling)
local Locomotion = require(script.Parent.Locomotion)

-- The least seconds from the first motion of a blow until it is live: the first of an exchange, a heavy one, one that follows
-- another. What a player needs to see it, decide, and be heard by the server.
export type Tells = { light: number, heavy: number, chain: number }
export type Caps = {
	alive: boolean,
	limbs: { [string]: boolean }, -- limb name -> still works
	weapon: string?, hand: string?, -- held weapon and the limb holding it
	yaw: number?, -- which way the body is travelling, as Action.yaw: where a lost limb throws it
	tempo: number?, -- windups take this many times as long (1); opponents telegraph with it
	tells: Tells?, -- and at least this long
	natural: { string }?, -- weapons that are part of the body and still on it (Weapons.natural); nil: a kick
	winded: boolean?, -- too little stamina for a roll
	charged: boolean?, -- the meter of the held weapon is full: its ultimate may be used
}
export type Intent = {
	kind: "Attack" | "Feint" | "GuardUp" | "GuardDown" | "Equip" | "Roll",
	move: string?, pitch: number?, -- Equip: move is the id of the weapon to draw
	yaw: number?, -- Roll: where to, seen from the body, as Action.yaw. A blow that goes up a wall: how a body looks that faces it, world
	advance: number?, -- latency compensation: the action starts this far in
}
export type Event = {
	-- Broken: a wound has broken its blow.
	-- Thrown, Dropped: somebody who held it has let go of it in the air (Locomotion.lifted).
	-- Falling: no ground under it any more. Landed: there is again; duration: how long that staggers it.
	kind: "Clash" | "Blocked" | "Wall" | "Parried" | "Hit" | "WeaponLost" | "Knockdown" | "Broken" | "Thrown" | "Dropped" | "Falling" | "Landed",
	at: number?, -- action time of the stop (Attack.stoppedAt)
	duration: number?, -- recoil or stagger length
	yaw: number?, -- Hit, Knockdown, Thrown: where the blow pushes, as Action.yaw
}
export type Phase = "Idle" | "Windup" | "Active" | "Recovery" | "Recoil" | "Guard" | "Stagger" | "Roll" | "Dead"
export type Machine = {
	action: Pose.Action?, since: number, nextId: number, dead: boolean,
	advance: number, -- how far the player's view of the action is behind
	buffered: { intent: Intent, expires: number, asked: number }?, -- asked: when the key went down
	readyAt: { [string]: number },
	limbs: { [string]: boolean }, -- what worked at the last update
	held: string?, -- and the hand that held the weapon then
	weapon: string?, -- and which weapon that was
	free: number?, -- when the last action was over
	riposte: number?, -- until then the next attack is a riposte
	steady: number?, -- until then it cannot be knocked down (again)
	firm: number?, -- until then no wound breaks a blow of it (again)
	owed: number?, -- and until then its next blow is struck, however slow it is; nil once it has begun
	swatted: boolean?, -- struck out of its leap: it will not land on its feet
}

-- An attacker as the defender could see them: pass their frame and action from that moment, not the newest.
export type Threat = {
	frame: CFrame,
	action: Pose.Action?, t: number, -- action time
	side: number, -- 1 when the weapon is in the right arm, -1 in the left
}

local ROLL_FROM = 0.55 -- share of a recovery after which a roll may cut it short: whoever struck at nothing is open first
local ROLL_BLEND = 0.15 -- seconds after which a rolling body no longer shows what it did before
local FEINT_TIME = 0.15
local LOST_TIME = 0.3
local SPENT_TIME = 0.5 -- at least so long whoever has struck to the end with one arm for two is open, and never less than with both
local PARRIED_TIME = 0.7
local STEADY = 1 -- seconds on its feet before a body can be knocked down again
local LANDED = 0.12 -- seconds a leap that was stopped in the air goes on after its feet are down
local STAGGERS = 0.4 -- what a knockdown is to a body that is steady
local ARM_LOST_TIME, LEG_LOST_TIME = 0.35, 0.6
local DRAW_TIME, DRAW_HEFT = 0.25, 0.2 -- seconds to draw a weapon, and more for a heavy one
local ARMS = { "RightArm", "LeftArm" }
local KICK = { "Kick" }
-- What can be lost, of any body; a leg names a double loss.
local LOSABLE = { "LeftLeg", "RightLeg", "FrontLeftLeg", "FrontRightLeg", "BackLeftLeg", "BackRightLeg", "LeftArm", "RightArm", "Jaw" }
local THREAT_LIMB, THREAT_BODY = 2.5, 1 -- studs added to a weapon's length to tell whether a swing can arrive

local CombatState = {}
CombatState.BUFFER = 0.25 -- seconds something that was asked for too early waits
CombatState.ROLL_BUFFER = 0.35 -- an attack asked for from the middle of a roll on follows it
CombatState.RIPOSTE = 0.6 -- seconds after a parry in which an attack is a riposte
CombatState.RIPOSTE_WINDUP = 0.5 -- the share of its windup that a riposte needs
CombatState.STEADY = 0.25 -- cubic studs of wound that break the blow of most bodies (Pose.Kit.steady)
-- Whoever had a blow broken is spared the next time: seconds after its stagger in which no wound breaks a blow of it, and
-- seconds it has to begin one that is struck through whatever happens. 0 and 0: every blow can be broken.
CombatState.SPARED = { again = 1, answer = 3 }
CombatState.KNOCKDOWN = 1.3 -- seconds from falling to standing again

function CombatState.new(): Machine
	return { action = nil, since = 0, nextId = 1, dead = false, advance = 0, buffered = nil, readyAt = {}, limbs = {}, held = nil, weapon = nil }
end

-- The guard line for a player who did not name one: the one that meets the swing coming from the nearest attacker in
-- front, and that swing's pitch, for a player who did not aim the guard either. nil when nothing is coming, so that the
-- caller leaves the guard where it is (or takes the default).
function CombatState.guardLine(weapon: string, defender: CFrame, threats: { Threat }, side: number?): (string?, number?)
	local own = Weapons.all[weapon]
	if not own or not own.guard then
		return nil, nil
	end
	local best: string?, pitch: number?, nearest = nil :: string?, nil :: number?, math.huge
	local flat = Vector3.new(1, 0, 1)
	for _, threat in threats do
		local a = threat.action
		if not a or a.kind ~= "Attack" or (a.stopAt and threat.t >= a.stopAt) then
			continue
		end
		local w = Weapons.all[a.weapon]
		local move = w and w.moves[a.move :: string]
		if not move or threat.t >= a.startup + move.active then
			continue
		end
		local towards = (threat.frame.Position - defender.Position) * flat
		local distance = towards.Magnitude
		local _, far = Weapons.reach(w, THREAT_LIMB)
		if distance >= nearest or distance > far + THREAT_BODY
			or towards:Dot(defender.LookVector) <= 0 or towards:Dot(threat.frame.LookVector) >= 0 then
			continue
		end
		local line = Weapons.guardAgainst(own, move.id, threat.side, side)
		if line then
			best, pitch, nearest = line, a.pitch, distance
		end
	end
	return best, pitch
end

local function working(w: Weapons.Weapon, caps: Caps): number
	local n = 0
	for _, limb in w.limbs do
		if caps.limbs[limb] then
			n += 1
		end
	end
	return n
end

local HEAVY_HEFT, HEAVY_WINDUP = 0.9, 1.2
-- Is this one of the blows that are all weight: of a heavy weapon, or a heavy attack clearly slower than the first move.
function CombatState.heavy(w: Weapons.Weapon, move: Weapons.Move): boolean
	local slots = w.slots
	return (w.heft or 0) >= HEAVY_HEFT or move.ultimate ~= nil
		or (slots ~= nil and slots.Heavy == move.id and move.startup > w.moves[slots.Primary].startup * HEAVY_WINDUP)
end

-- The attack keys of a weapon that names no moves for them.
local KEYS = table.freeze({ Primary = "Slash", Secondary = "Backslash", Heavy = "Chop" })
-- What an attack key asks for while action `a` runs. A quick key goes on with whatever can follow, so that the same key makes a
-- series. The heavy key always means the heavy blow: if that cannot follow, it waits until it can be begun anew (kept).
function CombatState.meant(w: Weapons.Weapon, key: string, a: Pose.Action?): string
	local id = ((w.slots or KEYS) :: { [string]: string })[key]
	local running = if a and a.kind == "Attack" and a.weapon == w.id then w.moves[a.move :: string] else nil
	if key ~= "Heavy" and running and #running.next > 0 and not table.find(running.next, id) then
		return running.next[1]
	end
	return id
end

-- Whether this is the blow of the heavy key with that weapon in the hand.
function CombatState.heavyKey(weapon: string?, id: string?): boolean
	local w = if weapon then Weapons.all[weapon] else nil
	return w ~= nil and (w.slots or KEYS).Heavy == id
end

local SLACK = 0.05 -- seconds a step may come late
-- Seconds an attack is kept that is asked for `t` seconds into the blow `a`: the heavy one of the weapon in the hand until that
-- blow is over, however it ends, and until the same one may be struck again; every other only BUFFER seconds. The one rule for
-- the server and for the client.
function CombatState.kept(a: Pose.Action, t: number, weapon: string?, id: string): number
	local w = Weapons.all[a.weapon]
	local move = if a.kind == "Attack" and w then w.moves[a.move :: string] else nil
	if not w or not move or not CombatState.heavyKey(weapon, id) then
		return CombatState.BUFFER
	end
	return math.max(CombatState.BUFFER, a.startup + move.active + math.max(move.recovery, w.clashRecoil) + SLACK - t)
end

-- What a body guards with, and the limb that does it: with a shield as long as it has one and the arm to raise it, else with
-- the weapon in its hand. nil: with nothing.
function CombatState.guards(caps: Caps): (Weapons.Weapon?, string?)
	for _, name in caps.natural or KICK do
		local w = Weapons.all[name]
		local limb = w.limbs[1]
		-- an arm that has to hold the weapon as well is not free for it
		if w.guard and caps.limbs[limb] and limb ~= caps.hand then
			return w, limb
		end
	end
	local w = if caps.weapon then Weapons.all[caps.weapon] else nil
	local hand = caps.hand
	if w and w.guard and hand and caps.limbs[hand] and working(w, caps) >= w.hands then
		return w, hand
	end
	return nil, nil
end

-- Whether a guard stops this blow where the two meet. Nothing holds a kick, and a shield no heavy blow: that goes into it, unless
-- the shield is raised into the blow in time. timed: it is, so that this would be a parry. An ultimate goes through even then.
function CombatState.holds(guard: Weapons.Weapon, by: Weapons.Weapon, move: Weapons.Move, timed: boolean?): boolean
	if move.profile.unblockable then
		return false
	end
	return guard.strapped == nil or not CombatState.heavy(by, move) or (timed == true and move.ultimate == nil)
end

-- Seconds a blow is wound up; `chained`: it follows another without a pause.
function CombatState.windup(w: Weapons.Weapon, move: Weapons.Move, chained: boolean, tempo: number?, tells: Tells?): number
	local time = (if chained then move.chainStartup else move.startup) * (tempo or 1)
	return if tells then math.max(time, if chained then tells.chain elseif CombatState.heavy(w, move) then tells.heavy else tells.light) else time
end

-- Until when a started blow may be given up. One that is wound up more slowly may be given up later in it.
local function abandonable(a: Pose.Action, t: number, advance: number): boolean
	local move = Weapons.all[a.weapon].moves[a.move :: string]
	return t - advance < math.min(move.cancelUntil * math.max(1, a.startup / move.startup), a.startup * 0.6)
end

-- Whether an action can be rolled out of at time t: standing or guarding at any time, a windup only as early as it could be
-- feinted, a recovery only when most of it is over. Never while the weapon is live, stopped, or the body staggered.
-- advance: how far the player's view of the action is behind.
function CombatState.rollable(a: Pose.Action?, t: number, advance: number?): boolean
	if not a or a.kind == "Guard" then
		return true
	elseif a.kind ~= "Attack" or a.stopAt then
		return false
	end
	local move = Weapons.all[a.weapon].moves[a.move :: string]
	if t < a.startup then
		return abandonable(a, t, advance or 0)
	end
	return t + 1e-9 >= a.startup + move.active + ROLL_FROM * move.recovery
end

-- Whether the blows of one fighter go past another, as if nobody stood there: they are on one side, or the other is safe.
-- The one rule for the arena and for what a client shows before the arena has spoken.
export type Party = { id: number, side: string?, safe: boolean? }
function CombatState.spares(by: Party, on: Party): boolean
	return by.id ~= on.id and (on.safe == true or (by.side ~= nil and by.side == on.side))
end

-- Nothing can hit the body at this time of its action: in the window of a roll, while the dash of an ultimate carries it, and
-- while it falls out of a hand. A monster that charges or leaps can be hit all the way. It follows from the action alone, so
-- nothing has to be switched off again and nothing can be left on.
function CombatState.evading(a: Pose.Action?, t: number): boolean
	if not a then
		return false
	elseif a.kind == "Roll" then
		return t >= Locomotion.ROLL.evadeFrom and t <= Locomotion.ROLL.evadeTo
	end
	local _, _, carried = Locomotion.carried(a, t)
	local w = Weapons.all[a.weapon]
	local move = if a.kind == "Attack" and w then w.moves[a.move :: string] else nil
	return carried and not (move and move.rush)
end

local function anyArm(caps: Caps): boolean
	return caps.limbs.RightArm == true or caps.limbs.LeftArm == true
end

-- A move of a natural weapon as this body does it, see Weapon.armless.
local function naturally(w: Weapons.Weapon, id: string, caps: Caps): Weapons.Move?
	local last = w.armless
	if last and not anyArm(caps) then
		return if w.moves[id] then w.moves[last] else nil
	end
	return if id == last then nil else w.moves[id]
end

-- Which weapon, move and limb a request means, or why it cannot be done.
function CombatState.choose(id: string, caps: Caps): (Weapons.Weapon?, Weapons.Move?, string)
	local held = if caps.weapon then Weapons.all[caps.weapon] else nil
	if not (held and held.moves[id]) then
		local own = false
		for _, name in caps.natural or KICK do
			local w = Weapons.all[name]
			local move = naturally(w, id, caps)
			if move then
				for _, limb in move.limbs or w.limbs do
					if caps.limbs[limb] and (not move.limb or move.limb == limb) then
						return w, move, limb
					end
				end
				own = true
			end
		end
		if own then
			return nil, nil, "no limb for it"
		end
	end
	local hand = caps.hand
	if not anyArm(caps) then
		return nil, nil, "no arm left"
	elseif not held or not hand then
		return nil, nil, "unarmed"
	elseif not held.moves[id] then
		return nil, nil, "unknown move"
	elseif not caps.limbs[hand] or working(held, caps) < held.hands then
		return nil, nil, "not enough arms"
	end
	local move = held.moves[id]
	if not Weapons.usable(move, caps.limbs) then
		return nil, nil, "that arm is gone"
	elseif move.ultimate and not caps.charged then
		return nil, nil, "meter"
	end
	return held, move, move.limb or hand
end

local choose = CombatState.choose

-- A copy of an action as it was at time t, keeping only as much history as its pose at t still depends on.
local function frozen(a: Pose.Action, t: number): Pose.Action
	local copy = table.clone(a)
	local settled = if a.kind == "Attack" then math.min(t, a.stopAt or math.huge) >= a.startup
		elseif a.kind == "Guard" then math.min(t, a.releasedAt or math.huge) >= (Weapons.all[a.weapon].guard :: Weapons.Guard).raise
		elseif a.kind == "Roll" then t >= ROLL_BLEND
		else false
	if settled or not a.from then
		copy.from, copy.fromT = nil, nil
	else
		copy.from = frozen(a.from, a.fromT or 0)
	end
	return copy
end

local function set(m: Machine, action: Pose.Action, since: number)
	m.action, m.since = action, since
	m.nextId += 1
end

-- behind: how far the player's view is behind if that is more than the start is moved back.
local function attack(m: Machine, now: number, w: Weapons.Weapon, move: Weapons.Move, limb: string, pitch: number, startup: number, advance: number, from: Pose.Action?, fromT: number?, behind: number?)
	local duration = startup + move.active + move.recovery
	m.advance = math.max(advance, behind or 0)
	if m.firm and m.owed then
		m.firm = if now < m.owed then math.max(m.firm, now - advance + startup + move.active) else m.firm
		m.owed = nil
	end
	m.readyAt[`{w.id}/{move.id}`] = now - advance + duration + move.cooldown
	m.buffered = nil
	set(m, {
		id = m.nextId, kind = "Attack", weapon = w.id, move = move.id, limb = limb,
		pitch = math.clamp(pitch, move.arc.pitchMin, move.arc.pitchMax),
		startup = startup, duration = duration, from = from, fromT = fromT,
	}, now - advance)
end

local function opens(w: Weapons.Weapon, move: Weapons.Move): boolean
	return table.find(w.openers, move.id) ~= nil or move.ultimate ~= nil or move.id == w.armless
end

-- Which weapon, move and limb a blow is that was asked for while action `a` ran, if it may begin now, t seconds into that;
-- whether it follows without a pause; and since when in `a` it may begin. The one rule for the server and for the client, which
-- begins it by itself.
function CombatState.follows(a: Pose.Action?, t: number, id: string, caps: Caps): (Weapons.Weapon?, Weapons.Move?, string, boolean, number)
	local w, move, limb = choose(id, caps)
	if not w or not move then
		return nil, nil, limb, false, 0
	end
	local last = if a and a.kind == "Attack" and not a.stopAt and a.weapon == w.id then w.moves[a.move :: string] else nil
	if a and last and table.find(last.next, move.id) then
		local at = a.startup + last.active + last.chainAt
		if t + 1e-9 >= at then
			return w, move, limb, true, at
		end
	end
	if a and a.kind ~= "Guard" and t + 1e-9 < a.duration then
		return nil, nil, "busy", false, 0
	elseif not opens(w, move) then
		return nil, nil, "not an opener", false, 0
	end
	return w, move, limb, false, if a and a.kind ~= "Guard" then a.duration else 0
end

-- Starts a move from a standing start (or out of a guard or a feint). Returns why not.
local function open(m: Machine, intent: Intent, now: number, caps: Caps, advance: number, behind: number?): string?
	local w, move, limb = choose(intent.move or "", caps)
	if not w or not move then
		return limb
	elseif not opens(w, move) then
		return "not an opener"
	elseif (m.readyAt[`{w.id}/{move.id}`] or 0) > now + 1e-9 then
		return "cooldown"
	elseif move.rush then
		for name, works in caps.limbs do
			if not works and string.sub(name, -3) == "Leg" then
				return "needs all legs"
			end
		end
		if move.rush.climb and not intent.yaw then
			return "no wall"
		end
	end
	local from, fromT = nil :: Pose.Action?, nil :: number?
	if m.action then
		fromT = now - m.since
		from = frozen(m.action, fromT :: number)
	end
	local startup = CombatState.windup(w, move, false, caps.tempo, caps.tells)
	if m.riposte and now <= m.riposte then
		startup *= CombatState.RIPOSTE_WINDUP
		advance = math.min(advance, startup * 0.5)
	end
	m.riposte = nil
	attack(m, now, w, move, limb, intent.pitch or 0, startup, math.clamp(advance, 0, startup * 0.5), from, fromT, behind)
	if move.rush and move.rush.climb and m.action then
		m.action.yaw = intent.yaw
	end
	return nil
end

-- Over the shoulder, out of whatever the body is doing now.
local function roll(m: Machine, intent: Intent, now: number, caps: Caps, advance: number): string?
	if not caps.limbs.RightLeg or not caps.limbs.LeftLeg then
		return "needs both legs"
	elseif caps.winded then
		return "stamina"
	end
	local a = m.action
	local t = now - m.since
	advance = math.clamp(advance, 0, Locomotion.ROLL.evadeFrom)
	m.advance, m.buffered = advance, nil
	set(m, {
		id = m.nextId, kind = "Roll", weapon = caps.weapon or "", limb = caps.hand or "", pitch = 0, startup = 0, duration = Locomotion.ROLL.time,
		yaw = ((intent.yaw or 0) + math.pi) % (2 * math.pi) - math.pi, from = if a then frozen(a, t) else nil, fromT = if a then t else nil,
	}, now - advance)
	return nil
end

-- Starts what was asked for before it could be done. may: since when it can be done.
-- A player's request took a while to get here, and their screen has begun the blow by itself: as soon as it could begin, but not
-- before the key went down. So much is given back, as to a blow from standing.
local function given(b: { intent: Intent, asked: number }, may: number, now: number): (number, number)
	local behind = b.intent.advance or 0
	return if behind > 0 then math.max(0, now - math.max(may, b.asked)) else 0, behind
end
local function begin(m: Machine, b: { intent: Intent, expires: number, asked: number }, may: number, now: number, caps: Caps): boolean
	if b.intent.kind == "Roll" then
		return roll(m, b.intent, now, caps, 0) == nil
	end
	local advance, behind = given(b, may, now)
	return open(m, b.intent, now, caps, advance, behind) == nil
end
local function wait(m: Machine, intent: Intent, now: number, seconds: number)
	m.buffered = { intent = intent, expires = now + seconds, asked = now - (intent.advance or 0) }
end

-- weapon, limb: what a pose needs to know when the body no longer shows it (a loss); else they are those of `from`.
local function stagger(m: Machine, now: number, duration: number, label: string?, from: Pose.Action?, fromT: number?, yaw: number?, weapon: string?, limb: string?)
	local a = m.action
	if not from and a then
		fromT = now - m.since
		from = frozen(a, fromT :: number)
	end
	-- whatever breaks its leap, it has to come down first, and does so on its back
	local high = if a and not Locomotion.airborne(a) then Locomotion.lifted(a, now - m.since) else 0
	m.swatted = high > 0.1
	if m.swatted then
		label = "Dropped"
		duration = Locomotion.fall(high)
	end
	m.buffered, m.riposte = nil, nil
	set(m, {
		id = m.nextId, kind = "Stagger", weapon = weapon or (if from then from.weapon else ""), move = label,
		limb = limb or (if from then from.limb else ""), pitch = if from then from.pitch else 0,
		startup = 0, duration = duration, from = from, fromT = fromT, yaw = yaw,
	}, now)
end

-- Whether a running blow goes on although an arm is gone: a firm one of a weapon for two hands does, as long as the hand that
-- leads it is there. Once it has cut to its end or was stopped, the weapon falls. lost: the limb it is about; nil: any arm.
function CombatState.clings(a: Pose.Action?, t: number, weapon: string?, hand: string?, limbs: { [string]: boolean }, lost: string?): boolean
	local w = if a and a.kind == "Attack" and weapon == a.weapon then Weapons.all[a.weapon] else nil
	local move = if a and w then w.moves[a.move :: string] else nil
	return a ~= nil and w ~= nil and move ~= nil and move.firm ~= nil and w.hands == 2 and (lost == nil or table.find(ARMS, lost) ~= nil)
		and not a.stopAt and hand == a.limb and limbs[a.limb] == true and t < a.startup + move.active
end

-- Can the limbs still carry on with the running attack or guard?
local function supported(a: Pose.Action, caps: Caps): boolean
	local w = Weapons.all[a.weapon]
	if not caps.limbs[a.limb] then
		return false
	end
	if w.hands == 0 then
		return table.find(caps.natural or KICK, w.id) ~= nil
	end
	return caps.weapon == a.weapon and (w.dual or caps.hand == a.limb) and working(w, caps) >= w.hands
end

-- What the body lost since the last update, as the stagger it causes; nil if nothing.
-- Also the limb that names it.
local function losses(m: Machine, caps: Caps): (string?, number, string?)
	local label: string?, duration = nil :: string?, 0
	local lost: string? = nil
	for _, limb in LOSABLE do
		if m.limbs[limb] and not caps.limbs[limb] then
			lost = limb
			break
		end
	end
	for limb, worked in m.limbs do
		if worked and not caps.limbs[limb] then
			label = "LimbLost"
			duration = math.max(duration, if table.find(ARMS, limb) then ARM_LOST_TIME else LEG_LOST_TIME)
		end
	end
	if label and m.held and not caps.hand then
		label = "WeaponLost" -- the hand itself, or the second arm a heavy weapon needs
	end
	m.limbs, m.held, m.weapon = table.clone(caps.limbs), caps.hand, caps.weapon
	return label, duration, lost
end

-- Time-driven transitions: loss of a limb or of life, chaining, the end of an action, buffered moves.
function CombatState.update(m: Machine, now: number, caps: Caps)
	if m.dead or not caps.alive then
		m.dead, m.action, m.buffered = true, nil, nil
		return
	end
	local weapon, hand = m.weapon or "", m.held -- as they were before this update
	local label, duration, lost = losses(m, caps)
	local a = m.action
	if label and a and Locomotion.airborne(a) and now - m.since < a.duration then
		return -- it flies on without it
	elseif label and a and a.move == "Knockdown" and now - m.since < a.duration then
		-- it lies there already, and gets up as what it is by then
		local longer = table.clone(a)
		longer.duration = math.max(a.duration, now - m.since + duration)
		m.action = longer
		return
	elseif label and lost and CombatState.clings(a, now - m.since, caps.weapon, caps.hand, caps.limbs, lost) then
		return
	elseif label then
		-- never ends a longer stagger early
		if a and a.kind == "Stagger" then
			duration = math.max(duration, a.duration - (now - m.since))
		end
		stagger(m, now, duration, label, nil, nil, caps.yaw or (a and a.yaw), weapon, lost or hand)
		return
	end
	local kind = if a then a.kind :: string else ""
	if a and (kind == "Attack" or kind == "Guard" or a.move == "Draw") and not supported(a, caps)
		and not CombatState.clings(a, now - m.since, caps.weapon, caps.hand, caps.limbs) then
		local spent = kind == "Attack" and Weapons.all[a.weapon].hands == 2 and caps.limbs[a.limb]
		stagger(m, now, if spent then math.max(SPENT_TIME, a.duration - (now - m.since)) else LOST_TIME, "WeaponLost", nil, nil, nil, weapon, hand)
		return
	end
	local buffered = m.buffered
	if buffered and now > buffered.expires then
		buffered, m.buffered = nil, nil
	end
	if not a then
		if buffered and begin(m, buffered, now, now, caps) then
			m.buffered = nil
		end
		return
	end
	local t = now - m.since
	if buffered and buffered.intent.kind == "Roll" then
		if CombatState.rollable(a, t) and begin(m, buffered, now, now, caps) then
			return
		end
	elseif buffered then
		local w, follow, limb, chained, at = CombatState.follows(a, t, buffered.intent.move or "", caps)
		if chained and w and follow then
			local advance, behind = given(buffered, m.since + at, now)
			local startup = CombatState.windup(w, follow, true, caps.tempo, caps.tells)
			attack(m, now, w, follow, limb, buffered.intent.pitch or 0, startup, math.min(advance, startup * 0.5), frozen(a, t), t, behind)
			return
		end
	end
	if t + 1e-9 >= a.duration then
		if a.move == "Thrown" or (a.move == "Dropped" and m.swatted) then -- it does not land on its feet
			m.steady = now + CombatState.KNOCKDOWN + STEADY
			stagger(m, now, CombatState.KNOCKDOWN, "Knockdown", nil, nil, a.yaw)
			return
		end
		m.action, m.free = nil, m.since + a.duration
		if buffered and begin(m, buffered, m.free :: number, now, caps) then
			m.buffered = nil
		end
	end
end

function CombatState.request(m: Machine, intent: Intent, now: number, caps: Caps): (boolean, string?)
	CombatState.update(m, now, caps)
	if m.dead then
		return false, "dead"
	end
	local pitch = intent.pitch or 0
	if type(pitch) ~= "number" or pitch ~= pitch or math.abs(pitch) == math.huge then
		return false, "bad pitch"
	end
	local advance = intent.advance or 0
	if type(advance) ~= "number" or not (advance >= 0 and advance < math.huge) then
		return false, "bad advance"
	end
	local kind = intent.kind :: string -- the value comes from outside, whatever its type says
	if kind ~= "Attack" and kind ~= "Feint" and kind ~= "GuardUp" and kind ~= "GuardDown" and kind ~= "Equip" and kind ~= "Roll" then
		return false, "unknown intent"
	end
	local a = m.action
	local t = if a then now - m.since else 0

	if intent.kind == "Attack" then
		if a and a.kind == "Attack" then
			if not a.stopAt and t < a.startup then
				return false, "busy"
			end
			local _, move, why = choose(intent.move or "", caps)
			if not move then
				return false, why
			end
			wait(m, intent, now, CombatState.kept(a, t, caps.weapon, move.id))
			return true, nil
		elseif a and a.kind == "Stagger" then
			if a.move ~= "Feint" and a.move ~= "Draw" then
				return false, "staggered"
			end
			wait(m, intent, now, CombatState.BUFFER)
			return true, nil
		elseif a and a.kind == "Roll" then
			local _, move, why = choose(intent.move or "", caps)
			if not move then
				return false, why
			end
			wait(m, intent, now, CombatState.ROLL_BUFFER)
			return true, nil
		end
		-- not before the body was free, however long the request took
		local why = open(m, intent, now, caps, if a or not m.free then advance else math.min(advance, math.max(0, now - m.free)), advance)
		return why == nil, why
	elseif intent.kind == "Roll" then
		local yaw = intent.yaw or 0
		if type(yaw) ~= "number" or yaw ~= yaw or math.abs(yaw) == math.huge then
			return false, "bad yaw"
		elseif not caps.limbs.RightLeg or not caps.limbs.LeftLeg then
			return false, "needs both legs"
		elseif caps.winded then
			return false, "stamina"
		elseif a and not CombatState.rollable(a, t, m.advance) then
			if a.kind == "Attack" and not a.stopAt and t < a.startup then
				return false, "too late" -- committed: the blow comes first
			elseif a.kind == "Stagger" and a.move ~= "Feint" and a.move ~= "Draw" then
				return false, "staggered"
			end
			wait(m, intent, now, CombatState.BUFFER)
			return true, nil
		end
		local why = roll(m, intent, now, caps, advance)
		return why == nil, why
	elseif intent.kind == "Equip" then
		local w = Weapons.all[intent.move or ""]
		if not w or w.hands == 0 then
			return false, "unknown weapon"
		elseif a then
			return false, "busy"
		elseif caps.weapon == w.id then
			return false, "already in hand"
		end
		local hand: string? = nil
		for _, limb in w.limbs do
			if caps.limbs[limb] then
				hand = limb
				break
			end
		end
		if not hand or working(w, caps) < w.hands then
			return false, if anyArm(caps) then "needs both arms" else "no arm left"
		end
		m.buffered = nil
		set(m, {
			id = m.nextId, kind = "Stagger", weapon = w.id, move = "Draw", limb = hand, pitch = 0,
			startup = 0, duration = DRAW_TIME + DRAW_HEFT * (w.heft or 0.5), fromT = 0,
			-- the stance before the draw, which the fighter's state no longer shows
			from = { id = 0, kind = "Stagger", move = "Held", weapon = caps.weapon or "", limb = hand, pitch = 0, startup = 0, duration = 1 }, -- never 0: poses divide by it
		}, now)
		m.held, m.weapon = hand, w.id
		return true, nil
	elseif intent.kind == "GuardDown" then
		if not a or a.kind ~= "Guard" or a.releasedAt then
			return false, "not guarding"
		end
		local lowered = table.clone(a)
		lowered.releasedAt = t
		lowered.duration = t + (Weapons.all[a.weapon].guard :: Weapons.Guard).lower
		m.action = lowered
		return true, nil
	end

	-- Feint and GuardUp may both abandon a windup, but only early in it. The player's view of time is `advance`
	-- behind, so that much is given back; never once the blade is live.
	local feintable = a ~= nil and a.kind == "Attack" and not a.stopAt and t < a.startup and abandonable(a, t, m.advance)
	if intent.kind == "Feint" then
		if not a or not feintable then
			return false, "too late"
		end
		m.readyAt[`{a.weapon}/{a.move}`] = now + FEINT_TIME
		stagger(m, now, FEINT_TIME, "Feint")
		return true, nil
	end
	local w, hand = CombatState.guards(caps)
	if not w or not hand then
		return false, "cannot guard"
	end
	-- A move name asks for the line that meets it; a line name asks for that line.
	local guard = w.guard :: Weapons.Guard
	local wanted = intent.move
	local line = if wanted == nil then nil elseif guard.lines[wanted] then wanted else guard.blocks[wanted]
	if wanted ~= nil and not line then
		return false, "unknown guard line"
	end
	local aimed = math.clamp(pitch, -0.6, 0.6)
	local up = a ~= nil and a.kind == "Guard" and not a.releasedAt
	-- A raised guard may be moved to another line or aim; the blade travels there in the raise time. Not before it has
	-- arrived, which also bounds the chain of actions a pose is blended from. Such a guard has a guard as its `from`.
	local moved = up and a ~= nil and now - m.since >= a.startup
		and ((line ~= nil and line ~= a.move) or math.abs(aimed - a.pitch) > 0.02)
	if a and not feintable and not moved and not (a.kind == "Guard" and a.releasedAt) then
		if m.buffered and CombatState.heavyKey(caps.weapon, m.buffered.intent.move) then
			m.buffered = nil -- the last word counts: whoever wants to guard by now does not want to be bound by a heavy blow
		end
		return false, "busy"
	end
	local from, fromT = nil :: Pose.Action?, nil :: number?
	if a then
		from, fromT = frozen(a, t), t
	end
	m.buffered = nil
	set(m, {
		id = m.nextId, kind = "Guard", weapon = w.id, move = line or (if moved and a then a.move else guard.default), limb = hand,
		pitch = aimed, startup = guard.raise, duration = math.huge, from = from, fromT = fromT,
	}, now - math.min(advance, guard.raise)) -- as a blow and a roll: it began when the key went down, not when that was heard
	return true, nil
end

-- The running blow becomes another move of the same weapon, without anybody asking for it: a hand that has caught somebody.
function CombatState.follow(m: Machine, now: number, weapon: string, id: string, limb: string)
	local w = Weapons.get(weapon)
	local a, t = m.action, now - m.since
	attack(m, now, w, w.moves[id], limb, 0, w.moves[id].startup, 0, if a then frozen(a, t) else nil, if a then t else nil)
end

-- It has just parried a blow: for a moment it strikes back faster than anybody could without having read the other.
function CombatState.parried(m: Machine, now: number)
	m.riposte = now + CombatState.RIPOSTE
end

-- Whether a wound can break its blow. Not twice in a row: whoever is hit first must not be kept from striking by somebody who
-- never stops.
function CombatState.breakable(m: Machine, now: number): boolean
	return not m.firm or now >= m.firm
end

-- Something done to the fighter. Call between steps.
-- The ground again after a fall. Who was knocked off their feet lies there; a stagger that the fall cut short goes on; and else it
-- is only the landing.
local function land(m: Machine, fall: Pose.Action, given: number, now: number)
	local from = fall.from
	if from and (from.move == "Knockdown" or from.move == "Thrown") then
		m.steady = now + CombatState.KNOCKDOWN + STEADY
		stagger(m, now, CombatState.KNOCKDOWN, "Knockdown", nil, nil, from.yaw)
		return
	end
	local rest = if from and from.kind == "Stagger" then from.duration - (fall.fromT or 0) - (now - m.since) else 0
	if math.max(given, rest) > 0 then
		stagger(m, now, math.max(given, rest), "Landing", nil, nil, fall.yaw)
	else
		m.action = nil
	end
end

function CombatState.interrupt(m: Machine, event: Event, now: number)
	local a = m.action
	if m.dead then
		return
	end
	local kind = event.kind
	local given = event.duration
	if kind == "Thrown" or kind == "Dropped" then
		stagger(m, now, if kind == "Thrown" then Locomotion.THROW.time else given or 0, kind, nil, nil, event.yaw)
		return
	elseif kind == "Falling" then
		if not (a and a.move == "Falling") then
			stagger(m, now, Falling.LASTS, "Falling", nil, nil, if a and a.kind == "Stagger" then a.yaw else nil)
		end
		return
	elseif kind == "Landed" then
		if a and a.move == "Falling" then
			land(m, a, given or 0, now)
		end
		return
	elseif a and Locomotion.airborne(a) and now - m.since < a.duration then
		-- Only a wall changes the way of a body in the air: it falls down there.
		if kind == "Wall" and a.move == "Thrown" and not a.stopAt then
			local at = event.at or (now - m.since)
			local stopped = table.clone(a)
			stopped.stopAt, stopped.duration = at, at + Locomotion.fall(Locomotion.lifted(a, at))
			m.action = stopped
		end
		return
	elseif kind == "Knockdown" then
		if not m.steady or now >= m.steady then
			local duration = given or CombatState.KNOCKDOWN
			m.steady = now + duration + STEADY
			stagger(m, now, duration, "Knockdown", nil, nil, event.yaw)
			return
		end
		kind, given = "Hit", STAGGERS
	end
	if kind == "Broken" then
		local free = now + (given or 0)
		m.firm, m.owed = free + CombatState.SPARED.again, free + CombatState.SPARED.answer
		kind = "Hit"
	end
	if kind == "Hit" or kind == "WeaponLost" then
		local duration = given or (if kind == "WeaponLost" then LOST_TIME else 0)
		if a and a.move == "Knockdown" and a.duration - (now - m.since) >= duration then
			return -- a body on the ground is not brought to its feet by the next blow
		end
		if duration > 0 then
			local lost = kind == "WeaponLost"
			stagger(m, now, duration, if lost then "WeaponLost" else nil, nil, nil, event.yaw, if lost then m.weapon else nil, if lost then m.held else nil)
		end
	elseif a and a.kind == "Attack" and not a.stopAt then
		local stopped = table.clone(a)
		local at: number = event.at or (now - m.since)
		stopped.stopAt = at
		if kind == "Parried" then
			stagger(m, now, event.duration or PARRIED_TIME, "Parried", frozen(stopped, now - m.since), now - m.since)
		else
			stopped.duration = at + (event.duration or Weapons.all[a.weapon].clashRecoil)
			local high = Locomotion.lifted(a, at)
			if high > 0 then -- it is not over before the body is down
				stopped.duration = math.max(stopped.duration, at + Locomotion.fall(high) + LANDED)
			end
			m.action = stopped
		end
	end
end

function CombatState.phase(m: Machine, now: number): Phase
	local a = m.action
	if m.dead then
		return "Dead"
	elseif not a then
		return "Idle"
	elseif a.kind ~= "Attack" then
		return a.kind :: any
	end
	local t = now - m.since
	if a.stopAt then
		return "Recoil"
	elseif t < a.startup then
		return "Windup"
	elseif t < a.startup + Weapons.all[a.weapon].moves[a.move :: string].active then
		return "Active"
	end
	return "Recovery"
end

return CombatState
