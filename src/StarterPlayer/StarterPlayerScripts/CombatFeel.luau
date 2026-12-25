--!strict
-- What a blow feels like: the trail of a weapon, its sound, the instant it hangs in what it struck, the jolt of the
-- camera. Read every frame from what ClientWorld shows; decides nothing and tells nobody.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
local CombatEffects = require(script.Parent.CombatEffects)
local CombatSound = require(script.Parent.CombatSound)

local LIVE_LEAD, LIVE_TAIL = 0.03, 0.05 -- seconds the trail shows around the active window
local HOLD, HOLD_HEFT = 0.045, 0.075 -- seconds a light weapon hangs in a body, and more for a heavy one
local STIFF, DAMP = 420, 30 -- of the camera's return
local NEAR = 6 -- studs between two weapons that can have met

type Track = { -- what has already been shown of a fighter's current action
	start: number, stopped: boolean, swung: boolean, touched: boolean,
	model: Model?, trail: Trail?, airborne: boolean, foot: number, weapon: string?,
}
type Fields = {
	world: ClientWorld.ClientWorld, effects: CombatEffects.CombatEffects, sound: CombatSound.CombatSound,
	tracks: { [number]: Track }, tilt: Vector3, rate: Vector3,
}

local CombatFeel = {}
CombatFeel.__index = CombatFeel
export type CombatFeel = typeof(setmetatable({} :: Fields, CombatFeel))

function CombatFeel.new(world: ClientWorld.ClientWorld, effects: CombatEffects.CombatEffects, sound: CombatSound.CombatSound): CombatFeel
	return setmetatable({
		world = world, effects = effects, sound = sound, tracks = {}, tilt = Vector3.zero, rate = Vector3.zero,
	} :: Fields, CombatFeel)
end

local function trailFor(model: Model, weapon: Weapons.Weapon): Trail
	local near, far = Weapons.reach(weapon, 0)
	local heft = weapon.heft or 0.5
	-- a blade draws its whole outer half, a hammer its head
	local drawn = (far - near) * (if heft > 0.8 then 0.35 else 0.6)
	local handle = model.PrimaryPart :: BasePart
	local ends = {}
	for i, z in { far - drawn, far } do
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(0, 0, -z)
		a.Parent = handle
		ends[i] = a
	end
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = ends[1], ends[2]
	trail.Lifetime = 0.09 + 0.08 * heft
	trail.MinLength = 0.05
	trail.LightEmission, trail.LightInfluence = 0.5, 0.2
	trail.Color = ColorSequence.new(Color3.fromRGB(235, 243, 255), Color3.fromRGB(150, 170, 200))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	trail.Enabled = false
	trail.Parent = handle
	return trail
end

-- A push on the camera: radians per second about its right, up and back axes.
function CombatFeel.kick(self: CombatFeel, rate: Vector3)
	self.rate += rate
end

local function met(self: CombatFeel, own: any, point: Vector3): boolean
	for _, other in self.world.fighters do
		local a = other.state.action
		local handle = other.weapon and other.weapon.PrimaryPart
		if other ~= own and handle and a and (a.kind == "Guard" or a.kind == "Attack") and (handle.Position - point).Magnitude < NEAR then
			return true
		end
	end
	return false
end

local function steps(self: CombatFeel, f: any, t: Track)
	local s = f.state
	local heavy = if f.kit.name == "Brute" then 1 else 0
	local ground = s.frame.Position
	local airborne = s.air > 0.05
	if t.airborne and not airborne then
		self.sound:play("step", ground, 0.5 + 0.4 * heavy, 0.95 - 0.3 * heavy)
		self.effects:thud(ground)
	end
	t.airborne = airborne
	-- a foot comes down twice in every cycle of the gait
	local foot = math.floor(s.phase / math.pi + 0.5)
	if foot ~= t.foot and s.walk > 0.35 and not airborne then
		self.sound:play("step", ground, (0.12 + 0.3 * heavy) * s.walk, 1.35 - 0.6 * heavy)
	end
	t.foot = foot
end

local function follow(self: CombatFeel, id: number, f: any)
	local s = f.state
	local a = s.action
	local own = id == self.world.yourId
	local t = self.tracks[id]
	if not t then
		t = { start = -1, stopped = false, swung = false, touched = false, airborne = false, foot = 0, weapon = s.weapon } :: Track
		self.tracks[id] = t
	end
	if f.weapon ~= t.model then
		local weapon = f.weapon and Weapons.all[s.weapon]
		t.model = f.weapon
		t.trail = if weapon then trailFor(f.weapon, weapon) else nil
	end
	local place = s.frame.Position + Vector3.yAxis * 3
	if s.weapon ~= t.weapon then
		t.weapon = s.weapon
		if s.weapon then
			self.sound:play("draw", place, 0.5, 1.2 - 0.4 * (Weapons.get(s.weapon).heft or 0.5))
		end
	end
	if f.startTime ~= t.start then
		t.start, t.stopped, t.swung, t.touched = f.startTime, false, false, false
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
		if live and since >= 0 and not t.touched then
			local point, struck = self.world:contact(f)
			if point and struck then
				t.touched = true
				self.world:hold(id, HOLD + HOLD_HEFT * heft)
				local blunt = move.profile.kind == "Blunt"
				self.sound:play(if blunt then "crush" else "cut", point, 0.7 + 0.3 * heft, 1.1 - 0.35 * heft)
				local away = s.frame.LookVector
				self.effects:at(point, away).sparks:Emit(math.round(4 + 6 * heft))
				if blunt then
					self.effects:thud(point)
				end
				local side = if a.move == "Backslash" or a.move == "Rise" then -1 else 1
				if own then
					self:kick(Vector3.new(-0.35 - 0.8 * heft, 0, side * (0.5 + 0.6 * heft)))
				elseif struck == self.world.fighters[self.world.yourId] then
					self:kick(Vector3.new(0.9 + 1.4 * heft, 0, -side * (0.9 + 1.2 * heft)))
				end
			end
		end
		if a.stopAt and not t.stopped then
			t.stopped = true
			local handle = f.weapon and f.weapon.PrimaryPart
			if handle and not t.touched then
				local point = (handle.CFrame * weapon.boxes[1].offset).Position
				local clashed = met(self, f, point)
				self.effects:clash(point, if clashed then 0.4 + 0.6 * heft else 0.3)
				self.sound:play(if clashed then "clash" else "snap", point, 0.8, 1.15 - 0.4 * heft)
				if own then
					self:kick(Vector3.new(0.9, 0, 0.6))
				end
			end
		end
	end
	if t.trail then
		t.trail.Enabled = live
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
	-- a damped spring, in steps it is stable in
	local left = math.min(dt, 0.1)
	while left > 0 do
		local h = math.min(left, 1 / 120)
		self.rate += (-STIFF * self.tilt - DAMP * self.rate) * h
		self.tilt += self.rate * h
		left -= h
	end
end

-- The camera's tilt now.
function CombatFeel.view(self: CombatFeel): CFrame
	return CFrame.Angles(self.tilt.X, self.tilt.Y, self.tilt.Z)
end

return CombatFeel
