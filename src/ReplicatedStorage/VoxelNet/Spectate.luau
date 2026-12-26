--!strict
-- Whom a fallen player watches: one of those who still fight, the other players first. Pure.

local Spectate = {}

Spectate.AFTER = 2.5 -- seconds a fallen player still sees their own end

-- fighters: as ClientWorld keeps them. current: who was watched until now. turn: 1 the next one, -1 the one before, 0 stay
-- as long as that one stands.
function Spectate.choose(fighters: { [number]: any }, own: number, current: number?, turn: number): number?
	local list: { { id: number, player: boolean } } = {}
	for id, f in fighters do
		if id ~= own and f.alive then
			table.insert(list, { id = id, player = f.kit.name == "Player" })
		end
	end
	if #list == 0 then
		return nil
	end
	table.sort(list, function(a: { id: number, player: boolean }, b: { id: number, player: boolean }): boolean
		if a.player ~= b.player then
			return a.player
		end
		return a.id < b.id
	end)
	for i, one in list do
		if one.id == current then
			return list[(i - 1 + turn) % #list + 1].id
		end
	end
	return list[1].id
end

return Spectate
