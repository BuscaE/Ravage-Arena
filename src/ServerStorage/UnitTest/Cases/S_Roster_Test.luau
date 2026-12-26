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
	local expect = t.expect

	-- Seconds from the first motion of a blow until it is live. The last roll that still saves a player at 20 ms comes
	-- 160 ms before that, at 80 ms 200 ms before, and people need about 250 ms to react.
	local LIGHT, HEAVY, CHAIN = 0.45, 0.65, 0.3
	local LESS: { [string]: number } = { Assassin = 0.4 } -- pays for it with reach and damage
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
					local floor = if w.hands == 0 then LIGHT else MORE[kind] or (if CombatState.heavy(w, move) then HEAVY else LESS[kind] or LIGHT)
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
end
