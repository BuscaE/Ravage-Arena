--!strict
-- What stands where in the arena. Numbers only: ArenaPlace builds it.
--
-- A ring of sixteen segments, each 20 wide: a gate on every axis and three walls between two gates. Everything else is
-- given once, as seen from one gate, and stands four times, so no gate is better than another. The axes stay clear for the
-- Colossus (17 high, 13.5 wide), and it gets round behind every pillar too: nobody is out of its reach for good.

local ArenaPlan = {}

export type Item = { piece: string, at: CFrame }

ArenaPlan.SEGMENTS, ArenaPlan.GATES = 16, 4
ArenaPlan.INSIDE = 10 / math.tan(math.pi / ArenaPlan.SEGMENTS) -- studs from the middle to the face of a wall: 50.3
ArenaPlan.RADIUS = 47 -- so far from the middle opponents may go: a man's width off the walls
ArenaPlan.PATH = 7 -- half the width that stays clear on the axes
ArenaPlan.OPENING, ArenaPlan.HIGH = 15, 19 -- of a gate
ArenaPlan.DEEP = 7 -- of the wall ring
ArenaPlan.CHAMBER = Vector3.new(17, 20, 18) -- behind each gate: inside width, height, length

-- Segment k of the ring: on the ground, looking to the middle. The gates are 0, 4, 8 and 12.
function ArenaPlan.segment(k: number): CFrame
	return CFrame.Angles(0, k * 2 * math.pi / ArenaPlan.SEGMENTS, 0) * CFrame.new(0, 0, ArenaPlan.INSIDE)
end

-- The gates look to the middle: Z runs outwards, X to the left of whoever looks out.
function ArenaPlan.gate(i: number): CFrame
	return ArenaPlan.segment((i - 1) * ArenaPlan.SEGMENTS / ArenaPlan.GATES)
end

-- As seen from the middle of the arena looking out through a gate, the gate towards +Z.
local QUARTER: { Item } = {
	-- Off the diagonal, so that the four of them turn like a wheel. High and wide enough to break a line of sight, to run
	-- round and, for the Stalker, to sit on.
	{ piece = "Pillar", at = CFrame.new(24, 0, 19) },
	-- Beside the way out of the gate, its stakes towards it: whoever stands behind it is safe from a spear, but not from a
	-- hammer.
	{ piece = "Barricade", at = CFrame.new(-15, 0, 36.5) * CFrame.Angles(0, math.rad(180 + 14), 0) },
	-- The same near the middle, two steps from where the players begin.
	{ piece = "Barricade", at = CFrame.new(-13, 0, 12.5) * CFrame.Angles(0, math.rad(180 + 42), 0) },
	{ piece = "Brazier", at = CFrame.new(-10.5, 0, ArenaPlan.INSIDE - 5.2) },
	{ piece = "Brazier", at = CFrame.new(10.5, 0, ArenaPlan.INSIDE - 5.2) },
}
local BANNER = 22.6 -- studs above the ground at which a banner hangs, on the pier between a wall's two arches

function ArenaPlan.items(): { Item }
	local out: { Item } = {}
	for k = 0, ArenaPlan.SEGMENTS - 1 do
		if k % (ArenaPlan.SEGMENTS / ArenaPlan.GATES) ~= 0 then
			table.insert(out, { piece = "Wall", at = ArenaPlan.segment(k) })
			table.insert(out, { piece = "Banner", at = ArenaPlan.segment(k) * CFrame.new(0, BANNER, 0) })
		end
	end
	for i = 1, ArenaPlan.GATES do
		local turn = CFrame.Angles(0, (i - 1) * 2 * math.pi / ArenaPlan.GATES, 0)
		for _, item in QUARTER do
			table.insert(out, { piece = item.piece, at = turn * item.at })
		end
	end
	return out
end

-- Two places for every gate, looking at it: 40 studs from it and 7 or more from each other.
function ArenaPlan.starts(): { CFrame }
	local out = {}
	for i = 1, ArenaPlan.GATES do
		for _, x in { -4, 4 } do
			table.insert(out, CFrame.Angles(0, (i - 1) * 2 * math.pi / ArenaPlan.GATES, 0) * CFrame.new(x, 0, 10) * CFrame.Angles(0, math.pi, 0))
		end
	end
	return out
end

-- In the chamber, as seen from its gate: four men or one monster.
ArenaPlan.WAITING = {
	{ at = CFrame.new(-3.6, 0, 11.5), large = false }, { at = CFrame.new(3.6, 0, 11.5), large = false },
	{ at = CFrame.new(-3.6, 0, 19.5), large = false }, { at = CFrame.new(3.6, 0, 19.5), large = false },
	{ at = CFrame.new(0, 0, 14.5), large = true },
}

return ArenaPlan
