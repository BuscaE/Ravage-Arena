-- Does everybody who comes find the player? The server script itself plays Endless in one layout; the player stands somewhere else in
-- every wave, and whoever comes is felled once it is near, or written down if it has not come after LONG seconds.
--   SEED=n "$LUNE" run tools/localtest.luau --script tools/reach.luau      about three minutes
-- SEED 1 to 13: one layout each, in the order of Venue.ARENAS; 14 to 26: the same with other places, traps and opponents. 101 to 113, 114 ...:
-- in every wave a great opponent, the Ravager, the Colossus and the Stalker by turns, and a Brute.
local WAVES, NEAR, LONG = 10, 9, 22 -- studs beyond the radius of the body; seconds from the first sight of it, behind its gate
local LAST = 3
local GREAT = { "Stalker", "Ravager", "Colossus" }
local DT, FLAT = 1 / 30, Vector3.new(1, 0, 1)

return function(here)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Protocol = require(game:GetService("ReplicatedStorage").VoxelNet.Protocol)
	local Configure, Venue = require(Lab.Arenas.Configure), require(Lab.Modes.Venue)
	local all = {}
	for _, d in Venue.ARENAS do
		for _, layout in d.layouts do
			local only = table.clone(d)
			only.layouts = { layout }
			table.insert(all, only)
		end
	end
	local great, number = here.first > 100, (here.first - 1) % 100
	local which, turn = all[number % #all + 1], number // #all
	if great then
		local Waves = require(Lab.Modes.Waves)
		local new = Waves.new
		Waves.new = function(...)
			local source = new(...)
			return function(wave, players)
				local fight = source(wave, players)
				local skill = fight.comers[1].skill
				fight.comers = { { kind = GREAT[wave % #GREAT + 1], elite = false, skill = skill }, { kind = "Brute", elite = false, skill = skill, personality = "Aggressive" } }
				fight.boss, fight.together, fight.entrances = true, 2, math.max(fight.entrances, 2)
				return fight
			end
		end
	end
	here.seed(5 + turn)
	workspace:SetAttribute("Auto", "Endless")
	local G = here.serve(function() end)
	local net, scene, random = G.net, G.scene, Random.new(9 + turn)
	local drawn, lost = 0, 0
	G.host.venue.pick = function(_, match, wave, source)
		drawn += 1
		return Configure.pick(which, drawn * 7 + 1 + turn * 1000, {}, Venue.wish(match, wave, source, Random.new(drawn)))
	end
	G.host.options.report = function(r) lost += r.lost or 0 end

	local player = { Name = "a", DisplayName = "a", UserId = 1, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
	local seen
	local function phase() return net:GetAttribute("Phase") end
	local function own() return G.binding:fighterOf(player) end
	local function place(f) return f.character.now.frame.Position end
	local function run(seconds, until_)
		for _ = 1, math.round(seconds / DT) do
			G.step(DT)
			local f = own()
			if f and f ~= seen then seen = f; G.fire("Hello", player, Protocol.encodeSeen(f.id)) end
			if until_() then return true end
		end
		return false
	end
	G.join(player); G.fire("Hello", player, Protocol.encodeHello())

	local came, slowest, falls, never, kinds = 0, 0, 0, {}, {}
	for wave = 1, WAVES do
		if not run(60, function() return phase() == "Fight" end) then error(`wave {wave} never begins: {phase()}`, 0) end
		local middle, spot, guard = scene.place.center.Position, scene.spots[random:NextInteger(1, #scene.spots)], G.binding.bound[player].guard
		local root = player.Character.HumanoidRootPart
		root.CFrame = CFrame.new(spot + Vector3.new(0, 3, 0)); root.Position = root.CFrame.Position
		guard:reset(root.CFrame.Position, G.now())
		local since, was, t, fallen = {}, {}, 0, false -- was: where it stood LAST seconds before it is written down
		run(120, function()
			t += DT
			G.binding:mend()
			local me = own()
			if not me or not me.status.alive then fallen = true; return true end
			if math.abs(t - 1) < DT / 2 then assert(((place(me) - spot) * FLAT).Magnitude < 2, "the player is not where it was put") end
			for _, o in scene.director.opponents do
				local f = o.fighter
				if not f or not f.status.alive then continue end
				since[f] = since[f] or t
				local took, near = t - since[f], ((place(f) - place(me)) * FLAT).Magnitude < NEAR + (f.character.kit.radius or 1)
				if took > LONG - LAST and not was[f] then was[f] = place(f) end
				if near then
					came, slowest = came + 1, math.max(slowest, took)
					kinds[f.kitName] = math.max(kinds[f.kitName] or 0, took)
				elseif took > LONG then
					local p, q, wants = place(f) - middle, place(me) - middle, o.brain and o.brain.move or Vector3.zero
					table.insert(never, string.format("\n  %s stands at %.1f %.1f %.1f, the player at %.1f %.1f %.1f; it wants to go %.2f %.2f (%s) and went %.1f studs in the last %d s", f.kitName, p.X, p.Y, p.Z, q.X, q.Y, q.Z, wants.X, wants.Z, o.brain and o.brain.state or "at its gate", ((place(f) - was[f]) * FLAT).Magnitude, LAST))
				end
				if near or took > LONG then G.probe("fell", f.id) end
			end
			return phase() ~= "Fight"
		end)
		if fallen then -- a leap from farther away than NEAR; the next run begins with wave 1
			falls += 1
			run(20, function() G.fire("Session", player, { kind = "again" }); return phase() ~= "Results" and own() ~= nil and own().status.alive end)
		else
			G.fire("Session", player, { kind = "ready", yes = true })
		end
	end
	G.stop()
	local each = {}
	for kind, took in kinds do
		table.insert(each, string.format("%s %.1f", kind, took))
	end
	table.sort(each)
	return string.format("%s: %d came, the slowest in %.1f s (%s); %d never%s; %d taken out, the player fell %d times", which.layouts[1].name, came, slowest, table.concat(each, ", "), #never, table.concat(never), lost, falls)
end
