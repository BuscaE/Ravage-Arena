--!strict
--!native
--!optimize 2
-- After a rush that ended at a wall the body stands there and does not know where it is. It has to be seen from afar that now
-- is the time to strike it, so this lies over whatever pose the body has, and is gone just before it can act again.

local Pose = require(script.Parent.Parent.Pose)
local Weapons = require(script.Parent.Parent.Weapons)
local Strain = require(script.Parent.Strain)

local Daze = {}

local REEL = 4.4 -- rad/s the head circles at

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- How dazed (0..1) at time t of a blow, and for how long it has been. A rush that ended at an edge, not at a wall, leaves its
-- body no longer than any blow that was stopped, and that is no daze.
function Daze.of(action: Pose.Action, move: Weapons.Move, t: number): (number, number)
	local stop, rush = action.stopAt, move.rush
	if not stop or not rush or t <= stop or action.duration - stop < 0.9 * rush.crash then
		return 0, 0
	end
	local since = t - stop
	return smooth(since / 0.25) * (1 - smooth((since / (action.duration - stop) - 0.62) / 0.38)), since
end

-- On two legs: thrown back by the wall, then bent over with hanging arms, the head going round. out as in Posture.
function Daze.biped(out: { number }, share: number, since: number)
	local back, a = Strain.pulse(since, 0.09), REEL * since
	out[3] += 0.16 * back
	out[8] += 0.45 * back - 0.3 * share
	out[1] += 0.05 * math.sin(a) * share
	out[6] += 0.06 * math.sin(a) * share
	out[9] += 0.1 * math.sin(a - 0.5) * share
	out[10] += 0.3 * math.cos(a - 0.9) * share
	out[11] += 0.5 * back + (0.12 * math.sin(2 * a) - 0.2) * share
	out[12] += 0.35 * math.sin(a - 0.9) * share
	for _, hand in { 13, 20 } do
		out[hand] += (0.3 - out[hand]) * share
		out[hand + 1] += (-0.38 - out[hand + 1]) * share
		out[hand + 2] += (-0.3 - 0.08 * math.sin(a - 1.2) - out[hand + 2]) * share
		out[hand + 3] += (0.7 - out[hand + 3]) * share
	end
end

-- On four: the head hangs and swings from side to side, the trunk after it. p as in QuadrupedBody.
function Daze.quadruped(p: { number }, share: number, since: number)
	local back, a = Strain.pulse(since, 0.08), 1.6 * REEL * since
	p[3] += 0.2 * back
	p[2] -= 0.08 * share
	p[6] += 0.1 * math.sin(a) * share
	p[7] += 0.12 * math.sin(a - 0.5) * share
	p[9] += 0.45 * math.sin(a - 0.9) * share
	p[10] += 0.4 * back - 0.45 * share
	p[11] += 0.35 * math.cos(a - 0.9) * share
	p[14] -= 0.35 * share
end

return Daze
