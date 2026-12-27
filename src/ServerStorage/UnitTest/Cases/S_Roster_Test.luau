--!native
-- The opponents as a roster: what holds for every one of them, and what each is there for.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local CombatState = require(Core.CombatState)
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Arena = require(Lab.Arena)
	local Archetypes = require(Lab.AI.Archetypes)
	local Director = require(Lab.AI.Director)
	local Mind = require(Lab.AI.Mind)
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
			expect.truthy(kit.name == a.kit and (a.loadout[1] or kit.natural[1]) == a.weapon, `{kind}: kit {kit.name}, weapon {a.weapon}`)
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

	-- Turned aside the wrong way every one of these goes through the middle, and nothing else would tell.
	t.test("strikes: a blow that is meant for a limb leaves somebody who stands there alive", function()
		local seen: { [string]: boolean }, n, killed = {}, 0, {}
		for kind, a in Archetypes do
			for _, id in a.loadout do
				if seen[id] then continue end
				seen[id] = true
				for _, s in a.strikes[id] do
					if s.finish then continue end
					local folder = Instance.new("Folder")
					folder.Parent = workspace
					local arena: any = Arena.new(folder, {})
					local gap = (s.near + s.far) / 2
					local target = arena:spawn({ kitName = "Player", frame = CFrame.lookAt(Vector3.new(0, 0, -gap), Vector3.zero), weapon = "Longsword" })
					local striker = arena:spawn({ kitName = a.kit, frame = CFrame.lookAlong(Vector3.zero, Mind.turned(Vector3.new(0, 0, -1), s.yaw)), weapon = id, tempo = a.tempo, tells = a.tells })
					expect.truthy(arena:request(striker, { kind = "Attack", move = s.move, pitch = s.pitch }), `{id} {s.move}`)
					for _ = 1, math.ceil((CombatState.windup(Weapons.get(id), Weapons.get(id).moves[s.move], false, a.tempo, a.tells) + 0.6) * 60) do arena:step(1 / 60) end
					n += 1
					if not target.status.alive then table.insert(killed, string.format("%s %s %.1f/%d", id, s.move, s.pitch, s.yaw)) end
					arena:clear(); folder:Destroy()
				end
			end
		end
		local report = `{#killed} of {n} killed: {table.concat(killed, ", ")}`
		expect.truthy(#killed <= 0.2 * n, report)
		return report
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

	-- Somebody stands before him, or runs round him: which blows come, does he guard or give ground, and how long does he rest?
	t.test("Ravager: fists for whoever stands in front of him, the arm for whoever is beside him, and never a step back", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local rows, others, back, rest, rests = {}, 0, 0, 0, 0
		for _, round in { 0, 1.8 } do
			local arena: any = Arena.new(folder, {})
			local requests = {}
			local director: any = Director.new(arena, { seed = 3, visible = function() return true end, onRequest = function(_, intent, ok)
				if ok then requests[intent.move or intent.kind] = (requests[intent.move or intent.kind] or 0) + 1 end
			end })
			local foe = director:add({ kind = "Ravager", frame = CFrame.identity })
			local kit = table.clone(Kit.get("Player"))
			kit.build = function(...)
				local grid, rig = Kit.get("Player").build(...)
				grid.damage = function() return false end
				return grid, rig
			end
			local target = arena:spawn({ kit = kit, frame = CFrame.new(0, 0, -5.5), weapon = "Longsword" })
			local angle, finished, thrownAt = 0, nil :: number?, -60
			target.character.drive = function(dt)
				angle += round * dt
				local middle = foe.fighter.character.now.frame.Position * FLAT
				return CFrame.lookAt(middle + Vector3.new(math.sin(angle), 0, -math.cos(angle)) * 5.5, middle)
			end
			for step = 1, 24 * 60 do
				director:step(1 / 60)
				arena:step(1 / 60)
				-- whom he has just thrown over his head he looks for where they were, for the time it takes him to see it
				thrownAt = if target.heldBy then step else thrownAt
				back += if step - thrownAt > 60 and foe.brain.move:Dot(towards(foe.fighter, target)) < -0.1 then 1 else 0
				local a = foe.fighter.machine.action
				if a and a.kind == "Attack" then
					if finished then rest, rests, finished = rest + step / 60 - finished, rests + 1, nil end
				elseif requests.Slam or requests.Maul or requests.Seize then
					finished = finished or step / 60
				end
			end
			for name, n in requests do others += if name ~= "Slam" and name ~= "Maul" and name ~= "Seize" then n else 0 end
			table.insert(rows, { slam = requests.Slam or 0, maul = requests.Maul or 0 })
			director:clear(); arena:clear()
		end
		folder:Destroy()
		local still, circling = rows[1], rows[2]
		local report = string.format("standing: %d Slams, %d Mauls; running round him: %d and %d; %.1f s of rest between two", still.slam, still.maul, circling.slam, circling.maul, rest / rests)
		expect.truthy(still.slam >= 2 and still.maul == 0, report)
		expect.truthy(circling.maul >= 2 and circling.maul > circling.slam, report)
		expect.equal(others, 0, "neither guards nor rolls")
		expect.equal(back, 0, "never a step back")
		expect.truthy(rest / rests >= 0.8, report) -- besides the 0.75 to 0.95 s that every blow takes to be over; at the first meeting twice that
		return report
	end)

	-- Whoever keeps close and walks round a giant gets some seconds at its back out of that, and not the whole fight.
	t.test("giants: nobody walks round them for ever", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local rows = {}
		for _, case in { { "Ravager", 3.6 }, { "Colossus", 4.4 } } :: { { any } } do
			local arena: any = Arena.new(folder, {})
			local blows, clock, last, longest = 0, 0, 0, 0
			local director: any = Director.new(arena, { seed = 3, visible = function() return true end, onRequest = function(_, intent, ok)
				if ok and intent.kind == "Attack" then
					blows += 1
					longest, last = if blows > 1 then math.max(longest, clock - last) else 0, clock
				end
			end })
			local foe = director:add({ kind = case[1], frame = CFrame.identity })
			local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.new(0, 0, -5.5), weapon = "Longsword" })
			local angle = 0
			target.character.drive = function(dt)
				angle += 7 / case[2] * dt -- a player's walk
				local middle = foe.fighter.character.now.frame.Position * FLAT
				return CFrame.lookAt(middle + Vector3.new(math.sin(angle), 0, -math.cos(angle)) * case[2], middle)
			end
			for _ = 1, 30 * 60 do
				clock += 1 / 60
				director:step(1 / 60)
				arena:step(1 / 60)
			end
			director:clear(); arena:clear()
			local row = string.format("%s: %d blows in 30 s, at most %.1f s between two", case[1], blows, longest)
			table.insert(rows, row)
			expect.truthy(blows >= 4 and longest <= 9 and clock - last <= 9, row)
		end
		folder:Destroy()
		return table.concat(rows, "; ")
	end)

	-- Somebody who rolls aside from what comes and stays there: his next blow is for whoever is beside him.
	t.test("Ravager: whoever rolled aside from the fists and stays beside him gets the arm, and has time to see it", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local rolls, arms, turned, soonest, seen = 0, 0, 0, math.huge, {}
		for seed = 1, 6 do
			local arena: any = Arena.new(folder, {})
			local blows, clock = {}, 0
			local director: any = Director.new(arena, { seed = seed, visible = function() return true end, onRequest = function(_, intent, ok)
				if ok and intent.kind == "Attack" then table.insert(blows, { move = intent.move, at = clock }) end
			end })
			local foe = director:add({ kind = "Ravager", frame = CFrame.identity })
			local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.new(0, 0, -6), weapon = "Longsword" })
			local side, left = if seed % 2 == 0 then 1 else -1, 0
			target.character.drive = function(dt)
				local here, middle = target.character.now.frame.Position, foe.fighter.character.now.frame.Position
				local to = ((middle - here) * FLAT).Unit
				if left > 0 then
					left -= dt
					here += to:Cross(Vector3.yAxis) * side * 7 / 0.55 * dt
				end
				return CFrame.lookAt(here, here + to)
			end
			while #blows < 2 and clock < 12 do
				clock += 1 / 60
				director:step(1 / 60)
				arena:step(1 / 60)
				local first = blows[1]
				if first and left == 0 and clock - first.at > 0.45 then left = 0.55 end
			end
			if #blows == 2 then
				local frame = foe.fighter.character.now.frame
				local to = ((target.character.now.frame.Position - frame.Position) * FLAT)
				rolls += 1
				arms += if blows[2].move == "Maul" then 1 else 0
				turned += math.deg(math.acos(math.clamp(frame.LookVector:Dot(to.Unit), -1, 1)))
				soonest = math.min(soonest, blows[2].at - blows[1].at)
				table.insert(seen, string.format("%s %.1f studs", blows[2].move, to.Magnitude))
			end
			director:clear(); arena:clear()
		end
		folder:Destroy()
		local report = string.format("%d of %d with the arm (%s), %.0f degrees beside him, soonest %.1f s after the first", arms, rolls, table.concat(seen, ", "), turned / math.max(rolls, 1), soonest)
		expect.truthy(rolls == 6 and arms >= 4, report)
		expect.truthy(soonest > 2, report)
		return report
	end)

	-- Somebody who does nothing but hold up a guard, with a trap to one side behind the Ravager's aim.
	t.test("Ravager: takes hold of whoever hides behind a guard, throws them, and lets them get up", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local seized, thrown, into, least, seen = 0, 0, 0, math.huge, {}
		for seed = 1, 4 do
			local arena: any = Arena.new(folder, {})
			local clock, opened, flying = 0, nil :: number?, nil :: number?
			local trap, middle = { kind = {} }, nil :: Vector3?
			local director: any = Director.new(arena, { seed = seed, visible = function() return true end,
				danger = function(at: Vector3, radius: number)
					local off = if middle then ((at - middle) * FLAT) else nil
					return if off and off.Magnitude < 4 + radius then { level = 0.15, way = if off.Magnitude > 0.1 then off.Unit else Vector3.xAxis, out = 1, due = nil, trap = trap } else nil
				end,
				onRequest = function(_, intent, ok)
					if ok and intent.kind == "Attack" then
						if intent.move == "Seize" then seized += 1 end
						if flying then least = math.min(least, clock - flying) flying = nil end
					end
				end })
			local foe = director:add({ kind = "Ravager", frame = CFrame.identity })
			local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -6), Vector3.zero), weapon = "Longsword" })
			local held = false
			while clock < 22 and not (opened and clock > opened + 6) do
				clock += 1 / 60
				if not target.machine.action and not target.heldBy then arena:request(target, { kind = "GuardUp" }) end
				director:step(1 / 60)
				arena:step(1 / 60)
				if target.heldBy and not held then
					held = true
					thrown += 1
					-- the trap is where he can still turn to, but does not look
					local frame = foe.fighter.character.now.frame
					middle = frame.Position + CFrame.Angles(0, math.rad(if seed % 2 == 0 then 28 else -28), 0) * frame.LookVector * 17
				elseif held and not target.heldBy and not opened then
					opened, flying = clock, clock
				elseif opened and clock - opened > 1 and clock - opened < 1.02 then
					local off = ((target.character.now.frame.Position - (middle :: Vector3)) * FLAT).Magnitude
					into += if off < 6 then 1 else 0
					table.insert(seen, string.format("%.0f", off))
				end
			end
			director:clear(); arena:clear()
		end
		folder:Destroy()
		local report = string.format("%d of 4 thrown (%d attempts), %d of them into the trap (%s studs from its middle), next blow %.1f s after letting go at the soonest", thrown, seized, into, table.concat(seen, ", "), least)
		-- whether they land where he aims is only reported
		expect.truthy(thrown >= 3 and least > 2, report)
		return report
	end)

	-- Somebody keeps sixteen studs away from him, once in the open and once with a wall behind them.
	t.test("Ravager: runs down whoever keeps away, and is only sometimes too wise to run against a wall", function()
		local rows, runs, earliest = {}, {}, math.huge
		for _, wall in { false, true } do
			local asked, first = 0, {}
			for seed = 1, 4 do
				local folder = Instance.new("Folder")
				folder.Parent = workspace
				local arena: any = Arena.new(folder, {})
				local clock = 0
				local foe, target
				local director: any = Director.new(arena, { seed = seed, visible = function(from: Vector3, to: Vector3)
					-- the wall: whatever looks more than two studs past them
					local over = (to - from).Magnitude - (target.character.now.frame.Position - from).Magnitude
					return not wall or over < 2
				end, onRequest = function(_, intent, ok)
					if ok and intent.move == "Ram" then
						asked += 1
						first[seed] = first[seed] or clock
					end
				end })
				target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.lookAt(Vector3.new(0, 0, -16), Vector3.zero), weapon = "Longsword" })
				foe = director:add({ kind = "Ravager", frame = CFrame.identity })
				target.character.drive = function()
					local at = foe.fighter.character.now.frame.Position * FLAT
					return CFrame.lookAt(at + Vector3.new(0, 0, -16), at)
				end
				while clock < 16 do
					clock += 1 / 60
					director:step(1 / 60)
					arena:step(1 / 60)
				end
				director:clear(); arena:clear(); folder:Destroy()
			end
			local soonest = math.huge
			for _, at in first do soonest = math.min(soonest, at) end
			earliest = math.min(earliest, soonest)
			table.insert(runs, asked)
			table.insert(rows, string.format("%s: %d runs in 4 times 16 s, the first after %.1f s", if wall then "wall behind them" else "open", asked, soonest))
		end
		local report = table.concat(rows, "; ")
		expect.truthy(runs[1] >= 3 and runs[1] <= 8 and runs[2] >= 1 and earliest > 5, report)
		return report
	end)

	t.test("Stalker: runs round whoever it hunts, out of their reach, leaps, strikes, and is gone again", function()
		local out, n, fastest, moves, first = 0, 0, 0, {}, math.huge
		for seed = 1, 2 do
			local r = Bouts.fight({ kind = "Stalker", style = "Wanderer", seed = seed, seconds = 24, distance = 16, sparring = true, each = function(_, opponent, person)
				n += 1
				out += if ((opponent.fighter.character.now.frame.Position - person.fighter.character.now.frame.Position) * FLAT).Magnitude > 7.5 then 1 else 0
				fastest = math.max(fastest, (opponent.legs.state.velocity * FLAT).Magnitude)
			end })
			for _, b in r.blows do
				if b.own then
					moves[b.move] = (moves[b.move] or 0) + 1
					if b.move == "Pounce" then first = math.min(first, b.at) end
				end
			end
		end
		local claws = (moves.Claw or 0) + (moves.Bite or 0)
		local report = string.format("%d leaps, the first after %.1f s, %d times claws and teeth; %.0f%% of the time out of reach, up to %.0f studs/s", moves.Pounce or 0, first, claws, 100 * out / n, fastest)
		expect.truthy((moves.Pounce or 0) >= 2 and claws >= 2 and first > 3, report)
		expect.truthy(out / n > 0.45 and fastest > 12, report)
		return report
	end)

	t.test("Stalker: with a wall near by it goes up there now and then, and comes down on whoever is far enough off", function()
		local walls = t.here and t.here.walls
		if not walls then return "needs the walls of the local runner" end
		local HIGH, FAR, GAP = 14, 17.5, 9 -- a hall around the one it hunts, whose walls are a leap away from them
		for i = 0, 3 do
			table.insert(walls, { CFrame = CFrame.new(0, 0, -GAP) * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, HIGH / 2, -FAR), Size = Vector3.new(2 * FAR + 2, HIGH, 2) })
		end
		local rows, seldom = {}, 0
		for _, style in { "Still", "Wanderer" } do
			local drops, landed, first, others = 0, 0, math.huge, 0
			for seed = 1, 2 do
				local r = Bouts.fight({ kind = "Stalker", style = style, seed = seed, seconds = 45, distance = GAP, ring = 24, sparring = true, walls = true })
				for _, b in r.blows do
					if b.own and b.move == "Drop" then
						drops += 1
						landed += if b.landed then 1 else 0
						first = math.min(first, b.at)
					elseif b.own then
						others += 1
					end
				end
			end
			table.insert(rows, string.format("%s: %d times down from a wall in 90 s, %d of them on somebody, the first after %.1f s, %d other blows", style, drops, landed, first, others))
			if style == "Still" then
				seldom = if first > 8 and drops <= 7 and others >= 6 then drops else 0
			end
		end
		local report = table.concat(rows, "; ")
		expect.truthy(seldom >= 2, report)
		return report
	end)

	t.test("great opponents: everybody gets a look at them before they strike, however good they are", function()
		local rows = {}
		for _, kind in { "Ravager", "Stalker", "Colossus" } do
			for _, skill in { 0.5, 1 } do
				local r = Bouts.fight({ kind = kind, style = "Still", seed = 3, seconds = 9, distance = 8, sparring = true, spawn = { skill = skill } })
				local first = r.first or math.huge
				table.insert(rows, string.format("%s %.1f s", kind, first))
				expect.truthy(first >= 3 and first < 8, `{kind}, skill {skill}: strikes after {first} s`)
			end
		end
		return table.concat(rows, ", ")
	end)

	-- Somebody at its feet, somebody before it, and somebody who keeps behind it.
	t.test("Colossus: its foot for whoever is at its feet, its fists for whoever is before it, and time for whoever is behind it", function()
		local rows = {}
		for _, case in { { gap = 3.4, turn = 0 }, { gap = 6.8, turn = 0 }, { gap = 5, turn = 1.9 } } do
			local folder = Instance.new("Folder")
			folder.Parent = workspace
			local arena: any = Arena.new(folder, {})
			local clock, row = 0, { Stomp = 0, fists = 0, behind = 0, n = 0 }
			local director: any = Director.new(arena, { seed = 4, visible = function() return true end, onRequest = function(_, intent, ok)
				if ok and intent.kind == "Attack" then row[if intent.move == "Stomp" then "Stomp" else "fists"] += 1 end
			end })
			local foe = director:add({ kind = "Colossus", frame = CFrame.identity })
			local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.new(0, 0, -case.gap), weapon = "Longsword" })
			local angle = 0
			target.character.drive = function(dt)
				angle += case.turn * dt
				local middle = foe.fighter.character.now.frame.Position * FLAT
				return CFrame.lookAt(middle + Vector3.new(math.sin(angle), 0, -math.cos(angle)) * case.gap, middle)
			end
			while clock < 24 do
				clock += 1 / 60
				director:step(1 / 60)
				arena:step(1 / 60)
				row.n += 1
				row.behind += if foe.brain.heading:Dot(towards(foe.fighter, target)) < 0.3 then 1 else 0
			end
			table.insert(rows, row)
			director:clear(); arena:clear(); folder:Destroy()
		end
		local feet, before, round = rows[1], rows[2], rows[3]
		local report = string.format("at its feet %d Stomps and %d fists, before it %d and %d, running round it %d and %d, and %.0f%% of the time out of its sight",
			feet.Stomp, feet.fists, before.Stomp, before.fists, round.Stomp, round.fists, 100 * round.behind / round.n)
		expect.truthy(feet.Stomp > feet.fists and before.fists >= 3 and before.fists >= before.Stomp and round.behind / round.n > 0.4, report)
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
