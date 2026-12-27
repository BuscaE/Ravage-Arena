-- What an average hand earns in Endless, and how long it plays for what it wants: the table in docs/ravage-shop-plan.md, part 5.
--   "$LUNE" run tools/localtest.luau --script tools/coins.luau
-- The prices and rewards are the game's own. RUNS is measured by tools/ai/run.sh runs (each wave fought alone with a whole
-- body): put in new numbers when there are some.
return function()
	local ReplicatedStorage, ServerStorage = game:GetService("ReplicatedStorage"), game:GetService("ServerStorage")
	local Rewards, Catalogue = require(ServerStorage.VoxelLab.Shop.Rewards), require(ReplicatedStorage.VoxelNet.Catalogue)
	local Encounters = require(ServerStorage.VoxelLab.Encounters.Encounters)

	-- 27 December 2026, ra/ai at 83b5a85, skill "Average", alone, Longsword, bare ring, 9 fights a wave: cleared, of, seconds.
	local RUNS = {
		{ name = "Easy", breath = 14, aim = 9, { 8, 9, 27 }, { 9, 9, 5 }, { 8, 9, 23 }, { 9, 9, 19 }, { 7, 9, 31 }, { 9, 9, 54 }, { 9, 9, 30 }, { 7, 9, 51 }, { 8, 9, 26 }, { 6, 9, 66 } },
		{ name = "Normal", breath = 10, aim = 6, { 7, 9, 23 }, { 8, 9, 16 }, { 9, 9, 23 }, { 7, 9, 26 }, { 5, 9, 34 }, { 8, 9, 59 }, { 8, 9, 23 }, { 4, 9, 40 } },
		{ name = "Hard", breath = 7, aim = 4, { 9, 9, 37 }, { 5, 9, 24 }, { 7, 9, 20 }, { 6, 9, 17 }, { 3, 9, 26 }, { 2, 9, 21 } },
	}
	local AROUND = 60 -- seconds from the end of a run to the first fight of the next: results, menu, loading. A guess.

	local cheapest, all = math.huge, 0
	for _, item in Catalogue.ITEMS do
		local three = item.kind == "Body" or (item.kind == "Look" and Catalogue.ITEMS[item.weapon].price == nil)
		if three and item.currency == "Arena" then cheapest, all = math.min(cheapest, item.price), all + item.price end
	end
	local veteran, first = Catalogue.ITEMS.ArenaVeteran.price, Catalogue.ITEMS.IronVanguard.price
	local out = { `the cheapest Basic skin {cheapest}, Arena Veteran {veteran}, Iron Vanguard {first}, all Basic skins {all}; hours without tasks, with the gift of {Rewards.WELCOME}` }

	local function pays(n, name) local a, b = Rewards.wave(n, n % 5 == 0, name); return a + b end
	for _, d in RUNS do
		-- clears(n): the share that clears wave n of those who reach it. Beyond what was measured: the mean of the last three.
		local function run(clears)
			local alive, coins, waves, seconds = 1, 0, 0, Encounters.FIRST
			for n = 1, 80 do
				local m = d[math.min(n, #d)]
				seconds += alive * (m[3] + (if n == 1 then 0 else d.breath + (if (n - 1) % 5 == 0 then Encounters.GREAT else Encounters.WON)))
				alive *= clears(n); waves += alive; coins += alive * pays(n, d.name)
			end
			return waves, coins, seconds, coins / (seconds + AROUND) * 3600
		end
		local function share(n)
			if n <= #d then return d[n][1] / d[n][2] end
			local sum = 0; for i = #d - 2, #d do sum += d[i][1] / d[i][2] end
			return sum / 3
		end
		for _, case in {
			{ "as measured", share },
			{ `ends in wave {d.aim}, the aim`, function(n) return if n < d.aim then 1 else 0 end },
		} do
			local waves, coins, seconds, hour = run(case[2])
			table.insert(out, string.format("%-6s %-24s %.1f waves, %3d coins, %.1f min; an hour %4d (%.0f a minute): Arena Veteran %.0f min, Iron Vanguard %.0f min, all %.1f h",
				d.name, case[1], waves, coins, (seconds + AROUND) / 60, hour, hour / 60, (veteran - Rewards.WELCOME) / hour * 60, (first - Rewards.WELCOME) / hour * 60, (all - Rewards.WELCOME) / hour))
		end
	end
	return table.concat(out, "\n")
end
