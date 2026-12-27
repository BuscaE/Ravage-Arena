
-- Real duels behind the one key at distances and heights that no fit and no search has seen, the level blow among them. A table
-- that is only good at the aims it was searched with shows here.
local BLOWS = { { "Longsword", "Slash" }, { "Longsword", "Backslash" }, { "Longsword", "Chop" }, { "Katana", "Kesa" },
	{ "Katana", "Rise" }, { "Katana", "Crosscut" }, { "Hammer", "Swing" }, { "Hammer", "Smash" } }
local all, whole, cells = 0, 0, 0
for _, blow in BLOWS do
	local n, held, lost, through = 0, 0, 0, {}
	for _, distance in { 2.6, 2.9, 3.4, 3.9 } do
		for _, pitch in { -0.175, -0.125, -0.025, 0, 0.025, 0.075 } do
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false, resolution = 1 })
			local a = arena:spawn({ frame = CFrame.new(), weapon = blow[1], kitName = "Player" })
			local v = arena:spawn({ frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0), weapon = "@W@", kitName = "@K@" })
			local gone = 0
			arena.listener = { damaged = function(f, list) if f == v then gone += #list end end }
			assert(arena:request(v, { kind = "GuardUp" }))
			for _ = 1, 25 do arena:step(1 / 60) end
			assert(arena:request(a, { kind = "Attack", move = blow[2], pitch = pitch }))
			for _ = 1, 80 do arena:step(1 / 60) end
			arena:clear(); folder:Destroy()
			n += 1
			lost += gone
			if gone == 0 then held += 1 else table.insert(through, `{distance}/{pitch}:{gone}`) end
		end
	end
	all += n; whole += held; cells += lost
	print(string.format("%-20s %d of %d held, %d cells lost  %s", blow[1] .. "." .. blow[2], held, n, lost, table.concat(through, " ")))
end
print("@K@ @W@", whole, "of", all, "held,", cells, "cells lost")
