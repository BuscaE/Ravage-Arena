--!strict
-- Whom somebody without a body watches: a player who still fights, or if there is none, an opponent. Pure.

local Spectate = {}

Spectate.AFTER = 2.5 -- seconds a fallen player still sees their own end

-- fighters: as ClientWorld keeps them. current: who was watched until now. turn: 1 the next one, -1 the one before, 0 stay
-- as long as that one stands. Second result: how many there are to choose from.
function Spectate.choose(fighters: { [number]: any }, own: number, current: number?, turn: number): (number?, number)
	local players: { number }, others: { number } = {}, {}
	for id, f in fighters do
		if id ~= own and f.alive then
			table.insert(if f.kit.name == "Player" then players else others, id)
		end
	end
	local list = if #players > 0 then players else others
	table.sort(list)
	for i, id in list do
		if id == current then
			return list[(i - 1 + turn) % #list + 1], #list
		end
	end
	return list[1], #list
end

return Spectate
