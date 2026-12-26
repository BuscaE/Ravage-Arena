-- Several opponents against one stand-in: groups=Raider+Raider+Brute,Assassin+Sentinel styles= skills= seeds= secs= spar=0|1
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local i = 0
for _, group in ("__groups__"):split(",") do for _, style in ("__styles__"):split(",") do for _, skill in ("__skills__"):split(",") do for seed = 1, __seeds__ do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local ok, r = pcall(Bouts.group, { kinds = group:split("+"), style = style, skill = skill, seed = seed, seconds = __secs__, sparring = __spar__ == 1 })
	if not ok then print("ERR " .. tostring(r)) continue end
	local least, rate = Bouts.rhythm(r)
	local behind, share = 0, {}
	for _, b in r.blows do
		behind += if b.behind then 1 else 0
		share[b.by] = (share[b.by] or 0) + 1
	end
	local list = {}
	for k in group:split("+") do table.insert(list, tostring(share[k] or 0)) end
	print(string.format("G %-34s %-8s %-7s %d | %4.1f s %-4s left %d | %4.0f blows/min (%s), at most %d at once, least %.2f s between two, %d from behind | %3.0f deg apart, waiting at %.1f, crossfire %d | %.2f ms",
		group, style, skill, seed, r.time, if r.won then "won" else "", r.left, rate, table.concat(list, "/"), r.most, least, behind, r.apart, r.waiting, r.crossfire, r.thinkMs))
end end end end
