-- What the blows of an opponent do that land in real bouts: kinds= styles= skills= seeds= secs=
-- F kind number(1 = the first that landed) move pitch gap result, where result is DEAD, the limbs it cost, or - for a wound,
-- then the degrees the attacker was turned aside and the gap at which the blow was begun. The styles stand, walk and strafe
-- are the targets of the maiming tests in L_AI_Test: a bout with one of them ends with its first blow.
local Bouts = require(game:GetService("ServerStorage").UnitTest.Bouts)
local FLAT = Vector3.new(1, 0, 1)
local function moving(style: string, seed: number, e: any, f: any): (dt: number) -> CFrame
	local clock = 0
	return function(dt)
		clock += dt
		local here = f.character.now.frame.Position
		local to = (e.character.now.frame.Position - here) * FLAT
		local dir, move = to.Unit, Vector3.zero
		if style == "walk" then
			move = dir * math.clamp(to.Magnitude - 5.5 - 2 * math.sin(clock * 1.6 + seed), -1, 1) * 6
		elseif style == "strafe" then
			move = Vector3.new(-dir.Z, 0, dir.X) * (if seed % 2 == 0 then 1 else -1) * 5 + dir * math.clamp(to.Magnitude - 5.5, -1, 1) * 4
		end
		local at = here + move * dt
		return CFrame.lookAt(at, at + dir)
	end
end
local i = 0
for _, kind in ("__kinds__"):split(",") do for _, style in ("__styles__"):split(",") do for _, skill in ("__skills__"):split(",") do for seed = 1, __seeds__ do
	i += 1
	if i % __N__ ~= __K__ - 1 then continue end
	local target = style == "stand" or style == "walk" or style == "strafe"
	local begun, from, driven, over = 0, 0, false, false
	local n, last, flinch, whole, waiting = 0, 0, nil, 4, nil :: any
	local function tell(f: any)
		if not waiting then return end
		local left = f.status.arms + f.status.legs
		print(string.format("F %s %d %s %.1f %.1f %s %.0f %.1f", kind, n, waiting.move, waiting.pitch, waiting.gap, if not f.status.alive then "DEAD" elseif left < whole then tostring(whole - left) else "-", waiting.yaw, waiting.from))
		over = target
		whole, waiting = left, nil
	end
	Bouts.fight({ kind = kind, style = if target then "Still" else style, skill = skill, seed = seed, seconds = __secs__, each = function(clock, opponent, person)
		local e, f = opponent.fighter, person.fighter
		if not e or not f then return false end
		if target and not driven then
			driven = true
			f.character.drive = moving(style, seed, e, f)
		end
		local space = ((e.character.now.frame.Position - f.character.now.frame.Position) * FLAT).Magnitude
		local running = e.machine.action
		if running and running.kind == "Attack" and running.id ~= begun then begun, from = running.id, space end
		local a, now = e.machine.action, f.character.now.flinch
		if waiting and (clock > waiting.at + 0.2 or not f.status.alive) then tell(f) end
		if now ~= flinch or not f.status.alive then
			flinch = now
			if a and a.kind == "Attack" and a.id ~= last then
				last = a.id
				n += 1
				local swing = opponent.brain and opponent.brain.swing
				waiting = { at = clock, move = a.move, pitch = a.pitch, gap = space, from = from, yaw = if swing then math.deg(swing.yaw) else 0 }
				if not f.status.alive then tell(f) end
			end
		end
		if not waiting then whole = f.status.arms + f.status.legs end
		return over
	end })
end end end end
