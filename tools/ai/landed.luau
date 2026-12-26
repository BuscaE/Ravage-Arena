-- What somebody was doing when a blow landed on them: kinds= styles= skills= seeds= secs=
-- Prints one line per opponent and direction: AI = blows of the opponent, MAN = blows of the stand-in.
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
local function doing(f: any, clock: number): string
	local a = f.machine.action
	if not a then return "free" end
	local t = clock - f.machine.since
	if a.kind == "Attack" then
		local move = Weapons.get(a.weapon).moves[a.move]
		return if a.stopAt then "recoil" elseif t < a.startup then "windup" elseif t < a.startup + move.active then "swing" else "recovery"
	elseif a.kind == "Roll" then
		return if t < 0.08 then "roll, too late" elseif t > 0.28 then "roll, too early" else "roll"
	end
	return a.kind
end
local i = 0
for _, kind in ("__kinds__"):split(",") do for _, style in ("__styles__"):split(",") do for _, skill in ("__skills__"):split(",") do for seed = 1, __seeds__ do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local last: { [any]: any } = {}
	Bouts.fight({ kind = kind, style = style, skill = skill, seed = seed, seconds = __secs__, each = function(clock, opponent, person)
		local e, f = opponent.fighter, person.fighter
		for name, pair in { AI = { e, f }, MAN = { f, e } } do
			local by, on = pair[1], pair[2]
			local a = by.machine.action
			local was = last[name] or {}
			local at = on.machine.since + on.character.now.actionT
			if a and a.kind == "Attack" and a.id ~= was.id then
				was = { id = a.id, flinch = on.character.now.flinch, began = doing(on, at) }
				print(`L {name} {kind} swings - -`)
			end
			if was.id and on.character.now.flinch ~= was.flinch then
				print(`L {name} {kind} lands {(was.now or "free"):gsub(" ", "_")} {was.began:gsub(" ", "_")}`)
				was.flinch = on.character.now.flinch
			end
			was.now = doing(on, at)
			last[name] = was
		end
	end })
end end end end
