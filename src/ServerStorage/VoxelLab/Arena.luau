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
local VoxelGrid = require(Core.VoxelGrid)
local Attack = require(Core.Attack)
local ClashSweep = require(Core.ClashSweep)
local CombatState = require(Core.CombatState)
local Integrity = require(Core.Integrity)
local Vitals = require(Core.Vitals)
local Kit = require(Core.Kit)
local Locomotion = require(Core.Locomotion)
local World = require(script.Parent.World)
local Character = require(script.Parent.Character)
local Obstacles = require(script.Parent.Obstacles)
local Impacts = require(script.Parent.Impacts)
local Ultimates = require(script.Parent.Ultimates)
local Lead = require(script.Parent.Lead)
local Harm = require(script.Parent.Harm)
local Grabs = require(script.Parent.Grabs)
local Climbs = require(script.Parent.Climbs)

export type Fighter = {
	id: number, kitName: string,
	skin: string?, -- what it wears, see Kit.get
	character: Character.Character, machine: CombatState.Machine,
	status: Integrity.Status, -- verdict of the last batch that changed the body
	rtt: number, -- round trip of the player's last request, seconds; 0 = controlled by the server
	reported: boolean, -- death has been announced
	guard: { pitch: number }?, -- a guard is held that the arena aims; the height it was last aimed at
	tempo: number, tells: CombatState.Tells?, -- see CombatState.Caps
	steady: number, -- cubic studs of wound that break its blow
	loadout: { [number]: string }, -- place -> weapon it carries, the one in hand included
	looks: { [number]: string }, -- place -> how that weapon looks, if it has a look of its own
	vitals: Vitals.Vitals,
	paid: number, -- id of the last action that was paid for
	growth: Ultimates.Growth?, -- while its weapon is larger than itself
	-- Whom blows go past, see CombatState.spares. Whoever runs the match sets them, between any two steps.
	side: string?, -- those of one side cannot harm each other; nil: everybody can
	safe: boolean?, -- no fighter can harm it
	rolled: number?, -- when it was last in the middle of a roll
	wronged: { by: Fighter, at: number }?, -- whose blow, quake or parry it felt last, see culprit
	fell: { by: Fighter?, what: string? }?, -- what killed it
	grip: Grabs.Grip?, heldBy: Grabs.Body?, loose: number?, -- whom it has hold of, who has hold of it, see Grabs
}
export type Intent = {
	kind: "Attack" | "Feint" | "GuardUp" | "GuardDown" | "Pickup" | "Equip" | "Roll",
	move: string?, pitch: number?,
	yaw: number?, -- Roll: where to, as the body sees it: 0 = backwards, positive = to its left
	place: number?, -- Equip: which weapon of the loadout to draw
}
export type Listener = {
	spawned: ((Fighter) -> ())?, removed: ((Fighter) -> ())?,
	-- Once per batch. by: whose blow, or whom a danger counts for; what: the kind of danger, nil for a blow.
	damaged: ((Fighter, cells: { number }, velocity: Vector3, by: number?, what: string?) -> ())?,
	shove: ((Fighter, velocity: Vector3) -> ())?,
	clash: ((point: Vector3, a: Fighter, b: Fighter?) -> ())?, -- b is nil for a wall
	impact: ((Impacts.Impact) -> ())?, -- at most one per swing, body and kind; a touch is told in the step it happens
	vitals: ((Fighter) -> ())?, -- stamina was spent or a meter moved; regeneration is not told
	dropped: ((Fighter, model: Model) -> ())?,
	-- by: see culprit; else who set off the danger that did it. what: the weapon or the kind of danger.
	died: ((Fighter, cause: string, by: Fighter?, what: string?) -> ())?,
	held: ((Fighter, by: Grabs.Body?) -> ())?, -- somebody has taken hold of it; nil: it is free again
}
export type SpawnOptions = { kit: any?, kitName: string?, frame: CFrame, weapon: string?, loadout: { string }?, tempo: number?, tells: CombatState.Tells?, steady: number?, resolution: number?, side: string?, safe: boolean?, skin: string?, looks: { [number]: string }? }
-- A danger of the arena under way, see Harm. by: who set it off, if anybody did.
type Danger = { attack: Attack.Attack, by: Fighter?, over: boolean, met: ((Fighter, voxels: number) -> ())? }
type Swing = { fighter: Fighter, attack: Attack.Attack, segments: { Attack.Segment }, done: boolean, holds: string? }

type Burst = {
	by: Fighter, on: Fighter, at: Vector3, velocity: Vector3, since: number, -- os.clock before the blow
	part: World.Structure?, pieces: number?, -- once it is known what is left of the body
}

local Arena = {}
Arena.__index = Arena

type Fields = {
	world: World.World, fighters: { Fighter }, listener: Listener, clock: number, nextId: number, resolution: number,
	group: string?, walls: { Instance }, -- never treated as walls
	ground: { Instance }?, -- all that holds bodies up, whatever else lies under them; nil: everything solid but `walls`
	waves: { { by: Fighter, wave: Ultimates.Wave } }, -- in the air
	bursts: { Burst }, -- struck by a giant; whoever dies of it bursts
	-- Solid dangers on their way, and what shapes took since the last step; danger: id of the last one, below 0 as no swing has.
	dangers: { Danger }, touches: { Danger }, danger: number,
}
export type Arena = typeof(setmetatable({} :: Fields, Arena))

local FAR = CFrame.new(0, 1e6, 0)
local FLAT = Vector3.new(1, 0, 1)
local PLACES = 4 -- weapons a fighter can carry
local LOOSE = 0 -- stands for everything that is no fighter where kinds of impact are counted per body
local SWINGS = 1048576 -- actions a fighter can have before the ids of its swings would run into another's
-- Whoever strikes first wins: a wound breaks the blow that the struck fighter is winding up or swinging, for so many seconds,
-- unless that blow touched the other less than so many seconds later. How large a wound that takes is up to the body.
local BROKEN, TOGETHER = 0.25, 0.02
local SHELTERED = 0.025 -- seconds before a haft stops a blow from which on that blow spares the fists on it
local CLASH_ROOM = 0.4 -- studs between the flanks of two blades that count as met, see ClashSweep
local BARELY = 0.12 -- seconds; a stagger shorter than that is none
local GIANT = 2 -- weight of a body that no quake throws to the ground
-- Where a striking player may be guessed to be: at no more than this multiple of the walking speed (as MovementGuard.SLACK);
-- walls are felt for at this height, and ground may lie so many studs lower before it is an edge.
local PACE, CHEST, EDGE = 1.2, 3, 2
local MOST_LATE = 0.3 -- seconds of a player's delay that opponents reckon with when they come near
local LUMP, LUMPS = 30, 3 -- voxels from which on a part of a body bursts on its own, and how many parts at most
-- Whoever answers a blow against the ground with a roll keeps their footing, for so many seconds after it as well: such
-- blows are announced long before they land, and the roll that answers them is over by then.
local FOOTING = 0.35
-- Seconds in which a shield that was pushed aside covers nothing. Whoever did it recoils for 0.4 of them; the next light blow of
-- somebody who is ready for it arrives before the shield is up again, that of somebody who waits does not.
local SHOVED = 0.75
local BLAME = 3 -- seconds for which whoever struck, shoved or parried a body answers for what happens to it
local HIGH = 1 -- studs; whoever dies further above the ground does not fold up on their feet
local HEAVY = 0.1 -- share of its voxels a body loses to a blow that shakes it as hard as it can be shaken

function Arena.new(folder: Folder, options: (World.Options & { resolution: number? })?): Arena
	local o: World.Options & { resolution: number? } = options or {}
	local ignore: { Instance } = { folder }
	if o.hidden then
		table.insert(ignore, o.hidden)
	end
	return setmetatable({
		world = World.new(folder, "Greedy", o), fighters = {}, listener = {}, clock = 0, nextId = 1, waves = {}, bursts = {},
		dangers = {}, touches = {}, danger = 0,
		resolution = o.resolution or Config.Resolution, group = o.collisionGroup, walls = ignore, ground = nil,
	} :: Fields, Arena)
end

-- The bodies this fighter's weapon goes through; nil if there are none.
local function spared(self: Arena, by: Fighter): { [World.Structure]: boolean }?
	local list: { [World.Structure]: boolean }? = nil
	for _, f in self.fighters do
		if CombatState.spares(by, f) then
			local l = list or {}
			list = l
			l[f.character.structure] = true
		end
	end
	return list
end

-- Who has to answer for what happens to this body now: the last one who struck, shoved or parried it, a moment ago. So a
-- man who is thrown into spikes was killed by whoever threw him.
function Arena.culprit(self: Arena, f: Fighter): Fighter?
	local w = f.wronged
	return if w and self.clock - w.at <= BLAME and table.find(self.fighters, w.by) then w.by else nil
end

local function blame(self: Arena, f: Fighter, by: Fighter?)
	if by and by ~= f then
		f.wronged = { by = by, at = self.clock }
	end
end

local function capsOf(f: Fighter): CombatState.Caps
	local now = f.character.now
	local v = now.vel
	return {
		alive = f.status.alive and f.character.active, limbs = f.status.limbs, weapon = now.weapon, hand = now.hand, tempo = f.tempo, tells = f.tells,
		natural = Weapons.natural(f.character.kit.natural, f.status.plates),
		-- whoever hangs in somebody's hand has no ground to roll on and no room for an ultimate
		winded = f.heldBy ~= nil or not Vitals.affords(f.vitals, Vitals.ROLL),
		charged = f.heldBy == nil and now.weapon ~= nil and Vitals.full(f.vitals, now.weapon),
		yaw = if (v * FLAT).Magnitude > 3 then math.atan2(-v.X, v.Z) else nil,
	}
end

-- Takes the price of an action when it starts, however long ago it was asked for.
local function pay(self: Arena, f: Fighter, action: Pose.Action)
	if action.id == f.paid then
		return
	end
	f.paid = action.id
	local paid = false
	if action.kind == "Roll" then
		paid = Vitals.spend(f.vitals, Vitals.ROLL)
	elseif action.kind == "Attack" and Weapons.get(action.weapon).ultimate == action.move then
		paid = Vitals.unleash(f.vitals, action.weapon)
	end
	if paid and self.listener.vitals then
		self.listener.vitals(f)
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
			return Obstacles.visible(c:led(1, c.now.frame).Position + shoulder, point, self.walls, self.group)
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
	local loadout: { [number]: string } = if options.loadout then table.clone(options.loadout) elseif options.weapon then { options.weapon } else {}
	local looks: { [number]: string } = table.clone(options.looks or {})
	local kit = options.kit or Kit.get(options.kitName or "Humanoid", options.skin)
	local inHand = if options.weapon then looks[table.find(loadout, options.weapon) or 0] else nil
	local character = Character.new(self.world, kit, options.frame, options.resolution or self.resolution, options.weapon, inHand)
	local f: Fighter = {
		id = self.nextId, kitName = options.kitName or "Humanoid", skin = kit.skin, character = character, machine = CombatState.new(),
		status = assert(character.structure.status, "a fighter's kit needs a body plan"), rtt = 0, reported = false, guard = nil, tempo = options.tempo or 1, tells = options.tells,
		steady = options.steady or character.kit.steady or CombatState.STEADY,
		loadout = loadout, looks = looks,
		vitals = Vitals.new(), paid = 0, growth = nil, side = options.side, safe = options.safe, rolled = nil, wronged = nil,
	}
	self.nextId += 1
	character.onDrop = function(model: Model, weapon: string)
		local look = model:GetAttribute("Look")
		for place, id in f.loadout do
			if id == weapon and f.looks[place] == look then
				f.loadout[place], f.looks[place] = nil, nil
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

-- Opens the hand of a fighter, if it holds somebody.
local function release(self: Arena, by: Grabs.Body)
	local on = by.grip and by.grip.on
	Grabs.open(by, self.clock)
	if on and self.listener.held then
		self.listener.held(on :: any, nil)
	end
end

function Arena.remove(self: Arena, f: Fighter)
	local i = table.find(self.fighters, f)
	if not i then
		return
	end
	table.remove(self.fighters, i)
	release(self, f)
	if f.heldBy then
		release(self, f.heldBy)
	end
	for j = #self.waves, 1, -1 do
		if self.waves[j].by == f then
			self.world:cancel(self.waves[j].wave.attack)
			table.remove(self.waves, j)
		end
	end
	f.character:destroy()
	if self.listener.removed then
		self.listener.removed(f)
	end
end

function Arena.clear(self: Arena)
	for i = #self.fighters, 1, -1 do
		self:remove(self.fighters[i])
	end
	self.dangers, self.touches = {}, {}
	self.world:clear()
end

-- A solid danger goes its way through everybody from the next step on, which is its second 0, and harms each body at most once.
-- Whoever is untouchable while it reaches them may still meet it after that. Returns what ends it early.
function Arena.strike(self: Arena, spec: Harm.Solid): () -> ()
	self.danger -= 1
	local d: Danger = { attack = Harm.launch(self.danger, spec), by = spec.by, over = false, met = spec.met }
	table.insert(self.dangers, d)
	return function()
		d.over = true
	end
end

-- Takes from one body what a shape holds of it now; committed with the next step, together with everything else that ends
-- there. Returns how many voxels; 0 for a body that is not in it, is dead or is just rolling out of it.
function Arena.harm(self: Arena, f: Fighter, spec: Harm.Shape): number
	local c = f.character
	if not f.status.alive or not c.active or CombatState.evading(c.now.action, c.now.actionT) then
		return 0
	end
	local attack = Harm.touch(self.danger - 1, spec.what, spec.profile)
	local count = self.world:take(attack, c.structure, spec.inside, spec.most or math.huge, spec.velocity or Vector3.zero, spec.skin, spec.bounds)
	if count > 0 then
		self.danger -= 1
		table.insert(self.touches, { attack = attack, by = spec.by, over = true, met = nil })
	end
	return count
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
	local look = d.model:GetAttribute("Look") :: string?
	d.model:Destroy()
	for place = 1, PLACES do
		if not f.loadout[place] then
			f.loadout[place], f.looks[place] = d.weapon, look
			break
		end
	end
	return c:equip(d.weapon, look), nil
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
		f.character:equip(weapon, f.looks[place :: number])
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
	local with, arm = CombatState.guards(capsOf(f))
	if not with then
		return nil, nil
	end
	local threats: { CombatState.Threat } = {}
	for _, other in self.fighters do
		if other ~= f and other.character.active and not CombatState.spares(other, f) then
			local seen = other.character:stateAt(1, f.rtt / 2)
			local action = seen.action
			if action and action.kind == "Attack" then
				local limb = other.character.kit.limbs and other.character.kit.limbs[action.limb]
				table.insert(threats, { frame = seen.frame, action = action, t = seen.actionT, side = if limb then limb.side else 1 })
			end
		end
	end
	return CombatState.guardLine(with.id, c.now.frame, threats, if arm == "LeftArm" then -1 else 1)
end

-- Whether a fighter could go up a wall where it stands, with this move of its own; the yaw at which it would look at it.
function Arena.climbable(self: Arena, f: Fighter, name: string): number?
	for _, id in f.character.kit.natural or {} do
		local move = Weapons.get(id).moves[name]
		if move and move.rush and move.rush.climb then
			return Climbs.wall(f.character.now.frame.Position, move.rush.climb, self.walls, self.group)
		end
	end
	return nil
end

-- What a fighter wants to do. rtt is the player's round trip in seconds; leave it out for fighters run by the server.
function Arena.request(self: Arena, f: Fighter, intent: Intent, rtt: number?): (boolean, string?)
	if type(intent) ~= "table" then
		return false, "bad intent"
	end
	if f.heldBy and intent.kind ~= "Attack" and intent.kind ~= "GuardDown" then
		return false, "held"
	elseif intent.kind == "Pickup" then
		return pickup(self, f)
	elseif intent.kind == "Equip" then
		return draw(self, f, intent.place)
	end
	f.rtt = math.clamp(rtt or 0, 0, 1)
	f.character.late = if f.rtt > 0 then math.min(f.rtt + Config.ViewDelay + Lead.ARRIVES, MOST_LATE) else 0
	local move, pitch = intent.move, intent.pitch
	local aimed = intent.kind == "GuardUp" and move == nil
	if aimed then
		local line, height = guardLine(self, f)
		move, pitch = line, height or pitch
	end
	local growth = f.growth
	if growth and intent.kind == "Attack" and type(pitch) == "number" and growth.weapon == f.character.now.weapon then
		pitch += (Weapons.get(growth.weapon).moves[growth.move].ultimate :: Weapons.Grow).aim
	end
	local ok, why = CombatState.request(f.machine, {
		kind = intent.kind, move = move, pitch = pitch, advance = math.min(f.rtt / 2, Config.MaxAdvance),
		yaw = if intent.kind == "Attack" and type(move) == "string" then Arena.climbable(self, f, move) else intent.yaw,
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
	local byId: { [number]: Fighter }, everybody: { [number]: Fighter } = {}, {} -- byId: those who swing
	for _, f in self.fighters do
		everybody[f.id] = f
	end
	for _, s in swings do
		local segments = s.segments
		if #segments > 0 and not s.attack.ultimate then -- those go past every weapon
			local knots = {}
			for _, seg in segments do
				table.insert(knots, seg.alpha1)
			end
			byId[s.fighter.id] = s.fighter
			table.insert(list, {
				id = s.fighter.id, kind = "Swing" :: "Swing", owner = s.fighter, boxes = s.attack.boxes,
				flesh = if s.attack.weapon then Weapons.get(s.attack.weapon).flesh else nil,
				spares = function(id: number): boolean
					return CombatState.spares(s.fighter, everybody[id])
				end,
				pose = s.attack.gripAt :: (number) -> CFrame, from = segments[1].alpha0, to = segments[#segments].alpha1, knots = knots,
				-- Two who strike at each other. Once a blade is in the other's body only a real meeting stops it.
				room = function(id: number): number
					local f, other = s.fighter.character, byId[id].character
					local theirs = other.attack
					if s.attack.touchedAt[other.structure] or (theirs and theirs.touchedAt[f.structure])
						or f.now.frame.LookVector:Dot(other.now.frame.LookVector) >= 0 then
						return 0
					end
					return CLASH_ROOM
				end,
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
			id = f.id, kind = "Guard" :: "Guard", owner = f, boxes = Weapons.boxes(weapon, action.move),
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
				local blow = byId[attacker].character.now.action
				local by = if blow then Weapons.get(blow.weapon) else nil
				if blow and by and not CombatState.holds(weapon, by, by.moves[blow.move :: string]) then
					return false
				end
				local frame = c.now.frame
				return ((byId[attacker].character.now.frame.Position - frame.Position) * FLAT):Dot(frame.LookVector) > 0
			end,
		})
	end
	return list
end

-- Whether something solid has stopped a body in its rush: along a wall it goes on.
local function crashes(c: Character.Character, dt: number): boolean
	local _, speed, under = Locomotion.carried(c.now.action, c.now.actionT)
	local went = (c.now.frame.Position - c.prev.frame.Position) * FLAT
	return under and went.Magnitude < 0.5 * speed * dt
end

local function wallHits(self: Arena, swings: { Swing }): { ClashSweep.Wall }
	local walls: { ClashSweep.Wall } = {}
	for _, s in swings do
		if s.attack.ultimate or s.attack.rush then
			continue -- a dash is stopped by its legs, and a giant weapon would always touch something
		end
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

-- Tells what a swing met, once per body and kind. by is nil for a danger of the arena, whoever set it off.
local function tell(self: Arena, by: Fighter?, attack: Attack.Attack, on: Fighter?, touch: Impacts.Touch)
	local impact = self.listener.impact
	local body = if on then on.id else LOOSE
	local told = attack.told[body] or {}
	attack.told[body] = told
	if not impact or told[touch.kind] or (not on and touch.kind ~= "Wall" and touch.kind ~= "Quake" and next(told)) then
		return
	end
	told[touch.kind] = true
	impact({
		kind = touch.kind, point = touch.point, direction = touch.direction, power = touch.power, by = if by then by.id else nil, on = if on then on.id else nil,
		weapon = attack.weapon or attack.danger,
		swing = if by then math.floor(attack.id % SWINGS) else nil, -- a wave belongs to the swing that sent it
	})
end

-- Whether this blow has gone into the shield somebody guards with because no shield holds it (CombatState.holds): that pushes the
-- shield aside, and whoever stood behind it is open.
local function pushedOpen(f: Fighter, by: Fighter, attack: number, marks: { World.Mark }): boolean
	local action, blow = f.machine.action, by.character.now.action
	local guard = if action and action.kind == "Guard" and not action.releasedAt then Weapons.get(action.weapon) else nil
	local with = if blow and blow.kind == "Attack" then Weapons.get(blow.weapon) else nil
	if not guard or not guard.strapped or not with or CombatState.holds(guard, with, with.moves[(blow :: Pose.Action).move :: string]) then
		return false
	end
	for _, m in marks do
		if m.attack == attack and m.kind == "Shield" then
			return true
		end
	end
	return false
end

-- Whether a wound can break a blow of this fighter now.
local function breakable(self: Arena, f: Fighter): boolean
	return staggerOf(f, BROKEN) > 0 and CombatState.breakable(f.machine, self.clock)
end

-- A wound breaks the blow that the fighter winds up or swings. False if there is none (any more).
local function breakBlow(self: Arena, f: Fighter, by: Fighter): boolean
	local action, attack = f.machine.action, f.character.attack
	if attack and action and action.kind == "Attack" and not action.stopAt and attack.elapsed < attack.startup + attack.active then
		CombatState.interrupt(f.machine, {
			kind = "Broken", duration = staggerOf(f, BROKEN), yaw = yawOf(f, by.character.now.frame.LookVector),
		}, self.clock)
		return true
	end
	return false
end

-- A haft is thinner than the fists around it, so whatever it stops has touched them an instant before. That much does not
-- count: the wood has caught the blow. What reached an arm earlier than that has gone round the haft, and does.
local function shelter(self: Arena, attack: Attack.Attack, by: Fighter)
	local action, body = by.character.now.action, by.character.structure
	local guard = action and action.kind == "Guard" and Weapons.get(action.weapon).guard
	if not guard or not guard.boxes then
		return
	end
	local since = (attack.stoppedAt or 0) - SHELTERED
	self.world:forget(attack, body, function(idx: number, at: number): boolean
		local region = buffer.readu8(body.grid.region, idx)
		return at >= since and (region == VoxelGrid.Region.RightArm or region == VoxelGrid.Region.LeftArm)
	end)
end

local function noteTouches(self: Arena, attack: Attack.Attack)
	for body, hits in self.world.contacts[attack] or {} do
		if not attack.touchedAt[body] and #hits.order > 0 then
			local first = math.huge
			for _, idx in hits.order do
				first = math.min(first, hits.at[idx] or 0)
			end
			attack.touchedAt[body] = self.clock - attack.elapsed + first
		end
	end
end

-- The blows that wounds of this step break: as soon as a weapon is deep enough in a body, not only when its cut is committed.
-- What such a blow has touched of its opponent since does not count.
local function breakBlows(self: Arena, owners: { [number]: Fighter }, bodies: { [World.Structure]: Fighter }): { { victim: Fighter, by: Fighter, blow: Attack.Attack } }
	local world = self.world
	local broken = {}
	for attack in world.contacts do
		local by = owners[attack.id]
		for body, hits in world.contacts[attack] or {} do
			local victim = bodies[body]
			local blow = victim and victim.character.attack
			local at = attack.touchedAt[body]
			if not victim or not blow or not by or not at or not breakable(self, victim) then
				continue
			end
			local back = blow.touchedAt[by.character.structure]
			if (not back or back > at + TOGETHER) and world:wound(body, hits) >= victim.steady then
				table.insert(broken, { victim = victim, by = by, blow = blow })
			end
		end
	end
	for _, b in broken do
		if world.contacts[b.blow] then
			world:pass(b.blow, b.by.character.structure)
		end
	end
	return broken
end

-- What this weapon touched, told in the step it did. holds: what held it, if something did.
local function touched(self: Arena, by: Fighter?, attack: Attack.Attack, bodies: { [World.Structure]: Fighter }, holds: string?)
	for body, hits in if self.listener.impact then self.world.contacts[attack] or {} else {} do
		local on = bodies[body]
		local first = if attack.told[if on then on.id else LOOSE] then nil else Impacts.first(body, hits, attack.profile)
		local held = if holds == "Armor" then Impacts.held(body, hits, attack.profile)
			elseif holds == "Flesh" then Impacts.stuck(body, hits, attack.profile) else nil
		for _, touch in { first or held, held } do
			tell(self, by, attack, on, touch)
		end
	end
end

-- How far the body of a player who strikes is ahead of what has arrived of it, see Lead. Nothing while something else than its
-- legs moves it, or has moved it a moment ago: a dash and a roll have their path from the server.
local function anticipate(self: Arena, f: Fighter, dt: number)
	local c, attack, before = f.character, f.character.attack, f.character.lead
	c.lead = nil
	if f.rtt == 0 or not attack or f.heldBy or (attack.ultimate and attack.ultimate.kind == "Dash") then
		return
	end
	local seen: { Lead.Seen } = {}
	for i = 0, 2 do
		local state = c:stateAt(1, i * Lead.SPAN)
		local action = state.action
		if state.held or (action and (action.kind == "Stagger" or select(3, Locomotion.carried(action, state.actionT)))) then
			return
		end
		seen[i + 1] = { at = state.frame.Position, yaw = Locomotion.yawOf(state.frame.LookVector, 0) }
	end
	local pace = PACE * (if f.status.locomotion == "Normal" then Config.WalkSpeed else Config.HopSpeed)
	local lead = Lead.guess(seen[1], seen[2], seen[3], Lead.time(f.machine.advance), pace)
	local far = lead.offset.Magnitude
	if far > 0.01 then
		-- Not into a wall, and not over an edge.
		local chest, way = seen[1].at + Vector3.yAxis * CHEST, lead.offset / far
		local room = c.kit.radius or Locomotion.RADIUS
		local wall = Obstacles.hit(chest, chest + way * (far + room), self.walls, self.group)
		if wall then
			far = math.clamp((wall - chest).Magnitude - room, 0, far)
		end
		local there, down = chest + way * far, Vector3.yAxis * -(CHEST + EDGE)
		if Obstacles.hit(chest, chest + down, self.walls, self.group) and not Obstacles.hit(there, there + down, self.walls, self.group) then
			far = 0
		end
		lead.offset = way * far
	end
	-- Before the blade cuts nobody minds where it is; from then on it goes there step by step.
	c.lead = if attack.live and before then { from = before.to, to = Lead.ease(before.to, lead, dt) } else { from = lead, to = lead }
end

-- The active window of a swing begins, at a fraction of this step.
local function goLive(self: Arena, f: Fighter, attack: Attack.Attack, alpha: number, dt: number)
	attack.live = true
	local c, what, growth = f.character, attack.ultimate, f.growth
	if not what then
		if growth and growth.weapon == attack.weapon then
			attack.giant, attack.light, attack.profile = true, nil, Weapons.TITAN
			attack.ultimate = Weapons.get(growth.weapon).moves[growth.move].ultimate -- so it earns nothing either
		end
		return
	end
	local action = c.now.action :: Pose.Action
	local from = Weapons.muzzle(c:stateAt(alpha).frame, c.structure.grid.sy * c.structure.grid.voxelSize, action.pitch)
	if what.kind == "Wave" then
		from = c:led(alpha, from)
		table.insert(self.waves, { by = f, wave = Ultimates.launch(attack, what, from, alpha * dt) })
	elseif what.kind == "Grow" then
		f.growth = Ultimates.grow(attack.weapon :: string, action.move :: string, self.clock)
	end
	tell(self, f, attack, nil, { kind = "Ultimate", point = from.Position, direction = from.LookVector, power = 1 })
end

-- Keeps the size of a grown weapon: nobody can hold on to it by dying, dropping it or being thrown about.
local function growOn(self: Arena, f: Fighter)
	local growth = f.growth
	if growth then
		local now, action = f.character.now, f.machine.action
		local _, over = Ultimates.grown(growth, self.clock)
		if over or not f.status.alive or not f.character.active or now.weapon ~= growth.weapon then
			growth = nil
		elseif action and action.kind == "Stagger" and action.move ~= "Feint" then
			growth = Ultimates.shrink(growth, self.clock)
		end
		f.growth = growth
	end
	f.character.grown = if growth then (Ultimates.grown(growth, self.clock)) else nil
end

-- A blow of a grown weapon destroys whoever it meets. Decided per body and once, not per voxel, so its size costs nothing.
local function overrun(self: Arena, f: Fighter, attack: Attack.Attack, segments: { Attack.Segment })
	local growth = f.growth
	local grown = if growth then (Ultimates.grown(growth, self.clock)) else 0
	local boxes = Ultimates.scaled(attack.boxes, Weapons.scale(attack.ultimate, grown), Weapons.shaft(attack.ultimate, grown))
	local met = attack.met or {}
	attack.met = met
	for _, other in self.fighters do
		local s = other.character.structure
		local place = s.place
		if other == f or met[s] or CombatState.spares(f, other) or not other.status.alive or not other.character.active or not place then
			continue
		end
		local height, radius = s.grid.sy * s.grid.voxelSize, other.character.kit.radius or 1
		for _, seg in segments do
			local foot = place(seg.alpha1, attack.rewind)
			local point = Ultimates.meets(boxes, seg.to, foot, height, radius)
			if not point or (attack.visible and not attack.visible(point)) then
				continue
			end
			met[s] = true
			local velocity = (seg.to * seg.from:PointToObjectSpace(point) - point) / seg.dt
			if s.evades and s.evades(seg.alpha1, attack.rewind) then
				tell(self, f, attack, other, Impacts.missed({ structure = s, point = point, velocity = velocity }))
				break
			end
			local stands = other.character.now.frame.Position -- the voxels are where the body is now
			local middle, crater = Ultimates.crater(point - foot + stands, stands, height)
			self.world:crush(attack, s, middle, crater, Ultimates.MOST, velocity)
			table.insert(self.bursts, { by = f, on = other, at = middle, velocity = velocity, since = os.clock() })
			break
		end
	end
end

-- The larger parts into which the blow has cut a body, largest first. The crater often takes the middle out, and then hardly
-- anything is left of what the world still counts as the body: what lies there is what came off it.
local function remains(self: Arena, b: Burst): { World.Structure }
	local body = b.on.character.structure
	local parts = {} :: { World.Structure }
	for _, s in self.world.structures do
		if (s == body or (s.isFragment and s.source == body.source and s.born >= b.since)) and s.grid.count >= LUMP then
			table.insert(parts, s)
		end
	end
	table.sort(parts, function(x: World.Structure, y: World.Structure): boolean
		return if x.grid.count == y.grid.count then x.id < y.id else x.grid.count > y.grid.count
	end)
	return parts
end

-- What a giant has killed bursts into chunks. That is much work, so it is done one step after the blow and for one part in a
-- step. Whoever lives through it stays as it is.
local function burst(self: Arena): World.Report?
	for i = #self.bursts, 1, -1 do
		if self.bursts[i].on.status.alive then
			table.remove(self.bursts, i)
		end
	end
	while #self.bursts > 0 do
		local b = table.remove(self.bursts, 1) :: Burst
		local body = b.on.character.structure
		if not b.part then
			local parts, cells = remains(self, b), 0
			for _, s in parts do cells += s.grid.count end
			for i = math.min(#parts, LUMPS), 1, -1 do
				local next = table.clone(b)
				next.part, next.pieces = parts[i], math.max(2, math.round(Config.ShatterPieces * parts[i].grid.count / cells))
				table.insert(self.bursts, 1, next)
			end
			continue
		end
		local report = self.world:shatter(b.part, b.at, b.velocity, b.pieces)
		if report.components > 0 then -- it is still there
			if b.part == body then
				b.on.character:refresh()
				if self.listener.damaged then
					self.listener.damaged(b.on, report.cells, b.velocity, b.by.id)
				end
			end
			return report
		end
	end
	return nil
end

-- Every wave flies on. Adds those that ended to `finished` and those that have left a body to `passing`.
local function flyWaves(self: Arena, dt: number, bodies: { [World.Structure]: Fighter }, finished: { Attack.Attack }, passing: { Attack.Attack })
	local world = self.world
	for i = #self.waves, 1, -1 do
		local by, wave = self.waves[i].by, self.waves[i].wave
		local attack = wave.attack
		attack.past = spared(self, by)
		local segments, done, wall = Ultimates.fly(wave, dt, function(from: Vector3, to: Vector3): Vector3?
			return Obstacles.hit(from, to, self.walls, self.group)
		end)
		if #segments > 0 then
			local middle = segments[#segments].to.Position
			attack.visible = function(point: Vector3): boolean -- a corner shelters what is behind it
				return Obstacles.visible(middle, point, self.walls, self.group)
			end
		end
		for _, e in world:sweep(attack, segments) or {} do
			tell(self, by, attack, bodies[e.structure], Impacts.missed(e))
		end
		local full = world:limit(attack)
		local spent, holds = world:spent(attack)
		noteTouches(self, attack)
		touched(self, by, attack, bodies, holds)
		if wall then
			tell(self, by, attack, nil, { kind = "Wall", point = wall, direction = attack.frame.LookVector, power = 1 })
		end
		if done or spent or full then
			table.insert(finished, attack)
			table.remove(self.waves, i)
		elseif world:landed(attack) then
			table.insert(passing, attack)
		end
	end
end

-- Every solid danger goes on, as the waves do.
local function runDangers(self: Arena, dt: number, bodies: { [World.Structure]: Fighter }, finished: { Attack.Attack }, passing: { Attack.Attack })
	local world = self.world
	for i = #self.dangers, 1, -1 do
		local d = self.dangers[i]
		local attack = d.attack
		if not d.over then
			local segments, done = attack:advance(dt)
			for _, e in world:sweep(attack, segments) or {} do
				tell(self, nil, attack, bodies[e.structure], Impacts.missed(e))
			end
			world:hold(attack)
			touched(self, nil, attack, bodies)
			d.over = done
		end
		if d.over then
			table.insert(finished, attack)
			table.remove(self.dangers, i)
		elseif world:landed(attack) then
			table.insert(passing, attack)
		end
	end
end

-- Everybody on the ground around the place where a blow came down loses their footing, whether it hit them or not. Being in
-- the air saves, and having rolled; having walked away does not.
local function shake(self: Arena, by: Fighter, attack: Attack.Attack, at: Vector3, quake: Weapons.Quake)
	tell(self, by, attack, nil, { kind = "Quake", point = at, direction = Vector3.yAxis, power = math.clamp(quake.radius / 10, 0.3, 1) })
	for _, f in self.fighters do
		local kit, now = f.character.kit, f.character.now
		local away = now.frame.Position - at
		local distance = (away * FLAT).Magnitude
		if f == by or CombatState.spares(by, f) or not f.status.alive or not f.character.active or distance > quake.radius + (kit.radius or 1)
			or math.abs(away.Y) > quake.radius or now.air > 0 or (f.rolled and self.clock - f.rolled <= FOOTING) then
			continue
		end
		local direction = if distance > 0.1 then (away * FLAT).Unit else by.character.now.frame.LookVector
		blame(self, f, by)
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
	local dangers: { [number]: Danger } = {} -- those without a hand; they have no owner

	-- Commits swings and everything that follows from it: bodies are read again, struck fighters stagger, and swings cut
	-- short by either are committed too. Every swing ends once, so this ends. running: swings that go on after they have
	-- left a body.
	local function commit(finished: { Attack.Attack }, running: { Attack.Attack }?)
		repeat
			local batch = world:commitAll(finished, running)
			finished, running = {}, nil
			local victims: { [number]: Fighter } = {}
			local lived: { [Fighter]: boolean }, had: { [Fighter]: { [string]: boolean } } = {}, {}
			for _, f in self.fighters do
				victims[f.character.structure.id] = f
				lived[f], had[f] = f.status.alive, f.status.limbs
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
					if attacks[m.attack] then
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
				local striker: Fighter? = nil -- the first with a hand: a danger that harms in the same step comes before them
				for _, id in r.attacks do
					striker = striker or owners[id]
				end
				blame(self, victim, striker)
				if victim.grip then
					Grabs.harmed(victim, r.cells)
				end
				local danger, first = dangers[r.attacks[1]], attacks[r.attacks[1]]
				local by = striker or (if danger then self:culprit(victim) or danger.by else nil)
				if lived[victim] and not victim.status.alive then
					victim.fell = { by = by, what = if first then first.weapon or first.danger else nil }
				end
				if damaged and r.destroyed + r.cracked > 0 then
					damaged(victim, r.cells, r.velocity, if by then by.id else nil, if striker or not first then nil else first.danger)
				end
				if striker and victim.status.alive and breakable(self, victim) then
					for name, worked in had[victim] do
						if worked and not victim.status.limbs[name] then -- however small the wound was
							local ended = if breakBlow(self, victim, striker) then sync(self, victim) else nil
							if ended then
								table.insert(finished, ended)
							end
							break
						end
					end
				end
				local c = victim.character
				if c:dying() and (not c.now.action or c.now.action.kind ~= "Death") then
					c:die(yawOf(victim, r.velocity))
				elseif c.active and r.destroyed + r.cracked > 0 then
					c:flinch(yawOf(victim, r.velocity), math.min(1, 0.3 + (r.destroyed + r.cracked / 2) / (HEAVY * c.voxels)))
				end
				for _, id in r.attacks do
					local attacker, attack, d = owners[id], attacks[id], dangers[id]
					if d and d.met then
						d.met(victim, r.destroyed)
					end
					if not (attacker or d) or not victim.character.active or not victim.status.alive then
						continue
					end
					local profile = attack.profile
					local way = if attacker then attacker.character.now.frame.LookVector else Harm.away(attack, victim.character.now.frame, r.velocity)
					if profile.shove > 0 then
						push(self, victim, way * profile.shove)
					end
					local stagger = math.max(staggerOf(victim, profile.stagger), if attacker and pushedOpen(victim, attacker, id, r.marks) then SHOVED else 0)
					local fells = profile.fells and (victim.character.kit.weight or 1) < GIANT
					if stagger > 0 or fells then
						CombatState.interrupt(victim.machine, {
							kind = if fells then "Knockdown" else "Hit", duration = if fells then nil else stagger, yaw = yawOf(victim, way),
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

	local shattered = burst(self)
	if shattered then
		table.insert(reports, shattered)
	end

	-- 1. Time-driven transitions.
	local early = {}
	for _, f in self.fighters do
		local attack = f.character.attack
		if attack then
			owners[attack.id], attacks[attack.id] = f, attack -- something may end it before it is swept again
		end
	end
	for _, w in self.waves do
		owners[w.wave.attack.id], attacks[w.wave.attack.id] = w.by, w.wave.attack
	end
	for _, d in self.dangers do
		dangers[d.attack.id], attacks[d.attack.id] = d, d.attack
	end
	for _, d in self.touches do
		dangers[d.attack.id], attacks[d.attack.id] = d, d.attack
		table.insert(early, d.attack)
	end
	self.touches = {}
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
			elseif f.character.now.actionT >= action.duration or f.character.now.air > HIGH then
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
	self.clock += dt
	local crashed: { Attack.Attack } = {}
	local function solid(from: Vector3, to: Vector3): Vector3?
		return Obstacles.hit(from, to, self.walls, self.group)
	end
	for _, held in { false, true } do -- whoever is held goes where the hand has gone
		for _, f in self.fighters do
			if (f.heldBy ~= nil) ~= held then
				continue
			elseif f.heldBy then
				Grabs.carry(f.heldBy, self.clock, solid)
			end
			growOn(self, f)
			local c = f.character
			c:step(dt)
			local now = c.now
			if now.action and now.action.kind == "Roll" and now.actionT >= Locomotion.ROLL.evadeFrom then
				f.rolled = self.clock
			end
			if c.blocked and now.action then
				local rush = c.attack and c.attack.rush
				if now.action.move == "Thrown" then
					CombatState.interrupt(f.machine, { kind = "Wall", at = now.actionT }, self.clock)
					sync(self, f)
				elseif c.attack and rush and crashes(c, dt) then
					local chest, ahead = now.frame.Position + Vector3.yAxis * CHEST, now.frame.LookVector
					local wall = solid(chest, chest + ahead * ((c.kit.radius or 1) + EDGE)) -- else it is only the edge of a drop
					if wall then
						tell(self, f, c.attack, nil, { kind = "Wall", point = wall, direction = ahead, power = 1 })
					end
					c.attack.stoppedAt = now.actionT
					if world.contacts[c.attack] then
						table.insert(crashed, c.attack)
					end
					CombatState.interrupt(f.machine, { kind = "Wall", at = now.actionT, duration = if wall then rush.crash else nil }, self.clock)
					sync(self, f)
				end
			end
			local fell = c.fell
			if fell then -- over an edge, or down again: what it was doing is broken off, and what that has cut already counts
				CombatState.interrupt(f.machine, { kind = fell.kind, duration = fell.duration }, self.clock)
				local cut = sync(self, f)
				if cut then
					table.insert(crashed, cut)
				end
			end
			anticipate(self, f, dt)
			Vitals.step(f.vitals, dt)
		end
	end
	debug.profileend()
	if #crashed > 0 then
		commit(crashed)
	end

	-- 3. Paths of all swings, cut short where they meet a weapon or a wall.
	debug.profilebegin("VoxelClash")
	local swings: { Swing } = {}
	for _, f in self.fighters do
		local attack = f.character.attack
		if attack and f.character.active then
			local segments, done = attack:advance(dt)
			attack.past = spared(self, f)
			owners[attack.id], attacks[attack.id] = f, attack
			if #segments > 0 and not attack.live then
				goLive(self, f, attack, segments[1].alpha0, dt)
			end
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
		local what = s.attack.ultimate
		if s.attack.grab then
			local on, alpha, point = Grabs.reach(s.fighter, self.fighters :: any, s.attack, segments, self.clock, function(other, at, velocity)
				tell(self, s.fighter, s.attack, other :: any, Impacts.missed({ structure = other.character.structure, point = at, velocity = velocity }))
			end)
			if on then
				-- the hand is closed before anything that would have stopped it further on
				stops[s.fighter.id], stop = nil, nil
				s.attack:stop(alpha, segments)
				local victim = on :: any
				tell(self, s.fighter, s.attack, victim, { kind = "Grab", point = point, direction = s.fighter.character.now.frame.LookVector, power = 1 })
				blame(self, victim, s.fighter)
				Grabs.seize(s.fighter, on, self.clock)
				if listener.held then
					listener.held(victim, s.fighter)
				end
			end
		elseif s.attack.throws then
			-- whoever is in the hand is let go of below
		elseif s.attack.giant then
			overrun(self, s.fighter, s.attack, segments)
		elseif not what or what.kind == "Dash" then -- the blade that sends a wave or grows harms nobody itself
			for _, e in world:sweep(s.attack, segments) or {} do
				tell(self, s.fighter, s.attack, bodies[e.structure], Impacts.missed(e))
			end
			if stop and stop.other and (stop.reason == "Blocked" or stop.reason == "Parried") then
				shelter(self, s.attack, byId[stop.other])
			end
		end
		if s.attack.rush then
			world:hold(s.attack) -- it runs on, and whoever it has struck falls at once
		end
		local spent, holds = world:spent(s.attack)
		noteTouches(self, s.attack)
		s.holds = holds
		if spent and spent < (s.attack.stoppedAt or math.huge) then
			s.attack.stoppedAt = spent -- in the body it struck, or on armour or in flesh that holds it: before anything else could stop it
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
	for _, w in self.waves do
		owners[w.wave.attack.id], attacks[w.wave.attack.id] = w.by, w.wave.attack -- some have only just left their blade
	end
	flyWaves(self, dt, bodies, finished, passing)
	runDangers(self, dt, bodies, finished, passing)
	local broken = breakBlows(self, owners, bodies)
	for _, s in swings do
		touched(self, s.fighter, s.attack, bodies, s.holds) -- without what does not count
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
			local kind = if e.kind == "Blocked" and against and Weapons.get(against.weapon).strapped then "Shield" else e.kind
			table.insert(met, { a = a, b = b, attack = attack, touch = { kind = kind, point = point, direction = direction, power = power } })
		end
	end
	debug.profileend()
	if #finished + #passing > 0 then
		commit(finished, passing)
	end
	for _, b in broken do
		if b.victim.character.attack == b.blow then
			breakBlow(self, b.victim, b.by)
		end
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
				blame(self, f, byId[stop.other])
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
		end
		for _, f in self.fighters do
			local on = f.grip and f.grip.on
			Grabs.step(f, self.clock)
			if on and not f.grip then
				blame(self, on :: any, f)
				if listener.held then
					listener.held(on :: any, nil)
				end
			end
		end
		for _, f in self.fighters do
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
				local fell = f.fell or {} :: { by: Fighter?, what: string? }
				listener.died(f, f.status.cause or "Unknown", self:culprit(f) or fell.by, fell.what)
			end
		end
	end
	world:endStep()
	return reports
end

return Arena
