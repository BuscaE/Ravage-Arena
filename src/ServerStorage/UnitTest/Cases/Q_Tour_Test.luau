--!nocheck
-- Endless from every arena into every other, with the server script itself and nobody at a screen: five waves in the first one,
-- the change, a wave in the second. What the next arena is made of is used there: whoever comes, comes through its gates; the
-- player stands at one of its places; and every danger it has goes off and meets who stands in it.
-- Another SEED (tools/localtest) plays other layouts, traps and opponents. A part of it: tools/test.sh gives this module six.
return function(t)
	local expect, here = t.expect, t.here
	if not here or not here.serve then
		return
	end
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Protocol = require(game:GetService("ReplicatedStorage").VoxelNet.Protocol)
	local Venue, Difficulty = require(Lab.Modes.Venue), require(Lab.Modes.Difficulty)
	local FLAT, DT = Vector3.new(1, 0, 1), 1 / 30
	local function fmt(x) return string.format("%.0f", x) end
	local EVERY = Difficulty.all.Normal.rotate

	-- The first number from this one on with which a server plays `from` first and then `to`.
	local function chance(from, to, start)
		for n = start, start + 10000 do
			local venue = Venue.new(n)
			local first = venue:draw()
			table.insert(venue.history, { arena = first.name, layout = "", trapSet = "", entrances = {}, props = {} })
			if first.name == from and (venue:draw()).name == to then return n end
		end
		error(`nobody ever goes from {from} to {to}`, 0)
	end

	local function tour(from, to)
		local n = chance(from, to, here.first * 1000)
		here.seed(n)
		workspace:SetAttribute("Auto", "Endless")
		local G = here.serve(function() end)
		local net, scene, seen = G.net, G.scene, nil
		G.host.venue = Venue.new(n)
		local player = { Name = "a", DisplayName = "a", UserId = 1, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
		local reports = {}
		G.host.options.report = function(report) table.insert(reports, report) end
		local function phase() return net:GetAttribute("Phase") end
		local function own() return G.binding:fighterOf(player) end
		local function place(f) return f.character.now.frame.Position end
		local function run(seconds, until_)
			for _ = 1, math.round(seconds / DT) do
				G.step(DT)
				local f = own()
				if f and f ~= seen then seen = f; G.fire("Hello", player, Protocol.encodeSeen(f.id)) end -- its screen shows it
				if until_ and until_() then return true end
			end
			return until_ == nil
		end
		local function ready() G.fire("Session", player, { kind = "ready", yes = true }) end
		local function others()
			local out = {}
			for _, o in scene.director.opponents do if o.fighter and o.fighter.status.alive then table.insert(out, o.fighter) end end
			return out
		end
		local function win(wave)
			expect.truthy(run(40, function() return phase() == "Fight" end), `wave {wave}: {phase()}`); expect.equal(net:GetAttribute("Wave"), wave)
			expect.truthy(run(60, function()
				for _, f in others() do G.probe("fell", f.id) end
				return phase() ~= "Fight"
			end), `wave {wave} is won`)
			expect.equal(phase(), "Won"); ready()
			local r = reports[wave]; expect.equal(#reports, wave, "one report for each wave"); expect.equal(r.wave, wave); expect.equal(r.won and r.earned, true); expect.equal(r.counted, wave)
			expect.equal(#r.shares, 1); expect.equal(r.shares[1].stood, r.seconds); expect.equal(r.shares[1].blows + r.shares[1].hits + r.shares[1].felled, 0, "only stood there")
		end

		local ok, why = pcall(function()
			G.join(player); G.fire("Hello", player, Protocol.encodeHello())
			for wave = 1, EVERY do win(wave) end
			local old = scene.place
			expect.equal(old.configuration.arena, from)
			expect.truthy(run(60, function() return phase() == "Breath" end), "the arena changes"); run(0.2)
			local new, hazards = scene.place, scene.hazards
			expect.equal(new.configuration.arena, to); expect.equal(#old.solids, 0, "the old one is gone")
			local near = math.huge
			for _, start in new.starts do near = math.min(near, ((start.Position - place(own())) * FLAT).Magnitude) end
			expect.truthy(near < 0.5, `{near} studs from the nearest place`)

			-- those who come
			local came, inside = {}, 0
			expect.truthy(run(40, function()
				for _, f in others() do
					if not came[f] then
						local gate = math.huge
						for i, g in new.gates do
							local p = g.frame:PointToObjectSpace(place(f))
							if p.Z > 1 then gate = math.min(gate, (p * FLAT).Magnitude) end
						end
						expect.truthy(gate < 25, `{f.kitName} appears {gate} studs behind the nearest gate`)
						came[f] = true
					end
				end
				return phase() == "Fight"
			end), "they come"); expect.truthy(next(came) ~= nil, "somebody waits behind the bars")
			expect.truthy(run(12, function()
				inside = 0
				for f in came do inside += if new:within(place(f)) then 1 else 0 end
				for _, f in others() do expect.truthy(came[f] or not new:within(place(f)) , "nobody appears in the middle of it") ; came[f] = true end
				return inside > 0
			end), "and come in")
			expect.truthy(run(20, function()
				for f in came do if ((place(f) - place(own())) * FLAT).Magnitude < 14 then return true end end
				return not own().status.alive
			end), "and find the player")

			-- its dangers: somebody stands in each of them until it goes off. The others hold still, and the wave goes on
			local traps, bait, met = hazards.traps, {}, {}
			expect.truthy(#traps > 0, "no danger at all"); G.probe("calm")
			local function left() local n = 0; for _, trap in traps do n += if met[trap] then 0 else 1 end; return n end
			local i, second = 0, math.round(1 / DT)
			expect.truthy(run(45, function()
				for trap, b in bait do -- wounded, thrown or gone, while it was at work
					local f = b.fighter
					if trap.began and (not f.status.alive or f.character.structure.grid.count < b.whole or ((place(f) - b.at) * FLAT).Magnitude > 1) then met[trap] = true end
				end
				if i % second == 0 then
					G.binding:mend()
					for _, trap in traps do
						if met[trap] or trap.began or trap.gone then continue end
						local at = Vector3.new(0, trap.at.Position.Y, 0) + trap:areas()[1].at.Position * FLAT
						local b = bait[trap]
						if not b or b.fighter.character.structure.grid.count < b.whole or ((place(b.fighter) - at) * FLAT).Magnitude > 1 then -- that was another one
							if b then scene.director:remove(b.o) end
							local o = scene.director:add({ kind = "Gladiator", frame = CFrame.new(at) })
							bait[trap] = { o = o, fighter = o.fighter, at = at, whole = o.fighter.character.structure.grid.count }
						end
						if trap.when == "Struck" and i >= 6 * second then scene:struck({ kind = "Quake", point = trap.at.Position, direction = Vector3.yAxis, power = 1 }) end
					end
				end
				i += 1
				return left() == 0
			end) or left() == 0, (function() local names = {}; for _, trap in traps do if not met[trap] then table.insert(names, `{trap.id} ({trap.kind.name}, round {trap.round}, {trap.state})`) end end; return `nobody is met by {table.concat(names, ", ")}` end)())
			local kinds = {}; for _, trap in traps do table.insert(kinds, trap.kind.name) end
			return `{n}: {old.configuration.layout} to {new.configuration.layout}, {#new.gates} gates, {table.concat(kinds, ", ")}, {fmt(i * DT)} s`
		end)
		G.stop(); table.clear(here.walls); workspace:SetAttribute("Auto", nil)
		if not ok then error(why, 0) end
		return why
	end

	for _, from in Venue.ARENAS do
		for _, to in Venue.ARENAS do
			if from ~= to then
				t.test(`tour: {from.name} to {to.name}`, function() return tour(from.name, to.name) end)
			end
		end
	end
end
