--!strict
-- Fighters, and the order in which one simulation step happens. Server only; owns no voxels and no geometry of its own.
--
--   time-driven transitions -> all bodies move -> all swings yield their paths -> clashes, blocks and walls cut paths
--   short, in time order -> paths are swept -> bodies that a weapon has left, and everything a finished or stopped swing
--   still touches, are committed together -> consequences
--
-- Nothing is damaged until every path has been swept, so the result does not depend on the order of the fighters.
-- A step is an atom of time: requests, starts and ends of actions fall between steps.

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Pose = require(Core.Pose)
local Weapons = require(Core.Weapons)
local Attack = require(Core.Attack)
local ClashSweep = require(Core.ClashSweep)
local CombatState = require(Core.CombatState)
local Integrity = require(Core.Integrity)
local Vitals = require(Core.Vitals)
local Kit = require(Core.Kit)
local World = require(script.Parent.World)
local Character = require(script.Parent.Character)
local Obstacles = require(script.Parent.Obstacles)
local Impacts = require(script.Parent.Impacts)

export type Fighter = {
	id: number, kitName: string,
	character: Character.Character, machine: CombatState.Machine,
	status: Integrity.Status, -- verdict of the last batch that changed the body
	rtt: number, -- round trip of the player's last request, seconds; 0 = controlled by the server
	reported: boolean, -- death has been announced
	guard: { pitch: number }?, -- a guard is held that the arena aims; the height it was last aimed at
	tempo: number, -- see CombatState.Caps
	loadout: { [number]: string }, -- place -> weapon it carries, the one in hand included
	vitals: Vitals.Vitals,
	paid: number, -- id of the last action that was paid for
}
export type Intent = {
	kind: "Attack" | "Feint" | "GuardUp" | "GuardDown" | "Pickup" | "Equip" | "Roll",
	move: string?, pitch: number?,
	yaw: number?, -- Roll: where to, as the body sees it: 0 = backwards, positive = to its left
	place: number?, -- Equip: which weapon of the loadout to draw
}
export type Listener = {
	spawned: ((Fighter) -> ())?, removed: ((Fighter) -> ())?,
	damaged: ((Fighter, cells: { number }, velocity: Vector3, by: number?) -> ())?, -- once per batch; by: whose blow
	shove: ((Fighter, velocity: Vector3) -> ())?,
	clash: ((point: Vector3, a: Fighter, b: Fighter?) -> ())?, -- b is nil for a wall
	impact: ((Impacts.Impact) -> ())?, -- at most one per swing, body and kind; a touch is told in the step it happens
	vitals: ((Fighter) -> ())?, -- stamina was spent or a meter moved; regeneration is not told
	dropped: ((Fighter, model: Model) -> ())?,
	died: ((Fighter, cause: string) -> ())?,
}
export type SpawnOptions = { kit: any?, kitName: string?, frame: CFrame, weapon: string?, loadout: { string }?, tempo: number?, resolution: number? }
type Swing = { fighter: Fighter, attack: Attack.Attack, segments: { Attack.Segment }, done: boolean }

local Arena = {}
Arena.__index = Arena

type Fields = {
	world: World.World, fighters: { Fighter }, listener: Listener, clock: number, nextId: number, resolution: number,
	group: string?, walls: { Instance }, -- never treated as walls
}
export type Arena = typeof(setmetatable({} :: Fields, Arena))

local FAR = CFrame.new(0, 1e6, 0)
local FLAT = Vector3.new(1, 0, 1)
local PLACES = 4 -- weapons a fighter can carry
local LOOSE = 0 -- stands for everything that is no fighter where kinds of impact are counted per body
local SWINGS = 1048576 -- actions a fighter can have before the ids of its swings would run into another's
local BARELY = 0.12 -- seconds; a stagger shorter than that is none
local GIANT = 2 -- weight of a body that no quake throws to the ground
local HEAVY = 0.1 -- share of its voxels a body loses to a blow that shakes it as hard as it can be shaken

function Arena.new(folder: Folder, options: (World.Options & { resolution: number? })?): Arena
	local o: World.Options & { resolution: number? } = options or {}
	local ignore: { Instance } = { folder }
	if o.hidden then
		table.insert(ignore, o.hidden)
	end
	return setmetatable({
		world = World.new(folder, "Greedy", o), fighters = {}, listener = {}, clock = 0, nextId = 1,
		resolution = o.resolution or Config.Resolution, group = o.collisionGroup, walls = ignore,
	} :: Fields, Arena)
end

local function capsOf(f: Fighter): CombatState.Caps
	local now = f.character.now
	local v = now.vel
	return {
		alive = f.status.alive and f.character.active, limbs = f.status.limbs, weapon = now.weapon, hand = now.hand, tempo = f.tempo,
		natural = Weapons.natural(f.character.kit.natural, f.status.plates), winded = not Vitals.affords(f.vitals, Vitals.ROLL),
		yaw = if (v * FLAT).Magnitude > 3 then math.atan2(-v.X, v.Z) else nil,
	}
end

-- Takes the price of an action when it starts, however long ago it was asked for.
local function pay(self: Arena, f: Fighter, action: Pose.Action)
	if action.id == f.paid then
		return
	end
	f.paid = action.id
	if action.kind == "Roll" then
		Vitals.spend(f.vitals, Vitals.ROLL)
		if self.listener.vitals then
			self.listener.vitals(f)
		end
	end
end

-- Makes the body do what the state machine says. Returns a swing that this ended before it was committed.
local function sync(self: Arena, f: Fighter): Attack.Attack?
	local c, action = f.character, f.machine.action
	if action then
		pay(self, f, action)
	end
	if c.now.action == action or not c.active or c:dying() then
		return nil
	end
	local running = c.attack
	local elapsed = self.clock - f.machine.since
	local rewind: number? = nil
	if f.rtt > 0 then
		rewind = math.clamp(f.rtt - elapsed + Config.ViewDelay, 0, Config.MaxRewind)
	end
	local shoulder = Vector3.yAxis * (c.structure.grid.sy * c.structure.grid.voxelSize * 0.65)
	c:act(action, {
		elapsed = elapsed, rewind = rewind,
		visible = function(point: Vector3): boolean
			return Obstacles.visible(c.now.frame.Position + shoulder, point, self.walls, self.group)
		end,
	})
	local attack = c.attack
	if attack == running then
		return nil
	elseif attack then
		attack.id = f.id * SWINGS + attack.id -- unique in the arena, so batches have one order
	end
	return if running and self.world.contacts[running] then running else nil
end

function Arena.spawn(self: Arena, options: SpawnOptions): Fighter
	local character = Character.new(self.world, options.kit or Kit.get(options.kitName or "Humanoid"), options.frame, options.resolution or self.resolution, options.weapon)
	local f: Fighter = {
		id = self.nextId, kitName = options.kitName or "Humanoid", character = character, machine = CombatState.new(),
		status = assert(character.structure.status, "a fighter's kit needs a body plan"), rtt = 0, reported = false, guard = nil, tempo = options.tempo or 1,
		loadout = if options.loadout then table.clone(options.loadout) elseif options.weapon then { options.weapon } else {},
		vitals = Vitals.new(), paid = 0,
	}
	self.nextId += 1
	character.onDrop = function(model: Model, weapon: string)
		for place, id in f.loadout do
			if id == weapon then
				f.loadout[place] = nil
				break
			end
		end
		if self.listener.dropped then
			self.listener.dropped(f, model)
		end
	end
	table.insert(self.fighters, f)
	if self.listener.spawned then
		self.listener.spawned(f)
	end
	return f
end

function Arena.remove(self: Arena, f: Fighter)
	local i = table.find(self.fighters, f)
	if not i then
		return
	end
	table.remove(self.fighters, i)
	f.character:destroy()
	if self.listener.removed then
		self.listener.removed(f)
	end
end

function Arena.clear(self: Arena)
	for i = #self.fighters, 1, -1 do
		self:remove(self.fighters[i])
	end
	self.world:clear()
end

local function pickup(self: Arena, f: Fighter): (boolean, string?)
	local c, world = f.character, self.world
	if not f.status.alive or not c.active then
		return false, "dead"
	elseif c.now.weapon or f.machine.action then
		return false, "busy"
	end
	local best, nearest = nil :: number?, Config.PickupReach
	for i, d in world.drops do
		local handle = d.model.PrimaryPart
		local distance = if handle then (handle.CFrame.Position - c.now.frame.Position).Magnitude else math.huge
		if distance <= nearest and c:handFor(d.weapon) then
			best, nearest = i, distance
		end
	end
	if not best then
		return false, "nothing in reach"
	end
	local d = table.remove(world.drops, best) :: World.Drop
	d.model:Destroy()
	for place = 1, PLACES do
		if not f.loadout[place] then
			f.loadout[place] = d.weapon
			break
		end
	end
	return c:equip(d.weapon), nil
end

local function draw(self: Arena, f: Fighter, place: number?): (boolean, string?)
	local weapon = if place then f.loadout[place] else nil
	if not weapon then
		return false, "nothing there"
	end
	local ok, why = CombatState.request(f.machine, { kind = "Equip", move = weapon }, self.clock, capsOf(f))
	if ok then
		f.guard = nil
		f.character:unequip()
		f.character:equip(weapon)
	end
	local ended = sync(self, f)
	if ended then
		self.world:commitAll({ ended })
	end
	return ok, why
end

-- The line and height that meet the swing coming at a fighter, as far as its player can have seen it.
local function guardLine(self: Arena, f: Fighter): (string?, number?)
	local c = f.character
	local weapon = c.now.weapon
	if not weapon then
		return nil, nil
	end
	local threats: { CombatState.Threat } = {}
	for _, other in self.fighters do
		if other ~= f and other.character.active then
			local seen = other.character:stateAt(1, f.rtt / 2)
			local action = seen.action
			if action and action.kind == "Attack" then
				local limb = other.character.kit.limbs and other.character.kit.limbs[action.limb]
				table.insert(threats, { frame = seen.frame, action = action, t = seen.actionT, side = if limb then limb.side else 1 })
			end
		end
	end
	return CombatState.guardLine(weapon, c.now.frame, threats, if c.now.hand == "LeftArm" then -1 else 1)
end

-- What a fighter wants to do. rtt is the player's round trip in seconds; leave it out for fighters run by the server.
function Arena.request(self: Arena, f: Fighter, intent: Intent, rtt: number?): (boolean, string?)
	if type(intent) ~= "table" then
		return false, "bad intent"
	end
	if intent.kind == "Pickup" then
		return pickup(self, f)
	elseif intent.kind == "Equip" then
		return draw(self, f, intent.place)
	end
	f.rtt = math.clamp(rtt or 0, 0, 1)
	local move, pitch = intent.move, intent.pitch
	local aimed = intent.kind == "GuardUp" and move == nil
	if aimed then
		local line, height = guardLine(self, f)
		move, pitch = line, height or pitch
	end
	local ok, why = CombatState.request(f.machine, {
		kind = intent.kind, move = move, pitch = pitch, yaw = intent.yaw, advance = math.min(f.rtt / 2, Config.MaxAdvance),
	}, self.clock, capsOf(f))
	if ok then
		f.guard = if aimed then { pitch = pitch or 0 } else nil
	end
	local ended = sync(self, f)
	if ended then
		self.world:commitAll({ ended }) -- only a swing whose window had closed can be replaced by a request
	end
	return ok, why
end

-- Action time from which a guard stops blades. One that moves from line to line stays up on the way (0).
local function guardReady(action: Pose.Action): number
	local from = action.from
	if from and from.kind == "Guard" and not from.releasedAt then
		return 0
	end
	return (Weapons.get(action.weapon).guard :: Weapons.Guard).raise
end

local function participants(self: Arena, swings: { Swing }, dt: number): { ClashSweep.Participant }
	local list: { ClashSweep.Participant } = {}
	local byId: { [number]: Fighter } = {}
	for _, s in swings do
		local segments = s.segments
		if #segments > 0 then
			local knots = {}
			for _, seg in segments do
				table.insert(knots, seg.alpha1)
			end
			byId[s.fighter.id] = s.fighter
			table.insert(list, {
				id = s.fighter.id, kind = "Swing" :: "Swing", owner = s.fighter, boxes = s.attack.boxes,
				pose = s.attack.gripAt :: (number) -> CFrame, from = segments[1].alpha0, to = segments[#segments].alpha1, knots = knots,
			})
		end
	end
	if #list == 0 then
		return list
	end
	for _, f in self.fighters do
		local c = f.character
		local action = c.now.action
		if not c.active or not action or action.kind ~= "Guard" then
			continue
		end
		local weapon = Weapons.get(action.weapon)
		local guard = weapon.guard :: Weapons.Guard
		local limb = action.limb
		local started = c.now.actionT - dt -- action time at the start of this step
		local ready = guardReady(action)
		-- The guard as each attacker saw it: it also blocks when it was up in their view.
		local function seen(attacker: number, alpha: number): CFrame
			local rewind = byId[attacker].character.attack
			local back = rewind and rewind.rewind
			if not back then
				return FAR
			end
			local past = c:stateAt(alpha, back)
			local then_, t = past.action, past.actionT
			if not then_ or then_.kind ~= "Guard" or t < guardReady(then_) or (then_.releasedAt and t > then_.releasedAt) then
				return FAR
			end
			return c:gripAt(alpha, limb, back)
		end
		local up = math.clamp((ready - started) / dt, 0, 1)
		local lowered = action.releasedAt ~= nil
		table.insert(list, {
			id = f.id, kind = "Guard" :: "Guard", owner = f, boxes = weapon.boxes,
			pose = function(alpha: number): CFrame
				return if lowered or alpha < up then FAR else c:gripAt(alpha, limb)
			end,
			from = -1, to = 1, knots = { up },
			seen = seen,
			parry = function(alpha: number): boolean
				return ready > 0 and started + alpha * dt <= guard.parryWindow
			end,
			-- Nobody braces against a blow from behind, even where the raised weapon sticks out into its path.
			against = function(attacker: number): boolean
				local swing = byId[attacker].character.attack
				if swing and swing.profile.unblockable then
					return false
				end
				local frame = c.now.frame
				return ((byId[attacker].character.now.frame.Position - frame.Position) * FLAT):Dot(frame.LookVector) > 0
			end,
		})
	end
	return list
end

local function wallHits(self: Arena, swings: { Swing }): { ClashSweep.Wall }
	local walls: { ClashSweep.Wall } = {}
	for _, s in swings do
		local longest = s.attack.boxes[1]
		for _, box in s.attack.boxes do
			longest = if box.size.Z > longest.size.Z then box else longest
		end
		for _, seg in s.segments do
			local point = Obstacles.wallAt(seg.to, longest, self.walls, self.group)
			if point then
				table.insert(walls, { id = s.fighter.id, alpha = seg.alpha1, point = point })
				break
			end
		end
	end
	return walls
end

-- Where a blow pushes a body, seen from it: 0 = backwards, positive = to its left.
local function yawOf(f: Fighter, velocity: Vector3): number
	local v = f.character.now.frame:VectorToObjectSpace(velocity)
	return if (v * FLAT).Magnitude > 1e-3 then math.atan2(-v.X, v.Z) else 0
end

-- A heavy body is thrown off its balance for less long, a giant not at all: it has to be taken apart. Losing a limb staggers
-- everybody.
local function staggerOf(f: Fighter, duration: number): number
	local time = duration / (f.character.kit.weight or 1)
	return if time < BARELY then 0 else time
end

local function push(self: Arena, f: Fighter, blow: Vector3)
	local velocity = blow / (f.character.kit.weight or 1)
	f.character.push += velocity
	if self.listener.shove then
		self.listener.shove(f, velocity)
	end
end

-- A meter grows with the flesh its own weapon destroys. An ultimate earns nothing: it would pay for the next one.
local function earn(self: Arena, by: Fighter?, attack: Attack.Attack?, volume: number)
	local weapon = attack and attack.weapon
	if by and attack and weapon and not attack.ultimate and Vitals.earn(by.vitals, weapon, volume) and self.listener.vitals then
		self.listener.vitals(by)
	end
end

-- Tells what a swing met, once per body and kind.
local function tell(self: Arena, by: Fighter, attack: Attack.Attack, on: Fighter?, touch: Impacts.Touch)
	local impact = self.listener.impact
	local body = if on then on.id else LOOSE
	local told = attack.told[body] or {}
	attack.told[body] = told
	if not impact or told[touch.kind] or (not on and touch.kind ~= "Wall" and touch.kind ~= "Quake" and next(told)) then
		return
	end
	told[touch.kind] = true
	impact({
		kind = touch.kind, point = touch.point, direction = touch.direction, power = touch.power, by = by.id, on = if on then on.id else nil,
		weapon = attack.weapon, swing = attack.id % SWINGS,
	})
end

-- Everybody on the ground around the place where a blow came down loses their footing, whether it hit them or not. Being in
-- the air or in the window of a roll at that moment saves.
local function shake(self: Arena, by: Fighter, attack: Attack.Attack, at: Vector3, quake: Weapons.Quake)
	tell(self, by, attack, nil, { kind = "Quake", point = at, direction = Vector3.yAxis, power = math.clamp(quake.radius / 10, 0.3, 1) })
	for _, f in self.fighters do
		local kit, now = f.character.kit, f.character.now
		local away = now.frame.Position - at
		local distance = (away * FLAT).Magnitude
		if f == by or not f.status.alive or not f.character.active or distance > quake.radius + (kit.radius or 1)
			or math.abs(away.Y) > quake.radius or now.air > 0 or CombatState.evading(now.action, now.actionT) then
			continue
		end
		local direction = if distance > 0.1 then (away * FLAT).Unit else by.character.now.frame.LookVector
		push(self, f, direction * (quake.shove * (1 - 0.5 * math.min(1, distance / quake.radius))))
		local yaw = yawOf(f, direction)
		local stagger = staggerOf(f, quake.stagger)
		if quake.knockdown and (kit.weight or 1) < GIANT then
			CombatState.interrupt(f.machine, { kind = "Knockdown", yaw = yaw }, self.clock)
		elseif stagger > 0 then
			CombatState.interrupt(f.machine, { kind = "Hit", duration = stagger, yaw = yaw }, self.clock)
		end
	end
end

function Arena.step(self: Arena, delta: number): { World.Report }
	local dt = math.min(delta, Config.MaxStep)
	local world, listener = self.world, self.listener
	local reports: { World.Report } = {}
	if dt <= 0 then
		return reports
	end
	local owners: { [number]: Fighter } = {} -- attack id -> attacker
	local attacks: { [number]: Attack.Attack } = {}

	-- Commits swings and everything that follows from it: bodies are read again, struck fighters stagger, and swings cut
	-- short by either are committed too. Every swing ends once, so this ends. running: swings that go on after they have
	-- left a body.
	local function commit(finished: { Attack.Attack }, running: { Attack.Attack }?)
		repeat
			local batch = world:commitAll(finished, running)
			finished, running = {}, nil
			local victims: { [number]: Fighter } = {}
			local lived: { [Fighter]: boolean } = {}
			for _, f in self.fighters do
				victims[f.character.structure.id] = f
				lived[f] = f.status.alive
				local ended = f.character:refresh()
				if ended then
					table.insert(finished, ended)
				end
				f.status = f.character.structure.status or f.status
			end
			for _, r in batch do
				table.insert(reports, r)
				local victim = victims[r.structure]
				for _, m in if listener.impact then r.marks else {} do
					if owners[m.attack] then
						tell(self, owners[m.attack], attacks[m.attack], victim, Impacts.marked(m))
					end
				end
				if not victim then
					continue
				end
				for _, m in if lived[victim] then r.marks else {} do
					if m.kind == "Flesh" or m.kind == "Crush" then
						earn(self, owners[m.attack], attacks[m.attack], m.volume)
					end
				end
				local damaged = listener.damaged
				local striker = owners[r.attacks[1]]
				if damaged and r.destroyed + r.cracked > 0 then
					damaged(victim, r.cells, r.velocity, if striker then striker.id else nil)
				end
				local c = victim.character
				if c:dying() and (not c.now.action or c.now.action.kind ~= "Death") then
					c:die(yawOf(victim, r.velocity))
				elseif c.active and r.destroyed + r.cracked > 0 then
					c:flinch(yawOf(victim, r.velocity), math.min(1, 0.3 + (r.destroyed + r.cracked / 2) / (HEAVY * c.voxels)))
				end
				for _, id in r.attacks do
					local attacker, attack = owners[id], attacks[id]
					if not attacker or not victim.character.active or not victim.status.alive then
						continue
					end
					local profile = attack.profile
					if profile.shove > 0 then
						push(self, victim, attacker.character.now.frame.LookVector * profile.shove)
					end
					local stagger = staggerOf(victim, profile.stagger)
					if stagger > 0 then
						CombatState.interrupt(victim.machine, {
							kind = "Hit", duration = stagger, yaw = yawOf(victim, attacker.character.now.frame.LookVector),
						}, self.clock)
						local ended = sync(self, victim)
						if ended then
							table.insert(finished, ended)
						end
					end
				end
			end
		until #finished == 0
	end

	-- 1. Time-driven transitions.
	local early = {}
	for _, f in self.fighters do
		local attack = f.character.attack
		if attack then
			owners[attack.id], attacks[attack.id] = f, attack -- something may end it before it is swept again
		end
	end
	for _, f in self.fighters do
		local ended = f.character:refresh() -- something outside the arena may have cut the body
		f.status = f.character.structure.status or f.status
		if ended then
			table.insert(early, ended)
		end
		CombatState.update(f.machine, self.clock, capsOf(f))
		ended = sync(self, f)
		if ended then
			table.insert(early, ended)
		end
		if f.character:dying() then
			local action = f.character.now.action
			if not action or action.kind ~= "Death" then
				f.character:die(0)
			elseif f.character.now.actionT >= action.duration then
				world:release(f.character.structure)
				f.character:refresh()
			end
		end
	end
	-- Held guards follow, once every new swing of this step has begun.
	for _, f in self.fighters do
		local action = f.machine.action
		if f.guard and (not action or action.kind ~= "Guard" or action.releasedAt) then
			f.guard = nil
		elseif f.guard and action then
			local line, pitch = guardLine(self, f)
			if line and pitch and (line ~= action.move or pitch ~= f.guard.pitch)
				and CombatState.request(f.machine, { kind = "GuardUp", move = line, pitch = pitch }, self.clock, capsOf(f)) then
				f.guard.pitch = pitch
				sync(self, f)
			end
		end
	end
	if #early > 0 then
		commit(early)
	end

	-- 2. Every body moves.
	debug.profilebegin("VoxelPose")
	for _, f in self.fighters do
		f.character:step(dt)
		Vitals.step(f.vitals, dt)
	end
	debug.profileend()
	self.clock += dt

	-- 3. Paths of all swings, cut short where they meet a weapon or a wall.
	debug.profilebegin("VoxelClash")
	local swings: { Swing } = {}
	for _, f in self.fighters do
		local attack = f.character.attack
		if attack and f.character.active then
			local segments, done = attack:advance(dt)
			owners[attack.id], attacks[attack.id] = f, attack
			if #segments > 0 or done then
				table.insert(swings, { fighter = f, attack = attack, segments = segments, done = done })
			end
		end
	end
	local events, stops = ClashSweep.resolve(participants(self, swings, dt), wallHits(self, swings))
	debug.profileend()

	local quakes: { { by: Fighter, attack: Attack.Attack, at: Vector3, quake: Weapons.Quake } } = {}

	-- 4. Sweep, then commit everything that ended.
	debug.profilebegin("VoxelSweep")
	local finished, passing = {}, {}
	local byId: { [number]: Fighter } = {}
	local bodies: { [World.Structure]: Fighter } = {}
	local wielded: { [number]: string? } = {} -- what everyone is acting with as the weapons meet
	for _, f in self.fighters do
		byId[f.id] = f
		bodies[f.character.structure] = f
		local action = f.character.now.action
		wielded[f.id] = if action then action.weapon else nil
	end
	for _, s in swings do
		local stop = stops[s.fighter.id]
		local segments = if stop then s.attack:stop(stop.alpha, s.segments) else s.segments
		for _, e in world:sweep(s.attack, segments) or {} do
			tell(self, s.fighter, s.attack, bodies[e.structure], Impacts.missed(e))
		end
		local spent, by = world:spent(s.attack)
		for body, hits in if listener.impact then world.contacts[s.attack] or {} else {} do
			local on = bodies[body]
			local first = if s.attack.told[if on then on.id else LOOSE] then nil else Impacts.first(body, hits, s.attack.profile)
			local held = if by == "Armor" then Impacts.held(body, hits, s.attack.profile) else nil
			for _, touch in { first or held, held } do
				tell(self, s.fighter, s.attack, on, touch)
			end
		end
		if spent and spent < (s.attack.stoppedAt or math.huge) then
			s.attack.stoppedAt = spent -- in the body it struck, or on armour: before anything else could stop it
			stops[s.fighter.id] = { alpha = 1, reason = "Wall" }
		end
		local quake = s.attack.quake
		if quake and (spent or s.done or stop) and not (stop and stop.other) then
			-- Where the weapon came down, on the ground its wielder stands on. Another weapon in its way holds it up.
			local alpha = if stop then stop.alpha elseif #segments > 0 then segments[#segments].alpha1 else 1
			local at = ((s.attack.gripAt :: (number) -> CFrame)(alpha) * s.attack.boxes[1].offset).Position
			table.insert(quakes, { by = s.fighter, attack = s.attack, at = Vector3.new(at.X, s.fighter.character.now.frame.Position.Y, at.Z), quake = quake })
		end
		if stop or spent or s.done then
			table.insert(finished, s.attack)
		elseif world:landed(s.attack) then
			table.insert(passing, s.attack)
		end
	end
	-- Where weapons met weapons and walls, while everybody still holds theirs as they did then.
	local met: { { a: Fighter, b: Fighter?, attack: Attack.Attack, touch: Impacts.Touch } } = {}
	for _, e in if listener.impact or listener.clash then events else {} do
		local a, b = byId[e.a], if e.b then byId[e.b] else nil
		local attack = a.character.attack
		local against = b and b.character.now.action
		if attack then
			local other = if b and against then { boxes = Weapons.boxes(Weapons.get(against.weapon), against.move), grip = b.character:gripAt(e.alpha, against.limb) } else nil
			local point, direction, power = Impacts.stopped(attack, e.alpha, other, e.point)
			table.insert(met, { a = a, b = b, attack = attack, touch = { kind = e.kind, point = point, direction = direction, power = power } })
		end
	end
	debug.profileend()
	if #finished + #passing > 0 then
		commit(finished, passing)
	end

	-- 5. The ground shakes, stopped swings recoil; a parried one leaves its owner open and lets the other strike back.
	for _, q in quakes do
		shake(self, q.by, q.attack, q.at, q.quake)
	end
	for _, s in swings do
		local f, stop = s.fighter, stops[s.fighter.id]
		if stop and f.character.active then
			local duration: number? = nil
			if stop.reason == "Parried" and stop.other then
				local guard = byId[stop.other].character.now.action
				local weapon = guard and Weapons.all[guard.weapon]
				duration = if weapon and weapon.guard then weapon.guard.parryStagger else nil
				CombatState.parried(byId[stop.other].machine, self.clock)
			elseif stop.other then
				local own, other = wielded[f.id], wielded[stop.other]
				duration = if own and other then Weapons.recoil(Weapons.get(own), Weapons.get(other)) else nil
			end
			CombatState.interrupt(f.machine, { kind = stop.reason, at = s.attack.stoppedAt, duration = duration }, self.clock)
		end
	end
	for _, e in met do
		tell(self, e.a, e.attack, e.b, e.touch)
		if listener.clash then
			listener.clash(e.touch.point, e.a, e.b)
		end
	end

	-- 6. Bodies agree with their machines before anyone looks. A limb lost in this step can end a swing here, and what
	-- that swing has touched may take another limb.
	repeat
		local cutShort = {}
		for _, f in self.fighters do
			CombatState.update(f.machine, self.clock, capsOf(f))
			local ended = sync(self, f)
			if ended then
				table.insert(cutShort, ended)
			end
		end
		if #cutShort > 0 then
			commit(cutShort)
		end
	until #cutShort == 0
	for _, f in self.fighters do
		if not f.status.alive and not f.reported then
			f.reported = true
			if listener.died then
				listener.died(f, f.status.cause or "Unknown")
			end
		end
	end
	world:endStep()
	return reports
end

return Arena
