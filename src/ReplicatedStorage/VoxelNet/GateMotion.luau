--!strict
-- How a gate's bars move, for the server, which only needs to know when bodies pass, and for the clients, which draw it.
-- Pure. They go up hand over hand, as men at a windlass pull them, and fall.

local GateMotion = {}

GateMotion.TAG = "ArenaGate" -- on the gate's model; its attributes: Up (boolean), Since (server time)
GateMotion.GLOW = "ArenaGlow" -- on the light of every fire
GateMotion.LIFT = 17.6 -- studs the bars go up; the rest stays to be seen under the lintel
GateMotion.RISE, GateMotion.FALL = 2, 0.55 -- seconds
GateMotion.PASS = 1.5 -- seconds after which bodies pass a rising gate
local PULLS = 5

-- Studs the bars are up, so many seconds after the gate was told to move.
function GateMotion.height(up: boolean, seconds: number): number
	if up then
		local u = math.clamp(seconds / GateMotion.RISE, 0, 1) * PULLS
		local pull = math.floor(u)
		local part = u - pull
		return GateMotion.LIFT * math.min(1, (pull + part * part * (3 - 2 * part)) / PULLS)
	end
	local u = math.clamp(seconds / GateMotion.FALL, 0, 1)
	return GateMotion.LIFT * (1 - u * u)
end

return GateMotion
