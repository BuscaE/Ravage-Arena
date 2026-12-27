--!strict
-- Sparks, chips, dust, shock waves and flashes, from small pools. Particles, and light in the cracks of the ground: what really
-- comes off a body are the rigid pieces the server cut loose, and nothing here may look like one of them.

local Styles = require(game:GetService("ReplicatedStorage").VoxelNet.Styles)

export type Name = "chips" | "sparks" | "dust" | "ring" | "flash" | "rays"
type Point = { at: Attachment, emitter: ParticleEmitter }
type Pool = { points: { Point }, next: number }
type Crack = { parts: { Part }, age: number }
type Fields = {
	cracks: { Crack }, nextCrack: number,
	pools: { [string]: Pool }, light: PointLight, lightAt: Attachment,
	pace: number, -- seconds a frame takes, on average
	thrown: ((emitter: ParticleEmitter, count: number) -> ())?, -- who throws them instead: for a photograph (Still)
}

local CombatEffects = {}
CombatEffects.__index = CombatEffects
export type CombatEffects = typeof(setmetatable({} :: Fields, CombatEffects))

local IRON = Color3.fromRGB(168, 172, 182)
CombatEffects.IRON = IRON
local LIGHT_FADE = 14 -- per second
local SHONE = 14 -- studs that the light of a flash reaches; in a colour of an Epic look half as far
local FLASH, LIGHT, DIM = Color3.fromRGB(255, 250, 235), Color3.fromRGB(255, 236, 200), 0.35 -- DIM: how clear a flash with a colour is
local PARTICLES = "rbxasset://textures/particles/"
-- How sparks shine: the usual ones as light that is added to what is behind them, and so much of it that they are white whatever
-- their colour is. Those of an Epic look have a colour that one shall see, so it is laid on. Neither says how large they are.
type Shine = { read emission: number, read brightness: number }
local SHINE: { read usual: Shine, read own: Shine } = table.freeze({ usual = table.freeze({ emission = 1, brightness = 6 }), own = table.freeze({ emission = 0.2, brightness = 1.2 }) })
CombatEffects.SHINE = SHINE
-- Rays of an Epic look are something extra, so they go first: only near, and only where there is time for them.
local RAYS, NEAR, PACE, QUALITY = 8, 60, 1 / 35, 3 -- how many; studs; seconds a frame; graphics level up to which there are none
-- Cracks of an Epic look: arms of two pieces each, how many at a time, and how long they are seen, which is as long as the flat
-- ring: what stays on the ground is taken for a trap.
local ARMS, CRACKS, CRACKED = 6, 3, 0.38
CombatEffects.CRACKED = CRACKED
local BENDS = { 0.5, -0.38, 0.3, -0.55, 0.42, -0.3 } -- radians by which the outer piece of an arm turns off
local AWAY = CFrame.new(0, -5000, 0)

local function fade(size: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(0.6, size * 0.7), NumberSequenceKeypoint.new(1, 0) })
end

-- How many blows of each sort can be shown at the same time, and how each is made.
local POOLS: { [string]: { count: number, make: (ParticleEmitter) -> () } } = {
	chips = { count = 6, make = function(e)
		e.Texture = PARTICLES .. "sparkles_main.dds"
		e.Size, e.Lifetime = fade(0.22), NumberRange.new(0.18, 0.42)
		e.Speed, e.SpreadAngle = NumberRange.new(8, 24), Vector2.new(28, 28)
		e.Acceleration, e.Drag = Vector3.new(0, -45, 0), 3
		e.LightEmission, e.Brightness = 0.7, 3
	end },
	sparks = { count = 6, make = function(e)
		e.Texture = PARTICLES .. "sparkles_main.dds"
		e.Color = Styles.PLAIN.sparks
		e.Size, e.Lifetime = fade(0.3), NumberRange.new(0.12, 0.35)
		e.Speed, e.SpreadAngle = NumberRange.new(18, 42), Vector2.new(60, 60)
		e.Acceleration, e.Drag = Vector3.new(0, -60, 0), 4
		e.LightEmission, e.Brightness = SHINE.usual.emission, SHINE.usual.brightness
	end },
	dust = { count = 6, make = function(e)
		e.Texture = PARTICLES .. "smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(150, 140, 128))
		e.Size = NumberSequence.new(0.5, 1.6)
		e.Transparency = NumberSequence.new(0.55, 1)
		e.Lifetime = NumberRange.new(0.3, 0.6)
		e.Speed, e.SpreadAngle, e.Drag = NumberRange.new(2, 6), Vector2.new(80, 80), 3
	end },
	ring = { count = 3, make = function(e)
		e.Texture = PARTICLES .. "explosion01_shockwave_main.dds"
		e.Transparency = NumberSequence.new(0.35, 1)
		e.Speed, e.SpreadAngle = NumberRange.new(0.05), Vector2.zero
	end },
	-- Short lines out of the point where it happened, gone before the next blow, and no farther out than a hand is long.
	rays = { count = 2, make = function(e)
		e.Texture = PARTICLES .. "sparkles_main.dds"
		e.Orientation, e.Squash = Enum.ParticleOrientation.VelocityParallel, NumberSequence.new(-1.5)
		e.Size, e.Lifetime = fade(0.28), NumberRange.new(0.1, 0.14)
		e.Speed, e.SpreadAngle = NumberRange.new(6, 8), Vector2.new(180, 180)
		e.LightEmission, e.Brightness = SHINE.own.emission, SHINE.own.brightness
	end },
	flash = { count = 2, make = function(e)
		e.Texture = PARTICLES .. "explosion01_core_main.dds"
		e.Lifetime, e.Speed = NumberRange.new(0.08), NumberRange.new(0)
		e.ZOffset = 1
	end },
}

function CombatEffects.new(parent: Instance): CombatEffects
	local anchor = Instance.new("Part")
	anchor.Name = "Effects"
	anchor.Anchored, anchor.Transparency, anchor.Size = true, 1, Vector3.one * 0.1
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.CFrame = CFrame.identity
	anchor.Parent = parent
	local pools: { [string]: Pool } = {}
	for name, def in POOLS do
		local points: { Point } = {}
		for i = 1, def.count do
			local at = Instance.new("Attachment")
			at.Name = name
			local e = Instance.new("ParticleEmitter")
			e.Enabled, e.Rate = false, 0
			e.EmissionDirection = Enum.NormalId.Front
			def.make(e)
			e.Parent, at.Parent = at, anchor
			points[i] = { at = at, emitter = e }
		end
		pools[name] = { points = points, next = 1 }
	end
	local lightAt = Instance.new("Attachment")
	lightAt.Name = "Light"
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows, light.Enabled = LIGHT, SHONE, 0, false, false
	light.Parent, lightAt.Parent = lightAt, anchor
	local cracks: { Crack } = {}
	for i = 1, CRACKS do
		local parts = {}
		for n = 1, ARMS * 2 do
			local p = Instance.new("Part")
			p.Name = "Crack"
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material, p.Transparency, p.CFrame = Enum.Material.Neon, 1, AWAY
			p.Parent = parent
			parts[n] = p
		end
		cracks[i] = { parts = parts, age = math.huge }
	end
	return setmetatable({ cracks = cracks, nextCrack = 1, pools = pools, light = light, lightAt = lightAt, pace = 1 / 60, thrown = nil } :: Fields, CombatEffects)
end

local function take(self: CombatEffects, name: Name, position: Vector3, direction: Vector3): ParticleEmitter
	local pool = self.pools[name]
	local point = pool.points[pool.next]
	pool.next = pool.next % #pool.points + 1
	point.at.CFrame = if direction.Magnitude > 1e-3 then CFrame.lookAlong(position, direction) else CFrame.new(position)
	return point.emitter
end

local function throw(self: CombatEffects, e: ParticleEmitter, count: number)
	if self.thrown then
		self.thrown(e, count)
	else
		e:Emit(count)
	end
end

-- count particles flying along `direction`. color: chips have always one; sparks without one have their usual.
function CombatEffects.burst(self: CombatEffects, name: "chips" | "sparks" | "dust", position: Vector3, direction: Vector3, count: number, color: (Color3 | ColorSequence)?)
	if count < 1 then
		return
	end
	local e = take(self, name, position, direction)
	local painted = color
	if name == "sparks" then -- the blow before it may have had others
		local shine = if color then SHINE.own else SHINE.usual
		painted, e.LightEmission, e.Brightness = color or Styles.PLAIN.sparks, shine.emission, shine.brightness
	end
	if painted then
		e.Color = if typeof(painted) == "Color3" then ColorSequence.new(painted) else painted :: ColorSequence
	end
	throw(self, e, count)
end

-- Whether this computer has been told to save, as far as it says so: "Automatic" does not tell what it has come to.
local function saving(): boolean
	local ok, level = pcall(function(): number
		return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel.Value
	end)
	return ok and level > 0 and level <= QUALITY
end

-- Whether there is time for something extra, `away` studs from the camera.
function CombatEffects.spare(self: CombatEffects, away: number): boolean
	return away <= NEAR and self.pace <= PACE and not saving()
end

-- The rays of an Epic look.
function CombatEffects.rays(self: CombatEffects, position: Vector3, away: number, color: ColorSequence)
	if not self:spare(away) then
		return
	end
	local e = take(self, "rays", position, Vector3.yAxis)
	e.Color = color
	throw(self, e, RAYS)
end

-- A shock wave that grows to `radius` studs; flat: over the ground.
function CombatEffects.ring(self: CombatEffects, position: Vector3, radius: number, flat: boolean?)
	if radius <= 0 then
		return
	end
	local e = take(self, "ring", position, Vector3.yAxis)
	e.Orientation = if flat then Enum.ParticleOrientation.VelocityPerpendicular else Enum.ParticleOrientation.FacingCamera
	e.Size = NumberSequence.new(radius * 0.4, radius * 2)
	e.Lifetime = NumberRange.new(if flat then 0.38 else 0.16)
	e.LightEmission = if flat then 0.15 else 1
	e.Color = ColorSequence.new(if flat then Color3.fromRGB(200, 185, 165) else Color3.fromRGB(255, 240, 215))
	throw(self, e, 1)
end

-- Light in the cracks of the ground around `position`, as far as `radius` studs: where there is ground. bodies: they are none.
function CombatEffects.crack(self: CombatEffects, position: Vector3, away: number, radius: number, colors: Styles.Wave, bodies: Instance)
	if radius <= 0 or not self:spare(away) then
		return
	end
	local crack = self.cracks[self.nextCrack]
	self.nextCrack = self.nextCrack % CRACKS + 1
	crack.age = 0
	local params = RaycastParams.new()
	params.FilterType, params.FilterDescendantsInstances, params.RespectCanCollide = Enum.RaycastFilterType.Exclude, { bodies }, true
	local turn = (position.X * 7 + position.Z * 3) % (2 * math.pi) -- not the same star every time
	for arm = 1, ARMS do
		local yaw, from = turn + arm * 2 * math.pi / ARMS, position
		for n = 1, 2 do
			local part = crack.parts[(arm - 1) * 2 + n]
			local way = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
			local length = radius * (if n == 1 then 0.5 else 0.45)
			local middle = from + way * (length / 2)
			local hit = workspace:Raycast(middle + Vector3.yAxis, Vector3.yAxis * -1.5, params)
			if hit and math.abs(hit.Position.Y - position.Y) < 0.4 then
				part.Color = if n == 1 then colors.middle else colors.ends
				part.Size = Vector3.new(math.max(0.07, radius * (if n == 1 then 0.045 else 0.025)), 0.06, length)
				part.Transparency = 0
				part.CFrame = CFrame.lookAlong(Vector3.new(middle.X, hit.Position.Y + 0.02, middle.Z), way)
			else
				part.CFrame = AWAY
			end
			from += way * length
			yaw += BENDS[arm]
		end
	end
end

-- color: that of an Epic look; it is laid on and not brighter, as its sparks are.
function CombatEffects.flash(self: CombatEffects, position: Vector3, strength: number, color: Color3?)
	if strength <= 0 then
		return
	end
	local e = take(self, "flash", position, Vector3.yAxis)
	e.Size = NumberSequence.new(1 + 2.2 * strength, 0.4)
	e.Color, e.Transparency = ColorSequence.new(color or FLASH), NumberSequence.new(if color then DIM else 0)
	e.LightEmission, e.Brightness = if color then SHINE.own.emission else 1, if color then SHINE.own.brightness else 5
	throw(self, e, 1)
	self.lightAt.Position, self.light.Color = position, color or LIGHT
	self.light.Range = if color then SHONE / 2 else SHONE -- or the whole ground about them takes that colour
	self.light.Brightness, self.light.Enabled = 5 * strength, true
end

-- A cut or a blow on a body: along the weapon's path, in the colour of the opened flesh.
function CombatEffects.wound(self: CombatEffects, positions: { Vector3 }, velocity: Vector3, color: Color3, power: number)
	if #positions == 0 then
		return
	end
	local middle = Vector3.zero
	for _, p in positions do
		middle += p
	end
	self:burst("chips", middle / #positions, velocity, math.round(6 + 14 * power), color)
end

-- Once per frame.
function CombatEffects.frame(self: CombatEffects, dt: number)
	self.pace += (dt - self.pace) * math.min(1, dt)
	local light = self.light
	if light.Enabled then
		light.Brightness *= math.exp(-LIGHT_FADE * dt)
		light.Enabled = light.Brightness > 0.05
	end
	for _, crack in self.cracks do
		if crack.age < CRACKED then
			crack.age += dt
			local over = crack.age >= CRACKED
			for _, part in crack.parts do
				part.Transparency = if over then 1 else (crack.age / CRACKED) ^ 2
				if over then
					part.CFrame = AWAY
				end
			end
		end
	end
end

return CombatEffects
