--!strict
-- Which pieces of the arena (pillars, barricades, braziers) stand between the lens and the fight, and how far each is
-- see-through by now. Only the eye of one player: nothing about the piece itself changes. Pure.

-- What a piece fills, as a box.
export type Box = { at: CFrame, size: Vector3 }
export type Veil = { amount: number, hold: number }

local Veil = {}

Veil.TAG = "ArenaCover" -- CollectionService: models that may become see-through. Walls do not, the camera stays inside them
Veil.CLEAR = 0.75 -- transparency of a piece that is in the way
Veil.AROUND = 6 -- studs around the body that are always to be seen: a blade's length and whoever it can reach
Veil.FAR = 25 -- studs to an opponent who counts as near

local IN, OUT = 0.15, 0.3 -- seconds until it is see-through, and solid again
local HOLD = 0.15 -- seconds that it stays so after it was last in the way: an edge would flicker with every step
local AIR = 0.3 -- studs a sight line keeps from a piece

local RING: { Vector3 } = {}
for i = 0, 7 do
	local a = i * math.pi / 4
	table.insert(RING, Vector3.new(math.cos(a), 0, math.sin(a)) * Veil.AROUND)
end

function Veil.new(): Veil
	return { amount = 0, hold = 0 }
end

-- Does the straight way between two points go through the box?
function Veil.between(box: Box, from: Vector3, to: Vector3): boolean
	local a, b = box.at:PointToObjectSpace(from), box.at:PointToObjectSpace(to)
	local way, half = b - a, box.size / 2 + Vector3.one * AIR
	local enter, leave = 0, 1
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		local p, d, h = a:Dot(axis), way:Dot(axis), half:Dot(axis)
		if math.abs(d) < 1e-6 then
			if math.abs(p) > h then
				return false
			end
		else
			local s, t = (-h - p) / d, (h - p) / d
			enter = math.max(enter, math.min(s, t))
			leave = math.min(leave, math.max(s, t))
		end
	end
	return enter <= leave
end

-- Is the piece in the way? body, foe: the middle of the own body, and of the nearest opponent.
function Veil.covers(box: Box, lens: Vector3, body: Vector3, foe: Vector3?): boolean
	if Veil.between(box, lens, body) then
		return true
	end
	for _, offset in RING do
		if Veil.between(box, lens, body + offset) then
			return true
		end
	end
	-- An opponent farther off, but not one whom the piece hides from the body itself: behind a pillar one is hidden.
	return foe ~= nil and (foe - body).Magnitude < Veil.FAR and Veil.between(box, lens, foe) and not Veil.between(box, body, foe)
end

-- One frame on; returns how see-through it is, 0 to CLEAR.
function Veil.step(self: Veil, covers: boolean, dt: number): number
	self.hold = if covers then HOLD else self.hold - dt
	local goal = if self.hold > 0 then Veil.CLEAR else 0
	local far = Veil.CLEAR * dt / (if goal > 0 then IN else OUT)
	self.amount += math.clamp(goal - self.amount, -far, far)
	return self.amount
end

return Veil
