-- One bout as a list of what both did and what came of it: kind= who= style= skill= seeds=a,b secs=
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
for _, seed in ("__seeds__"):split(",") do
	if __K__ ~= 1 then break end
	print(`== __kind__ against __style__ __skill__, seed {seed}`)
	local last: { [any]: any } = {}
	local function limbs(f: any): string
		local s = f.status
		return `{s.arms}a{s.legs}l`
	end
	local r = Bouts.fight({ kind = "__kind__", personality = if "__who__" == "-" then nil else "__who__", style = "__style__", skill = "__skill__", seed = tonumber(seed) :: number, seconds = __secs__,
		each = function(clock, opponent, person)
			local e, f = opponent.fighter, person.fighter
			local gap = ((e.character.now.frame.Position - f.character.now.frame.Position) * Vector3.new(1, 0, 1)).Magnitude
			for name, who in { ["  AI"] = e, MAN = f } do
				local was = last[name] or {}
				local a = who.machine.action
				local flinch = who.character.now.flinch
				local body = limbs(who)
				local line = {}
				if (a and a.id) ~= was.id or (a and a.move) ~= was.move then
					table.insert(line, if a then `{a.kind} {a.move or ""}{if a.kind == "Attack" then string.format(" pitch %.2f windup %.2f", a.pitch, a.startup) else ""}` else "free")
				end
				if a and a.stopAt and not was.stop then table.insert(line, "STOPPED") end
				if a and a.releasedAt and not was.released then table.insert(line, "lowers") end
				if flinch ~= was.flinch and flinch then table.insert(line, "IS HIT") end
				if body ~= was.body and was.body then table.insert(line, body) end
				local weapon = who.character.now.weapon or "bare hands"
				if weapon ~= was.weapon and was.weapon then table.insert(line, weapon) end
				if not who.status.alive and was.alive then table.insert(line, "DIES") end
				if #line > 0 then
					print(string.format("%5.2f %s gap %4.1f %-10s %s", clock, name, gap, if who == e then opponent.brain.state else (person.answer or ""), table.concat(line, ", ")))
				end
				last[name] = { id = a and a.id, move = a and a.move, stop = a and a.stopAt, released = a and a.releasedAt, flinch = flinch, body = body, weapon = weapon, alive = who.status.alive }
			end
		end })
	print(`-- {if r.won then "AI wins" elseif r.lost then "man wins" else "time"} after {math.floor(r.time * 10) / 10} s`)
end
