--!native
-- How opponents choose: personalities, adaptation. Measured in bouts against stand-ins with a player's legs (StandIns).
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Adaptation = require(Lab.AI.Adaptation)
	local Archetypes = require(Lab.AI.Archetypes)
	local Defence = require(Lab.AI.Defence)
	local Perception = require(Lab.AI.Perception)
	local Personalities = require(Lab.AI.Personalities)
	local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)
	local Bouts = require(script.Parent.Parent.Bouts)
	local expect = t.expect

	t.test("personalities: every one shifts any temper to something sane, hurt or not", function()
		local n = 0
		for kind, archetype in Archetypes do
			expect.truthy(Personalities.all[archetype.personality], `{kind}: no personality {archetype.personality}`)
			for name, personality in Personalities.all do
				for _, part in { personality.calm, personality.hurt or {} } do
					for _, list in { part.times or {}, part.plus or {} } do
						for key in list do
							expect.truthy(archetype.temper[key] ~= nil, `{name} shifts {key}, which {kind} does not have`)
						end
					end
				end
				for _, hurt in { 0, 0.5, 1 } do
					local temper = Personalities.temper(archetype.temper, name, hurt)
					for key, value in temper :: any do
						if type(value) == "table" then
							expect.truthy(value[1] >= 0 and value[1] <= value[2] and value[2] < 60, `{kind} {name} {key}: {value[1]} .. {value[2]}`)
						elseif key ~= "preferred" and key ~= "patience" then
							expect.truthy(value >= 0 and value <= 1, `{kind} {name} {key}: {value}`)
						end
					end
					n += 1
				end
			end
			local same = Personalities.temper(archetype.temper, "Balanced", 1)
			for key, value in archetype.temper :: any do
				expect.truthy(type(value) == "table" or same[key] == value, `Balanced changes {key}`)
			end
		end
		return `{n} tempers`
	end)

	t.test("personalities: a Berserker cares less the more it is hurt, and only by what it chooses", function()
		local base = Archetypes.Raider.temper
		local fresh, torn = Personalities.temper(base, "Berserker", 0), Personalities.temper(base, "Berserker", 1)
		expect.truthy(torn.cooldown[2] < fresh.cooldown[2] * 0.4 and torn.guard == 0 and torn.flinch == 0 and torn.preferred < fresh.preferred)
		expect.truthy(Personalities.hurt(0.02, 0) < 0.1 and Personalities.hurt(0.1, 1) > 0.6 and Personalities.hurt(1, 4) == 1)
	end)

	local function many(options, seeds: number)
		local total = Bouts.total()
		for seed = 1, seeds do
			local o = table.clone(options)
			o.seed = seed
			Bouts.add(total, Bouts.fight(o))
		end
		return Bouts.numbers(total)
	end

	t.test("personalities: the same Raider fights differently with each", function()
		local n, share, out = {}, {}, {}
		for _, name in { "Aggressive", "Balanced", "Defensive", "Cowardly" } do
			local steps, behind = 0, 0
			n[name] = many({ kind = "Raider", personality = name, style = "Still", seconds = 16, distance = 10, each = function(_, opponent)
				local action = opponent.fighter.machine.action
				steps += 1
				behind += if action and action.kind == "Guard" then 1 else 0
			end }, 4)
			share[name] = behind / steps
			table.insert(out, string.format("%s: first %.1f s, %.0f attacks a minute, %.0f%% of the time behind its guard, gap %.1f", name, n[name].first, n[name].attacks, 100 * share[name], n[name].distance))
		end
		local report = table.concat(out, "; ")
		expect.truthy(n.Aggressive.first < n.Balanced.first and n.Balanced.first + 1 < n.Defensive.first, report)
		expect.truthy(n.Aggressive.attacks > 1.5 * n.Defensive.attacks and n.Defensive.attacks > n.Cowardly.attacks, report)
		expect.truthy(share.Defensive > 1.4 * share.Balanced and share.Balanced > 1.4 * share.Aggressive, report)
		expect.truthy(n.Cowardly.distance > n.Balanced.distance + 1, report)
		return report
	end)

	t.test("alone nobody is kept waiting, not even by a cowardly beginner; while others fight, that one may hang back", function()
		local function watch(kind: string, crowded: boolean): (number, number)
			local longest, blows = 0, 0
			for seed = 1, 2 do
				local since, striking = nil :: number?, false
				Bouts.fight({ kind = kind, personality = "Cowardly", spawn = { skill = 0 }, style = "Still", seed = seed, seconds = 30, distance = 18, sparring = true,
					each = function(clock, opponent, person)
						local gap = (opponent.fighter.character.now.frame.Position - person.fighter.character.now.frame.Position).Magnitude
						if not since and gap > 12 then
							return
						end
						if crowded and opponent.brain then
							opponent.brain.io.crowded = function() return true end
						end
						local action = opponent.fighter.machine.action
						local now = action ~= nil and action.kind == "Attack"
						blows += if now and not striking then 1 else 0
						since = if now then clock else since or clock
						longest = math.max(longest, clock - since :: number)
						striking = now
					end })
			end
			return longest, blows
		end
		local out = {}
		for _, kind in { "Gladiator", "Raider" } do
			local alone, often = watch(kind, false)
			local among, seldom = watch(kind, true)
			table.insert(out, string.format("%s: alone %d blows, at most %.1f s without one; among others %d, %.1f s", kind, often, alone, seldom, among))
			expect.truthy(alone < 7, out[#out])
			expect.truthy(often > 1.5 * seldom, out[#out])
		end
		return table.concat(out, "; ")
	end)

	t.test("a Sentinel turns heavy blows away now and then, never two in a row, and shows it before", function()
		local blows, parried, unseen, row, most = 0, 0, 0, 0, 0
		for seed = 1, 3 do
			local high = nil :: number? -- since when his shield has been up there
			local shown = {} :: { [number]: number } -- blow -> how long the shield had been there when it began
			local id, n = nil :: number?, 0
			local r = Bouts.fight({ kind = "Sentinel", spawn = { skill = 0.8 }, weapon = "Hammer", style = "Allround", seed = seed, seconds = 45, sparring = true,
				each = function(clock, opponent, person)
					local his, action = opponent.fighter.machine.action, person.fighter.machine.action
					local up = his ~= nil and his.kind == "Guard" and his.move == "High" and not his.releasedAt
					if action and action.kind == "Attack" and action.id ~= id then
						id = action.id
						n += 1
						shown[n] = if high then clock - high else 0
					end
					high = if up then high or clock else nil
				end })
			n, row = 0, 0
			for _, b in r.blows do
				if not b.own then
					n += 1
					blows += 1
					parried += if b.parried then 1 else 0
					unseen += if b.parried and (shown[n] or 0) < 0.15 then 1 else 0
					row = if b.parried then row + 1 else 0
					most = math.max(most, row)
				end
			end
		end
		local report = `{parried} of {blows} turned away, {most} in a row, {unseen} without a warning`
		expect.truthy(parried >= 2 and parried <= 0.16 * blows and most == 1 and unseen == 0, report)
		return report
	end)

	t.test("adaptation: a habit is learned, variety is not, one blow says next to nothing, and all of it fades", function()
		local of = {}
		local memory = Adaptation.new({})
		Adaptation.learn(memory, of, "Blow", "Left/Middle", 0)
		local once = Adaptation.expects(memory, of, "Blow", "Left/Middle", 0)
		expect.truthy(once > 0 and once < 0.2, `after one: {once}`)
		for i = 1, 40 do
			Adaptation.learn(memory, of, "Blow", "Left/Middle", i)
		end
		local habit = Adaptation.expects(memory, of, "Blow", "Left/Middle", 40)
		expect.truthy(habit > 0.5 and habit <= memory.cap, `a habit: {habit}`)
		expect.equal(Adaptation.likely(memory, of, "Blow", 40), "Left/Middle")
		expect.equal(Adaptation.expects(memory, of, "Blow", "Right/Low", 40), 0)
		local later = Adaptation.expects(memory, of, "Blow", "Left/Middle", 40 + 5 * memory.halfLife)
		expect.truthy(later < habit / 2, `long after: {later}`)
		local varied = Adaptation.new({})
		for i = 1, 40 do
			Adaptation.learn(varied, of, "Blow", ({ "Left/Low", "Right/Middle", "High/High", "Left/High", "Right/Low" })[i % 5 + 1], i)
		end
		local _, most = Adaptation.likely(varied, of, "Blow", 40)
		expect.truthy(most < 0.05, `variety: {most}`)
		expect.equal(Adaptation.expects(nil, of, "Blow", "Left/Middle", 0), 0)
		Adaptation.forget(memory, {})
		expect.equal(next(memory.of), nil)
		return string.format("once %.2f, habit %.2f, much later %.2f, varied %.2f", once, habit, later, most)
	end)

	t.test("adaptation: watching a fight teaches a habit, and nothing about somebody who has none", function()
		local sure, out = {}, {}
		for _, style in { "Repeater", "Varied" } do
			Bouts.fight({ kind = "Raider", style = style, seed = 1, seconds = 18, distance = 7, sparring = true, spawn = { adapts = {} }, each = function(clock, opponent, person)
				local _, most = Adaptation.likely(opponent.brain.memory, person.fighter, "Blow", clock)
				sure[style] = math.max(sure[style] or 0, if clock > 9 then most else 0)
			end })
			table.insert(out, string.format("%s: %.2f", style, sure[style]))
		end
		local report = "expects at most " .. table.concat(out, ", ")
		expect.truthy(sure.Repeater > 0.3 and sure.Varied < sure.Repeater - 0.12, report)
		return report
	end)

	-- The same blow, answered a few hundred times: by somebody who has seen it often, never, or expects another one.
	t.test("adaptation: the blow it expects meets the right guard more often, another one less often", function()
		local share: { [string]: number } = {}
		Bouts.fight({ kind = "Raider", style = "Still", seed = 1, seconds = 4, distance = 5, sparring = true, spawn = { adapts = {} }, each = function(clock, opponent, person)
			if share.expected or clock < 0.5 or opponent.fighter.machine.action then
				return -- (whoever has a guard up already is asked for the line only)
			end
			local brain, of = opponent.brain, person.fighter
			local seen = Perception.look(of, clock)
			seen.action, seen.move, seen.actionWeapon, seen.actionId = "Attack", "Slash", "Longsword", 99
			seen.t, seen.startup, seen.pitch, seen.stopped = 0.02, 0.26, -0.15, false
			local blow = Adaptation.blow(seen) :: string
			local right = Weapons.guardAgainst(Weapons.get("Longsword"), "Slash", seen.side, 1)
			for name, learned in { expected = blow, surprised = "High/High", none = "" } do
				brain.memory = Adaptation.new({})
				for i = 1, if learned ~= "" then 8 else 0 do
					Adaptation.learn(brain.memory, of, "Blow", learned, clock)
				end
				local met = 0
				for _ = 1, 600 do
					brain.guardAt, brain.guardLine, brain.rollAt = nil, nil, nil
					brain.pressed, brain.lastBlow, brain.punishUntil = 0, nil, 0 -- every one is the first in a while
					Defence.answer(brain, of, seen, clock)
					met += if brain.guardAt and brain.guardLine == right then 1 else 0
				end
				share[name] = met / 600
			end
		end })
		local report = string.format("right guard: %.0f%% unknown, %.0f%% expected, %.0f%% surprised", share.none * 100, share.expected * 100, share.surprised * 100)
		expect.truthy(share.expected > share.none + 0.05 and share.expected < 0.99, report)
		expect.truthy(share.surprised < share.none - 0.1, report)
		return report
	end)

	-- A blow from the side of his spear, and one that his shield holds, five times each, by a few hundred Sentinels.
	t.test("shield: a blow that comes round it catches him out at first, and less and less often", function()
		local rows, away = {}, {}
		Bouts.fight({ kind = "Sentinel", style = "Still", seed = 1, seconds = 4, distance = 5, sparring = true, each = function(clock, opponent, person)
			if away.Slash or clock < 0.5 or opponent.fighter.machine.action then
				return
			end
			local brain, of = opponent.brain, person.fighter
			local seen = Perception.look(of, clock)
			seen.action, seen.actionWeapon, seen.actionId = "Attack", "Longsword", 99
			seen.t, seen.startup, seen.pitch, seen.stopped = 0.02, 0.26, -0.15, false
			for _, move in { "Backslash", "Slash" } do
				local steps = { 0, 0, 0, 0, 0 }
				seen.move = move
				for _ = 1, 300 do
					brain.gaps = 0
					for i = 1, 5 do
						brain.guardAt, brain.guardLine, brain.rollAt, brain.retreatUntil = nil, nil, nil, 0
						brain.pressed, brain.lastBlow, brain.punishUntil = 0, nil, 0
						Defence.answer(brain, of, seen, clock)
						steps[i] += if brain.retreatUntil > clock and not brain.guardAt then 1 / 300 else 0
					end
				end
				away[move] = steps
				table.insert(rows, string.format("%s %.0f, %.0f, %.0f, %.0f, %.0f%%", move, steps[1] * 100, steps[2] * 100, steps[3] * 100, steps[4] * 100, steps[5] * 100))
			end
		end })
		local report = "steps away from " .. table.concat(rows, "; ")
		expect.truthy(away.Backslash[1] < 0.3 and away.Backslash[3] > away.Backslash[1] + 0.2 and away.Backslash[5] < 0.95, report)
		expect.truthy(away.Slash[5] < 0.3, report)
		return report
	end)

	t.test("stand-ins: they run as fast as a player and see late", function()
		local fastest = 0
		local last
		Bouts.fight({ kind = "Raider", style = "Masher", seed = 1, seconds = 1.2, distance = 22, each = function(_, _, person)
			local at = person.fighter.character.now.frame.Position
			if last then fastest = math.max(fastest, (at - last).Magnitude * 60) end
			last = at
		end })
		expect.near(fastest, 12, 0.6)
	end)
end
