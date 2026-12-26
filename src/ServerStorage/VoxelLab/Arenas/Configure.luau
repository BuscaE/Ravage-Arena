--!strict
-- From an arena to what is played in it. Pure.

local Schema = require(script.Parent.Schema)

local Configure = {}

type Choice = { seed: number, danger: number, traps: { Schema.Trap }, trapSet: string, entrances: { string } }

local function joined(a: { any }, b: { any }?): { any }
	local out = table.clone(a)
	if b then
		table.move(b, 1, #b, #out + 1, out)
	end
	return out
end

local function made(definition: Schema.Definition, layout: Schema.Layout, choice: Choice): Schema.Configuration
	local open, closed = {}, {}
	for _, e in definition.entrances do
		table.insert(if table.find(choice.entrances, e.id) then open else closed, e)
	end
	return {
		arena = definition.name, layout = layout.name, title = layout.title, seed = choice.seed, danger = choice.danger, light = definition.light,
		items = joined(definition.items, layout.items), obstacles = layout.obstacles, ground = layout.ground or definition.ground,
		traps = choice.traps, trapSet = choice.trapSet, entrances = open, closed = closed,
		starts = layout.starts, duel = layout.duel, within = definition.within, edge = definition.edge or "Fence",
	}
end

local function layoutOf(definition: Schema.Definition, name: string?): Schema.Layout
	for _, layout in definition.layouts do
		if layout.name == name or name == nil then
			return layout
		end
	end
	error(`{definition.name} has no layout {name}`)
end

-- A layout as it was drawn: its plain set of traps, its first group of entrances. name: nil: the first one.
function Configure.of(definition: Schema.Definition, name: string?): Schema.Configuration
	local layout = layoutOf(definition, name)
	local set = layout.traps[1]
	return made(definition, layout, { seed = 0, danger = set.danger, traps = set.of, trapSet = set.name, entrances = layout.entrances[1] })
end

return Configure
