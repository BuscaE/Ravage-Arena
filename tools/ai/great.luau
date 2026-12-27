-- bouts of an average hand against the great ones: kinds=Stalker:0.5,Colossus:0.5 seeds=9
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local styles = { "Allround", "Roller", "Spacer" }
local i = 0
for _, name in ("__kinds__"):split(",") do
	local kind = name:split(":")
	for seed = 1, tonumber("__seeds__") do
		i += 1
		if i % __N__ ~= __K__ - 1 then continue end
		local style = styles[seed % 3 + 1]
		local cause, knees, arm = "-", nil :: number?, nil :: number?
		local r = Bouts.fight({ kind = kind[1], spawn = { skill = tonumber(kind[2]) }, style = style, skill = if ("__hand__"):find("^__") then "Average" else "__hand__", seed = seed, seconds = 90, each = function(clock, o, p)
			if o.fighter.status.legs < 2 then knees = knees or clock end
			if o.fighter.status.arms < 2 then arm = arm or clock end
			cause = o.fighter.status.cause or p.fighter.status.cause or "-"
		end })
		local moves, landed = {}, {}
		for _, b in r.blows do if b.own then moves[b.move] = (moves[b.move] or 0) + 1; if b.landed then landed[b.move] = (landed[b.move] or 0) + 1 end end end
		local list = {}
		for m, n in moves do table.insert(list, m .. " " .. n .. "/" .. (landed[m] or 0)) end
		table.sort(list)
		print(string.format("G %s %s %d %s %.0f s, lost %d limbs, its own %d, hits taken %d, %s%s%s | %s", name, style, seed, if r.won then "FELL" elseif r.lost then "won" else "time", r.time, r.limbs, r.own, r.taken, cause, if knees then string.format(", a leg after %.0f s", knees) else "", if arm then string.format(", an arm after %.1f s", arm) else "", table.concat(list, ", ")))
	end
end
