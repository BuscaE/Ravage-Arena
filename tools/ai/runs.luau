-- Waves of endless runs against stand-ins: diffs=Easy,Normal,Hard from=1 to=12 seeds=8 skills=Average styles=Allround,Roller secs=120
-- The style changes with the seed. python tools/ai/runs.py out.txt: what is survived, and how far somebody comes with that.
local Runs = require(game:GetService("ServerStorage").UnitTest.Runs)
local styles = ("__styles__"):split(",")
local i = 0
for wave = tonumber("__from__") :: number, tonumber("__to__") :: number do for _, difficulty in ("__diffs__"):split(",") do for _, skill in ("__skills__"):split(",") do for seed = 1, tonumber("__seeds__") :: number do
	local name = difficulty:split(":") -- Hard:5 only up to wave 5
	if wave > (tonumber(name[2]) or math.huge) then continue end
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local style = styles[(seed - 1) % #styles + 1]
	local ok, r = pcall(Runs.wave, { difficulty = name[1], wave = wave, seed = seed, style = style, skill = skill, seconds = tonumber("__secs__") })
	if not ok then print("ERR " .. tostring(r)) continue end
	print(string.format("W %s %s %s %d %d %s %d %s %.1f %d %d", name[1], skill, style, wave, seed, r.theme, r.count, if r.won then "won" elseif r.fell then "fell" else "time", r.time, r.limbs, r.most))
end end end end
