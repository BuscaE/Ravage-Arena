-- Waves of endless runs against stand-ins: diffs=Easy,Normal,Hard from=1 to=12 seeds=8 skills=Average styles=Allround,Roller secs=120
-- The style changes with the seed. python tools/ai/runs.py out.txt: what is survived, and how far somebody comes with that.
-- arenas=Colosseum,Wasteland: each wave in one of these, with walls, gates and traps, instead of on a bare ring.
return function(here)
local Runs = require(game:GetService("ServerStorage").UnitTest.Runs)
local styles = ("__styles__"):split(",")
local arenas = if ("__arenas__"):find("^__") then nil else ("__arenas__"):split(",")
local i = 0
for wave = tonumber("__from__") :: number, tonumber("__to__") :: number do for _, difficulty in ("__diffs__"):split(",") do for _, skill in ("__skills__"):split(",") do for seed = 1, tonumber("__seeds__") :: number do
	local name = difficulty:split(":") -- Hard:5 only up to wave 5
	if wave > (tonumber(name[2]) or math.huge) then continue end
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local style = styles[(seed - 1) % #styles + 1]
	local ok, r = pcall(Runs.wave, { difficulty = name[1], wave = wave, seed = seed, style = style, skill = skill, seconds = tonumber("__secs__"),
		arena = if arenas then arenas[(seed + wave) % #arenas + 1] else nil, look = if arenas then here.look else nil })
	if not ok then print("ERR " .. tostring(r)) continue end
	if arenas then print(string.format("L %s %s wave %d seed %d %s: %s, %d times hurt by traps, the others %d times, astray %d, gone %d, over an edge %d, silence %.1f s (%s)", r.layout or "-", name[1], wave, seed, if r.won then "won" elseif r.fell then "fell" else "time", r.cause or "-", r.traps, r.theirs, r.astray, r.gone, r.fallen, r.silence, r.quiet or "-")) end
	if r.fell then print(string.format("D %s %s %d %d %s %d %.1f %s", name[1], skill, wave, seed, r.cause or "-", r.blows, r.time, r.last or "-")) end
	print(string.format("W %s %s %s %d %d %s %d %s %.1f %d %d", name[1], skill, style, wave, seed, r.theme, r.count, if r.won then "won" elseif r.fell then "fell" else "time", r.time, r.limbs, r.most))
end end end end
end
