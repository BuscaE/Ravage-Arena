--!strict
-- Keeps the feet of the own body in step with those of the body that the server strikes and judges with. Both count their
-- steps by the way they have gone, so they agree wherever nothing was lost: but a new body begins elsewhere, a hitch cuts a
-- corner, and what is apart once stays so. The server tells its step with a place, where the own body was a moment before; so
-- the own way of the last second is kept, and the two are compared at the same place and not at the same time. Pure.

type Mark = { time: number, pos: Vector3, yaw: number, raw: number }
export type Sample = { time: number, pos: Vector3, yaw: number, phase: number }
export type InStep = {
	off: number, goal: number, -- radians added to the own count so far, and what there should be
	raw: number, -- the own count without that
	trail: { Mark }, told: Sample?, -- told: the last one looked at
}

local InStep = {}

InStep.SHARE = 0.25 -- of its pace by which the stride may hurry or lag: more, and the feet are seen to slide
local TRAIL = 1 -- seconds of the way that are kept
local STILL = 0.02 -- State.walk below which the legs just stand
local NEAR = 0.35 -- studs between the place the server says and the nearest one of the way: farther, and it was put elsewhere
local TURN = 0.5 -- studs that a radian of turning counts for: it moves the feet as well

local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

function InStep.new(): InStep
	return { off = 0, goal = 0, raw = 0, trail = {}, told = nil }
end

-- Once per frame, after the body has moved. now: server time. Returns what its phase has to be.
function InStep.step(self: InStep, phase: number, walk: number, pos: Vector3, yaw: number, last: Sample?, now: number): number
	local raw = phase - self.off
	local went = math.abs(raw - self.raw)
	self.raw = raw
	local trail = self.trail
	if went > 0 or #trail == 0 then
		table.insert(trail, { time = now, pos = pos, yaw = yaw, raw = raw })
	end
	while #trail > 1 and trail[2].time < now - TRAIL do
		table.remove(trail, 1)
	end
	if last and last ~= self.told then
		self.told = last
		local best: Mark?, least = nil, NEAR
		for _, mark in trail do
			local away = ((mark.pos - last.pos) * Vector3.new(1, 0, 1)).Magnitude + TURN * math.abs(wrap(mark.yaw - last.yaw))
			if away < least and mark.time <= last.time then
				best, least = mark, away
			end
		end
		if best then
			self.goal = last.phase - best.raw
		end
	end
	local gap = wrap(self.goal - self.off)
	local most = if walk < STILL then math.pi else InStep.SHARE * went
	local by = math.clamp(gap, -most, most)
	self.off += by
	return phase + by
end

return InStep
