local SHARD, SHARDS = __K__, __N__
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local i = 0
for _, style in ("__styles__"):split(",") do for _, adapts in ("__adapts__"):split(",") do for seed = 1, __seeds__ do
	i += 1
	if i % SHARDS == SHARD - 1 then
		local r = Bouts.fight({ kind = "__kind__", style = style, skill = "__skill__", seed = seed, seconds = __secs__, sparring = true, distance = 8,
			spawn = { adapts = if tonumber(adapts) > 0 then { strength = tonumber(adapts) } else nil } })
		for _, b in r.blows do
			print(string.format("B %s %s %d %.2f %s %s %d %d %d", style, adapts, seed, b.at, if b.own then "own" else "foe", b.move, if b.landed then 1 else 0, if b.blocked then 1 else 0, if b.parried then 1 else 0))
		end
		print(string.format("T %s %s %d think %.3f feints %d kicks %d guards %d", style, adapts, seed, r.thinkMs, r.feints, r.kicks, r.guards))
	end
end end end
