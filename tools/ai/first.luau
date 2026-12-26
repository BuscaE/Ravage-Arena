-- What the blows of an opponent do that land in real bouts: kinds= styles= skills= seeds= secs=
-- F kind number(1 = the first that landed) move pitch gap result, where result is DEAD, the limbs it cost, or - for a wound.
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local i = 0
for _, kind in ("__kinds__"):split(",") do for _, style in ("__styles__"):split(",") do for _, skill in ("__skills__"):split(",") do for seed = 1, __seeds__ do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local n, last, flinch, whole, waiting = 0, 0, nil, 4, nil :: any
	local function tell(f: any)
		if not waiting then return end
		local left = f.status.arms + f.status.legs
		print(string.format("F %s %d %s %.1f %.1f %s", kind, n, waiting.move, waiting.pitch, waiting.gap, if not f.status.alive then "DEAD" elseif left < whole then tostring(whole - left) else "-"))
		whole, waiting = left, nil
	end
	Bouts.fight({ kind = kind, style = style, skill = skill, seed = seed, seconds = __secs__, each = function(clock, opponent, person)
		local e, f = opponent.fighter, person.fighter
		if not e or not f then return end
		local a, now = e.machine.action, f.character.now.flinch
		if waiting and (clock > waiting.at + 0.2 or not f.status.alive) then tell(f) end
		if now ~= flinch or not f.status.alive then
			flinch = now
			if a and a.kind == "Attack" and a.id ~= last then
				last = a.id
				n += 1
				local gap = ((e.character.now.frame.Position - f.character.now.frame.Position) * Vector3.new(1, 0, 1)).Magnitude
				waiting = { at = clock, move = a.move, pitch = a.pitch, gap = gap }
				if not f.status.alive then tell(f) end
			end
		end
		if not waiting then whole = f.status.arms + f.status.legs end
	end })
end end end end
