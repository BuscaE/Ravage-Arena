-- How often a player is parried: kinds=Brute,Sentinel skills=0.2,0.5,0.8 seeds=6 hand=Average weapon=Longsword
-- of 100 of the player's blows, how many are turned away (parried), stopped by a guard, and land; how many of its blows can be
-- seen coming, how often somebody raises the shield for one (sets), and the most parries in a row.
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local styles = { "Allround", "Roller", "Spacer", "Spammer" }
local i = 0
for _, kind in ("__kinds__"):split(",") do
	for _, skill in ("__skills__"):split(",") do
		i += 1
		if i % __N__ ~= __K__ - 1 then continue end
		local blows, parried, blocked, landed, seconds = 0, 0, 0, 0, 0
		local slow, sets, most, tries, quick = 0, 0, 0, 0, 0
		local moves = Weapons.get("__weapon__").moves
		for seed = 1, tonumber("__seeds__") :: number do
			local set, row = 0, 0
			local r = Bouts.fight({ kind = kind, weapon = "__weapon__",
				each = function(clock: number, opponent: any, person: any)
					local brain = opponent.brain
					if brain and brain.setUntil > set then
						set = brain.setUntil
						sets += 1
					elseif brain and brain.setUntil == 0 and set > clock then
						local action = person.fighter.machine.action
						local long = action and moves[action.move or ""] and action.startup >= 0.3
						tries += if long then 1 else 0
						quick += if long then 0 else 1
						set = 0
					end
				end,
				 spawn = { skill = tonumber(skill) }, style = styles[seed % #styles + 1], skill = "__hand__", seed = seed, seconds = 60, sparring = true })
			seconds += r.time
			for _, b in r.blows do
				if not b.own then
					blows += 1
					slow += if moves[b.move] and moves[b.move].startup >= 0.3 then 1 else 0
					row = if b.parried then row + 1 else 0
					most = math.max(most, row)
					parried += if b.parried then 1 else 0
					blocked += if b.blocked and not b.parried then 1 else 0
					landed += if b.landed then 1 else 0
				end
			end
		end
		local function share(n: number): number return 100 * n / math.max(1, blows) end
		print(string.format("P %s %s: %d blows in %.0f s, of 100 parried %.1f, stopped %.1f, landed %.1f; parried every %.0f s; %.0f of 100 slow, %d sets (met by %d slow and %d quick ones), %d in a row", kind, skill, blows, seconds, share(parried), share(blocked), share(landed), seconds / math.max(1, parried), share(slow), sets, tries, quick, most))
	end
end
