-- Which arena a match gets: what is wished for, that it fits, and that it is not the same one again.
return function(t)
	local expect = t.expect
	local Modes = game:GetService("ServerStorage").VoxelLab.Modes
	local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
	local Difficulty, Venue, Waves = require(Modes.Difficulty), require(Modes.Venue), require(Modes.Waves)

	t.test("venue: a run: another layout every time, as dangerous as the wave allows, with room and gates for those who come", function()
		local venue, seen, worst = Venue.new(3), {}, 0
		local match = SessionModel.describe({ kind = "open", mode = "Endless", difficulty = "Normal" }, nil, 1)
		local source, profile = Waves.new("Normal", 11), Difficulty.all.Normal
		local last
		for wave = 1, 1 + 11 * profile.rotate, profile.rotate do
			local wish = Venue.wish(match, wave, source, Random.new(1))
			expect.near(wish.danger, profile.danger(wave), 1e-6)
			for w = wave, wave + profile.rotate - 1 do expect.truthy(source(w, 4).entrances <= wish.entrances) end
			local t0 = os.clock(); local c = venue:pick(match, wave, source); worst = math.max(worst, os.clock() - t0)
			expect.truthy(c.layout ~= last, `{c.layout} twice`); expect.truthy(c.danger <= wish.danger + 1e-6 or #c.traps == 0); last = c.layout
			seen[c.layout] = (seen[c.layout] or 0) + 1
		end
		local names = {}
		for name in seen do table.insert(names, name) end
		expect.truthy(#names >= 3, table.concat(names, " "))
		return string.format("%s; the slowest choice took %.0f ms", table.concat(names, " "), worst * 1000)
	end)

	t.test("venue: a duel is played where neither has the better end, and without dangers unless they want them; free for all has them", function()
		local venue = Venue.new(5)
		local duel = SessionModel.describe({ kind = "open", mode = "Duel" }, nil, 1); expect.equal(duel.hazards, false)
		for _ = 1, 12 do local c = venue:pick(duel, 1); expect.equal(#c.duel, 2, c.layout); expect.equal(#c.traps, 0, c.layout) end
		local risky, all = 0, SessionModel.describe({ kind = "open", mode = "FreeForAll" }, nil, 1)
		for _ = 1, 12 do risky += #venue:pick(all, 1).traps end
		expect.truthy(risky > 5, `{risky} traps in twelve`)
	end)

	t.test("venue: the arena that was voted for; one alone is no choice; an unknown one is any", function()
		local one = Venue.ARENAS[1]; local other = table.clone(one); other.name, other.title = "Other", "The Other"
		expect.equal(#Venue.new(1, { one }):choices(), 0)
		local venue = Venue.new(1, { one, other }); expect.equal(#venue:choices(), 2); expect.equal(venue:titled("Other"), "The Other")
		local match = SessionModel.describe({ kind = "open", mode = "FreeForAll" }, nil, 1)
		for _ = 1, 3 do expect.equal(venue:pick(match, 1, nil, "Other").arena, "Other") end
		expect.equal(venue:pick(match, 1, nil, nil).arena, one.name, "not the same again"); expect.equal(venue:pick(match, 1, nil, "Nowhere").arena, "Other")
	end)

	t.test("venue: every layout can be asked for by its name, whichever arena it is in; a wrong name says which there are", function()
		local seen, count = {}, 0
		for _, definition in Venue.ARENAS do
			for _, layout in definition.layouts do
				expect.equal(seen[layout.name], nil, `{layout.name} is there twice`); seen[layout.name] = true; count += 1
				local c = Venue.drawn(layout.name); expect.equal(c.layout, layout.name); expect.equal(c.arena, definition.name)
			end
		end
		expect.equal(Venue.drawn().layout, Venue.ARENAS[1].layouts[1].name)
		local ok, why = pcall(Venue.drawn, "Nowhere"); expect.equal(ok, false)
		for name in seen do expect.truthy(string.find(why, name, 1, true), `{name} in "{why}"`) end
		return `{count} layouts`
	end)

	t.test("venue: from the lines in the output the same can be drawn again", function()
		local Configure, Rotation = require(Modes.Parent.Arenas.Configure), require(Modes.Parent.Arenas.Rotation)
		local lines, drawn = {}, {}
		local venue = Venue.new(8, nil, function(line) table.insert(lines, line) end)
		local source = Waves.new("Hard", 4)
		for i, mode in { "Endless", "FreeForAll", "Duel", "Endless", "FreeForAll", "Endless", "Duel", "Endless", "Endless", "FreeForAll" } do
			drawn[i] = venue:pick(SessionModel.describe({ kind = "open", mode = mode, difficulty = "Hard" }, nil, 1), i * 3, source)
		end
		local history = {}
		for i, c in drawn do
			local arena, layout, seed, danger, entrances, largest, duel = lines[i]:match("(%a+), (%a+), seed (%d+); wish: danger ([%d%.]+), entrances (%d+), largest ([%d%.]+)(,? ?%a*);")
			expect.truthy(arena, lines[i])
			local definition
			for _, d in Venue.ARENAS do definition = if d.name == arena then d else definition end
			local again = Configure.pick(definition, tonumber(seed), history, { danger = tonumber(danger), entrances = tonumber(entrances), largest = tonumber(largest), duel = duel == ", duel" or nil })
			expect.equal(again.layout, layout)
			local function ids(of) local out = {}; for k, one in of do out[k] = one.id end; return table.concat(out, " ") end
			expect.equal(ids(again.traps), ids(c.traps), lines[i]); expect.equal(ids(again.entrances), ids(c.entrances), lines[i])
			expect.equal(table.concat(again.props, " "), table.concat(c.props, " "), lines[i]); expect.truthy(lines[i]:find(table.concat(c.props, " "), 1, true))
			expect.truthy(lines[i]:find(ids(c.traps), 1, true) and lines[i]:find(ids(c.entrances), 1, true), "and one can read what they are")
			history = Rotation.note(history, again)
		end
		return lines[1]
	end)

	t.test("venue: which arena comes says nothing about how it is laid out: on the first server as on any other", function()
		local seen = {}
		for server = 1, 400 do
			local definition, seed = Venue.new(server):draw()
			local quarters = seen[definition.name] or {}; seen[definition.name] = quarters
			quarters[Random.new(seed):NextInteger(1, 4)] = true -- the first thing that is drawn from it is the layout
		end
		for _, definition in Venue.ARENAS do
			for quarter = 1, 4 do expect.truthy((seen[definition.name] or {})[quarter], `{definition.name}, {quarter}`) end
		end
	end)
end
