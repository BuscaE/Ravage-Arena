--!strict
-- Who has done what in a match. Kept by UserId, so that somebody who loses the connection and comes back goes on where they
-- were. Pure.

export type Entry = {
	id: number, name: string, kills: number, monsters: number, helped: number, falls: number, rounds: number,
	limbs: number, -- of others, that it has made useless
	parries: number,
}
type Fields = { entries: { [number]: Entry }, order: { number }, wounds: { [any]: { [number]: boolean } } }

local Tally = {}
Tally.__index = Tally
export type Tally = typeof(setmetatable({} :: Fields, Tally))

-- Opponents that count as monsters.
Tally.MONSTERS = table.freeze({ Ravager = true, Stalker = true, Colossus = true }) :: { [string]: boolean }

function Tally.new(): Tally
	return setmetatable({ entries = {}, order = {}, wounds = {} } :: Fields, Tally)
end

function Tally.enter(self: Tally, id: number, name: string): Entry
	local e = self.entries[id]
	if not e then
		e = { id = id, name = name, kills = 0, monsters = 0, helped = 0, falls = 0, rounds = 0, limbs = 0, parries = 0 }
		self.entries[id] = e
		table.insert(self.order, id)
	end
	return e
end

-- body: whatever stands for the one who was wounded, the same thing as in fell.
function Tally.wounded(self: Tally, body: any, by: number)
	local list = self.wounds[body] or {}
	self.wounds[body] = list
	list[by] = true
end

-- by has taken so many limbs of somebody.
function Tally.maimed(self: Tally, by: number, limbs: number)
	local e = self.entries[by]
	if e then
		e.limbs += limbs
	end
end

function Tally.parried(self: Tally, by: number)
	local e = self.entries[by]
	if e then
		e.parries += 1
	end
end

-- A body has fallen. player: UserId, if it was one's. kind: the opponent's. by: UserId of who gets it. Everybody else who has
-- wounded it has helped.
function Tally.fell(self: Tally, body: any, player: number?, kind: string?, by: number?)
	local own = if player then self.entries[player] else nil
	if own then
		own.falls += 1
	end
	local striker = if by and by ~= player then self.entries[by] else nil
	if striker then
		striker.kills += 1
		striker.monsters += if kind and Tally.MONSTERS[kind] then 1 else 0
	end
	for id in self.wounds[body] or {} do
		local e = self.entries[id]
		if e and id ~= by and id ~= player then
			e.helped += 1
		end
	end
	self.wounds[body] = nil
end

return Tally
