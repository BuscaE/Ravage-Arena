-- what somebody does without arms: kinds=Gladiator,Raider seeds=3 hand=Average
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local styles = { "Allround", "Roller", "Spacer" }
local i = 0
for _, kind in ("__kinds__"):split(",") do for seed = 1, tonumber("__seeds__") :: number do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local near, steps = 0, 0
	local states: { [string]: number } = {}
	local r = Bouts.fight({ kind = kind, style = styles[seed % 3 + 1], skill = "__hand__", seed = seed, seconds = 40, maim = { "LeftArm", "RightArm" }, each = function(_, o, p)
		steps += 1
		local gap = ((o.fighter.character.now.frame.Position - p.fighter.character.now.frame.Position) * Vector3.new(1, 0, 1)).Magnitude
		near += if gap < 5 then 1 else 0
		states[o.brain.state] = (states[o.brain.state] or 0) + 1
	end })
	local moves, landed = {}, {}
	for _, b in r.blows do if b.own then moves[b.move] = (moves[b.move] or 0) + 1; if b.landed then landed[b.move] = (landed[b.move] or 0) + 1 end end end
	local list, how = {}, {}
	for m, n in moves do table.insert(list, m .. " " .. n .. "/" .. (landed[m] or 0)) end
	for s, n in states do table.insert(how, string.format("%s %d%%", s, 100 * n / steps)) end
	table.sort(list); table.sort(how)
	print(string.format("A %s %d %s %.0f s, own limbs %d, near %d%% of the time, it lost %d | %s | %s", kind, seed, if r.won then "FELL" elseif r.lost then "won" else "time", r.time, r.own, 100 * near / steps, r.limbs, table.concat(list, ", "), table.concat(how, ", ")))
end end
