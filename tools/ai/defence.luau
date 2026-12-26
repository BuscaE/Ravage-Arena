local SHARD, SHARDS = __K__, __N__
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local i = 0
for _, style in ("__styles__"):split(",") do for seed = 1, __seeds__ do
	i += 1
	if i % SHARDS ~= SHARD - 1 then continue end
	local current, wasLanded = nil, false
	Bouts.fight({ kind = "__kind__", style = style, skill = "__skill__", seed = seed, seconds = __secs__, sparring = true, distance = 8,
		each = function(clock, opponent, person)
			local f, e = person.fighter, opponent.fighter
			local a, o = f.machine.action, e.machine.action
			local t = f.character.now.actionT
			if a and a.kind == "Attack" and (not current or current.id ~= a.id) then
				current = { id = a.id, start = clock, startup = a.startup, move = a.move, kind = if o then o.kind .. (if o.kind == "Attack" then (if e.character.now.actionT < o.startup then "Windup" else "After") else "") else "Free", chained = a.from ~= nil and a.from.kind == "Attack",
					gap = (e.character.now.frame.Position - f.character.now.frame.Position).Magnitude, flinch = e.character.now.flinch, up = nil, done = false }
			end
			if current and not current.done then
				if not current.up and o and o.kind == "Guard" then current.up = clock - current.start end
				local stopped = a and a.id == current.id and a.stopAt
				local landed = e.character.now.flinch ~= current.flinch
				if landed or stopped or not a or a.id ~= current.id then
					current.done = true
					print(string.format("W %s start=%s chained=%s move=%s result=%s guardAfter=%s at=%.2f gap=%.1f line=%s endkind=%s", style, current.kind, tostring(current.chained), current.move,
						if landed then "land" elseif stopped or (a and a.kind == "Stagger") then "stop" else "miss", if current.up then string.format("%.2f", current.up) else "-", clock - current.start, current.gap, if o and o.kind == "Guard" then o.move else "-", if o then o.kind else "Free"))
				end
			end
		end })
end end
