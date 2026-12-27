--!strict
-- Which arena comes next, and what was played lately. Pure: the caller keeps the history.

local Schema = require(script.Parent.Schema)

local Rotation = {}

Rotation.EVERY = 5 -- waves in one arena
local KEPT = 40 -- entries of the history: each of the layouts three times, or what stood in it would be forgotten before it comes again

-- Does a new arena come after this wave?
function Rotation.due(wave: number, every: number?): boolean
	return wave > 0 and wave % (every or Rotation.EVERY) == 0
end

-- The history with what is played now at its end; the old one stays as it is.
function Rotation.note(history: { Schema.Played }, c: Schema.Configuration): { Schema.Played }
	local ids = {}
	for i, e in c.entrances do
		ids[i] = e.id
	end
	local out = table.clone(history)
	table.insert(out, { arena = c.arena, layout = c.layout, trapSet = c.trapSet, entrances = ids, props = c.props })
	while #out > KEPT do
		table.remove(out, 1)
	end
	return out
end

-- Never the arena of the last time if there is another, and rather one that was not played for long.
function Rotation.next(definitions: { Schema.Definition }, seed: number, history: { Schema.Played }): Schema.Definition
	assert(definitions[1], "no arenas")
	local random = Random.new(seed)
	local function age(name: string): number
		for i = #history, 1, -1 do
			if history[i].arena == name then
				return #history - i
			end
		end
		return #history + 1
	end
	local oldest = -1
	local list: { Schema.Definition } = {}
	for _, d in definitions do
		local a = age(d.name)
		if a > oldest then
			oldest = a
			list = { d }
		elseif a == oldest then
			table.insert(list, d)
		end
	end
	if #list == 1 and #definitions > 2 then -- not always in the same order: sometimes the second oldest
		local second = -1
		local other: Schema.Definition? = nil
		for _, d in definitions do
			local a = age(d.name)
			if d ~= list[1] and a > second then
				second = a
				other = d
			end
		end
		if other and second > 0 and random:NextNumber() < 0.35 then
			return other
		end
	end
	return list[random:NextInteger(1, #list)]
end

return Rotation
