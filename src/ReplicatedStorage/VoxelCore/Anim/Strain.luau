--!strict
--!native
--!optimize 2
-- What acts on the trunk from outside, on top of any posture: speed, turning, landing, a missing arm, blows. Twelve
-- numbers added to the pelvis, torso and head channels.

local Posture = require(script.Parent.Posture)
local Gait = require(script.Parent.Gait)
local Pose = require(script.Parent.Parent.Pose)

local Strain = {}

-- 0 .. 1 .. 0: quickly up to its peak at `peak` seconds, then dying away.
function Strain.pulse(t: number, peak: number): number
	local x = t / peak * math.exp(1 - t / peak)
	return if t <= 0 then 0 else x * x
end

-- Leaning into the way one goes, `share` of it.
function Strain.lean(pace: Gait.Pace, p: Posture.Posture, share: number)
	local lean = 0.05 * pace.speed * pace.moving * share
	p[5] -= 0.4 * lean * pace.ahead
	p[6] -= 0.4 * lean * pace.aside
	p[8] -= 0.6 * lean * pace.ahead
	p[9] -= 0.6 * lean * pace.aside
end

function Strain.of(s: Pose.State, pace: Gait.Pace, out: { number })
	for i = 1, 12 do
		out[i] = 0
	end
	-- leaning into the way one goes and into a turn
	Strain.lean(pace, out, 1)
	out[9] += math.clamp(0.012 * s.turn * pace.speed, -0.2, 0.2)

	local two = not (s.missing.LeftLeg or s.missing.RightLeg)
	if two and s.landed < 0.8 and s.air <= 0 then
		local give = Strain.pulse(s.landed, 0.08)
		out[2] -= 0.13 * give
		out[8] -= 0.15 * give
	end
	-- without an arm the trunk leans over to the heavier side
	local list = (if s.missing.RightArm then 1 else 0) - (if s.missing.LeftArm then 1 else 0)
	if list ~= 0 then
		out[1] += 0.015 * list
		out[7] -= 0.10 * list
		out[9] += 0.09 * list
	end

	local f = s.flinch
	if f then
		local t = s.time - f.at
		if t > 0 and t < 1.2 then
			local back, left = math.cos(f.yaw) * f.power, math.sin(f.yaw) * f.power
			local hit, sway, after = Strain.pulse(t, 0.045), Strain.pulse(t, 0.13), Strain.pulse(t - 0.05, 0.09)
			out[1] -= 0.07 * left * sway
			out[2] -= 0.06 * f.power * sway
			out[3] += 0.07 * back * sway
			out[5] += 0.10 * back * sway
			out[6] += 0.12 * left * sway
			out[7] += 0.40 * left * hit
			out[8] += 0.34 * back * hit
			out[9] += 0.30 * left * hit
			-- the head stays behind for a moment, then whips after the chest
			out[10] += 0.25 * left * after
			out[11] += 0.45 * back * after
			out[12] += 0.35 * left * after
		end
	end
end

function Strain.add(strain: { number }, p: Posture.Posture)
	for i = 1, 12 do
		p[i] += strain[i]
	end
end

return Strain
