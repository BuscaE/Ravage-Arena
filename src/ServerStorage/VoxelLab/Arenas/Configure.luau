--!strict
-- From an arena to what is played in it: one of its layouts, some of the traps of one of its sets, one of its groups of entrances, and
-- something on each of its plots. The same seed, history and wish always give the same one. Pure.

local Check = require(script.Parent.Check)
local Footprint = require(script.Parent.Footprint)
local Grid = require(script.Parent.Grid)
local Schema = require(script.Parent.Schema)

-- attempts: how often it was drawn. plain: nothing drawn could be played, so it is the layout as it was made by hand, or without traps if
-- not even that can be played. faults: of all that was
-- thrown away.
export type Report = { attempts: number, plain: boolean, faults: { Check.Fault } }

local Configure = {}

Configure.NONE = "None" -- name of the set where there is no trap, because none is as harmless as wished or none can be played
local NOTHING: Schema.TrapSet = { name = Configure.NONE, of = {}, least = 0, most = 0, danger = 0 }
local TRIES = 20
local MIRROR = 0.5 -- studs, as in Check
-- What can be walked on is the dear part of a check, and only pits and holes change it from one choice of a layout to the next: so it is
-- reckoned once for each choice of them. Only to be read, and only for its ground.
local grounds: { [Schema.Layout]: { [string]: Grid.Grid } } = {}
local BIG = 2 -- radius from which a body needs a waiting place for the large
-- Studs. What is so high is seen over everything; what is higher than a man (OVER) and so wide hides him; round what is so long one has to go.
local HIGH, OVER, WIDE, LONG = 10, 6, 8, 16
local AGAIN = 12 -- times something else is drawn for the plots if everything large stands as it did the time before

type Choice = { seed: number, danger: number, traps: { Schema.Trap }, trapSet: string, entrances: { string }, stands: Stands }
-- What stands on the plots: names as in Schema.Configuration.props.
type Stands = { props: { string }, obstacles: { Schema.Obstacle }, ground: { Schema.Slab }, items: { Schema.Item } }
type Offer = { props: Schema.Props, mirrored: boolean }

local function joined(a: { any }, b: { any }?): { any }
	local out = table.clone(a)
	if b then
		table.move(b, 1, #b, #out + 1, out)
	end
	return out
end

local function nothing(): Stands
	return { props = {}, obstacles = {}, ground = {}, items = {} }
end

-- Is one of the holes in the ground there, open or shut?
local function overHole(plot: Schema.Plot): boolean
	return plot.of[1].ground ~= nil
end

-- The ground with what closes the pits and holes that are not in this game.
local function groundOf(definition: Schema.Definition, layout: Schema.Layout, traps: { Schema.Trap }, lids: { Schema.Slab }): { Schema.Slab }?
	local ground = layout.ground or definition.ground
	if #lids > 0 then
		ground = joined(assert(ground, `{layout.name} has a hole and no ground`), lids)
	end
	local taken: { [string]: boolean } = {}
	for _, trap in traps do
		taken[trap.id] = true
	end
	local plugs: { [string]: Schema.Slab } = {} -- a pit may be in several sets
	for _, set in layout.traps do
		for _, trap in set.of do
			if trap.plug and not taken[trap.id] and not plugs[trap.id] then
				plugs[trap.id] = trap.plug
				ground = joined(assert(ground, `{layout.name} has a pit and no ground`), { trap.plug })
			end
		end
	end
	return ground
end

local function made(definition: Schema.Definition, layout: Schema.Layout, choice: Choice): Schema.Configuration
	local open, closed = {}, {}
	for _, e in definition.entrances do
		table.insert(if table.find(choice.entrances, e.id) then open else closed, e)
	end
	return {
		arena = definition.name, layout = layout.name, title = layout.title, seed = choice.seed, danger = choice.danger, light = definition.light,
		items = joined(joined(definition.items, layout.items), choice.stands.items), obstacles = joined(layout.obstacles, choice.stands.obstacles), ground = groundOf(definition, layout, choice.traps, choice.stands.ground),
		traps = choice.traps, trapSet = choice.trapSet, props = choice.stands.props, entrances = open, closed = closed,
		starts = layout.starts, duel = layout.duel, within = definition.within, edge = definition.edge or "Fence", event = definition.event,
	}
end

local function ground(c: Schema.Configuration, layout: Schema.Layout, breathe: (() -> ())?): Grid.Grid
	local pits = {}
	for _, trap in c.traps do
		if trap.plug then
			table.insert(pits, trap.id)
		end
	end
	for _, plot in layout.plots or {} do
		for _, name in if overHole(plot) then c.props else {} do
			if string.match(name, "^%a+") == plot.name then
				table.insert(pits, name)
			end
		end
	end
	table.sort(pits)
	local key, known = table.concat(pits, " "), grounds[layout] or {}
	grounds[layout] = known
	local grid = known[key] or Grid.new(c, breathe)
	known[key] = grid
	return grid
end

-- Seen in a mirror that stands along the way through the middle of a plot.
local function mirror(at: CFrame): CFrame
	local _, yaw = at:ToOrientation()
	return CFrame.new(-at.X, at.Y, at.Z) * CFrame.Angles(0, -yaw, 0)
end

local function put(out: Stands, plot: Schema.Plot, side: number, props: Schema.Props, mirrored: boolean)
	local at = CFrame.Angles(0, (side - 1) * 2 * math.pi / (plot.sides or 1), 0) * plot.at
	table.insert(out.props, `{plot.name}{side}={props.name}{if mirrored then "*" else ""}`)
	for _, item in props.of do
		local copy = table.clone(item)
		copy.at = at * (if mirrored then mirror(item.at) else item.at)
		table.insert(out.obstacles, copy)
	end
	for _, slab in props.ground or {} do
		table.insert(out.ground, { at = at * slab.at, size = slab.size, look = slab.look })
	end
	for _, item in props.items or {} do
		table.insert(out.items, { piece = item.piece, at = at * item.at })
	end
end

-- As the layout was drawn by hand: the first set on every plot.
local function first(layout: Schema.Layout): Stands
	local out = nothing()
	for _, plot in layout.plots or {} do
		for side = 1, plot.sides or 1 do
			put(out, plot, side, plot.of[1], false)
		end
	end
	return out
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
	return made(definition, layout, { seed = 0, danger = set.danger, traps = set.of, trapSet = set.name, entrances = layout.entrances[1], stands = first(layout) })
end

-- How many choices ago something was last taken: 0: the last time; more than all: never.
local function since(history: { Schema.Played }, is: (Schema.Played) -> boolean): number
	for i = #history, 1, -1 do
		if is(history[i]) then
			return #history - i
		end
	end
	return #history + 1
end

-- One of them by chance, those with more worth more likely.
local function drawn<T>(random: Random, list: { T }, worth: (T) -> number): T
	local sum, sums = 0, {}
	for i, item in list do
		sum += math.max(1e-3, worth(item))
		sums[i] = sum
	end
	local at = random:NextNumber() * sum
	for i, item in list do
		if at < sums[i] then
			return item
		end
	end
	return list[#list]
end

-- Traps as they are taken: singly, or for two duellists together with the like on the other side.
local function units(set: Schema.TrapSet, duel: boolean): { { Schema.Trap } }
	local out: { { Schema.Trap } } = {}
	local used: { [string]: boolean } = {}
	for _, trap in set.of do
		if used[trap.id] then
			continue
		end
		used[trap.id] = true
		local unit = { trap }
		if duel then
			local want = (CFrame.Angles(0, math.pi, 0) * trap.at).Position
			local found = (want - trap.at.Position).Magnitude <= MIRROR
			for _, other in set.of do
				if not found and not used[other.id] and other.kind == trap.kind and (other.at.Position - want).Magnitude <= MIRROR then
					used[other.id] = true
					table.insert(unit, other)
					found = true
				end
			end
			if not found then
				continue
			end
		end
		table.insert(out, unit)
	end
	return out
end

-- The danger of so many traps of a set.
local function dangerOf(set: Schema.TrapSet, count: number): number
	return if set.most > 0 then set.danger * count / set.most else set.danger
end

-- How many traps of a set can be taken without being more than is wished: at least `least`, and what its units add up to.
local function countsOf(set: Schema.TrapSet, wish: Schema.Wish): { number }
	local sums: { [number]: boolean } = { [0] = true }
	for _, unit in units(set, wish.duel == true) do
		for n = set.most - #unit, 0, -1 do
			sums[n + #unit] = sums[n + #unit] or sums[n]
		end
	end
	local out: { number } = {}
	for n = set.least, set.most do
		if sums[n] and dangerOf(set, n) <= wish.danger + 1e-6 then
			table.insert(out, n)
		end
	end
	return out
end

local function trapsFrom(random: Random, set: Schema.TrapSet, wish: Schema.Wish): { Schema.Trap }?
	local counts, list = countsOf(set, wish), units(set, wish.duel == true)
	local want = counts[random:NextInteger(1, #counts)]
	local out: { Schema.Trap } = {}
	while #out < want and #list > 0 do
		local unit = table.remove(list, random:NextInteger(1, #list)) :: { Schema.Trap }
		if #out + #unit <= want then
			table.move(unit, 1, #unit, #out + 1, out)
		end
	end
	return if #out >= set.least then out else nil
end

local function groupsFor(definition: Schema.Definition, layout: Schema.Layout, wish: Schema.Wish): { { string } }
	local fit: { { string } } = {}
	for _, group in layout.entrances do
		local large = wish.largest < BIG
		for _, e in definition.entrances do
			if table.find(group, e.id) then
				for _, w in e.waiting do
					large = large or w.large
				end
			end
		end
		if large then
			table.insert(fit, group)
		end
	end
	local out: { { string } } = {}
	for _, group in fit do
		if #group >= wish.entrances then
			table.insert(out, group)
		end
	end
	if #out == 0 then -- none has as many: those with the most
		local most = 0
		for _, group in fit do
			most = math.max(most, #group)
		end
		for _, group in fit do
			if #group == most then
				table.insert(out, group)
			end
		end
	end
	return if #out > 0 then out else layout.entrances
end

local function same(a: { string }, b: { string }): boolean
	if #a ~= #b then
		return false
	end
	for _, id in a do
		if not table.find(b, id) then
			return false
		end
	end
	return true
end

-- The sides of a plot, together where they have to get the same: for two duellists those that lie opposite each other.
local function sidesOf(plot: Schema.Plot, duel: boolean): { { number } }
	local sides, out = plot.sides or 1, {}
	local half = if duel and sides % 2 == 0 then sides // 2 else sides
	for side = 1, half do
		out[side] = if half < sides then { side, side + half } else { side }
	end
	return out
end

-- Something for every plot. played: the times this layout was, newest last; what stood on that plot lately stands there again last of all.
-- No room comes out bare, and nobody is shut in: at most half of the sides of a plot and half of all together stay free, if not more of them
-- lie under a trap, and what closes a way does so on one side of the arena only, or, where the sides are not alike, in one place.
local function standsFor(random: Random, layout: Schema.Layout, traps: { Schema.Trap }, wish: Schema.Wish, played: { Schema.Played }): Stands
	local out = nothing()
	local closed: number?, free, places = nil, 0, 0
	for _, plot in layout.plots or {} do
		places += if overHole(plot) then 0 else plot.sides or 1
	end
	for _, plot in layout.plots or {} do
		local sides, bare, others, hole = plot.sides or 1, 0, 0, overHole(plot)
		local times: { [Schema.Props]: number } = {}
		local shares = false
		for _, props in plot.of do
			shares = shares or props.often ~= nil
		end
		local function may(props: Schema.Props, group: { number }): boolean
			if props.closes and (#group > 1 or (closed ~= nil and (closed ~= group[1] or sides == 1))) then
				return false
			elseif #props.of == 0 and not hole and (bare + #group > math.max(sides / 2, 1) or free + #group > math.max(places / 2, 1)) then
				return false
			elseif props ~= plot.of[1] and others + #group > sides - (plot.keeps or 0) then
				return false
			end
			return (times[props] or 0) + #group <= (props.most or sides)
		end
		-- what can stand there without a trap striking it. any: something can, and it is not free anyway.
		local groups: { { sides: { number }, offers: { Offer }, any: boolean } } = {}
		for i, group in sidesOf(plot, wish.duel == true) do
			groups[i] = { sides = group, offers = {}, any = false }
			for _, props in plot.of do
				for _, mirrored in if props.mirror then { false, true } else { false } do
					local try = nothing()
					for _, side in group do
						put(try, plot, side, props, mirrored)
					end
					local clear = true
					for _, trap in traps do
						clear = clear and not Check.covers(try.obstacles, trap)
					end
					if clear then
						table.insert(groups[i].offers, { props = props, mirrored = mirrored })
						groups[i].any = groups[i].any or hole or #props.of > 0
					end
				end
			end
		end
		local chosen: { [number]: Offer } = {}
		while #groups > 0 do
			-- not in order, because the first has the most to choose from; but those that stay free anyway count before all others
			local next_ = random:NextInteger(1, #groups)
			for i, one in groups do
				next_ = if one.any then next_ else i
			end
			local taken = table.remove(groups, next_) :: { sides: { number }, offers: { Offer }, any: boolean }
			local group, list = taken.sides, {} :: { Offer }
			for _, offer in taken.offers do
				if may(offer.props, group) then
					table.insert(list, offer)
				end
			end
			local own = `{plot.name}{group[1]}=`
			local empty = plot.of[1] -- traps strike wherever something could stand: they are what is there this time
			for _, props in plot.of do
				empty = if #props.of == 0 and not hole then props else empty
			end
			local one = if #list == 0 then { props = empty, mirrored = false } else drawn(random, list, function(c: Offer): number
				if shares then
					return (c.props.often or 1) / (if c.props.mirror then 2 else 1)
				end
				local name = own .. c.props.name
				-- mirrored it is something else, but not something new
				local either = since(played, function(p) return table.find(p.props, name) ~= nil or table.find(p.props, name .. "*") ~= nil end)
				local same = since(played, function(p) return table.find(p.props, name .. (if c.mirrored then "*" else "")) ~= nil end)
				return either * either * (1 + same) / (if c.props.mirror then 2 else 1)
			end)
			for _, side in group do
				chosen[side] = one
			end
			closed = if one.props.closes then group[1] else closed
			local without = if #one.props.of == 0 and not hole then #group else 0
			bare += without
			free += without
			others += if one.props ~= plot.of[1] then #group else 0
			times[one.props] = (times[one.props] or 0) + #group
		end
		for side, one in ipairs(chosen) do
			put(out, plot, side, one.props, one.mirrored)
		end
	end
	return out
end

-- Whether one sees it from where one begins, without looking for it: somebody is hidden behind it, or has to go round it.
function Configure.large(props: Schema.Props): boolean
	for _, item in props.of do
		for _, box in Footprint.of(item.piece) do
			local top, long = box.at.Y + box.size.Y / 2, math.max(box.size.X, box.size.Z)
			if top >= HIGH or (top >= OVER and long >= WIDE) or long >= LONG then
				return true
			end
		end
	end
	return props.closes == true or (props.ground ~= nil and #props.ground > 0)
end

-- Whether something large stands on a plot now that did not the time before, or the other way round. Where holes can be shut, they are what
-- one knows the place by: then it is other holes, and nothing else counts.
function Configure.differs(layout: Schema.Layout, now: { string }, before: { string }): boolean
	local holes = false
	for _, plot in layout.plots or {} do
		holes = holes or overHole(plot)
	end
	for _, plot in layout.plots or {} do
		for _, props in if overHole(plot) == holes then plot.of else {} do
			for side = 1, if Configure.large(props) then plot.sides or 1 else 0 do
				local name = `{plot.name}{side}={props.name}`
				local function has(list: { string }): boolean
					return table.find(list, name) ~= nil or table.find(list, name .. "*") ~= nil
				end
				if has(now) ~= has(before) then
					return true
				end
			end
		end
	end
	return false
end

-- history: newest last (Rotation.note). options: as in Check; with breathe (ArenaPlace.pacer) it has to run in a thread of its own.
function Configure.pick(definition: Schema.Definition, seed: number, history: { Schema.Played }, wish: Schema.Wish, options: Check.Options?): (Schema.Configuration, Report)
	local random = Random.new(seed)
	local here: { Schema.Played } = {}
	for _, played in history do
		if played.arena == definition.name then
			table.insert(here, played)
		end
	end
	local function age(is: (Schema.Played) -> boolean): number
		return since(here, is)
	end

	local layouts: { Schema.Layout } = {}
	for _, layout in definition.layouts do
		if (layout.duel or not wish.duel) and (wish.layout or layout.name) == layout.name then
			table.insert(layouts, layout)
		end
	end
	assert(layouts[1], `{definition.name} has no layout {wish.layout or "for two"}`)
	local fresh: { Schema.Layout } = {}
	for _, layout in layouts do
		if age(function(p) return p.layout == layout.name end) > 0 then
			table.insert(fresh, layout)
		end
	end
	local layout = drawn(random, if #fresh > 0 then fresh else layouts, function(l: Schema.Layout)
		return age(function(p) return p.layout == l.name end)
	end)

	local o: Check.Options = options or {}
	local played: { Schema.Played } = {}
	for _, p in here do
		if p.layout == layout.name then
			table.insert(played, p)
		end
	end
	local function faultsOf(c: Schema.Configuration): { Check.Fault }
		return Check.faults(c, wish, { like = ground(c, layout, o.breathe), kind = o.kind, breathe = o.breathe })
	end
	local report: Report = { attempts = 0, plain = false, faults = {} }
	local groups = groupsFor(definition, layout, wish)
	local sets: { Schema.TrapSet }, quiet: { Schema.TrapSet } = {}, {} -- those of which some traps are as wished; those without any
	for _, set in layout.traps do
		local counts = countsOf(set, wish)
		if #counts > 0 then
			table.insert(if counts[#counts] > 0 then sets else quiet, set)
		end
	end
	if #sets == 0 then -- an arena without traps is for those who wish for so little danger
		sets = quiet
	end
	local wished = #sets > 0
	if not wished then
		sets = { NOTHING }
	end
	for _ = 1, TRIES do
		report.attempts += 1
		local set = drawn(random, sets, function(s: Schema.TrapSet)
			local near = 1 - math.abs(wish.danger - s.danger) -- as dangerous as it may be, more often than not
			return near * near * age(function(p) return p.layout == layout.name and p.trapSet == s.name end)
		end)
		local group = drawn(random, groups, function(g: { string })
			return age(function(p) return p.layout == layout.name and same(p.entrances, g) end) ^ 2
		end)
		local traps = trapsFrom(random, set, wish)
		if not traps then
			continue
		end
		local last, stands = played[#played], standsFor(random, layout, traps, wish, played)
		local other = not last or Configure.differs(layout, stands.props, last.props)
		for _ = 1, if other then 0 else AGAIN do
			if o.breathe then
				o.breathe()
			end
			stands = standsFor(random, layout, traps, wish, played)
			other = Configure.differs(layout, stands.props, last.props)
			if other then
				break
			end
		end
		if not other and report.attempts <= TRIES / 2 then
			continue -- these traps leave nothing else
		end
		local configuration = made(definition, layout, {
			seed = seed, danger = dangerOf(set, #traps), traps = traps, trapSet = set.name, entrances = group, stands = stands,
		})
		local faults = faultsOf(configuration)
		if #faults == 0 then
			return configuration, report
		end
		table.move(faults, 1, #faults, #report.faults + 1, report.faults)
	end
	-- As it was made by hand, if that is wanted and right, else without any trap.
	local set = layout.traps[1]
	local plain = made(definition, layout, { seed = seed, danger = set.danger, traps = set.of, trapSet = set.name, entrances = layout.entrances[1], stands = first(layout) })
	report.plain = true
	if wished and #faultsOf(plain) == 0 then
		return plain, report
	end
	local group = drawn(random, groups, function(g: { string })
		return age(function(p) return p.layout == layout.name and same(p.entrances, g) end) ^ 2
	end)
	return made(definition, layout, { seed = seed, danger = 0, traps = {}, trapSet = Configure.NONE, entrances = group, stands = first(layout) }), report
end

return Configure
