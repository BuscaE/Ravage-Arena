local VoxelGrid = require(Core.VoxelGrid)
local DEF, WEAPON, MODE = "@K@", "@W@", "@M@"
local function loseRightArm(arena, f)
	local name = f.character.now.weapon
	local s = f.character.structure
	local cut = { map = {}, at = {}, order = {}, duplicates = 0 }
	for _, idx in s.grid:occupied() do
		if buffer.readu8(s.grid.region, idx) == VoxelGrid.Region.RightArm then cut.map[idx] = Vector3.zero; table.insert(cut.order, idx) end
	end
	arena.world:cut(s, cut, 255)
	for _ = 1, 150 do arena:step(1 / 60) end
	if not arena:request(f, { kind = "Pickup" }) then assert(f.character:equip(name)) end -- it may have flown too far
	for _ = 1, 60 do arena:step(1 / 60) end
	assert(f.character.now.hand == "LeftArm")
end
local total, good, by = 0, 0, {}
local skipped = 0
for _, m in MOVES do
	if MODE == "attacker" and m[1] == "Hammer" then continue end
	local n, ok = 0, 0
	for _, d in { 2.5, 3.5, 4.5 } do
		for _, pitch in { -0.5, -0.25, 0, 0.3 } do
			local arena, a, v = scene(DEF, DEF, WEAPON, m[1], d)
			loseRightArm(arena, if MODE == "attacker" then a else v)
			local lost = 0
			arena.listener = { damaged = function(f, cells) if f == v then lost += #cells end end }
			assert(arena:request(v, { kind = "GuardUp" }))
			for _ = 1, 20 do arena:step(1 / 60) end
			assert(arena:request(a, { kind = "Attack", move = m[2], pitch = pitch }))
			for _ = 1, 90 do
				for _, r in arena:step(1 / 60) do
					if r.structure == v.character.structure.id then lost += r.cracked end
				end
			end
			arena:clear()
			n += 1; if lost == 0 then ok += 1 end
		end
	end
	total += n; good += ok
	table.insert(by, `{m[1]}.{m[2]} {ok}`)
end
print(string.format("LEFT %s %s %s %d/%d = %d%% | %s", MODE, WEAPON, DEF, good, total, math.floor(100 * good / total + 0.5), table.concat(by, ", ")))
