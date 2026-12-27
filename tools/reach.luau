-- Does everybody who comes find the player, and does the fight then begin? The server script itself plays Endless in one layout; the
-- player stands somewhere else in every wave, every other time right behind a trap. Whoever comes is felled once it strikes within its
-- reach, or written down if it has not come after LONG seconds. Written down as well: every silence of more than QUIET seconds, in which
-- somebody is near (or as good as: ABOUT) and nobody strikes.
--   SEED=n "$LUNE" run tools/localtest.luau --script tools/reach.luau      about three minutes
-- SEED 1 to 13: one layout each, in the order of Venue.ARENAS; 14 to 26: the same with other places, traps and opponents. 101 to 113, 114 ...:
-- in every wave a great opponent, the Ravager, the Colossus and the Stalker by turns, and a Brute.
local WAVES, NEAR, LONG = 10, 9, 22 -- studs beyond the radius of the body; seconds from the first sight of it, behind its gate
local LAST = 3
local QUIET, ABOUT, BEHIND = 6, 5, 3.5 -- seconds; studs more than NEAR; studs from the edge of the trap to the player
local GREAT = { "Stalker", "Ravager", "Colossus" }
local DT, FLAT = 1 / 30, Vector3.new(1, 0, 1)

return function(here)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Protocol = require(game:GetService("ReplicatedStorage").VoxelNet.Protocol)
	local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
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

	-- Of the places to stand the one nearest to the far side of a trap that is not under it.
	local function behind(): Vector3
		local traps, best, least = scene.hazards.traps, nil, math.huge
		local trap = #traps > 0 and traps[random:NextInteger(1, #traps)]
		for _, spot in scene.spots do
			local gap = trap and math.huge or random:NextNumber()
			for _, area in trap and trap:areas() or {} do gap = math.min(gap, (trap.gap(area, spot))) end
			if trap then gap = if gap < 1.5 then math.huge else math.abs(gap - BEHIND) + random:NextNumber(0, 0.5) end
			if gap < least then best, least = spot, gap end
		end
		return best or scene.spots[1]
	end
	-- What keeps somebody from striking at this moment.
	local function why(o, me): string
		local b, now, act = o.brain, scene.director.clock, o.fighter.machine.action
		local under = scene.hazards:danger(place(o.fighter), (o.fighter.character.kit.radius or 1) + 0.6, 1.5)
		return if act then act.kind elseif under and under.due then "danger" elseif now < b.respiteUntil then "respite" elseif now < b.stillUntil then "still"
			elseif now < b.breathUntil then "breath" elseif now < b.nextAttack then "pause" elseif now < (b.met[me] or math.huge) then "measure"
			elseif scene.director.claims and next(scene.director.claims) and not o.claimed then "turn" else "way"
	end
	local came, slowest, falls, never, kinds = 0, 0, 0, {}, {}
	local quiets, longest = {}, 0
	for wave = 1, WAVES do
		if not run(60, function() return phase() == "Fight" end) then error(`wave {wave} never begins: {phase()}`, 0) end
		local middle, spot, guard = scene.place.center.Position, if wave % 2 == 0 then behind() else scene.spots[random:NextInteger(1, #scene.spots)], G.binding.bound[player].guard
		local root = player.Character.HumanoidRootPart
		root.CFrame = CFrame.new(spot + Vector3.new(0, 3, 0)); root.Position = root.CFrame.Position
		guard:reset(root.CFrame.Position, G.now())
		local since, was, t, fallen = {}, {}, 0, false -- was: where it stood LAST seconds before it is written down
		local arrived, quiet, silent, reasons = {}, 0, nil, {}
		run(120, function()
			t += DT
			G.binding:mend()
			local me = own()
			if not me or not me.status.alive then fallen = true; return true end
			if math.abs(t - 1) < DT / 2 then assert(((place(me) - spot) * FLAT).Magnitude < 2, "the player is not where it was put") end
			local about, struck = nil, false
			for _, o in scene.director.opponents do
				local f = o.fighter
				if not f or not f.status.alive then continue end
				since[f] = since[f] or t
				local took, near = t - since[f], ((place(f) - place(me)) * FLAT).Magnitude < NEAR + (f.character.kit.radius or 1)
				if took > LONG - LAST and not was[f] then was[f] = place(f) end
				local gap, act = ((place(f) - place(me)) * FLAT).Magnitude, f.machine.action
				local radius = f.character.kit.radius or 1
				if gap < NEAR + ABOUT + radius and o.brain then about = about or o end
				-- a blow counts if it can meet: from within the reach of its weapon and a step
				local strikes = act and act.kind == "Attack" and gap < select(2, Weapons.reach(Weapons.get(act.weapon), 2.5 * radius)) + 2 + radius
				struck = struck or strikes
				if near and not arrived[f] then
					arrived[f] = true
					came, slowest = came + 1, math.max(slowest, took)
					kinds[f.kitName] = math.max(kinds[f.kitName] or 0, took)
				elseif took > LONG and not arrived[f] then
					local p, q, wants = place(f) - middle, place(me) - middle, o.brain and o.brain.move or Vector3.zero
					table.insert(never, string.format("\n  %s stands at %.1f %.1f %.1f, the player at %.1f %.1f %.1f; it wants to go %.2f %.2f (%s) and went %.1f studs in the last %d s", f.kitName, p.X, p.Y, p.Z, q.X, q.Y, q.Z, wants.X, wants.Z, o.brain and o.brain.state or "at its gate", ((place(f) - was[f]) * FLAT).Magnitude, LAST))
				end
				if strikes or (took > LONG and not arrived[f]) or (arrived[f] and quiet > 20) then G.probe("fell", f.id) end
			end
			quiet = if about and not struck then quiet + DT else 0
			longest = math.max(longest, quiet)
			if about then
				local reason = `{about.fighter.kitName} {why(about, me)}`
				reasons[reason] = (reasons[reason] or 0) + DT
			end
			if quiet == 0 then
				silent, reasons = nil, {}
			elseif quiet > QUIET then
				if not silent then
					local f = about.fighter
					local p, q, wants = place(f) - middle, place(me) - middle, about.brain.move
					local nearest, gap = "nothing", math.huge
					for _, trap in scene.hazards.traps do
						for _, area in trap:areas() do
							local g = (trap.gap(area, place(f)))
							if g < gap then nearest, gap = `{trap.id} ({trap.kind.name}, {trap.state})`, g end
						end
					end
					silent = { string.format("wave %d: %s at %.1f %.1f, the player at %.1f %.1f; wants to go %.2f %.2f (%s), %.1f studs from %s", wave, f.kitName, p.X, p.Z, q.X, q.Z, wants.X, wants.Z, about.brain.state, gap, nearest), 0, reasons }
					table.insert(quiets, silent)
				end
				silent[2] = quiet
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
	for i, silent in quiets do
		local because = {}
		for reason, took in silent[3] do table.insert(because, string.format("%s %.1f", reason, took)) end
		table.sort(because)
		quiets[i] = string.format("\n  %.1f s, %s: %s", silent[2], silent[1], table.concat(because, ", "))
	end
	return string.format("%s: %d came, the slowest in %.1f s (%s); %d never%s; %d taken out, the player fell %d times; %d silences, the longest %.1f s%s", which.layouts[1].name, came, slowest, table.concat(each, ", "), #never, table.concat(never), lost, falls, #quiets, longest, table.concat(quiets))
end
