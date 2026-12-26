--!native
-- The opponents as a roster: what holds for every one of them, and what each is there for.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Archetypes = require(Lab.AI.Archetypes)
	local Strikes = require(Lab.AI.Strikes)
	local Bouts = require(script.Parent.Parent.Bouts)
	local expect = t.expect

	-- Seconds from the first motion of a blow until it is live. The last roll that still saves a player at 20 ms comes
	-- 160 ms before that, at 80 ms 200 ms before, and people need about 250 ms to react (tools/dodge.sh measures it).
	local LIGHT, HEAVY, CHAIN = 0.52, 0.65, 0.3
	local LESS: { [string]: number } = { Assassin = 0.46 } -- pays for it with reach and damage
	local MORE: { [string]: number } = { Executioner = 0.8 }

	t.test("tells: no opponent has a blow that a player cannot see coming in time", function()
		local quickest, n = {}, 0
		for kind, a in Archetypes do
			local carried = table.clone(a.loadout)
			for _, natural in Weapons.natural(Kit.get(a.kit).natural, { Shield = true }) do
				table.insert(carried, natural)
			end
			local least = math.huge
			for _, id in carried do
				local w = Weapons.get(id)
				for _, move in w.moves do
					local first, follow = CombatState.windup(w, move, false, a.tempo, a.tells), CombatState.windup(w, move, true, a.tempo, a.tells)
					local floor = if w.hands == 0 then LESS[kind] or LIGHT else MORE[kind] or (if CombatState.heavy(w, move) then HEAVY else LESS[kind] or LIGHT)
					expect.truthy(first >= floor - 1e-9, `{kind} {id} {move.id}: {first} s, at least {floor}`)
					expect.truthy(follow >= CHAIN - 1e-9, `{kind} {id} {move.id} in a chain: {follow} s`)
					least, n = math.min(least, first), n + 2
				end
			end
			table.insert(quickest, string.format("%s %.2f", kind, least))
		end
		table.sort(quickest)
		return `{n} windups; quickest first blow: ` .. table.concat(quickest, ", ")
	end)

	t.test("roster: every archetype has its body, its weapons and a strike for each of them", function()
		for kind, a in Archetypes do
			local kit = Kit.get(a.kit)
			expect.truthy(kit.name == a.kit and a.loadout[1] == a.weapon, `{kind}: kit {kit.name}, weapon {a.weapon}`)
			for _, id in a.loadout do
				local w = Weapons.get(id)
				local whole, finishing = 0, 0
				for _, s in a.strikes[id] or {} do
					expect.truthy(table.find(w.openers, s.move), `{id}: {s.move} opens nothing`)
					expect.truthy(s.near < s.far and s.weight > 0, `{id} {s.move}: {s.near} .. {s.far}`)
					if s.finish then finishing += 1 else whole += 1 end
				end
				expect.truthy(whole >= 2 and finishing >= 1, `{kind} {id}: {whole} strikes, {finishing} finishing`)
			end
		end
		for id in Strikes do
			expect.truthy(Weapons.all[id], `strikes for {id}, which is no weapon`)
		end
	end)

	local FLAT = Vector3.new(1, 0, 1)
	local function towards(from: any, to: any): Vector3
		return ((to.character.now.frame.Position - from.character.now.frame.Position) * FLAT).Unit
	end

	t.test("Gladiator: once a blow of his has taken a limb he stops to be admired", function()
		local lost, at, struck, moved = 0, nil :: number?, false, 0
		for seed = 1, 6 do
			local whole, from = 4, nil :: Vector3?
			at = nil
			Bouts.fight({ kind = "Gladiator", style = "Still", seed = seed, seconds = 14, distance = 8, each = function(clock, opponent, person)
				local s, me = person.fighter.status, opponent.fighter
				if at and clock - at < 0.7 and clock - at > 0.3 then
					local action = me.machine.action
					struck = struck or (action ~= nil and action.kind == "Attack" and action.id ~= opponent.shown)
					from = from or me.character.now.frame.Position
					moved = math.max(moved, (me.character.now.frame.Position - from :: Vector3).Magnitude)
				end
				if s.alive and s.arms + s.legs < whole then
					whole, at, from = s.arms + s.legs, clock, nil
					lost += 1
					opponent.shown = me.machine.action and me.machine.action.id
				end
			end })
			if lost >= 2 then break end
		end
		expect.truthy(lost > 0, "nobody lost anything")
		expect.truthy(not struck, "struck on without a pause")
		return string.format("%d limbs, moved %.1f studs meanwhile", lost, moved)
	end)

	t.test("Assassin: rolls out of blows as long as he has breath, strikes, and is gone again", function()
		local r = Bouts.fight({ kind = "Assassin", style = "Masher", seed = 2, seconds = 25, distance = 12, sparring = true })
		local own = 0
		for _, b in r.blows do own += if b.own then 1 else 0 end
		local report = string.format("%d rolls, %d blows, giving ground %.0f%% of the time, gap %.1f", r.rolls, own, r.retreat * 100, r.distance)
		expect.truthy(r.rolls >= 2 and r.rolls <= 3 + 25 * 22 / 30, report)
		expect.truthy(own >= 4 and r.retreat > 0.08, report)
		return report
	end)

	t.test("Sentinel: keeps the distance of his spear, and shoves with the shield whoever gets past it", function()
		local far, n, bashes = 0, 0, 0
		for seed = 1, 3 do
		local r = Bouts.fight({ kind = "Sentinel", style = "Masher", seed = seed, seconds = 14, distance = 12, sparring = true, each = function(_, opponent, person)
			n += 1
			local gap = ((opponent.fighter.character.now.frame.Position - person.fighter.character.now.frame.Position) * FLAT).Magnitude
			far += if gap > 4.2 then 1 else 0
		end })
		for _, b in r.blows do bashes += if b.own and b.move == "Bash" then 1 else 0 end
		end
		local report = string.format("%d%% of the time beyond 4.2 studs, %d bashes", 100 * far / n, bashes)
		expect.truthy(far / n > 0.6 and bashes >= 2, report)
		return report
	end)

	t.test("Executioner: walks on, slowly, and never gives ground of his own accord", function()
		local back, fastest, n = 0, 0, 0
		Bouts.fight({ kind = "Executioner", style = "Wanderer", seed = 1, seconds = 20, distance = 14, sparring = true, each = function(_, opponent, person)
			local me, legs = opponent.fighter, opponent.legs
			n += 1
			back += if opponent.brain.move:Dot(towards(me, person.fighter)) < -0.3 then 1 else 0
			fastest = math.max(fastest, (legs.state.velocity * FLAT).Magnitude)
		end })
		local report = string.format("backwards %.0f%% of the time, at most %.1f studs/s", 100 * back / n, fastest)
		expect.truthy(back / n < 0.02 and fastest < 9, report)
		return report
	end)

	for _, kind in { "Gladiator", "Raider" } do
		t.test(`{kind}: takes the measure of a newcomer from a few steps away, and does not strike out of a run`, function()
			local soonest, fastest, struck, guarded = math.huge, 0, 0, 0
			for i, style in { "Wanderer", "Wanderer", "Wanderer", "Masher", "Masher", "Masher" } do
				local near, attacked, last, speed, shown = nil :: number?, false, nil :: Vector3?, 0, false
				Bouts.fight({ kind = kind, style = style, seed = i, seconds = 9, distance = 24, sparring = true, each = function(clock, opponent, person)
					local f, at = opponent.fighter, opponent.fighter.character.now.frame.Position
					local before = last
					last = at
					speed = if before then speed * 0.8 + ((at - before) * Vector3.new(1, 0, 1)).Magnitude * 60 * 0.2 else 0
					if attacked then return end
					near = near or if (at - person.fighter.character.now.frame.Position).Magnitude < 10.5 then clock else nil
					shown = shown or (f.machine.action ~= nil and f.machine.action.kind == "Guard")
					local theirs = person.fighter.machine.action
					if theirs and theirs.kind == "Attack" then
						attacked = true -- whoever is attacked may answer
					elseif f.machine.action and f.machine.action.kind == "Attack" then
						attacked = true
						struck += 1
						soonest, fastest = math.min(soonest, clock - (near :: number)), math.max(fastest, speed)
					end
				end })
				guarded += if shown then 1 else 0
			end
			local report = string.format("%d first blows, the soonest %.1f s after it came near, at most at %.1f studs/s, guard shown in %d of 6", struck, soonest, fastest, guarded)
			expect.truthy(struck >= 3 and soonest >= 1.1 and fastest <= 8.5 and guarded >= 5, report)
			return report
		end)
	end

	t.test("Champion: uses an ultimate he has earned, and shows somebody who repeats himself that he has read him", function()
		local used, nodded, shown = nil :: string?, 0, 0
		Bouts.fight({ kind = "Champion", style = "Still", seed = 1, seconds = 8, distance = 13, sparring = true, each = function(clock, opponent)
			if clock < 0.05 then opponent.fighter.vitals.meters.Longsword = 1 end
			local action = opponent.fighter.machine.action
			if action and action.move == "AirSlash" then used = used or string.format("%.1f s", clock) end
		end })
		expect.truthy(used, "never used it")
		for seed = 1, 4 do
			local at = nil :: number?
			Bouts.fight({ kind = "Champion", style = "Repeater", seed = seed, seconds = 20, distance = 10, sparring = true, each = function(clock, opponent, person)
				if opponent.brain.nodded[person.fighter] then at = at or clock end
			end })
			if at then nodded, shown = nodded + 1, shown + at end
		end
		local report = string.format("AirSlash after %s, the nod in %d of 4 bouts, after %.0f s", used :: string, nodded, shown / math.max(nodded, 1))
		expect.truthy(nodded >= 2, report)
		return report
	end)
end
