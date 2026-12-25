local t0 = os.clock()
local DEF, WEAPON = "@K@", "@W@"
local total, stopped, by = 0, 0, {}
for _, m in MOVES do
	local n, good = 0, 0
	for _, d in { 2.5, 3.5, 4.5 } do
		for _, pitch in { -0.5, -0.25, 0, 0.3 } do
			n += 1
			if duel(DEF, WEAPON, m[1], m[2], d, pitch) == 0 then good += 1 end
		end
	end
	total += n; stopped += good
	table.insert(by, `{m[1]}.{m[2]} {good}`)
end
print(string.format("RESULT %s %s %d/%d = %d%% | %s", WEAPON, DEF, stopped, total, math.floor(100 * stopped / total + 0.5), table.concat(by, ", ")))
print("seconds", os.clock() - t0)
