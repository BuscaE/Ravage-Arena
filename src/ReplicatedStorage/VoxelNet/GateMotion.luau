--!strict
-- What the server writes on the arena's moving things and how a gate's bars move by it: the server only needs to know when
-- bodies pass, the clients draw it. Pure. The bars go up hand over hand, as men at a windlass pull them, and fall; a door turns or
-- slides as its piece says (ArenaPiece).

local GateMotion = {}

GateMotion.TAG = "ArenaGate" -- on the gate's model; its attributes: Up (boolean), Since (server time)
GateMotion.BARRICADE = "ArenaBarricade" -- where a barricade belongs; its attributes: Stands (boolean), Since (server time)
GateMotion.GLOW = "ArenaGlow" -- on the light of every fire
GateMotion.LIFT = 17.6 -- studs the bars go up; the rest stays to be seen under the lintel
GateMotion.RISE, GateMotion.FALL = 2, 0.55 -- seconds
GateMotion.PASS = 1.5 -- seconds after which bodies pass a rising gate
GateMotion.PULLS = 5

-- Studs the bars are up, so many seconds after the gate was told to move.
function GateMotion.height(up: boolean, seconds: number): number
	if up then
		local u = math.clamp(seconds / GateMotion.RISE, 0, 1) * GateMotion.PULLS
		local pull = math.floor(u)
		local part = u - pull
		return GateMotion.LIFT * math.min(1, (pull + part * part * (3 - 2 * part)) / GateMotion.PULLS)
	end
	local u = math.clamp(seconds / GateMotion.FALL, 0, 1)
	return GateMotion.LIFT * (1 - u * u)
end

-- The same for a leaf that turns or slides: the share of its way that it is open, 0..1. It takes as long as the bars, but nobody pulls.
function GateMotion.leaf(up: boolean, seconds: number): number
	local u = math.clamp(seconds / (if up then GateMotion.RISE else GateMotion.FALL), 0, 1)
	return if up then u * u * (3 - 2 * u) else 1 - u * u
end

return GateMotion
