--!strict
-- Sparks, chips and dust. Particles only: what really comes off a body are the rigid pieces the server cut loose, and
-- nothing here may look like one of them.

local POINTS = 10 -- blows that can be shown at the same time

export type Emitters = { chips: ParticleEmitter, sparks: ParticleEmitter, dust: ParticleEmitter }

local CombatEffects = {}
CombatEffects.__index = CombatEffects

type Fields = { points: { { at: Attachment, emitters: Emitters } }, next: number }
export type CombatEffects = typeof(setmetatable({} :: Fields, CombatEffects))

local function fade(size: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(0.6, size * 0.7), NumberSequenceKeypoint.new(1, 0) })
end

local function emitter(parent: Attachment, set: (ParticleEmitter) -> ()): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled, e.Rate = false, 0
	e.EmissionDirection = Enum.NormalId.Front
	set(e)
	e.Parent = parent
	return e
end

function CombatEffects.new(parent: Instance): CombatEffects
	local anchor = Instance.new("Part")
	anchor.Name = "Effects"
	anchor.Anchored, anchor.Transparency, anchor.Size = true, 1, Vector3.one * 0.1
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.CFrame = CFrame.identity
	anchor.Parent = parent
	local points = {}
	for i = 1, POINTS do
		local at = Instance.new("Attachment")
		at.Parent = anchor
		points[i] = {
			at = at,
			emitters = {
				chips = emitter(at, function(e)
					e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
					e.Size, e.Lifetime = fade(0.22), NumberRange.new(0.18, 0.42)
					e.Speed, e.SpreadAngle = NumberRange.new(8, 24), Vector2.new(28, 28)
					e.Acceleration, e.Drag = Vector3.new(0, -45, 0), 3
					e.LightEmission, e.Brightness = 0.7, 3
				end),
				sparks = emitter(at, function(e)
					e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
					e.Color = ColorSequence.new(Color3.fromRGB(255, 236, 190), Color3.fromRGB(255, 140, 40))
					e.Size, e.Lifetime = fade(0.3), NumberRange.new(0.12, 0.35)
					e.Speed, e.SpreadAngle = NumberRange.new(18, 42), Vector2.new(70, 70)
					e.Acceleration, e.Drag = Vector3.new(0, -60, 0), 4
					e.LightEmission, e.Brightness = 1, 6
				end),
				dust = emitter(at, function(e)
					e.Texture = "rbxasset://textures/particles/smoke_main.dds"
					e.Color = ColorSequence.new(Color3.fromRGB(150, 140, 128))
					e.Size = NumberSequence.new(0.5, 1.6)
					e.Transparency = NumberSequence.new(0.55, 1)
					e.Lifetime = NumberRange.new(0.3, 0.6)
					e.Speed, e.SpreadAngle, e.Drag = NumberRange.new(2, 6), Vector2.new(80, 80), 3
				end),
			},
		}
	end
	return setmetatable({ points = points, next = 1 } :: Fields, CombatEffects)
end

function CombatEffects.at(self: CombatEffects, position: Vector3, direction: Vector3): Emitters
	local point = self.points[self.next]
	self.next = self.next % POINTS + 1
	point.at.CFrame = if direction.Magnitude > 1e-3 then CFrame.lookAlong(position, direction) else CFrame.new(position)
	return point.emitters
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
	local e = self:at(middle / #positions, velocity)
	e.chips.Color = ColorSequence.new(color)
	e.chips:Emit(math.round(6 + 14 * power))
end

function CombatEffects.clash(self: CombatEffects, position: Vector3, power: number)
	self:at(position, Vector3.yAxis).sparks:Emit(math.round(10 + 16 * power))
end

function CombatEffects.thud(self: CombatEffects, position: Vector3)
	self:at(position, Vector3.yAxis).dust:Emit(8)
end

return CombatEffects
