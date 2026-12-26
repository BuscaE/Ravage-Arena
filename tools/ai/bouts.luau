local SHARD, SHARDS = __K__, __N__
local UT = game:GetService("ServerStorage").UnitTest
local Bouts = require(UT.Bouts)
local kinds, personalities, styles, skills, seeds, seconds = ("__kinds__"):split(","), ("__who__"):split(","), ("__styles__"):split(","), ("__skills__"):split(","), tonumber("__seeds__"), tonumber("__secs__")
local i = 0
for _, kind in kinds do for _, who in personalities do for _, style in styles do for _, skill in skills do for seed = 1, seeds do
	i += 1
	if i % SHARDS == SHARD - 1 then
		local name = kind:split(":") -- Raider:0.25 is one of that skill, Raider:0.25:elite a master
		local ok, r = pcall(Bouts.fight, { kind = name[1], spawn = { skill = tonumber(name[2]), elite = name[3] ~= nil }, personality = if who == "-" then nil else who, style = style, skill = skill, seed = seed, seconds = seconds })
		if not ok then print("ERR " .. tostring(r)) continue end
		local parts = {}
		for k, v in r do if type(v) ~= "table" then table.insert(parts, `{k}={if type(v) == "boolean" then (if v then 1 else 0) else v}`) end end
		print(`R {kind}/{who}/{style}/{skill} ` .. table.concat(parts, " "))
	end
end end end end end
