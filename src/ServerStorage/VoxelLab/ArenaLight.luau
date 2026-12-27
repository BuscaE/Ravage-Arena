--!strict
-- Light and air of the arena, and the fire in its braziers.
--
-- One rule stands above the mood: orange belongs to wounds. Open flesh is Neon and keeps its colour in any light, so whatever
-- warms skin, brass, sand and wood hides cuts. The sun is therefore nearly white and the fires are golden, not red, and reach
-- no farther than they must. Assets/Blender/Arena/measure_wounds.py says how far every paint stays from it; run it after a change.
--
-- Every light has a name, so that another hour can be added as data. Properties of Lighting itself stand in `air`; of each
-- class in `effects` there is one in Lighting while the arena stands, and what was there before waits outside.

local GateMotion = require(game:GetService("ReplicatedStorage").VoxelNet.GateMotion)

-- lamp: what every point of a piece whose name begins with Lamp gives, straight down from there. Without shadows: those are the sun's.
export type Lamp = { color: Color3, brightness: number, range: number, angle: number }
-- shine: what every point named Shine gives to all sides. glow: the same for Glow, if not as below in ArenaLight.glow.
export type Shine = { color: Color3, brightness: number, range: number }
export type Light = { air: { [string]: any }, effects: { [string]: { [string]: any } }, lamp: Lamp?, shine: Shine?, glow: Shine? }

local ArenaLight = {}

ArenaLight.DEFAULT = "Afternoon"
ArenaLight.LIGHTS = {
	-- One sun from the side, high enough (about 45 degrees) that the walls' shadow covers no more than the edge of the
	-- ring, and cool, rather dark shade. So every voxel shows three different faces, and what glows by itself (cuts, eyes,
	-- the core of the Colossus) is brighter than anything the sun lights.
	Afternoon = {
		air = {
			ClockTime = 14.4, GeographicLatitude = 53.5,
			Brightness = 2.4, ExposureCompensation = 0, ColorShift_Top = Color3.fromRGB(14, 11, 8), ColorShift_Bottom = Color3.new(),
			Ambient = Color3.fromRGB(38, 36, 48), OutdoorAmbient = Color3.fromRGB(100, 102, 122),
			EnvironmentDiffuseScale = 0.3, EnvironmentSpecularScale = 0.4, GlobalShadows = true, ShadowSoftness = 0.15,
		},
		effects = {
			Atmosphere = { -- begins beyond every opponent: one 40 studs away is as clear as one at 10, only the far wall is paler
				StartDistance = 60, Density = 0.3, Offset = 0.1, Haze = 1.4, Glare = 0.2, Color = Color3.fromRGB(206, 184, 160), Decay = Color3.fromRGB(112, 92, 100),
			},
			BloomEffect = { Intensity = 0.55, Size = 22, Threshold = 1.5 }, -- what is Neon, not what is merely bright
			ColorCorrectionEffect = { Contrast = 0.06, Saturation = 0, Brightness = 0 },
			SunRaysEffect = { Intensity = 0.06, Spread = 0.8 },
		},
	},
	-- Under the ground there is no sun. What stands in for it comes weakly and almost straight down through the ceiling, which casts no
	-- shadow, so that everybody still has one under his feet. The light one sees by falls from the lamps: cold pools with dark
	-- between them. Six of ten burn (HallCeiling).
	Underground = {
		air = {
			ClockTime = 12.5, GeographicLatitude = 18,
			Brightness = 1.05, ExposureCompensation = 0.1, ColorShift_Top = Color3.fromRGB(4, 7, 8), ColorShift_Bottom = Color3.new(),
			Ambient = Color3.fromRGB(56, 60, 66), OutdoorAmbient = Color3.fromRGB(74, 79, 87),
			EnvironmentDiffuseScale = 0.05, EnvironmentSpecularScale = 0.2, GlobalShadows = true, ShadowSoftness = 0.25,
		},
		effects = {
			Atmosphere = { StartDistance = 50, Density = 0.34, Offset = 0, Haze = 0.6, Glare = 0, Color = Color3.fromRGB(62, 70, 74), Decay = Color3.fromRGB(24, 28, 32) },
			BloomEffect = { Intensity = 0.5, Size = 20, Threshold = 1.6 },
			ColorCorrectionEffect = { Contrast = 0.08, Saturation = 0.06, Brightness = 0 },
		},
		lamp = { color = Color3.fromRGB(216, 232, 236), brightness = 1.2, range = 44, angle = 88 }, -- with 2.6 everything white under it lost its shape
		glow = { color = Color3.fromRGB(255, 206, 150), brightness = 0.9, range = 34 }, -- the furnace stands beside a starting place: colours are to stay what they are
	},
	-- An even white light from above on pale decks, and nothing of it below them: whoever stands is seen, and so is every gap.
	Nexus = {
		air = {
			ClockTime = 12.5, GeographicLatitude = 14,
			Brightness = 1.7, ExposureCompensation = 0.1, ColorShift_Top = Color3.fromRGB(8, 8, 6), ColorShift_Bottom = Color3.new(),
			Ambient = Color3.fromRGB(70, 71, 74), OutdoorAmbient = Color3.fromRGB(92, 93, 97),
			EnvironmentDiffuseScale = 0.05, EnvironmentSpecularScale = 0.35, GlobalShadows = true, ShadowSoftness = 0.2,
		},
		effects = {
			Atmosphere = { StartDistance = 70, Density = 0.26, Offset = 0, Haze = 0.3, Glare = 0, Color = Color3.fromRGB(40, 41, 44), Decay = Color3.fromRGB(16, 16, 18) },
			BloomEffect = { Intensity = 0.45, Size = 18, Threshold = 1.7 },
			ColorCorrectionEffect = { Contrast = 0.1, Saturation = 0.05, Brightness = 0 },
		},
		lamp = { color = Color3.fromRGB(240, 240, 230), brightness = 1.6, range = 50, angle = 100 },
		shine = { color = Color3.fromRGB(206, 234, 212), brightness = 1.8, range = 34 },
	},
	-- A low sun through dust: long shadows over burnt earth, a third of the basin in the shade of the rock. The sky is warm, the light on
	-- the bodies hardly is, because of the wounds.
	Wasteland = {
		air = {
			ClockTime = 15.3, GeographicLatitude = 47.5,
			Brightness = 2.5, ExposureCompensation = 0, ColorShift_Top = Color3.fromRGB(13, 10, 7), ColorShift_Bottom = Color3.new(),
			Ambient = Color3.fromRGB(60, 55, 64), OutdoorAmbient = Color3.fromRGB(122, 116, 128),
			EnvironmentDiffuseScale = 0.25, EnvironmentSpecularScale = 0.2, GlobalShadows = true, ShadowSoftness = 0.2,
		},
		effects = {
			Atmosphere = { StartDistance = 45, Density = 0.38, Offset = 0.15, Haze = 2.3, Glare = 0.45, Color = Color3.fromRGB(198, 166, 138), Decay = Color3.fromRGB(116, 84, 74) },
			BloomEffect = { Intensity = 0.55, Size = 22, Threshold = 1.5 },
			ColorCorrectionEffect = { Contrast = 0.08, Saturation = 0, Brightness = 0 },
			SunRaysEffect = { Intensity = 0.12, Spread = 0.9 },
		},
		glow = { color = Color3.fromRGB(255, 206, 150), brightness = 1, range = 18 },
	},
} :: { [string]: Light }
local BLUR = { "DepthOfFieldEffect", "BlurEffect" } -- a fight is no place for them

-- Sets the light. What it returns puts everything back as it was.
function ArenaLight.set(name: string?, service: any?): () -> ()
	local light = assert(ArenaLight.LIGHTS[name or ArenaLight.DEFAULT], `there is no light {name}`)
	local lighting: any = service or game:GetService("Lighting")
	local before: { [string]: any } = {}
	for property, value in light.air do
		before[property] = lighting[property]
		lighting[property] = value
	end
	local waiting: { Instance }, made: { Instance } = {}, {}
	for _, child in lighting:GetChildren() do
		if light.effects[child.ClassName] or table.find(BLUR, child.ClassName) then
			table.insert(waiting, child)
			child.Parent = nil
		end
	end
	for class, values in light.effects do
		local effect: any = Instance.new(class :: any)
		effect.Name = "Arena" .. class
		for property, value in values do
			effect[property] = value
		end
		effect.Parent = lighting
		table.insert(made, effect)
	end
	return function()
		for property, value in before do
			lighting[property] = value
		end
		for _, effect in made do
			effect:Destroy()
		end
		for _, child in waiting do
			child.Parent = lighting
		end
		table.clear(made)
		table.clear(waiting)
	end
end

local function keys(points: { { number } }): NumberSequence
	local list = {}
	for _, p in points do
		table.insert(list, NumberSequenceKeypoint.new(p[1], p[2]))
	end
	return NumberSequence.new(list)
end

-- One small flame and one light without shadows at a point.
function ArenaLight.fire(at: Attachment)
	local flame = Instance.new("ParticleEmitter")
	flame.Name = "Fire"
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Rate, flame.Lifetime, flame.Speed = 16, NumberRange.new(0.45, 0.8), NumberRange.new(3, 5)
	flame.SpreadAngle, flame.Acceleration = Vector2.new(9, 9), Vector3.new(0, 5, 0)
	flame.Rotation, flame.RotSpeed = NumberRange.new(-25, 25), NumberRange.new(-50, 50)
	flame.Size = keys({ { 0, 1.5 }, { 0.35, 2.1 }, { 1, 0.3 } })
	flame.Transparency = keys({ { 0, 0.55 }, { 0.2, 0.15 }, { 0.7, 0.5 }, { 1, 1 } })
	flame.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 190)), ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 204, 104)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 112, 62)),
	})
	flame.LightEmission, flame.LightInfluence = 0.9, 0
	flame.Parent = at
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow:AddTag(GateMotion.GLOW)
	glow.Color, glow.Brightness, glow.Range, glow.Shadows = Color3.fromRGB(255, 206, 150), 0.8, 15, false
	glow.Parent = at
end

-- A lamp under a ceiling: a pool of light on the ground, none on what hangs beside it.
function ArenaLight.lamp(at: Attachment, name: string)
	local lamp = (ArenaLight.LIGHTS[name] or error(`there is no light {name}`)).lamp
	if not lamp then
		return
	end
	local light = Instance.new("SpotLight")
	light.Name, light.Face = "Lamp", Enum.NormalId.Bottom
	light.Color, light.Brightness, light.Range, light.Angle, light.Shadows = lamp.color, lamp.brightness, lamp.range, lamp.angle, false
	light.Parent = at
end

-- Where something glows without a flame, as in the mouth of a furnace: the same golden light as a fire's, and it flickers with them.
function ArenaLight.glow(at: Attachment, name: string)
	local own = (ArenaLight.LIGHTS[name] or error(`there is no light {name}`)).glow or { color = Color3.fromRGB(255, 206, 150), brightness = 1.6, range = 34 }
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow:AddTag(GateMotion.GLOW)
	glow.Color, glow.Brightness, glow.Range, glow.Shadows = own.color, own.brightness, own.range, false
	glow.Parent = at
end

-- What has burned goes on smoking: few large slow clouds, high above everybody's head. A point SmokeFar is a chimney on the horizon.
function ArenaLight.smoke(at: Attachment)
	local far = if at.Name == "SmokeFar" then 2.5 else 1
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "Smoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate, smoke.Lifetime, smoke.Speed = 1.6, NumberRange.new(6, 9), NumberRange.new(2.4 * far, 3.4 * far)
	smoke.SpreadAngle, smoke.Acceleration = Vector2.new(6, 6), Vector3.new(0.5, 0, 0.2)
	smoke.Rotation, smoke.RotSpeed = NumberRange.new(0, 360), NumberRange.new(-8, 8)
	smoke.Size = keys({ { 0, 1.6 * far }, { 1, 7 * far } })
	smoke.Transparency = keys({ { 0, 1 }, { 0.12, 0.62 }, { 0.6, 0.8 }, { 1, 1 } })
	smoke.Color = ColorSequence.new(Color3.fromRGB(62, 54, 54))
	smoke.LightEmission, smoke.LightInfluence = 0, 1
	smoke.Parent = at
end

-- Lights what a piece has named points for: Flame, Lamp..., Glow..., Smoke..., Shine. name: the light of the arena.
function ArenaLight.points(origin: Instance, name: string)
	for _, at in origin:GetChildren() do
		if not at:IsA("Attachment") then
			continue
		elseif at.Name == "Flame" then
			ArenaLight.fire(at)
		elseif at.Name:sub(1, 4) == "Lamp" then
			ArenaLight.lamp(at, name)
		elseif at.Name:sub(1, 4) == "Glow" then
			ArenaLight.glow(at, name)
		elseif at.Name:sub(1, 5) == "Smoke" then
			ArenaLight.smoke(at)
		elseif at.Name == "Shine" then
			local shine = (ArenaLight.LIGHTS[name] or error(`there is no light {name}`)).shine
			if shine then
				local light = Instance.new("PointLight")
				light.Color, light.Brightness, light.Range, light.Shadows = shine.color, shine.brightness, shine.range, false
				light.Parent = at
			end
		end
	end
end

return ArenaLight
