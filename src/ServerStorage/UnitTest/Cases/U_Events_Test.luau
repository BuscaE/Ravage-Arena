-- What an arena does of its own: when it comes, how it is told, and where its stones fall. Bodies and stones are marks on paper; the
-- ground is that of the real layouts.
return function(t)
	local expect = t.expect
	local Lab = game:GetService("ServerStorage").VoxelLab
	local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
	local Configure, Grid = require(Lab.Arenas.Configure), require(Lab.Arenas.Grid)
	local Endless, Events = require(Lab.Modes.Endless), require(Lab.Modes.Events)
	local Difficulty, Venue = require(Lab.Modes.Difficulty), require(Lab.Modes.Venue)
	local DT = 1 / 20

	t.test("events: every arena's own has its words, a place it comes from, and an end", function()
		local named = 0
		for _, d in Venue.ARENAS do
			if d.event then
				named += 1
				expect.truthy(Events.KINDS[d.event.id], d.event.id); expect.truthy(SessionModel.EVENTS[d.event.id], d.event.id)
			end
		end
		for id, kind in Events.KINDS do expect.truthy(kind.seconds >= 10 and kind.seconds <= 30, id) end
		expect.truthy(named > 0)
		return `{named} of {#Venue.ARENAS} arenas have one`
	end)

	t.test("events: only in the third wave of an arena, never beside a great opponent, not where it is to be easy, and not every time", function()
		local came = 0
		for seed = 1, 200 do
			came += if Events.comes("Engine", 3, false, 0.5, seed) then 1 else 0
			expect.equal(Events.comes("Engine", 3, false, 0.5, seed), Events.comes("Engine", 3, false, 0.9, seed), "settled by the arena")
			for nth = 1, 5 do expect.truthy(nth == 3 or not Events.comes("Engine", nth, false, 1, seed)) end
			expect.equal(Events.comes("Engine", 3, true, 1, seed), false); expect.equal(Events.comes("Engine", 3, false, 0.1, seed), false); expect.equal(Events.comes(nil, 3, false, 1, seed), false)
		end
		expect.truthy(came > 110 and came < 170, `{came} of 200`)
		-- the first arena of an easy run has none, whatever else
		expect.truthy(Difficulty.all.Easy.danger(3) < Events.LEAST); expect.truthy(Difficulty.all.Normal.danger(3) >= Events.LEAST)
		return `{came} of 200`
	end)

	-- where: who is there. full: no room for a stone beside this one.
	local function engine(where, full)
		local W = { clock = 0, stones = {}, shown = {} }
		local event = Events.new("Engine", {
			bodies = function() return where end,
			stone = function(at)
				if full and full(at) then return false end
				table.insert(W.stones, { clock = W.clock, at = at }); return true
			end,
		}, Random.new(5))
		for _ = 1, 60 / DT do
			W.clock += DT
			if event:step(DT) then table.insert(W.shown, { clock = W.clock, shown = event:shown() }) end
		end
		return W
	end

	t.test("events: the old engine is told four seconds ahead and throws eight stones, no two marks at once, at the players in turn and every third at an opponent", function()
		local a, b, foe, other = { id = "a", player = true, at = Vector3.new(1, 0, 0) }, { id = "b", player = true, at = Vector3.new(2, 0, 0) }, { id = "x", player = false, at = Vector3.new(3, 0, 0) }, { id = "y", player = false, at = Vector3.new(4, 0, 0) }
		local W = engine({ foe, a, other, b })
		expect.equal(#W.shown, 2, "told, and over")
		expect.near(W.shown[1].clock, Events.LATER, 0.1); expect.near(W.shown[1].shown.starts, Events.WARNING, 0.1); expect.near(W.shown[1].shown.ends, Events.WARNING + 25, 0.1)
		expect.equal(W.shown[2].shown, nil); expect.near(W.shown[2].clock, Events.LATER + Events.WARNING + 25, 0.1)
		expect.equal(#W.stones, 8); expect.truthy(W.stones[1].clock >= Events.LATER + Events.WARNING - 0.01)
		local at = {}
		for i, stone in W.stones do
			at[stone.at.X] = (at[stone.at.X] or 0) + 1
			expect.equal(stone.at.X >= 3, i % 3 == 0, `stone {i}`)
			if i > 1 then expect.truthy(stone.clock - W.stones[i - 1].clock >= 2.5, "the last one is down before the next is marked") end
			expect.truthy(stone.clock <= W.shown[2].clock - 2.5, "none comes after the end")
		end
		expect.equal(at[1], 3); expect.equal(at[2], 3); expect.equal(at[3], 1); expect.equal(at[4], 1)
	end)

	t.test("events: who stands where no stone can fall is passed over, and with nobody there is none", function()
		local a, foe = { id = "a", player = true, at = Vector3.new(1, 0, 0) }, { id = "x", player = false, at = Vector3.new(3, 0, 0) }
		local W = engine({ a, foe }, function(at) return at.X < 2 end)
		expect.equal(#W.stones, 8); for _, stone in W.stones do expect.equal(stone.at.X, 3) end
		expect.equal(#engine({}).stones, 0); expect.equal(#engine({ a }, function() return true end).stones, 0)
		expect.equal(#engine({ a }).stones, 8, "with nobody else all are for the only one")
	end)

	t.test("events: a stone falls near whoever it is meant for, on ground that is even, with its mark flat on it", function()
		local places, none, far, lean, out = 0, 0, 0, 0, {}
		for _, d in Venue.ARENAS do
			if not d.event or d.event.id ~= "Engine" then continue end
			for _, layout in d.layouts do
				local c = Configure.of(d, layout.name); local grid = Grid.new(c)
				local here, missed = 0, 0
				for n = 1, grid.count, 7 do
					if grid.edge[n] or grid.room[n] < 1.1 then continue end
					local at = Vector3.new(grid.x[n], grid.y[n], grid.z[n])
					local spot = Events.spot(grid, at, 7, d.event.from)
					here += 1
					if not spot then missed += 1; continue end
					far = math.max(far, ((spot.Position - at) * Vector3.new(1, 0, 1)).Magnitude); lean = math.max(lean, math.deg(math.acos(spot.UpVector.Y)))
					expect.truthy(spot.LookVector:Dot((d.event.from - spot.Position).Unit) > 0.5, "its front looks to where it comes from")
					expect.near(spot.RightVector:Cross(spot.UpVector):Dot(-spot.LookVector), 1, 0.01)
					-- all of the mark lies on the ground: nowhere deeper than a step in it, or as high over it
					for _, m in grid:inside(CFrame.new(spot.X, spot.Y - 4, spot.Z), Vector3.new(6, 8, 6)) do
						local off = spot:PointToObjectSpace(Vector3.new(grid.x[m], grid.y[m], grid.z[m])).Y
						expect.truthy(math.abs(off) < 0.6, `{layout.name}: {off} studs off the ground`)
					end
				end
				places += here; none += missed
				table.insert(out, `{layout.name} {math.round(100 * missed / here)} %`)
				expect.truthy(missed / here < 0.25, `{layout.name}: {missed} of {here} places are out of its reach`)
			end
		end
		expect.truthy(far <= 7.1, `{far}`)
		return `{places} places; out of its reach: {table.concat(out, ", ")}; at most {far} studs away, leaning {lean} degrees`
	end)

	t.test("events: in a run it is told to everybody, goes with the fight, and the waves go on as ever", function()
		local clock, there, thrown, stopped, told = 0, {}, 0, 0, 0
		local run
		run = Endless.new({ players = function() return { { id = 1, alive = true } } end, told = function() told += 1 end }, {
			next = function(wave) return { wave = wave, title = "", comers = { { kind = "Raider" } }, boss = false, entrances = 1, together = 5 } end,
			enter = function() local o = { stands = true }; table.insert(there, o); return o end, stands = function(o) return o.stands end, leave = function(o) o.stands = false end,
			mend = function() end, clean = function() end, begin = function() stopped = 0 end, ended = function() stopped += 1 end,
			event = function(fight)
				return if fight.wave ~= 2 then nil else Events.new("Engine", { bodies = function() return { { id = 1, player = true, at = Vector3.zero } } end, stone = function() thrown += 1; return true end }, Random.new(1))
			end,
		}, 3)
		local function till(phase, wave) for _ = 1, 4000 do if run.state.phase == phase and run.state.wave == wave then return true end; clock += DT; run:step(DT) end; return false end
		local function pass(seconds) for _ = 1, seconds / DT do run:step(DT) end end
		local function fall() for _, o in there do o.stands = false end end
		expect.truthy(till("Fight", 1)); pass(12); expect.equal(run.state.event, nil); fall()
		expect.truthy(till("Fight", 2)); expect.equal(run.state.event, nil, "not yet"); pass(Events.LATER + 0.2)
		expect.equal(run.state.event.id, "Engine"); expect.near(run.state.event.starts, Events.WARNING, 0.3); expect.equal(thrown, 0)
		pass(10); expect.truthy(thrown >= 2)
		fall(); run:step(DT); run:step(DT); expect.equal(run.state.phase, "Won"); expect.equal(run.state.event, nil, "it is over with the fight"); expect.equal(stopped, 1)
		local before = thrown; pass(2); expect.equal(thrown, before)
		expect.truthy(till("Fight", 3)); pass(12); expect.equal(run.state.event, nil); expect.equal(thrown, before)
		expect.truthy(told > 5)
	end)

	t.test("events: over the wire and back", function()
		local s = SessionModel.read({ Stage = "Match", Phase = "Fight", Mode = "Endless" })
		expect.equal(s.course.event, nil)
		s.course.event = { id = "Engine", at = 1004, ends = 1029 }
		local back = SessionModel.read(SessionModel.write(s))
		expect.equal(back.course.event.id, "Engine"); expect.equal(back.course.event.at, 1004); expect.equal(back.course.event.ends, 1029)
	end)
end
