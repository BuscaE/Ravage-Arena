--!strict
-- What a blow feels like: the trail of a weapon, its sound, the instant it hangs in what it struck, the jolt of the
-- camera. What the blows did is told by the server (ClientWorld's impact); only the contact of your own weapon is shown
-- before that, from what is on screen. Decides nothing and tells nobody.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local Contact = require(ReplicatedStorage.VoxelNet.Contact)
local Feedback = require(ReplicatedStorage.VoxelNet.Feedback)
local Giant = require(ReplicatedStorage.VoxelNet.Giant)
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Styles = require(ReplicatedStorage.VoxelNet.Styles)
local Falling = require(ReplicatedStorage.VoxelCore.Falling)
local Pose = require(ReplicatedStorage.VoxelCore.Pose)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
local CombatEffects = require(script.Parent.CombatEffects)
local CombatGlow = require(script.Parent.CombatGlow)
local CombatSound = require(script.Parent.CombatSound)

local LIVE_LEAD, LIVE_TAIL = 0.03, 0.05 -- seconds the trail shows around the active window
local STIFF, DAMP = 420, 30 -- of the camera's return
local JOLT, STRUCK = 1, 1.7 -- radians per second a full push gives the camera of the striker, of the one who is struck
local EARSHOT = 90 -- studs; farther blows are neither heard nor drawn
local SHAKE, SHAKE_FADE, SHAKE_REACH = 16, 2.4, 45 -- radians/s^2 of a full quake, lost per second, studs it is felt over
local BACK, ABOVE, WIDEN = 13, 6, 5 -- studs the camera goes back and up while the own weapon is a giant's, and per second how fast
local GUESSED = 0.6 -- power of a contact the server has not measured yet
local WAIT = 0.12 -- seconds a weapon hangs at what will most likely stop it, unless the server's word is here before
local TOUCH, SETTLE = 0.5, 0.15 -- studs over the ground at which a weapon is on it; seconds after its active window in which it may still come there
local CRACKED, WIDER = 1.2, 3.5 -- studs that the ground cracks there; and up to how many times that under the head of a giant weapon
local SPLIT = 0.5 -- how far they go where a giant's comes down, as a share of the ring
local HEAVY = 0.5 -- heft from which on a blade does not just cut but falls in

type Track = { -- what has already been shown of a fighter's current action
	start: number, swung: boolean, touched: { [number]: boolean }, tip: Vector3?, heavy: number,
	model: Model?, trail: { Trail }, ground: Styles.Wave?, landed: boolean, airborne: boolean, beats: { [string]: number }, crashed: boolean, weapon: string?,
	edge: number?, away: number, gone: boolean, -- it falls: from what height, how many sounds of that have been heard, and whether it was the end
}
type Fields = {
	world: ClientWorld.ClientWorld, effects: CombatEffects.CombatEffects, sound: CombatSound.CombatSound,
	tracks: { [number]: Track }, seen: Feedback.Seen, glow: CombatGlow.CombatGlow,
	tilt: Vector3, rate: Vector3, shaking: number, time: number, wide: number, -- of the camera
}

local CombatFeel = {}
CombatFeel.__index = CombatFeel
export type CombatFeel = typeof(setmetatable({} :: Fields, CombatFeel))

function CombatFeel.new(world: ClientWorld.ClientWorld, effects: CombatEffects.CombatEffects, sound: CombatSound.CombatSound): CombatFeel
	return setmetatable({
		world = world, effects = effects, sound = sound, tracks = {}, seen = Feedback.seen(), glow = CombatGlow.new(),
		tilt = Vector3.zero, rate = Vector3.zero, shaking = 0, time = 0, wide = 0,
	} :: Fields, CombatFeel)
end

-- style: the stripes of an Epic look share the width of the usual one. All the rest is the same for every look: the trail shows
-- where the weapon cuts.
local FADING = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
local LAID = 0.2 -- how much light there is in a trail that is laid on what is behind it
local function trailFor(model: Model, weapon: Weapons.Weapon, style: Styles.Style?): { Trail }
	local near, far = Weapons.reach(weapon, 0)
	local heft = weapon.heft or 0.5
	-- a blade draws its whole outer half, a hammer its head
	local drawn = (far - near) * (if heft > 0.8 then 0.35 else 0.6)
	local handle = model.PrimaryPart :: BasePart
	local colors = style and style.trail or { Styles.PLAIN.trail }
	local lines = style and style.lines
	local function edge(share: number): Attachment
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(0, 0, -(far - drawn * (1 - share)))
		a.Parent = handle
		return a
	end
	local trails, inner, share = {}, edge(0), 0
	for i, color in colors do
		local line = lines and lines[i]
		share = if i == #colors then 1 else share + (if line then line.width else 1 / #colors)
		local outer = edge(share)
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = inner, outer
		trail.Lifetime = 0.09 + 0.08 * heft
		trail.MinLength = 0.05
		trail.LightEmission, trail.LightInfluence = if line then LAID else 0.5, 0.2
		trail.Color = color
		trail.Transparency = if line then line.clear else FADING
		trail.Enabled = false
		trail.Parent = handle
		trails[i], inner = trail, outer
	end
	return trails
end

-- A push on the camera along a direction in the world: the head goes with it.
local function jolt(self: CombatFeel, direction: Vector3, strength: number)
	local camera = workspace.CurrentCamera
	if camera and direction.Magnitude > 1e-3 then
		local d = camera.CFrame:VectorToObjectSpace(direction.Unit)
		self.rate += Vector3.new(d.Z - d.Y * 0.5, -d.X * 0.25, -d.X) * strength
	end
end

local function fleshOf(f: any): Color3?
	local look = f and f.grid.look
	return look and look.palette[look.flesh].color
end

-- What lies about gives way: a blade that goes through it is heard and seen, but neither hangs nor jolts anybody, or a blow
-- that missed the man and met his arm on the ground would feel like a hit.
local BODIES = { Flesh = true, Heavy = true, Crush = true, Armor = true, ArmorBreak = true, Shield = true, Sever = true, Stuck = true }
local LOOSE = 0.5 -- of the volume

-- The style of the weapon that struck; where two weapons met and that has none, of the other one.
local function styleOf(world: ClientWorld.ClientWorld, kind: string, blow: { by: number?, on: number?, weapon: string? }): Styles.Style?
	local by, on = blow.by and world.fighters[blow.by], blow.on and world.fighters[blow.on]
	local style = if by then Styles.of(by.look, by.state.weapon, blow.weapon) else nil
	return style or (if on and kind == "Clash" then Styles.of(on.look, on.state.weapon, on.state.weapon) else nil)
end

-- One blow, by its recipe. after: what of it your screen has shown already, see Feedback.scaled. waits: it is a guess, and
-- the weapon will most likely come no further.
local function show(self: CombatFeel, kind: string, blow: { point: Vector3, direction: Vector3, power: number, by: number?, on: number?, weapon: string? }, after: string?, waits: boolean?)
	local camera = workspace.CurrentCamera
	local away = if camera then (camera.CFrame.Position - blow.point).Magnitude else 0
	if away > EARSHOT then
		return
	end
	local world, effects, point, direction = self.world, self.effects, blow.point, blow.direction
	local weapon = blow.weapon and Weapons.all[blow.weapon]
	local heft = if weapon then weapon.heft or 0.5 else 0.5
	local r = if blow.weapon and not weapon and not blow.by then Feedback.harmed(kind, blow.power, blow.weapon) else Feedback.scaled(kind, blow.power, heft, after)
	local loose = blow.by ~= nil and blow.on == nil and BODIES[kind]
	for _, voice in r.sounds do
		self.sound:play(voice.name, point, voice.volume * (if loose then LOOSE else 1), voice.speed)
	end
	local style = styleOf(world, kind, blow)
	effects:burst("sparks", point, if r.back then -direction else direction, r.sparks, style and style.sparks)
	if style and style.rays and Styles.RAYS[kind] and not loose and not (after and Styles.RAYS[after]) then
		effects:rays(point, away, style.rays)
	end
	effects:burst("chips", point, direction, r.chips, if kind == "ArmorBreak" then CombatEffects.IRON else fleshOf(blow.on and world.fighters[blow.on]) or CombatEffects.IRON)
	effects:burst("dust", point, Vector3.yAxis, r.dust)
	effects:ring(point, r.ring, r.flat)
	-- a parry looks the same with every weapon: both have to know it at once
	effects:flash(point, r.flash, if style and kind ~= "Parried" then style.flash else nil)
	if style and style.ground and r.flat then
		effects:crack(point, away, r.ring * SPLIT, style.ground, world.options.parent)
	end
	local yours = world.yourId
	if loose then
		return
	end
	-- What was shown before the server spoke hangs already, and does so as long as the truth asks for. If it has gone on since,
	-- only a limb that comes off catches the blade again.
	local by, hang = blow.by, Feedback.hang(kind, heft)
	if by and hang > 0 and not (after and world:settle(by, hang)) and (not after or kind == "Sever") then
		world:hold(by, if waits then math.max(hang, WAIT) else r.hold)
	end
	if r.both and blow.on then
		world:hold(blow.on, hang)
	end
	if blow.on then
		world:sway(blow.on, direction, r.sway)
		if r.both and blow.by then
			world:sway(blow.by, -direction, r.sway)
		end
	end
	if blow.by == yours then
		jolt(self, if r.back then -direction else direction, r.push * JOLT)
	elseif blow.on == yours then
		jolt(self, direction, r.push * STRUCK)
	end
	self.shaking = math.min(1, self.shaking + r.shake * math.max(0, 1 - away / SHAKE_REACH))
end

-- An abyss has somebody. It takes them apart as any danger does, only that nobody shall see or hear that.
local function gone(self: CombatFeel, id: number, point: Vector3)
	local t = self.tracks[id]
	if not t or t.gone then
		return
	end
	t.gone = true
	local there = Vector3.new(point.X, math.max(point.Y, (t.edge or point.Y) - Feedback.ECHO), point.Z)
	for _, voice in Feedback.GONE do
		self.sound:play(voice.name, there, voice.volume, voice.speed)
	end
end

-- The server's word on what a blow did, at the moment it is due on this screen.
local STOPS = { Armor = true, Shield = true, Blocked = true, Clash = true, Crush = true }
function CombatFeel.blow(self: CombatFeel, e: Protocol.Impact)
	if e.weapon == "Abyss" then
		if e.on then
			gone(self, e.on, e.point)
		end
		return
	end
	local news, shown = "New", nil :: string?
	if e.by == self.world.yourId then
		news, shown = self.seen:fact(e.swing, e.on, e.kind)
	end
	if news ~= "Known" then
		show(self, e.kind, e :: any, if news == "Rest" then shown else nil)
	elseif STOPS[e.kind] then -- as guessed: it need not wait any longer
		local weapon = Weapons.all[e.weapon or ""]
		self.world:settle(self.world.yourId, Feedback.hang(e.kind, if weapon then weapon.heft or 0.5 else 0.5))
	end
end

-- What your own weapon has probably met, going by what is on screen.
local MET: { [Contact.What]: string } = { Armor = "Armor", Shield = "Shield", Guard = "Blocked", Blade = "Clash" }
local function guess(what: Contact.What, move: any, heft: number): string
	return MET[what] or (if move.profile.kind == "Blunt" then "Crush" elseif heft >= HEAVY then "Heavy" else "Flesh")
end

local TWO = { RightLeg = 0, LeftLeg = 0.5 } -- where in the cycle feet come down whose animator does not tell

-- The ground under a limb, as the body is drawn.
local function below(f: any, name: string): Vector3
	local ground, limb = f.state.frame.Position, f.kit.limbs and f.kit.limbs[name]
	local pose = limb and f.poses[limb.tail or limb.lower]
	if not pose then
		return ground
	end
	local at = (f.corner * pose * CFrame.new(limb.tip * (f.kit.unit or 0))).Position
	return Vector3.new(at.X, ground.Y, at.Z)
end

-- How much of a shock there reaches the camera.
local function felt(there: Vector3): number
	local camera = workspace.CurrentCamera
	return if camera then math.max(0, 1 - (camera.CFrame.Position - there).Magnitude / SHAKE_REACH) else 0
end

local function steps(self: CombatFeel, f: any, t: Track)
	local s = f.state
	local heavy = t.heavy
	local ground = s.frame.Position
	local airborne = s.air > 0.05
	if s.action and s.action.move == "Falling" then
		local feet = Falling.feet(s)
		local edge = t.edge or feet.Y
		t.edge = edge
		local next = Feedback.AWAY[t.away + 1]
		if next and edge - feet.Y >= next.under then
			t.away += 1
			self.sound:play(next.voice.name, feet, next.voice.volume, next.voice.speed)
		end
	elseif not t.gone then
		t.edge, t.away = nil, 0
	end
	if t.airborne and not airborne and not t.gone then
		self.sound:play("step", ground, 0.5 + 0.4 * heavy, 0.95 - 0.3 * heavy)
		self.effects:burst("dust", ground, Vector3.yAxis, 8)
	end
	t.airborne = airborne
	local kit: Pose.Kit = f.kit
	local beats: { [string]: number } = if kit.beats then kit.beats(s) else TWO
	for limb, at in beats do
		local landed
		landed, t.beats[limb] = Feedback.landed(t.beats[limb], (s.phase / (2 * math.pi) - at) % 1)
		if landed and s.walk > 0.35 and not airborne then
			local step, there = Feedback.step(heavy, s.walk), below(f, limb)
			self.sound:play("step", there, step.volume, step.speed)
			self.effects:burst("dust", there, Vector3.yAxis, step.dust)
			-- one after the other they do not add up to a quake
			self.shaking = math.max(self.shaking, step.shake * felt(there))
		end
	end
	local a = s.action
	local crash = if a and kit.crash then kit.crash(a) else nil
	if a and crash and s.actionT >= crash and not t.crashed then
		t.crashed = true
		if s.actionT < crash + 0.3 then
			local r, there = Feedback.crash(heavy), if a.kind == "Attack" then below(f, a.limb) else ground
			for _, voice in r.sounds do
				self.sound:play(voice.name, there, voice.volume, voice.speed)
			end
			self.effects:burst("dust", there, Vector3.yAxis, r.dust)
			self.effects:ring(there, r.ring, r.flat)
			self.shaking = math.max(self.shaking, r.shake * felt(there))
		end
	end
end

-- Whether a blow falls from above: one that goes across only skims the ground.
local function falls(move: Weapons.Move): boolean
	local arc = move.arc
	return not move.ultimate and math.sin(arc.roll) * (arc.from - arc.to) > 1.5
end

-- Of a look that the ground answers to: once a blow, where the weapon comes down on it.
local function land(self: CombatFeel, f: any, t: Track, weapon: Weapons.Weapon)
	local box = Giant.boxes(weapon.boxes, f.scale, f.shaft)[1]
	local head, size = f.weapon.PrimaryPart.CFrame * box.offset, box.size
	local camera, ground = workspace.CurrentCamera, f.state.frame.Position.Y
	local low = head.Y - (math.abs(head.RightVector.Y) * size.X + math.abs(head.UpVector.Y) * size.Y + math.abs(head.LookVector.Y) * size.Z) / 2
	if low - ground < TOUCH and f.state.air <= 0.05 and t.ground then
		t.landed = true
		local there = Vector3.new(head.X, ground, head.Z)
		self.effects:crack(there, if camera then (camera.CFrame.Position - there).Magnitude else 0, CRACKED * math.min(f.scale, WIDER), t.ground, self.world.options.parent)
	end
end

local function follow(self: CombatFeel, id: number, f: any)
	local s = f.state
	local a = s.action
	local own = id == self.world.yourId
	local t = self.tracks[id]
	if not t then
		t = {
			start = -1, swung = false, touched = {}, tip = nil, airborne = false, beats = {}, crashed = false, weapon = s.weapon, trail = {},
			ground = nil, landed = false,
			edge = nil, away = 0, gone = false,
			heavy = Feedback.weight(f.grid.count * f.grid.voxelSize ^ 3),
		} :: Track
		self.tracks[id] = t
	end
	if f.weapon ~= t.model then
		local weapon = f.weapon and Weapons.all[s.weapon]
		t.model = f.weapon
		local style = Styles.of(f.look, s.weapon, s.weapon)
		t.trail = if weapon then trailFor(f.weapon, weapon, style) else {}
		t.ground = style and style.ground
	end
	local place = s.frame.Position + Vector3.yAxis * 3
	if s.weapon ~= t.weapon then
		t.weapon = s.weapon
		if s.weapon then
			self.sound:play("draw", place, 0.5, 1.2 - 0.4 * (Weapons.get(s.weapon).heft or 0.5))
		end
	end
	if f.startTime ~= t.start then
		t.start, t.swung, t.touched, t.tip, t.crashed, t.landed = f.startTime, false, {}, nil, false, false
	end
	steps(self, f, t)

	local weapon = if a and a.kind == "Attack" then Weapons.all[a.weapon] else nil
	local move = weapon and weapon.moves[a.move]
	local live = false
	if a and weapon and move then
		local heft = weapon.heft or 0.5
		local since = s.actionT - a.startup
		live = since > -LIVE_LEAD and since < move.active + LIVE_TAIL and not a.stopAt
		if live and not t.swung then
			t.swung = true
			self.sound:play("swing", place, 0.35 + 0.45 * heft, 1.45 - 0.75 * heft)
		end
		local handle = f.weapon and f.weapon.PrimaryPart
		if t.ground and handle and not t.landed and a.weapon == s.weapon and since > 0 and since < move.active + SETTLE and not a.stopAt and falls(move) then
			land(self, f, t, weapon)
		end
		if own and handle then
			self.seen:swing(f.startTime, a.id)
			local tip = (handle.CFrame * weapon.boxes[1].offset).Position
			local path = if t.tip then tip - t.tip else s.frame.LookVector
			t.tip = tip
			if live and since >= 0 then
				local met = self.world:contact(f, t.touched)
				if met then
					t.touched[met.with.id] = true
					local kind = guess(met.what, move, heft)
					if self.seen:guess(met.with.id, kind) then
						show(self, kind, { point = met.point, direction = path, power = GUESSED, by = id, on = met.with.id, weapon = a.weapon }, nil, met.stops)
					end
				end
			end
		end
	end
	-- A weapon that grows is only held up: what strikes is the ground. The trail would show it falling once that is over, and go
	-- out halfway.
	local rises = move ~= nil and move.ultimate ~= nil and move.ultimate.kind == "Grow"
	for _, trail in t.trail do
		trail.Enabled = live and not rises
	end
end

-- Call once per frame, after ClientWorld:render.
function CombatFeel.frame(self: CombatFeel, dt: number)
	for id, f in self.world.fighters do
		if f.view then
			follow(self, id, f)
		end
	end
	for id in self.tracks do
		if not self.world.fighters[id] then
			self.tracks[id] = nil
		end
	end
	self.effects:frame(dt)
	self.glow:frame(self.world, self.effects, dt)
	local own = self.world.fighters[self.world.yourId]
	local grown = if own and own.view then own.state.grown or 0 else 0
	self.wide += (grown - self.wide) * (1 - math.exp(-WIDEN * dt))
	-- a damped spring, in steps it is stable in
	local left = math.min(dt, 0.1)
	while left > 0 do
		local h = math.min(left, 1 / 120)
		self.time += h
		self.shaking = math.max(0, self.shaking - SHAKE_FADE * h)
		local quake = Vector3.new(math.noise(self.time * 22, 0.5), math.noise(self.time * 22, 7.5) * 0.4, math.noise(self.time * 22, 13.5))
			* (2 * SHAKE * self.shaking ^ 2)
		self.rate += (quake - STIFF * self.tilt - DAMP * self.rate) * h
		self.tilt += self.rate * h
		left -= h
	end
end

-- What is done to the camera now, in its own space: its tilt, and how far it stands back from a giant weapon. room: how much
-- of a way (in the world) is free.
function CombatFeel.view(self: CombatFeel, camera: CFrame, room: (from: Vector3, way: Vector3) -> number): CFrame
	local tilt = self.tilt * (if GuiService.ReducedMotionEnabled then 0.25 else 1)
	local turned = CFrame.Angles(tilt.X, tilt.Y, tilt.Z)
	if self.wide < 0.005 then
		return turned
	end
	local way = (camera.LookVector * -BACK + Vector3.yAxis * ABOVE) * self.wide
	local free: Vector3 = camera:VectorToObjectSpace(way * math.clamp(room(camera.Position, way), 0, 1))
	return CFrame.new(free) * turned
end

return CombatFeel
