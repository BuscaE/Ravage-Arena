
-- Every line and knot of one weapon: depth into Head/Torso, into the other arm, behind the back (Hammer: and the free
-- hand's distance to the haft). Worst over the raise (1/3, 2/3, 1, held) and the three kits, per hand.
local Weapons2 = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local WEAPON = "@W@"
local lines = {}
for name in Weapons2.get(WEAPON).guard.lines do table.insert(lines, name) end
table.sort(lines)
local probes = {}
for _, kit in { "Player", "Raider", "Brute" } do probes[kit] = Clear.new(kit, WEAPON) end
for _, hand in (if WEAPON == "Hammer" then { "RightArm" } else { "RightArm", "LeftArm" }) do
	for _, line in lines do
		local cells, bad = {}, {}
		for i, pitch in { -0.6, -0.3, 0, 0.25, 0.5 } do
			local core, arm, behind, off = 0, 0, 0, 0
			for _, kit in { "Player", "Raider", "Brute" } do
				for _, t in { 1 / 3, 2 / 3, 1, 3 } do
					local d = probes[kit].measure(line, pitch, hand, t)
					core, arm, behind = math.max(core, d.core), math.max(arm, d.arm), math.max(behind, d.behind)
					if t >= 1 then off = math.max(off, d.offhand) end
					if d.core > 0.1 or d.arm > 0.1 or d.behind > 0.1 or (t >= 1 and d.offhand > 0.3) then bad[kit] = true end
				end
			end
			table.insert(cells, string.format("%.2f/%.2f/%.2f%s", core, arm, behind, if WEAPON == "Hammer" then string.format("/%.2f", off) else ""))
		end
		local who = {}
		for kit in bad do table.insert(who, kit) end
		table.sort(who)
		print("CLEAR", WEAPON, hand, line, table.concat(cells, "  "), "touches:", table.concat(who, ","))
	end
end
