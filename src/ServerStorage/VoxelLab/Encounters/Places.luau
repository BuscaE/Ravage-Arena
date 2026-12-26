--!strict
-- Where somebody enters: one of the places the arena was built with. Pure.

local Places = {}

Places.OPPONENT, Places.PLAYER = "OpponentSpawn", "PlayerSpawn" -- CollectionService tags of parts; they look along their front
Places.LARGE = "Large" -- attribute of an OpponentSpawn: a monster fits through
Places.GATE = "Gate" -- attribute of an OpponentSpawn: the number of the gate it waits behind

local FLAT = Vector3.new(1, 0, 1)
local FAR = 30 -- studs beyond which farther is no better: the fight should come to them. Never less than 25 where there is a choice
local ROOM = 6 -- studs to somebody who has just entered

export type Place = { frame: CFrame, large: boolean, gate: number? }

-- The ground frame of the best place: far from `away`, not on top of `taken`. large: only where there is room for a monster,
-- if there is such a place.
function Places.choose(places: { Place }, away: { Vector3 }, taken: { Vector3 }, large: boolean?): CFrame
	local fitting = {}
	for _, p in places do
		if p.large or not large then
			table.insert(fitting, p)
		end
	end
	local best, most = places[1], -math.huge
	for _, p in if #fitting > 0 then fitting else places do
		local value = FAR
		for _, at in away do
			value = math.min(value, ((p.frame.Position - at) * FLAT).Magnitude)
		end
		for _, at in taken do
			if ((p.frame.Position - at) * FLAT).Magnitude < ROOM then
				value -= 2 * FAR
			end
		end
		if value > most then
			best, most = p, value
		end
	end
	return best.frame
end

-- So many places on a circle, looking to its middle: for an arena that has none of its own.
function Places.ring(middle: CFrame, radius: number, count: number, turn: number?): { Place }
	local out: { Place } = {}
	for i = 1, count do
		local angle = (turn or 0) + (i - 1) / count * 2 * math.pi
		local at = middle * CFrame.new(math.sin(angle) * radius, 0, math.cos(angle) * radius)
		out[i] = { frame = CFrame.lookAt(at.Position, middle.Position), large = true }
	end
	return out
end

return Places
