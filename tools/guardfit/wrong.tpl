-- One-button replaced by a named guard on a line that is not the move's own: how much does it still stop?
local WEAPON = "@W@"
local total, stopped = 0, 0
local blocks = Weapons.get(WEAPON).guard.blocks
for _, kitName in { "Player", "Raider" } do
	for _, m in MOVES do
		for _, line in { "Left", "Right", "High", "Diagonal" } do
			if line == blocks[m[2]] then continue end
			for _, d in { 2.5, 3.5, 4.5 } do
				for _, pitch in { -0.25, 0 } do
					local arena, a, v = scene(kitName, kitName, WEAPON, m[1], d)
					local lost = 0
					arena.listener = { damaged = function(f, cells) if f == v then lost += #cells end end }
					assert(arena:request(v, { kind = "GuardUp", move = line, pitch = pitch }))
					for _ = 1, 20 do arena:step(1 / 60) end
					assert(arena:request(a, { kind = "Attack", move = m[2], pitch = pitch }))
					for _ = 1, 75 do
						for _, r in arena:step(1 / 60) do
							if r.structure == v.character.structure.id then lost += r.cracked end
						end
					end
					arena:clear()
					total += 1; if lost == 0 then stopped += 1 end
				end
			end
		end
	end
end
print("WRONG", WEAPON, stopped, total)
