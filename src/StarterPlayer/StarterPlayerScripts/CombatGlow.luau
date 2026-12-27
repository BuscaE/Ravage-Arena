--!strict
-- What shines on a body in an Epic skin breathes, and a thin smoke may rise from it. It says nothing: neither how anybody
-- is, nor what they are about to do. So all of them breathe together, by a clock that nothing else goes by, slowly and only a little.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local CombatEffects = require(script.Parent.CombatEffects)

local BREATH = 4 -- seconds of one
local TICK = 0.1 -- seconds between two looks: a step is then under a fiftieth of the light, which nobody sees

type Fields = { time: number, since: number }

local CombatGlow = {}
CombatGlow.__index = CombatGlow
export type CombatGlow = typeof(setmetatable({} :: Fields, CombatGlow))
CombatGlow.BREATH = BREATH

function CombatGlow.new(): CombatGlow
	return setmetatable({ time = 0, since = TICK } :: Fields, CombatGlow)
end

-- Once per frame. Far off, with low graphics and on a slow computer what shines keeps its full light, and nothing smokes.
function CombatGlow.frame(self: CombatGlow, world: ClientWorld.ClientWorld, effects: CombatEffects.CombatEffects, dt: number)
	self.time += dt
	self.since += dt
	if self.since < TICK then
		return
	end
	self.since = 0
	local camera = workspace.CurrentCamera
	local depth = (1 - math.cos(2 * math.pi * self.time / BREATH)) / 2
	for _, f in world.fighters do
		local adorn = f.adorn
		local action = f.state.action
		if f.view and adorn and action and action.kind == "Death" then
			adorn:leave() -- it is still on its feet and folds up, but nothing lives in it any more
		elseif f.view and adorn and (adorn.low or adorn.smoke) then
			local spare = camera ~= nil and effects:spare((camera.CFrame.Position - f.state.frame.Position).Magnitude)
			adorn:shine(if spare then depth else 0, spare)
		end
	end
end

return CombatGlow
