-- How often a player is parried: kinds=Brute,Sentinel skills=0.2,0.5,0.8 seeds=6 hand=Average
-- of 100 of the player's blows, how many are turned away (parried), stopped by a guard, and land.
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local styles = { "Allround", "Roller", "Spacer", "Spammer" }
local i = 0
for _, kind in ("__kinds__"):split(",") do
	for _, skill in ("__skills__"):split(",") do
		i += 1
		if i % __N__ ~= __K__ - 1 then continue end
		local blows, parried, blocked, landed, seconds = 0, 0, 0, 0, 0
		for seed = 1, tonumber("__seeds__") :: number do
			local r = Bouts.fight({ kind = kind, spawn = { skill = tonumber(skill) }, style = styles[seed % #styles + 1], skill = "__hand__", seed = seed, seconds = 60, sparring = true })
			seconds += r.time
			for _, b in r.blows do
				if not b.own then
					blows += 1
					parried += if b.parried then 1 else 0
					blocked += if b.blocked and not b.parried then 1 else 0
					landed += if b.landed then 1 else 0
				end
			end
		end
		local function share(n: number): number return 100 * n / math.max(1, blows) end
		print(string.format("P %s %s: %d blows in %.0f s, of 100 parried %.1f, stopped %.1f, landed %.1f; parried every %.0f s", kind, skill, blows, seconds, share(parried), share(blocked), share(landed), seconds / math.max(1, parried)))
	end
end
