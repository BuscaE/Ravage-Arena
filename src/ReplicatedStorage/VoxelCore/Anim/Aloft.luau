--!strict
--!native
--!optimize 2
-- Somebody who has been taken off their feet and hangs in a hand: the legs kick for the ground, tire and try again, the hips
-- swing after them, and a hand that holds nothing presses against the fist about the waist. What the arms do otherwise stays.
-- Read off how high the body is and its own clock, so that it comes and goes without a jump and a server agrees with it.

local Posture = require(script.Parent.Posture)
local Skeleton = require(script.Parent.Skeleton)
local Pose = require(script.Parent.Parent.Pose)

local TAU = 2 * math.pi
local HIGH = 1.2 -- studs above the ground from which on nothing of standing is left
local KICKS = 1.6 -- a second
local GRASP = { -0.05, -0.62, -0.42, 0.5, 0, 0, 0 } -- the free hand: arm lengths from its shoulder, elbow, twist and wrist

local Aloft = {}

function Aloft.dangle(k: Skeleton.Skeleton, s: Pose.State, p: Posture.Posture, share: number)
	local w = math.clamp(s.air / HIGH, 0, 1)
	w = w * w * (3 - 2 * w) * share
	if w <= 0 then
		return
	end
	local strength = 0.65 + 0.35 * math.sin(TAU * 0.37 * s.time)
	for _, g in k.legs do
		if s.missing[g.name] then
			continue
		end
		local at = TAU * KICKS * s.time + (if g.side > 0 then 0 else 2.7)
		local swing, bent = math.sin(at) * strength, math.cos(at) * strength
		local c = g.first
		p[c] += (0.12 - p[c]) * w
		p[c + 1] += (0.17 + 0.12 * bent - p[c + 1]) * w
		p[c + 2] += (-0.06 - 0.34 * swing - p[c + 2]) * w
		p[c + 3] += (0.75 - 0.35 * swing - p[c + 3]) * w
		p[c + 4] += (0.15 - p[c + 4]) * w
	end
	local sway = math.sin(TAU * KICKS * s.time - 0.5) * strength
	p[4] += (0.14 * sway - p[4]) * w
	p[5] += (0.10 - p[5]) * w
	p[7] -= 0.10 * sway * w
	p[8] += 0.10 * w
	p[9] += 0.06 * sway * w
	p[11] += 0.12 * w
	if s.action or p[Posture.Both] > 0.5 then
		return
	end
	for _, arm in k.arms do
		if arm.name ~= s.hand and not s.missing[arm.name] then
			for i, to in GRASP do
				p[arm.first + i - 1] += (to - p[arm.first + i - 1]) * w
			end
			p[arm.first + 1] += 0.04 * sway * w
		end
	end
end

return Aloft
