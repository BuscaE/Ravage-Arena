--!strict
-- Where a player's body is by now, while the server still has it where it was. The client moves its own capsule and sees its
-- own swing at once; here position and facing arrive a moment later than the swing they belong to. So the blade of a running
-- player struck where that player had been, and passed behind somebody who ran as well. This guesses the rest of the way: on
-- at the last speed for the time that is missing, less of it while speed or facing are changing, and never far.
--
-- Only the player's own swing uses it. Where the body stands, is seen and is struck stays what has arrived.
-- Pure: no services, no clock.

local Lead = {}

export type Seen = { at: Vector3, yaw: number } -- a body on the ground
export type Lead = { offset: Vector3, yaw: number }

Lead.NONE = table.freeze({ offset = Vector3.zero, yaw = 0 }) :: Lead
Lead.SPAN = 0.05 -- seconds between the reports that are compared
Lead.ARRIVES = 0.06 -- seconds the engine takes to hand on the motion of a capsule, on top of the way of a packet: measured
Lead.MOST_TIME, Lead.MOST, Lead.MOST_TURN = 0.15, 1.4, 0.5 -- seconds, studs, rad
local UNSTEADY, WILD = 14, 12 -- change of speed (studs/s) and of turning (rad/s) from one span to the next that is no motion to go by
local CATCH, CATCH_TURN = 20, 8 -- studs/s and rad/s at which a guess may change, so that no blade ever jumps

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

-- Seconds by which the body is behind the swing. advance: how far into its windup the swing was started.
function Lead.time(advance: number): number
	return math.min(advance + Lead.ARRIVES, Lead.MOST_TIME)
end

-- now, before, earlier: the body as it arrived last, one and two SPANs ago. most: studs/s it can walk.
function Lead.guess(now: Seen, before: Seen, earlier: Seen, late: number, most: number): Lead
	local flat = Vector3.new(1, 0, 1)
	local v, u = (now.at - before.at) * flat / Lead.SPAN, (before.at - earlier.at) * flat / Lead.SPAN
	local offset = v * (late * math.clamp(1 - (v - u).Magnitude / UNSTEADY, 0, 1))
	local far = math.min(Lead.MOST, most * late)
	if offset.Magnitude > far then
		offset = offset.Unit * far
	end
	local w, x = wrap(now.yaw - before.yaw) / Lead.SPAN, wrap(before.yaw - earlier.yaw) / Lead.SPAN
	local yaw = w * late * math.clamp(1 - math.abs(w - x) / WILD, 0, 1)
	return { offset = offset, yaw = math.clamp(yaw, -Lead.MOST_TURN, Lead.MOST_TURN) }
end

-- The guess of the step before, brought nearer to a new one.
function Lead.ease(from: Lead, to: Lead, dt: number): Lead
	local d, turn = to.offset - from.offset, to.yaw - from.yaw
	return {
		offset = if d.Magnitude <= CATCH * dt then to.offset else from.offset + d.Unit * (CATCH * dt),
		yaw = from.yaw + math.clamp(turn, -CATCH_TURN * dt, CATCH_TURN * dt),
	}
end

-- What moves something that belongs to a body standing in `frame` to where it is by now.
function Lead.shift(frame: CFrame, lead: Lead): CFrame
	local at = frame.Position
	return CFrame.new(at + lead.offset) * CFrame.Angles(0, lead.yaw, 0) * CFrame.new(-at)
end

function Lead.mix(a: Lead, b: Lead, alpha: number): Lead
	return { offset = a.offset:Lerp(b.offset, alpha), yaw = a.yaw + (b.yaw - a.yaw) * alpha }
end

return Lead
