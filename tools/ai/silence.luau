-- How long an opponent does nothing to somebody who only stands there: kinds=Gladiator,Raider who=Balanced,Cowardly
-- skills=0,0.3 seeds=4 secs=60. One opponent, bodies that cannot be cut. A silence: from the end of a blow, or from when it is
-- near, to the beginning of the next.
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local NEAR = 10.5 -- studs
local i = 0
for _, kind in ("__kinds__"):split(",") do for _, who in ("__who__"):split(",") do for _, skill in ("__skills__"):split(",") do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local silences, blows, seconds, sum, long, first = {}, 0, 0, 0, 0, 0
	for seed = 1, tonumber("__seeds__") :: number do
		local since, striking, met = nil :: number?, false, false
		local r = Bouts.fight({
			kind = kind, personality = who, spawn = { skill = tonumber(skill) }, style = "Still", skill = "Average", seed = seed, seconds = tonumber("__secs__"), sparring = true,
			each = function(clock: number, opponent: any, person: any)
				local gap = opponent.fighter.character.now.frame.Position - person.fighter.character.now.frame.Position
				if not since and gap.Magnitude < NEAR then since = clock end
				local action = opponent.fighter.machine.action
				local now = action ~= nil and action.kind == "Attack"
				if now and not striking then
					blows += 1
					local quiet = clock - (since or clock)
					if met then table.insert(silences, quiet) else first = math.max(first, quiet) end
					met = true
				elseif striking and not now then
					since = clock
				end
				striking = now
			end,
		})
		if not striking then table.insert(silences, r.time - (since or 0)) end
		seconds += r.time
	end
	table.sort(silences)
	local n = #silences
	for _, s in silences do
		sum += s
		long += if s > 6 then 1 else 0
	end
	print(string.format("Q %s %s %s: %.1f blows a minute; %d silences, mean %.1f s, one in ten over %.1f, longest %.1f, %d over 6 s; before the first blow %.1f at most",
		kind, who, skill, blows / seconds * 60, n, sum / math.max(n, 1), silences[math.max(1, math.ceil(n * 0.9))] or 0, silences[n] or 0, long, first))
end end end
