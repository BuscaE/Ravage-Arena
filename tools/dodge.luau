-- One shard of tools/dodge.sh: prints one line per opponent, blow, way to roll and way to look at it.
local SHARD, SHARDS, LATENCY, WINDUP = __K__, __N__, __LATENCY__, __WINDUP__
local Archetypes = require(game:GetService("ServerStorage").VoxelLab.AI.Archetypes)
local Dodge = require(game:GetService("ServerStorage").UnitTest.Dodge)
local kinds = {}
for kind in Archetypes do
	if ("__KINDS__" == "all" or (",__KINDS__,"):find(`,{kind},`, 1, true)) then table.insert(kinds, kind) end
end
table.sort(kinds)
local i = 0
for _, kind in kinds do for _, blow in Dodge.strikes(kind) do for _, way in Dodge.WAYS do for _, mode in ("__MODES__"):split(",") do
	i += 1
	if i % SHARDS ~= SHARD - 1 then continue end
	local ok, r = pcall(Dodge.span, {
		kind = kind, weapon = blow.weapon, strike = blow.strike, latency = LATENCY, way = way, windup = WINDUP, pinned = mode == "window", open = mode == "reach",
	})
	local name = `D|{kind}|{if blow.strike.move == "Kick" then "-" else blow.weapon}|{blow.strike.move}|{way}|{mode}|`
	if not ok then print(`{name}error {r}`)
	elseif not r then print(name .. "never")
	else print(name .. string.format("%.3f|%.3f|%.3f|%.3f|%s|%.3f", r.windup, r.sight, r.from, r.to, r.by, r.more)) end
end end end end
