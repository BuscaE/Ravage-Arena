-- What an average hand earns in Endless, and how long it plays for what it wants: the table in docs/ravage-shop-plan.md, part 5.
--   "$LUNE" run tools/localtest.luau --script tools/coins.luau
-- The prices and rewards are the game's own. RUNS is measured by tools/ai/run.sh runs (each wave fought alone with a whole
-- body): put in new numbers when there are some.
return function()
	local ReplicatedStorage, ServerStorage = game:GetService("ReplicatedStorage"), game:GetService("ServerStorage")
	local Rewards, Catalogue = require(ServerStorage.VoxelLab.Shop.Rewards), require(ReplicatedStorage.VoxelNet.Catalogue)
	local Encounters = require(ServerStorage.VoxelLab.Encounters.Encounters)

	-- 26 December 2026, around a5f6636, skill "Average", Longsword and Katana, 9 seeds a wave (Hard 5: 12): cleared, of, seconds.
	local RUNS = {
		{ name = "Easy", breath = 14, aim = 9, { 8, 9, 28 }, { 9, 9, 21 }, { 9, 9, 11 }, { 9, 9, 18 }, { 9, 9, 30 }, { 9, 9, 29 }, { 7, 9, 26 }, { 5, 9, 19 }, { 7, 9, 29 } },
		{ name = "Normal", breath = 10, aim = 6, { 8, 9, 36 }, { 9, 9, 6 }, { 8, 9, 26 }, { 9, 9, 16 }, { 8, 9, 37 }, { 8, 9, 32 }, { 6, 9, 25 } },
		{ name = "Hard", breath = 7, aim = 4, { 9, 9, 21 }, { 8, 9, 25 }, { 6, 9, 16 }, { 6, 9, 21 }, { 4, 12, 23 } },
	}
	local AROUND = 60 -- seconds from the end of a run to the first fight of the next: results, menu, loading. A guess.

	local cheapest, all = math.huge, 0
	for _, item in Catalogue.ITEMS do
		local three = item.kind == "Body" or (item.kind == "Look" and Catalogue.ITEMS[item.weapon].price == nil)
		if three and item.currency == "Arena" then cheapest, all = math.min(cheapest, item.price), all + item.price end
	end
	local first = Catalogue.ITEMS.IronVanguard.price
	local out = { `the cheapest Basic skin {cheapest}, Iron Vanguard {first}, all Basic skins {all}` }

	local function pays(n, name) local a, b = Rewards.wave(n, n % 5 == 0, name); return a + b end
	for _, d in RUNS do
		-- clears(n): the share that clears wave n of those who reach it. Beyond what was measured: the mean of the last three.
		local function run(clears)
			local alive, coins, waves, seconds = 1, 0, 0, Encounters.FIRST
			for n = 1, 80 do
				local m = d[math.min(n, #d)]
				seconds += alive * (m[3] + (if n > 1 then d.breath + Encounters.WON else 0))
				alive *= clears(n); waves += alive; coins += alive * pays(n, d.name)
			end
			return waves, coins, seconds, coins / (seconds + AROUND) * 3600
		end
		local function share(n, more)
			if n <= #d then return d[n][1] / (d[n][2] + more) end
			local sum = 0; for i = #d - 2, #d do sum += d[i][1] / (d[i][2] + more) end
			return sum / 3
		end
		for _, case in {
			{ "as measured", function(n) return share(n, 0) end }, { "half a loss more a wave", function(n) return share(n, 0.5) end },
			{ `ends in wave {d.aim}, the aim`, function(n) return if n < d.aim then 1 else 0 end },
		} do
			local waves, coins, seconds, hour = run(case[2])
			table.insert(out, string.format("%-6s %-24s %.1f waves, %3d coins, %.1f min; an hour %4d: cheapest %.1f h, Iron Vanguard %.1f h, all %.1f h",
				d.name, case[1], waves, coins, (seconds + AROUND) / 60, hour, cheapest / hour, first / hour, all / hour))
		end
	end
	return table.concat(out, "\n")
end
