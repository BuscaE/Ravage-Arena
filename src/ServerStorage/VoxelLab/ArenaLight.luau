--!strict
-- Light and air of the arena, and the fire in its braziers.
--
-- A hazy afternoon behind high walls: one warm sun from the side, high enough (about 45 degrees) that the walls' shadow
-- never covers more than the edge of the ring, and cool, rather dark shade. So every voxel shows three different faces, and
-- what glows by itself (cuts, eyes, the core of the Colossus) is brighter than anything the sun lights.

local GateMotion = require(game:GetService("ReplicatedStorage").VoxelNet.GateMotion)

local ArenaLight = {}

local AIR: { [string]: any } = {
	ClockTime = 14.4, GeographicLatitude = 53.5,
	Brightness = 2.4, ExposureCompensation = 0, ColorShift_Top = Color3.fromRGB(46, 26, 4), ColorShift_Bottom = Color3.new(),
	Ambient = Color3.fromRGB(38, 36, 48), OutdoorAmbient = Color3.fromRGB(104, 100, 116),
	EnvironmentDiffuseScale = 0.3, EnvironmentSpecularScale = 0.4, GlobalShadows = true, ShadowSoftness = 0.15,
}
-- Of each class there is one in Lighting; what was there before waits outside.
local EFFECTS: { [string]: { [string]: any } } = {
	Atmosphere = { -- a little: the far wall is paler than the near one, nobody in between is
		Density = 0.32, Offset = 0.1, Haze = 1.9, Glare = 0.25, Color = Color3.fromRGB(206, 184, 160), Decay = Color3.fromRGB(112, 92, 100),
	},
	BloomEffect = { Intensity = 0.55, Size = 22, Threshold = 1.5 }, -- what is Neon, not what is merely bright
	ColorCorrectionEffect = { Contrast = 0.08, Saturation = 0.06, Brightness = 0 },
	SunRaysEffect = { Intensity = 0.06, Spread = 0.8 },
}
local BLUR = { "DepthOfFieldEffect", "BlurEffect" } -- a fight is no place for them

-- Sets the light. What it returns puts everything back as it was.
function ArenaLight.set(service: any?): () -> ()
	local lighting: any = service or game:GetService("Lighting")
	local before: { [string]: any } = {}
	for name, value in AIR do
		before[name] = lighting[name]
		lighting[name] = value
	end
	local waiting: { Instance }, made: { Instance } = {}, {}
	for _, child in lighting:GetChildren() do
		if EFFECTS[child.ClassName] or table.find(BLUR, child.ClassName) then
			table.insert(waiting, child)
			child.Parent = nil
		end
	end
	for class, values in EFFECTS do
		local effect: any = Instance.new(class :: any)
		effect.Name = "Arena" .. class
		for name, value in values do
			effect[name] = value
		end
		effect.Parent = lighting
		table.insert(made, effect)
	end
	return function()
		for name, value in before do
			lighting[name] = value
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
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 226, 150)), ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 150, 56)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 40, 20)),
	})
	flame.LightEmission, flame.LightInfluence = 0.9, 0
	flame.Parent = at
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow:AddTag(GateMotion.GLOW)
	glow.Color, glow.Brightness, glow.Range, glow.Shadows = Color3.fromRGB(255, 166, 84), 1.6, 24, false
	glow.Parent = at
end

return ArenaLight
