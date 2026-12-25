
-- The Player in every guard line of one weapon at three aims, as points for sheet.py.
local Weapons2 = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local WEAPON = "@W@"
local lines = {}
for name in Weapons2.get(WEAPON).guard.lines do table.insert(lines, name) end
table.sort(lines)
local probe = Clear.new("Player", WEAPON)
for _, line in lines do
	for _, pitch in { -0.6, 0, 0.6 } do
		local parts, seen = {}, {}
		probe.measure(line, pitch, "RightArm", 3, nil, function(region, x, y, z)
			local key = `{region} {math.floor(x * 20)} {math.floor(y * 20)} {math.floor(z * 20)}`
			if not seen[key] then
				seen[key] = true
				table.insert(parts, string.format("%d %.2f %.2f %.2f", region, x, y, z))
			end
		end)
		print(`POSE {line} {pitch} | {table.concat(parts, ",")}`)
	end
end
