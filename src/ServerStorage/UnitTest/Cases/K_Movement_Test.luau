-- How bodies travel (Locomotion, Legs), what the server accepts of a player's capsule (MovementGuard), and what damage
-- does to a fighter's abilities.
return function(t)
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerStorage = game:GetService("ServerStorage")
	local expect = t.expect
	local Core = ReplicatedStorage.VoxelCore
	local Locomotion = require(Core.Locomotion)
	local Support = require(ServerStorage.UnitTest.Support)

	local FORWARD, RIGHT = Vector3.new(0, 0, -1), Vector3.new(1, 0, 0)

	-- Runs one input for a while. each(state, travel, stageBefore) sees every frame.
	local function run(s, p, input, seconds, hz, each)
		local travel = Vector3.zero
		for _ = 1, math.round(seconds * hz) do
			local before = s.stage
			local d = Locomotion.step(s, p, input, 1 / hz)
			travel += d
			if each then each(s, d, before) end
		end
		return travel
	end
	local function hopInput(wish, face, action, actionT)
		return { wish = wish or FORWARD, face = face, mode = "Hop", action = action, actionT = actionT }
	end

	t.test("hop: a planted foot does not travel, and the flight keeps the direction of take-off", function()
		for _, kit in { "Player", "Brute" } do
			local p, s = Locomotion.params(kit), Locomotion.new(0)
			local planted, worst, direction, flights = 0, 0, nil, 0
			local wish = FORWARD
			local clock = 0
			for _ = 1, 600 do
				clock += 1 / 60
				-- the player keeps changing their mind, also in mid air
				wish = if clock % 1.3 < 0.4 then FORWARD elseif clock % 1.3 < 0.8 then RIGHT else -FORWARD
				local before = s.stage
				local d = Locomotion.step(s, p, hopInput(wish), 1 / 60)
				if before == "Flight" and s.stage == "Flight" then
					if direction then
						worst = math.max(worst, math.deg(math.acos(math.clamp(direction:Dot(s.velocity.Unit), -1, 1))))
					else
						direction = s.velocity.Unit
						flights += 1
					end
				else
					direction = nil
					if before ~= "Flight" and s.stage ~= "Flight" then
						planted += d.Magnitude
					end
				end
			end
			expect.equal(planted, 0, `{kit} travel with the foot down`)
			expect.truthy(flights > 10, `{kit} hops: {flights}`)
			expect.truthy(worst < 4, `{kit} direction changed {worst} degrees in flight`)
		end
	end)

	t.test("hop: average speed and height are those of a heavy, one-legged body", function()
		local out = {}
		for kit, range in { Player = { 5, 6 }, Raider = { 5, 6 }, Humanoid = { 5, 6 }, Brute = { 4, 5 } } do
			local p, s = Locomotion.params(kit), Locomotion.new(0)
			local top, contacts, air = 0, {}, false
			local clock = 0
			run(s, p, hopInput(), 2, 120)
			local travel = run(s, p, hopInput(), 6, 120, function(state)
				clock += 1 / 120
				top = math.max(top, state.air)
				if air and state.stage ~= "Flight" then table.insert(contacts, clock) end
				air = state.stage == "Flight"
			end)
			local speed = travel.Magnitude / 6
			local period = (contacts[#contacts] - contacts[1]) / (#contacts - 1)
			expect.truthy(speed >= range[1] and speed <= range[2], `{kit} speed {speed}`)
			expect.truthy(top >= 0.59 and top <= 0.9, `{kit} height {top}`)
			expect.truthy(period >= 0.45 and period <= 0.6, `{kit} seconds per hop {period}`)
			table.insert(out, string.format("%s %.2f studs/s, %.2f high, %.3f s", kit, speed, top, period))
		end
		table.sort(out)
		return table.concat(out, "; ")
	end)

	t.test("hop: the same at 30, 60 and 144 frames per second", function()
		local ends = {}
		for _, hz in { 30, 60, 144 } do
			local p, s = Locomotion.params("Player"), Locomotion.new(0)
			local at = run(s, p, hopInput(FORWARD), 2, hz)
			at += run(s, p, hopInput(RIGHT, 1.5), 2, hz)
			at += run(s, p, hopInput(Vector3.zero), 1, hz)
			at += run(s, p, hopInput(-FORWARD), 1.5, hz)
			table.insert(ends, { at = at, air = s.air, yaw = s.yaw, stage = s.stage })
		end
		for i = 2, 3 do
			expect.near((ends[i].at - ends[1].at).Magnitude, 0, 0.02, "position")
			expect.near(ends[i].air, ends[1].air, 0.02, "height")
			expect.near(ends[i].yaw, ends[1].yaw, 0.02, "yaw")
			expect.equal(ends[i].stage, ends[1].stage, "stage")
		end
	end)

	t.test("hop: starts gently, settles with a small hop, loses momentum when reversing", function()
		local p = Locomotion.params("Player")
		local function flights(s, input, seconds)
			local list, current = {}, nil
			run(s, p, input, seconds, 120, function(state, d, before)
				if state.stage == "Flight" or before == "Flight" then
					if not current then current = { length = 0, top = 0 } table.insert(list, current) end
					current.length += d.Magnitude
					current.top = math.max(current.top, state.air)
					if state.stage ~= "Flight" then current = nil end
				end
			end)
			return list
		end
		local s = Locomotion.new(0)
		local going = flights(s, hopInput(), 2)
		expect.truthy(going[1].length < going[2].length * 0.85, "the first hop is shorter")
		-- let go while planted after a full hop
		while s.stage ~= "Land" do Locomotion.step(s, p, hopInput(), 1 / 120) end
		local loaded = false
		for _ = 1, 40 do
			local before = s.stage
			Locomotion.step(s, p, hopInput(Vector3.zero), 1 / 120)
			if s.stage == "Flight" then expect.equal(before, "Load", "no flight without a load") break end
			loaded = loaded or s.stage == "Load"
		end
		expect.truthy(loaded, "the settling hop is pushed off like any other")
		local stopping = flights(s, hopInput(Vector3.zero), 2)
		expect.equal(#stopping, 1, "one settling hop")
		expect.truthy(stopping[1].length < going[2].length * 0.3 and stopping[1].top < p.height * 0.6, "it is small")
		expect.equal(s.stage, "Stand")
		s = Locomotion.new(0)
		flights(s, hopInput(), 2)
		while s.stage ~= "Land" do Locomotion.step(s, p, hopInput(), 1 / 120) end
		local back = flights(s, hopInput(-FORWARD), 1)
		expect.truthy(back[1].length < going[2].length * 0.65, "reversing starts over")
	end)

	t.test("hop: turning is limited, and turning hard on the spot takes a balance hop", function()
		local p, s = Locomotion.params("Player"), Locomotion.new(0)
		Locomotion.step(s, p, hopInput(Vector3.zero, 3), 0.05)
		expect.truthy(s.yaw <= p.turnPlanted * 0.05 + 1e-6, "no instant turn")
		local top = 0
		local travel = run(s, p, hopInput(Vector3.zero, 3), 1.5, 60, function(state) top = math.max(top, state.air) end)
		expect.near(s.yaw, 3, 1e-6)
		expect.truthy(top > 0.2 and top < p.height, `balance hop height {top}`)
		expect.equal(travel, Vector3.zero, "it hops on the spot")
		local calm = Locomotion.new(0)
		top = 0
		run(calm, p, hopInput(Vector3.zero, 0.5), 1, 60, function(state) top = math.max(top, state.air) end)
		expect.equal(top, 0, "a small turn needs no hop")
	end)

	t.test("hop: a shove moves a planted body by throwing it, and throws a flying one further", function()
		local p = Locomotion.params("Player")
		local s = Locomotion.new(0)
		s.mode = "Hop"
		Locomotion.shove(s, RIGHT * 12)
		expect.truthy(s.stage == "Load" and s.load <= 0.06, "the leg gives for an instant")
		local travel = run(s, p, hopInput(Vector3.zero), 1.5, 60)
		expect.truthy(travel.X > 1 and math.abs(travel.Z) < 1e-6, `stumbled {travel}`)
		local function flight(shove)
			local state = Locomotion.new(0)
			while state.stage ~= "Flight" do Locomotion.step(state, p, hopInput(), 1 / 120) end
			if shove then Locomotion.shove(state, FORWARD * 12) end
			local d, land = Vector3.zero, nil
			while state.stage == "Flight" do d += Locomotion.step(state, p, hopInput(), 1 / 120) end
			land = state.land
			return d.Magnitude, land
		end
		local plain, plainLand = flight(false)
		local shoved, stumbleLand = flight(true)
		expect.truthy(shoved > plain + 1, `further: {plain} -> {shoved}`)
		expect.truthy(stumbleLand > plainLand, "and lands badly")
	end)

	t.test("hop: losing a leg while running throws the body on in that direction", function()
		local p, s = Locomotion.params("Player"), Locomotion.new(0)
		run(s, p, { wish = FORWARD, mode = "Normal" }, 1, 60)
		local travel = Locomotion.step(s, p, hopInput(Vector3.zero), 1 / 60)
		run(s, p, hopInput(Vector3.zero), 0.05, 60, function(_, d) travel += d end)
		expect.equal(s.stage, "Flight")
		travel += run(s, p, hopInput(Vector3.zero), 1.5, 60)
		expect.truthy(-travel.Z > 1.5 and s.stage == "Stand", `stumble {travel}`)
		local still = Locomotion.new(0)
		Locomotion.step(still, p, hopInput(Vector3.zero), 1 / 60)
		expect.equal(still.stage, "Stand", "standing, nothing to stumble from")
	end)

	t.test("hop: a kick on the only leg is a hop kick, at the top when the foot strikes", function()
		local p, s = Locomotion.params("Player"), Locomotion.new(0)
		local action = { id = 7, kind = "Attack", weapon = "Kick", move = "Kick", limb = "RightLeg", pitch = 0, startup = 0.3, duration = 0.82 }
		local clock, best, at = 0, 0, 0
		run(s, p, hopInput(Vector3.zero), 0.8, 120, function() end)
		for _ = 1, 100 do
			clock += 1 / 120
			local travel = Locomotion.step(s, p, hopInput(Vector3.zero, nil, action, clock), 1 / 120)
			expect.equal(travel, Vector3.zero)
			if s.air > best then best, at = s.air, clock end
		end
		expect.near(at, 0.36, 0.03, "top of the hop")
		expect.truthy(best > 0.3, "off the ground")
		expect.equal(s.stage, "Stand", "one hop per kick")
	end)

	t.test("hop: an observer reads the stage of a hop from the height alone", function()
		local p, s = Locomotion.params("Player"), Locomotion.new(0)
		local landed, previous, wrong, frames = 10, 0, 0, 0
		run(s, p, hopInput(), 3, 60, function(state)
			landed = if state.air > 0 then 0 else landed + 1 / 60
			local stage, fraction = Locomotion.hopStage(p, state.air, (state.air - previous) * 60, landed)
			previous = state.air
			expect.truthy(fraction >= 0 and fraction <= 1)
			frames += 1
			if stage ~= state.stage then wrong += 1 end
		end)
		expect.truthy(wrong < frames * 0.1, `{wrong} of {frames} frames misread`)
	end)

	t.test("hop: the leg straightens gently out of a load that is given up, and only take-off is fast", function()
		local p, s = Locomotion.params("Player"), Locomotion.new(0)
		s.mode = "Hop"
		local previous = 0
		local function step(wish)
			Locomotion.step(s, p, hopInput(wish), 1 / 120)
			local rise = (s.air - previous) * 120
			previous = s.air
			return rise
		end
		while s.air > -0.15 do step(FORWARD) end
		for i = 1, 40 do
			-- giving up, and half way up asking again
			local rise = step(if i < 8 then Vector3.zero else FORWARD)
			if s.stage ~= "Flight" then expect.truthy(rise < 3, `up at {rise}`) end
		end
		s, previous = Locomotion.new(0), 0
		s.mode = "Hop"
		while s.air > -0.15 do step(FORWARD) end
		for _ = 1, 30 do
			local rise = step(Vector3.zero)
			expect.truthy(rise >= 0 and rise <= 2, `straightening at {rise}`)
		end
		expect.equal(s.air, 0)
	end)

	t.test("walk: speeds up, brakes, is slower backwards and sideways, and reverses with momentum", function()
		local p = Locomotion.params("Player")
		local function input(wish) return { wish = wish, face = 0, mode = "Normal" } end
		local s = Locomotion.new(0)
		run(s, p, input(FORWARD), 0.1, 60)
		expect.truthy(s.velocity.Magnitude > 1 and s.velocity.Magnitude < p.walk * 0.8, "not at once")
		run(s, p, input(FORWARD), 1, 60)
		expect.near(s.velocity.Magnitude, p.walk, 1e-3)
		Locomotion.step(s, p, input(-FORWARD), 1 / 60)
		expect.truthy(s.velocity.Z < -p.walk / 2, "still going forward")
		run(s, p, input(-FORWARD), 1, 60)
		expect.near(s.velocity.Magnitude, p.walk * p.back, 1e-3, "backwards")
		run(s, p, input(RIGHT), 1, 60)
		expect.near(s.velocity.Magnitude, p.walk * p.side, 1e-3, "sideways")
		local travel = run(s, p, input(Vector3.zero), 1, 60)
		expect.truthy(s.velocity == Vector3.zero and travel.Magnitude < 1.5, "stops")
		local ends = {}
		for _, hz in { 30, 60, 144 } do
			local state = Locomotion.new(0)
			local at = run(state, p, input(FORWARD), 1, hz)
			at += run(state, p, input(RIGHT), 1, hz)
			table.insert(ends, at)
		end
		expect.near((ends[1] - ends[3]).Magnitude, 0, 0.02, "30 and 144 frames per second")
		expect.near((ends[2] - ends[3]).Magnitude, 0, 0.02, "60 and 144 frames per second")
	end)

	t.test("combat: heavy weapons root their wielder, and a lunge steps as far as the move says", function()
		local function attack(weapon, move)
			local m = require(Core.Weapons).get(weapon).moves[move]
			return { id = 1, kind = "Attack", weapon = weapon, move = move, limb = "RightArm", pitch = 0, startup = m.startup, duration = m.startup + m.active + m.recovery }, m
		end
		local katana, k = attack("Katana", "Kesa")
		local hammer, h = attack("Hammer", "Smash")
		local light = Locomotion.combat(katana, k.startup + k.active / 2)
		local heavy = Locomotion.combat(hammer, h.startup + h.active / 2)
		expect.truthy(heavy < light and heavy >= 0, `{heavy} < {light}`)
		expect.equal(Locomotion.combat(nil, 0), 1)
		local before = k.lunge
		k.lunge = 1.5
		local s, p, travel = Locomotion.new(0), Locomotion.params("Player"), 0
		local clock = 0
		for _ = 1, 120 do
			clock += 1 / 120
			travel += Locomotion.step(s, p, { wish = Vector3.zero, mode = "Normal", action = katana, actionT = clock }, 1 / 120).Magnitude
		end
		k.lunge = before
		expect.near(travel, 1.5, 0.35, "lunge")
	end)

	local function rolling(yaw, id)
		return { id = id or 5, kind = "Roll", weapon = "", limb = "", pitch = 0, startup = 0, duration = Locomotion.ROLL.time, yaw = yaw }
	end

	t.test("roll: a quick start, a controlled end, and exactly its distance", function()
		local ROLL = Locomotion.ROLL
		expect.equal(ROLL.time, 0.55); expect.equal(ROLL.distance, 7)
		expect.equal(Locomotion.roll(-1), 0); expect.equal(Locomotion.roll(0), 0)
		expect.equal(Locomotion.roll(ROLL.time), ROLL.distance); expect.equal(Locomotion.roll(9), ROLL.distance)
		local previous, top = 0, 0
		for i = 1, 5500 do
			local time = i / 10000
			local at, speed = Locomotion.roll(time)
			expect.truthy(at >= previous, "never backwards")
			if time < ROLL.time - 1e-9 then expect.near((at - previous) * 10000, speed, 0.05, `speed is the slope at {time}`) end
			previous, top = at, math.max(top, speed)
		end
		expect.near(select(1, Locomotion.roll(ROLL.time - 1e-7)), ROLL.distance, 1e-4, "arrives without a step")
		expect.truthy(Locomotion.roll(0.1) > 1, "gone within a tenth of a second")
		expect.truthy(Locomotion.roll(ROLL.evadeTo) > ROLL.distance * 0.6, "most of the way while nothing can hit")
		local _, last = Locomotion.roll(ROLL.time - 1e-6)
		expect.truthy(last < 4, `ends at {last} studs/s`)
		return string.format("top speed %.1f studs/s, %.1f studs untouchable", top, Locomotion.roll(ROLL.evadeTo) - Locomotion.roll(ROLL.evadeFrom))
	end)

	t.test("roll: goes where its yaw says, whatever the keys and the camera do meanwhile, at any frame rate", function()
		for facing = -3, 3 do
			for _, case in { { 0, -FORWARD }, { math.pi, FORWARD }, { -math.pi / 2, RIGHT }, { math.pi / 2, -RIGHT } } do
				local world = CFrame.Angles(0, facing, 0):VectorToWorldSpace(case[2])
				expect.near((Locomotion.direction(facing, case[1]) - world).Magnitude, 0, 1e-5, "direction")
				local d = (Locomotion.bearing(facing, world) - case[1] + math.pi) % (2 * math.pi) - math.pi
				expect.near(d, 0, 1e-5, "and back")
			end
		end
		local p = Locomotion.params("Player")
		for _, hz in { 15, 30, 60, 144 } do
			local s = Locomotion.new(0.4)
			run(s, p, { wish = RIGHT, face = 0.4, mode = "Normal" }, 0.5, hz)
			local travel, clock = Vector3.zero, 0
			while clock < Locomotion.ROLL.time do
				clock += 1 / hz
				travel += Locomotion.step(s, p, { wish = RIGHT, face = 2.5, mode = "Normal", action = rolling(1.1), actionT = clock }, 1 / hz)
				if clock < Locomotion.ROLL.time then expect.near(s.yaw, 0.4, 1e-6, "the body does not turn in a roll") end
			end
			-- the last frame may already hold a few steps of walking
			local along = travel:Dot(Locomotion.direction(0.4, 1.1))
			expect.near(along, Locomotion.ROLL.distance, 0.25, `{hz} Hz`)
			expect.truthy((travel - Locomotion.direction(0.4, 1.1) * along).Magnitude < 0.6, `straight at {hz} Hz`)
			local stop = run(s, p, { wish = Vector3.zero, mode = "Normal" }, 0.5, hz)
			expect.truthy(stop.Magnitude < 0.6, `and then stands: {stop.Magnitude}`)
		end
	end)

	t.test("roll: its distance is exact when the clock and the frames disagree, when it is heard of late, and twice in a row", function()
		local p = Locomotion.params("Player")
		local function roll(late, wobble, s)
			local travel, clock, frame = Vector3.zero, late, 0
			while clock < Locomotion.ROLL.time do
				frame += 1
				clock += 1 / 60 + wobble * (if frame % 2 == 0 then 1 else -1) -- the clock the client reads, not the frame's length
				travel += Locomotion.step(s, p, { wish = Vector3.zero, mode = "Normal", action = rolling(0, if frame > 6 then 9 else 0), actionT = clock }, 1 / 60)
			end
			return travel:Dot(-FORWARD)
		end
		for _, wobble in { 0, 0.003, 0.02 } do
			expect.near(roll(0, wobble, Locomotion.new(0)), Locomotion.ROLL.distance, 0.12, `clock wobbling by {wobble} s`)
		end
		expect.near(roll(0.06, 0, Locomotion.new(0)), Locomotion.ROLL.distance, 0.12, "heard of 60 ms late")
		expect.near(roll(0.2, 0, Locomotion.new(0)), Locomotion.ROLL.distance, 0.12, "a machine that hung for 0.2 s as it began")
		expect.truthy(roll(0.5, 0, Locomotion.new(0)) < 4.5, "heard of far too late, the body is not thrown after it")
		local s = Locomotion.new(0)
		roll(0, 0, s)
		expect.near(roll(0, 0, s), Locomotion.ROLL.distance, 0.12, "the second of two")
	end)

	t.test("dash: a move that dashes covers its distance in its active window, forward, and stops where it is stopped", function()
		local Weapons = require(Core.Weapons)
		local move = table.clone(Weapons.get("Katana").moves.Kesa)
		move.ultimate = { kind = "Dash", distance = 9 }
		Weapons.all.Katana.moves.Kesa, move = move, Weapons.all.Katana.moves.Kesa
		local dash = Weapons.all.Katana.moves.Kesa
		local ok, why = pcall(function()
			local p = Locomotion.params("Player")
			for _, case in { { nil, 9 }, { dash.startup + dash.active / 3, 3 } } do
				local action = { id = 1, kind = "Attack", weapon = "Katana", move = "Kesa", limb = "RightArm", pitch = 0, startup = dash.startup, duration = 0.6, stopAt = case[1] }
				local s, travel, clock = Locomotion.new(0), Vector3.zero, 0
				for _ = 1, 40 do
					clock += 1 / 60
					local before = clock <= dash.startup
					local d = Locomotion.step(s, p, { wish = RIGHT * 0, mode = "Normal", action = action, actionT = clock }, 1 / 60)
					if before then expect.truthy(d.Magnitude < 0.3, "nothing before the window") end
					travel += d
				end
				expect.near(-travel.Z, case[2], 0.35, "studs forward")
			end
		end)
		Weapons.all.Katana.moves.Kesa = move
		if not ok then error(why, 0) end
	end)

	t.test("knocked down or let fall, a body does not walk", function()
		local p = Locomotion.params("Player")
		for _, action in { { id = 1, kind = "Stagger", move = "Knockdown", weapon = "", limb = "", pitch = 0, startup = 0, duration = 1.3 }, { id = 1, kind = "Stagger", move = "Dropped", weapon = "", limb = "", pitch = 0, startup = 0, duration = 0.6 } } do
			local s, clock = Locomotion.new(0), 0
			local travel = 0
			for _ = 1, 30 do
				clock += 1 / 60
				travel += Locomotion.step(s, p, { wish = FORWARD, mode = "Normal", action = action, actionT = clock }, 1 / 60).Magnitude
			end
			expect.equal(travel, 0, action.move)
		end
	end)

	local function fighter(arena, kit, frame)
		return arena:spawn({ kitName = kit, frame = frame, weapon = "Sword" })
	end
	local function legless(arena, f)
		local region = require(Core.VoxelGrid).Region.LeftLeg
		local g = f.character.structure.grid
		local cells = {}
		for _, idx in g:occupied() do
			if buffer.readu8(g.region, idx) == region then
				local x, y, z = g:coords(idx)
				table.insert(cells, { x, y, z })
			end
		end
		Support.cutCells(arena.world, f.character.structure, cells)
	end

	t.test("bodies: one stops APART from another, slides past it, and two that overlap ease apart", function()
		local APART, separate = Locomotion.APART, Locomotion.separate
		local back = -FORWARD
		local other = { FORWARD * 5 }
		for _, step in { 0.05, 0.2, 3 } do -- walking, hopping or lunging, shoved
			local at = Vector3.zero
			for _ = 1, 200 do at += separate(at, FORWARD * step, other, 1 / 60, true, back) end
			expect.near((other[1] - at).Magnitude, APART, 1e-3, `stops, {step} studs a step`)
		end
		local at = Vector3.new(0.5, 0, 0)
		for _ = 1, 200 do
			at += separate(at, FORWARD * 0.2, other, 1 / 60, true, back)
			expect.truthy((other[1] - at).Magnitude > APART - 0.01, "never inside")
		end
		expect.truthy(-at.Z > 10, `slid past: {at}`)
		-- two clients, each seeing the other 0.15 s late, both pushing forward
		local a, b, seen = Vector3.zero, FORWARD * 1, {}
		for frame = 1, 300 do
			seen[frame] = { a, b }
			local old = seen[math.max(1, frame - 9)]
			local before = (b - a).Magnitude
			a += separate(a, if frame < 150 then FORWARD * 0.2 else Vector3.zero, { old[2] }, 1 / 60, true, back)
			b += separate(b, if frame < 150 then -FORWARD * 0.2 else Vector3.zero, { old[1] }, 1 / 60, true, -back)
			local distance = (b - a).Magnitude
			expect.truthy(math.abs(distance - before) <= 0.07, `a jump of {distance - before}`)
			-- the late view makes one soft swing past the mark, then they rest
			expect.truthy(frame < 30 or math.abs(distance - APART) < 0.2, `{distance} at frame {frame}`)
			expect.truthy(frame < 90 or math.abs(distance - before) < 0.005, `still moving at frame {frame}`)
		end
		expect.equal(separate(Vector3.zero, Vector3.zero, { FORWARD }, 1 / 60, false, back), Vector3.zero, "a planted foot stays")
		-- next to a giant and a man, each at its own distance
		local there, gaps = { FORWARD * 10, Vector3.new(6, 0, 0) }, { 4.1, APART }
		local walked = Vector3.zero
		for _ = 1, 200 do walked += separate(walked, FORWARD * 0.2, there, 1 / 60, true, back, gaps) end
		expect.near((there[1] - walked).Magnitude, 4.1, 1e-3, "a large body keeps one off by its own radius")
		walked = Vector3.zero
		for _ = 1, 200 do walked += separate(walked, Vector3.new(0.2, 0, 0), there, 1 / 60, true, back, gaps) end
		expect.near((there[2] - walked).Magnitude, APART, 1e-3)
		expect.equal(separate(Vector3.zero, FORWARD, { Vector3.new(0, 9, -1) }, 1 / 60, true, back), FORWARD, "another floor")
	end)

	t.test("legs: a server fighter walks, loses a leg and from then on only travels in flight", function()
		local Arena = require(ServerStorage.VoxelLab.Arena)
		local Legs = require(ServerStorage.VoxelLab.Legs)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, {})
		local f = fighter(arena, "Humanoid", CFrame.new(0, 0, 0))
		local other = fighter(arena, "Humanoid", CFrame.new(0, 0, -30))
		local legs = Legs.new(f.character, { others = function() return { f.character, other.character } end })
		legs:steer(FORWARD, 0)
		for _ = 1, 60 do arena:step(1 / 60) end
		expect.truthy(-f.character.now.frame.Position.Z > 9, "walked")
		legless(arena, f)
		local from = f.character.now.frame.Position
		local planted, top = 0, 0
		for _ = 1, 120 do
			local before, stage = f.character.now.frame.Position, legs.state.stage
			arena:step(1 / 60)
			top = math.max(top, f.character.now.air)
			if stage ~= "Flight" and legs.state.stage ~= "Flight" then
				planted += (f.character.now.frame.Position - before).Magnitude
			end
		end
		expect.truthy(f.status.alive and f.status.locomotion == "Hop")
		expect.near(planted, 0, 1e-3, "travel with the foot down")
		expect.truthy(top > 0.5, "hops")
		expect.truthy((f.character.now.frame.Position - from).Magnitude > 4, "and gets somewhere")
		for _ = 1, 600 do arena:step(1 / 60) end
		expect.truthy((f.character.now.frame.Position - other.character.now.frame.Position).Magnitude > 2, "stops short of the other")
		arena:clear()
		folder:Destroy()
	end)

	local MovementGuard = require(ServerStorage.VoxelLab.Net.MovementGuard)
	local ROOT = MovementGuard.ROOT_HEIGHT

	-- A one-legged player's capsule as the server sees it: positions arrive `net` times a second, late by a jittering
	-- delay, and are interpolated in between. path(time) returns where the client really was. stall: every now and then
	-- nothing arrives for that long, then everything at once and without interpolation (seen with real clients over 4G).
	local function observe(path, seconds, net, jitter, random, stall)
		local samples = {}
		local held, nextStall = 0, 0.5
		for i = 0, math.ceil(seconds * net) do
			local sent = i / net
			local arrives = sent + 0.05 + random:NextNumber(0, jitter)
			if stall and sent >= nextStall then
				held, nextStall = sent + stall, sent + stall + random:NextNumber(0.1, 0.9)
			end
			table.insert(samples, { sent = sent, arrives = math.max(arrives, held), at = path(sent) })
		end
		local shown, index = samples[1].at, 1
		local guard = MovementGuard.new(shown, 0)
		local rejected, corrected = 0, 0
		for frame = 1, math.round(seconds * 60) do
			local now = frame / 60
			while samples[index + 1] and samples[index + 1].arrives <= now do index += 1 end
			shown = if stall then samples[index].at else shown:Lerp(samples[index].at, 0.6)
			local verdict = guard:check(shown, now, 6, { hop = true, air = shown.Y - ROOT })
			if not verdict.accepted then rejected += 1 end
			if verdict.correct then corrected += 1 end
		end
		return rejected, corrected, guard
	end
	local function hopped(seconds, wish)
		local p, s = Locomotion.params("Player"), Locomotion.new(0)
		local at, list = Vector3.new(0, ROOT, 0), {}
		for i = 0, math.ceil(seconds * 240) do
			list[i] = at
			local clock = i / 240
			local d = Locomotion.step(s, p, hopInput(wish(clock)), 1 / 240)
			at = Vector3.new(at.X + d.X, ROOT + s.air, at.Z + d.Z)
		end
		return function(time)
			return list[math.clamp(math.floor(time * 240), 0, #list)]
		end
	end

	t.test("movement guard: legitimate hops pass, with slow sending, jitter and a lag burst", function()
		local out = {}
		local circle = function(clock) return Vector3.new(math.sin(clock), 0, math.cos(clock)) end
		for _, case in { { net = 60, jitter = 0.01 }, { net = 20, jitter = 0.05 }, { net = 30, jitter = 0.3 } } do
			for seed = 1, 3 do
				for _, wish in { function() return FORWARD end, circle } do
					local rejected, corrected = observe(hopped(20, wish), 20, case.net, case.jitter, Random.new(seed))
					expect.equal(corrected, 0, `put back at {case.net} Hz, jitter {case.jitter}`)
					expect.truthy(rejected <= 4, `{rejected} rejected samples at {case.net} Hz, jitter {case.jitter}`)
					table.insert(out, rejected)
				end
			end
		end
		return `rejected samples per run: {table.concat(out, " ")}`
	end)

	t.test("movement guard: hops that arrive whole, hidden by a stalled connection, are not gliding", function()
		local worst = 0
		for _, case in { { net = 15, jitter = 0.05, stall = 0.3 }, { net = 15, jitter = 0.05, stall = 0.45 }, { net = 30, jitter = 0.03, stall = 0.6 } } do
			local path = hopped(30, function() return FORWARD end)
			for seed = 1, 40 do
				local rejected, corrected = observe(path, 30, case.net, case.jitter, Random.new(seed), case.stall)
				expect.equal(corrected, 0, `put back {corrected} times at {case.net} Hz with stalls of {case.stall} s (seed {seed})`)
				worst = math.max(worst, rejected)
			end
		end
		return `at most {worst} rejected samples in 30 s`
	end)

	t.test("movement guard: on one leg gliding is limited to a crawl, and speed, flight and teleport are refused", function()
		local function glide(speed, height, seconds)
			local _, _, guard = observe(function(time) return Vector3.new(speed * time, ROOT + height, 0) end, seconds, 60, 0, Random.new(1))
			return guard.position.X
		end
		local far = glide(6, 0, 20)
		expect.truthy(far <= MovementGuard.CRAWL * 20 + MovementGuard.CRAWL_MARGIN + 6.5, `gliding got {far}`)
		expect.truthy(glide(1.4, 0, 20) > 1.4 * 19, "a crawling pace passes")
		-- standing still to look like a stall and then jumping ahead must not beat honest hopping (5.4 studs/s)
		for _, period in { 0.15, 0.3, 0.6, 1.2 } do
			local _, _, guard = observe(function(time) return Vector3.new(6 * period * math.floor(time / period), ROOT, 0) end, 20, 60, 0, Random.new(1))
			expect.truthy(guard.position.X <= 5.4 * 20, `jerking every {period} s got {guard.position.X}`)
		end
		local hovering = glide(6, 0.5, 20)
		expect.truthy(hovering <= MovementGuard.CRAWL * 20 + MovementGuard.CRAWL_MARGIN + 6.5 * 1.5, `gliding just above the ground got {hovering}`)
		local bobbing = select(3, observe(function(time) return Vector3.new(20 * time, ROOT + (time % 0.5), 0) end, 10, 60, 0, Random.new(1)))
		expect.truthy(bobbing.position.X <= 6 * MovementGuard.SLACK * 10 + 12, `speed hack got {bobbing.position.X}`)
		for _, hop in { true, false } do
			local guard = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
			local corrected = false
			for frame = 1, 600 do
				local at = Vector3.new(0, ROOT + frame / 60 * 4, 0)
				corrected = corrected or guard:check(at, frame / 60, 6, { hop = hop, air = at.Y - ROOT }).correct
			end
			expect.truthy(corrected and guard.position.Y <= ROOT + MovementGuard.CLIMB + 4, `flew to {guard.position.Y}`)
			local v
			for i = 1, MovementGuard.STRIKES do v = guard:check(Vector3.new(60, ROOT, 0), 11 + i / 60, 6, { hop = hop, air = 0 }) end
			expect.truthy(not v.accepted and v.correct, "teleport")
		end
	end)

	t.test("movement guard: falling, standing at an edge and losing a leg at a run are not cheating", function()
		local guard = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
		for frame = 1, 240 do -- the floor ends under the middle of the capsule
			expect.truthy(guard:check(Vector3.new(0, ROOT, 0), frame / 60, 6, { hop = true, air = 4 }).accepted, "edge")
		end
		for frame = 1, 120 do
			local y = ROOT - 40 * (frame / 60) ^ 2
			expect.truthy(guard:check(Vector3.new(0, y, 0), 4 + frame / 60, 6, { hop = false, air = math.huge }).accepted, "fall")
		end
		local runner = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
		local x = 0
		for frame = 1, 60 do
			x += 12 / 60
			runner:check(Vector3.new(x, ROOT, 0), frame / 60, 12, { hop = false, air = 0 })
		end
		for frame = 1, 9 do -- the client has not heard of it yet
			x += 12 / 60
			expect.truthy(runner:check(Vector3.new(x, ROOT, 0), 1 + frame / 60, 6, { hop = true, air = 0 }).accepted, `latency {frame}`)
		end
	end)

	-- A two-legged player's capsule as the server sees it. at(time) = where the client really is; the server starts its
	-- rolls when it hears of them. Returns how far the server let it get, rejected samples, times it was put back.
	local WALK, SPAN = 12, Locomotion.ROLL.time
	local function watch(at, seconds, options)
		local o = options or {}
		local random = Random.new(o.seed or 1)
		local guard = MovementGuard.new(Vector3.new(at(0), ROOT, 0), 0)
		local rejected, corrected, shown = 0, 0, 0
		for frame = 1, math.round(seconds * 60) do
			local now = frame / 60
			for i, start in o.rolls or {} do
				local since = now - start - (o.event or 0)
				if since >= 0 and since < SPAN then
					guard:grant(i, Locomotion.ROLL.distance, SPAN, now) -- at every step of it, as PlayerBinding does
				end
			end
			-- what physics replication shows is late, by an amount that wanders and never goes back
			local stalled = o.stall and now > o.stall[1] and now < o.stall[2]
			if not stalled then
				shown = math.max(shown, now - (o.late or 0) - random:NextNumber(0, o.jitter or 0))
			end
			local verdict = guard:check(Vector3.new(at(shown), ROOT, 0), now, WALK, { hop = false, air = 0 })
			rejected += if verdict.accepted then 0 else 1
			corrected += if verdict.correct then 1 else 0
		end
		return guard.position.X, rejected, corrected
	end
	-- Walks at `speed` and does the rolls: `studs` in the time of one, from each start.
	local function mover(speed, rolls, studs)
		return function(time)
			local x, left = 0, time
			for _, start in rolls do
				local t = math.clamp(time - start, 0, SPAN)
				x += Locomotion.roll(t) * (studs or 7) / 7
				left -= t
			end
			return x + speed * math.max(0, left)
		end
	end

	t.test("movement guard: honest rolls pass at any ping, with jitter, after a stall and three in a row", function()
		local worst = 0
		for _, rolls in { { 1 }, { 1, 1 + SPAN }, { 1, 1 + SPAN, 1 + 2 * SPAN }, { 0.05 }, { 1, 2, 3, 4 } } do
			for _, case in {
				{}, { event = 0.05, late = 0.05 }, { event = 0.05, late = 0.09, jitter = 0.05 }, { event = 0.15, late = 0.15, jitter = 0.05 },
				{ event = 0.03, late = 0.12, jitter = 0.03 }, { event = 0.1, late = 0.04, jitter = 0.02 },
			} do
				for seed = 1, 4 do
					local o = table.clone(case)
					o.rolls, o.seed = rolls, seed
					local got, rejected, corrected = watch(mover(WALK, rolls), 7, o)
					expect.equal(corrected, 0, `put back with {#rolls} rolls, event {case.event}, late {case.late}`)
					worst = math.max(worst, rejected)
					expect.truthy(got > 7 * #rolls, "and it got there")
				end
			end
		end
		-- the connection freezes just before the roll, or in the middle of it, and then everything is there at once
		for _, stall in { { 0.8, 1.2 }, { 1.2, 1.6 }, { 0.6, 1 } } do
			local rolls = { math.max(1, stall[2] - 0.1) }
			local _, _, corrected = watch(mover(WALK, rolls), 4, { rolls = rolls, stall = stall, late = 0.05, event = 0.05 })
			expect.equal(corrected, 0, `put back after a stall from {stall[1]} to {stall[2]}`)
		end
		expect.truthy(worst <= 2, `{worst} samples rejected`)
		return `at most {worst} samples rejected in one run`
	end)

	t.test("movement guard: a roll without leave, two at once or a longer one get nobody further than the server granted", function()
		local seconds, slack = 6, MovementGuard.SLACK
		local burst = WALK * slack * MovementGuard.WINDOW + MovementGuard.MARGIN
		-- without leave: rolls back to back, never granted, are at best a sprint within the tolerance of walking
		local many = {}
		for i = 0, 10 do many[i + 1] = i * SPAN end
		local free = watch(mover(0, many), seconds)
		expect.truthy(free <= WALK * slack * seconds + MovementGuard.MARGIN, `rolling without leave got {free}`)
		-- faster ones, never granted
		local fast, rejected = watch(mover(0, many, 14), seconds)
		expect.truthy(fast <= WALK * slack * seconds + burst and rejected > 30, `double rolls without leave got {fast}`)
		-- one granted, and in its time the client covers more: another roll at the same moment, or a longer one
		for _, studs in { 10, 14, 21 } do
			local starts = 2
			local at = mover(WALK, { starts }, studs)
			local honest = mover(WALK, { starts })
			local _, _, corrected = watch(at, starts + SPAN + 0.02, { rolls = { starts } })
			local got = watch(at, starts + SPAN, { rolls = { starts } })
			expect.truthy(got <= honest(starts + SPAN) + MovementGuard.RIDE_MARGIN + 0.01, `a roll of {studs} studs got {got - honest(starts)}`)
			expect.truthy(corrected > 0, `a roll of {studs} studs is put back`)
		end
		-- a grant is not collected by asking again, and is worth nothing later
		local guard = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
		for frame = 1, 30 do
			guard:grant(1, 7, SPAN, frame / 60)
			guard:check(Vector3.new(0, ROOT, 0), frame / 60, WALK, { hop = false, air = 0 })
		end
		-- it stood still for half a second, which may have hidden as much walking: one roll and that, not thirty rolls
		expect.truthy(not guard:check(Vector3.new(7 + burst + 0.5, ROOT, 0), 0.51, WALK, { hop = false, air = 0 }).accepted, "granted at every step, it counts once")
		local later = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
		later:grant(1, 7, SPAN, 0)
		for frame = 1, 120 do later:check(Vector3.new(0, ROOT, 0), frame / 60, WALK, { hop = false, air = 0 }) end
		expect.equal(later.ride, nil, "forgotten")
		expect.truthy(not later:check(Vector3.new(burst + 1, ROOT, 0), 2.02, WALK, { hop = false, air = 0 }).accepted, "a saved roll adds nothing")
		return `ungranted rolls for {seconds} s: {math.round(free)} studs, walking {WALK * seconds}`
	end)

	-- A server that hangs. at(time) = where the client is; hangs = { { from, length } }. within: the hang falls into the step itself,
	-- after the server has looked for news and before it checks this body. Returns the guard, the samples refused, times put back.
	local function stands(at, seconds, hangs, o)
		o = o or {}
		local guard = MovementGuard.new(at(0), 0)
		local rejected, corrected, now, woke, next = 0, 0, 0, 0, 1
		local rolled = {} -- how long the server has been rolling this body: it takes no more than 0.1 s of a hang
		while now < seconds do
			now += 1 / 60
			local length = if hangs[next] and now >= hangs[next][1] then hangs[next][2] else 0
			next += if length > 0 then 1 else 0
			if not o.within then now += length end
			if not o.deaf then guard:hung(now - woke, now) end
			for i, start in o.rolls or {} do
				if now - 0.05 >= start then rolled[i] = (rolled[i] or 0) + math.min(now - woke, 0.1) end
				if rolled[i] and rolled[i] < SPAN then guard:grant(i, Locomotion.ROLL.distance, SPAN, now) end
			end
			woke = now
			local seen = at(math.max(0, now - 0.05))
			if o.within then now += length end
			local verdict = guard:check(seen, now, o.speed or WALK, { hop = o.hop == true, air = seen.Y - ROOT })
			rejected += if verdict.accepted then 0 else 1
			corrected += if verdict.correct then 1 else 0
		end
		return guard, rejected, corrected
	end
	local function along(speed) return function(time) return Vector3.new(speed * time, ROOT, 0) end end

	t.test("movement guard: whoever walks on while the server hangs is not put back, wherever in its step it hangs", function()
		local out = {}
		for _, length in { 0.2, 0.4, 0.6, 0.9, 1.2, 1.5 } do
			for _, within in { false, true } do
				local hangs = { { 2, length }, { 4 + length, length } }
				local guard, rejected, corrected = stands(along(WALK), 9, hangs, { within = within })
				expect.equal(rejected, 0, `walking, {length} s, within {within}: {guard.why}`); expect.equal(corrected, 0)
				-- without knowing of the hang the long ones are refused: that is what this is for
				if length >= 0.9 then expect.truthy(select(2, stands(along(WALK), 9, hangs, { within = within, deaf = true })) > 0, "the test shows it") end
				local worst = 0
				for _, wish in { function() return FORWARD end, function(clock) return Vector3.new(math.sin(clock), 0, math.cos(clock)) end } do
					local path = hopped(10, wish)
					for phase = 0, 11 do -- wherever in a hop it begins
						local from = 2 + phase * 0.05
						local hopper, _, back = stands(path, 9, { { from, length }, { from + 2 + length, length } }, { within = within, hop = true, speed = 6 })
						expect.equal(back, 0, `hopping, {length} s from {from}, within {within}: {hopper.why}`)
						worst = math.max(worst, hopper.rejected)
					end
				end
				table.insert(out, worst)
			end
		end
		return `hopping, samples refused at worst: {table.concat(out, " ")}`
	end)

	t.test("movement guard: whoever rolls out of a run while the server hangs is not put back, but gets that roll once", function()
		local worst, starts = 0, 3
		local function moves(pace, studs)
			local at = mover(pace, { starts }, studs)
			return function(time) return Vector3.new(at(time), ROOT, 0) end
		end
		for _, length in { 0.2, 0.4, 0.6, 0.9, 1.4 } do
			for _, within in { false, true } do
				for before = -0.6, length + 0.1, 0.05 do -- the hang begins so long before the roll
					local hangs = { { starts - before, length } }
					local guard, rejected, corrected = stands(moves(WALK), 7, hangs, { within = within, rolls = { starts } })
					expect.equal(corrected, 0, `a hang of {length} s, {before} s before the roll, within {within}: {guard.why}`)
					worst = math.max(worst, rejected)
					-- three times as far in the same time, and walking faster: never past what was granted and the pace that is allowed
					local cheat = stands(moves(WALK * 1.5, 21), 7, hangs, { within = within, rolls = { starts } })
					local most = WALK * MovementGuard.SLACK * (7 + 0.5) + MovementGuard.MARGIN + 7
					expect.truthy(cheat.position.X <= most, `{length} s, {before} s before the roll: {cheat.position.X} of {most}`)
				end
			end
		end
		-- the hang has outlasted the roll here, but the server is still rolling: it has been granted, once
		local guard, still = MovementGuard.new(Vector3.new(0, ROOT, 0), 0), { hop = false, air = 0 }
		guard:grant(1, 7, SPAN, 0.1); guard:check(Vector3.new(0, ROOT, 0), 0.1, WALK, still)
		for frame = 1, 90 do guard:check(Vector3.new(0, ROOT, 0), 0.1 + frame / 60, WALK, still); guard:grant(1, 7, SPAN, 0.1 + frame / 60) end
		expect.equal(guard.ride, nil)
		return `at most {worst} samples refused`
	end)

	t.test("movement guard: a hang of the server is worth its own time, once, and nobody can make use of it", function()
		local rate, ceiling = WALK * MovementGuard.SLACK, WALK * MovementGuard.SLACK * MovementGuard.WINDOW + MovementGuard.MARGIN
		local still = { hop = false, air = 0 }
		-- stands still with everything saved up until the server hangs for `length`; how far may it be `later` afterwards?
		local function reach(length, later, told, before)
			local far = 0
			for studs = 0, 60, 0.25 do
				local guard = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
				local now = 0
				for _ = 1, before or 1 do
					for _ = 1, 60 do now += 1 / 60; guard:check(Vector3.new(0, ROOT, 0), now, WALK, still) end
					now += length
					if told then guard:hung(length, now) end
				end
				for _ = 1, math.round(later * 60) do guard:check(Vector3.new(0, ROOT, 0), now, WALK, still); now += 1 / 60 end
				if guard:check(Vector3.new(studs, ROOT, 0), now, WALK, still).accepted then far = studs end
			end
			return far
		end
		for _, length in { 0.1, 0.4, 0.5 } do expect.near(reach(length, 0, true), ceiling, 0.3, `{length} s change nothing`) end
		expect.near(reach(0.9, 0, false), ceiling, 0.3, "a line that stalls is no hang of the server")
		expect.near(reach(0.9, 0, true), ceiling + rate * 0.4, 0.3, "only what the ceiling would have thrown away")
		expect.near(reach(5, 0, true), ceiling + rate * 1, 0.3, "and of 1.5 s at most")
		expect.near(reach(0.9, 0, true, 5), ceiling + rate * 0.4, 0.3, "five hangs are not saved up")
		expect.near(reach(0.9, 0.4, true), ceiling, 0.3, "nor is one kept for later")
		-- used once: whoever has taken it does not get it again
		local guard = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
		for frame = 1, 60 do guard:check(Vector3.new(0, ROOT, 0), frame / 60, WALK, still) end
		guard:hung(0.9, 1.9)
		local most = ceiling + rate * 0.4 - 0.1
		expect.truthy(guard:check(Vector3.new(most, ROOT, 0), 1.9, WALK, still).accepted, "once")
		expect.truthy(not guard:check(Vector3.new(most + 1, ROOT, 0), 1.92, WALK, still).accepted, "not twice")
		-- runs at any speed through a server that hangs all the time: never further than the pace that is allowed anyway
		local hangs = {}
		for i = 1, 12 do hangs[i] = { i * 1.1 - 0.6, 0.9 } end
		local got = {}
		for _, within in { false, true } do
			for _, speed in { 15, 18, 24, 60 } do
				local runner = stands(function(time) return Vector3.new(speed * time, ROOT, 0) end, 13, hangs, { within = within })
				expect.truthy(runner.position.X <= rate * 13 + ceiling + 0.5, `at {speed} studs/s it got {runner.position.X} of {rate * 13 + ceiling}`)
				table.insert(got, math.round(runner.position.X))
			end
			-- one that is put back every time and tries again from there, a little further than allowed
			local x, now, guard = 0, 0, MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
			for _ = 1, 12 do
				for _ = 1, 12 do now += 1 / 60; guard:check(guard.position, now, WALK, still) end
				if within then guard:check(guard.position, now + 0.9, WALK, still) end
				now += 0.9
				guard:hung(0.9, now)
				for try = 60, 0, -0.25 do
					if guard:check(Vector3.new(x + try, ROOT, 0), now, WALK, still).accepted then x += try; break end
				end
			end
			expect.truthy(x <= rate * now + ceiling, `jumping it got {x} of {rate * now + ceiling}`)
		end
		-- on one leg: sliding through hangs is not faster than hopping
		local slider = stands(along(6), 13, hangs, { hop = true, speed = 6 })
		expect.truthy(slider.position.X <= MovementGuard.HOP_PACE * 13 + MovementGuard.CRAWL_MARGIN, `slid {slider.position.X}`)
		return `runners in 13 s: {table.concat(got, " ")} studs, allowed {math.round(rate * 13)}`
	end)

	t.test("movement guard: nobody gets out through an open gate, and whoever is out may come in", function()
		local guard = MovementGuard.new(Vector3.new(0, ROOT, 0), 0)
		guard.holds = function(at) return at.X <= 5 end
		local still = { hop = false, air = 0 }
		local put = 0
		for frame = 1, 240 do -- walks on and on, and rolls once
			if frame == 20 then guard:grant(1, 7, SPAN, frame / 60) end
			local verdict = guard:check(Vector3.new(math.min(frame * 0.2, guard.position.X + 1), ROOT, 0), frame / 60, WALK, still)
			expect.truthy(verdict.position.X <= 5, `at {verdict.position.X}`)
			if verdict.correct then put += 1; guard.strikes = 0 end
		end
		expect.truthy(put > 0, "its capsule is put back"); expect.truthy(string.find(guard.why, "beyond the fence"), guard.why)
		guard:reset(Vector3.new(9, ROOT, 0), 5)
		for frame = 1, 60 do guard:check(Vector3.new(9 - frame * 0.15, ROOT, 0), 5 + frame / 60, WALK, still) end
		expect.near(guard.position.X, 0, 1e-6, "comes in")
		expect.equal(guard:check(Vector3.new(5.1, ROOT, 0), 7, WALK, still).accepted, false)
	end)

	t.test("movement guard: the server knows how far each action may carry a player, and pins one who lies down", function()
		local PlayerBinding = require(ServerStorage.VoxelLab.Net.PlayerBinding)
		local studs, seconds = PlayerBinding.ride(rolling(0))
		expect.equal(studs, Locomotion.ROLL.distance); expect.equal(seconds, SPAN)
		expect.equal(PlayerBinding.ride({ kind = "Attack", weapon = "Longsword", move = "Slash" }), 0)
		expect.equal(PlayerBinding.ride(nil), 0)
		local whole = { alive = true, locomotion = "Normal" }
		expect.equal(PlayerBinding.speedFor(whole, { kind = "Stagger", move = "Knockdown" }, 0.1), PlayerBinding.WALK_SPEED, "it may not know yet")
		expect.equal(PlayerBinding.speedFor(whole, { kind = "Stagger", move = "Knockdown" }, 0.5), PlayerBinding.PINNED)
		expect.equal(PlayerBinding.speedFor(whole, { kind = "Attack", move = "Slash" }, 0.5), PlayerBinding.WALK_SPEED)
	end)

	t.test("movement guard: a player's hop reaches the body as height", function()
		local frame = CFrame.new(0, 0, 0)
		expect.near(MovementGuard.lift(Vector3.new(0, ROOT + 0.6, 0), frame, true), 0.6, 1e-6)
		expect.near(MovementGuard.lift(Vector3.new(0, ROOT - 0.2, 0), frame, true), -0.2, 1e-6, "loading")
		expect.equal(MovementGuard.lift(Vector3.new(0, ROOT + 0.3, 0), frame, false), 0, "a bump is not a hop")
	end)

	local CombatState = require(Core.CombatState)
	local Weapons = require(Core.Weapons)
	local ARMS = { "RightArm", "LeftArm" }
	local function body()
		return { alive = true, limbs = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true, Head = true, Torso = true }, weapon = "Longsword", hand = "RightArm" }
	end
	-- Takes a limb as the arena sees it happen: the weapon falls when its hand, or a needed arm, is gone.
	local function lose(caps, limb)
		caps.limbs[limb] = false
		local w = caps.weapon and Weapons.all[caps.weapon]
		local arms = (if caps.limbs.RightArm then 1 else 0) + (if caps.limbs.LeftArm then 1 else 0)
		if w and (caps.hand == limb or arms < w.hands) then caps.weapon, caps.hand = nil, nil end
	end

	t.test("damage: losing a limb staggers, once, and says which kind of loss it was", function()
		for _, case in { { "LeftLeg", "LimbLost", "Longsword" }, { "LeftArm", "LimbLost", "Longsword" }, { "RightArm", "WeaponLost" }, { "LeftArm", "WeaponLost", "Hammer" } } do
			local m, caps = CombatState.new(), body()
			caps.weapon = case[3] or "Longsword"
			CombatState.update(m, 0, caps)
			local w = Weapons.get(caps.weapon)
			CombatState.request(m, { kind = "Attack", move = w.openers[1] }, 0, caps)
			lose(caps, case[1])
			caps.yaw = 0.7
			CombatState.update(m, 0.1, caps)
			expect.equal(m.action.kind, "Stagger", case[1])
			expect.equal(m.action.move, case[2], case[1])
			expect.equal(m.action.yaw, 0.7)
			expect.equal(m.action.limb, case[1], "which limb")
			expect.equal(m.action.weapon, case[3] or "Longsword", "what it held")
			local id = m.action.id
			CombatState.update(m, 0.12, caps)
			expect.equal(m.action.id, id, "told once")
			CombatState.update(m, 2, caps)
			expect.equal(m.action, nil, "and it passes")
		end
	end)

	t.test("damage: requests the body can no longer carry out are refused with the reason", function()
		local m, caps = CombatState.new(), body()
		CombatState.update(m, 0, caps)
		lose(caps, "RightArm")
		CombatState.update(m, 0, caps)
		local function ask(intent, at) return CombatState.request(m, intent, at, caps) end
		local ok, why = ask({ kind = "Attack", move = "Slash" }, 2)
		expect.truthy(not ok and why == "unarmed", why)
		ok, why = ask({ kind = "Equip", move = "Hammer" }, 2)
		expect.truthy(not ok and why == "needs both arms", why)
		expect.truthy(ask({ kind = "Equip", move = "Katana" }, 2), "the other hand draws")
		expect.equal(m.action.move, "Draw"); expect.equal(m.action.limb, "LeftArm")
		expect.equal(m.action.from.move, "Held"); expect.equal(m.action.from.weapon, "")
		caps.weapon, caps.hand = "Katana", "LeftArm"
		expect.truthy(ask({ kind = "Attack", move = "Kesa" }, 2 + m.action.duration - 0.1), "a blow asked for late in the draw follows it")
		CombatState.update(m, 2 + m.action.duration, caps)
		expect.equal(m.action.kind, "Attack")
		lose(caps, "LeftArm")
		CombatState.update(m, 3, caps)
		for _, intent in { { kind = "Attack", move = "Kesa" }, { kind = "Equip", move = "Katana" }, { kind = "GuardUp" } } do
			ok, why = ask(intent, 6)
			expect.truthy(not ok, intent.kind)
		end
		expect.equal(select(2, ask({ kind = "Equip", move = "Katana" }, 6)), "no arm left")
		expect.truthy(ask({ kind = "Attack", move = "Kick" }, 6), "the kick is left")
	end)

	t.test("damage: drawing takes longer the heavier the weapon, and only when nothing else is going on", function()
		local function draw(weapon)
			local m, caps = CombatState.new(), body()
			caps.weapon, caps.hand = nil, nil
			expect.truthy(CombatState.request(m, { kind = "Equip", move = weapon }, 0, caps))
			return m.action.duration, m, caps
		end
		expect.truthy(draw("Katana") < draw("Longsword") and draw("Longsword") < draw("Hammer"))
		local Pose = require(Core.Pose)
		for _, kit in { "Humanoid", "Player" } do
			local k = require(Core.Kit).get(kit)
			local _, rig = k.build(1, 0.3, 100)
			local state = Pose.rest(CFrame.identity, rig.supports)
			local _, _, drawing = draw("Katana")
			state.weapon, state.hand, state.action, state.actionT = "Katana", "RightArm", drawing.action, 0.1
			for bone, pose in select(2, Pose.solve(k, rig, CFrame.identity, state)) do
				expect.truthy(pose.Position == pose.Position and pose.LookVector == pose.LookVector, `{kit} draws with bone {bone} nowhere`)
			end
		end
		local _, m, caps = draw("Longsword")
		expect.equal(select(2, CombatState.request(m, { kind = "Equip", move = "Katana" }, 0.1, caps)), "busy")
		caps.weapon, caps.hand = "Longsword", "RightArm"
		expect.equal(select(2, CombatState.request(m, { kind = "Equip", move = "Longsword" }, 1, caps)), "already in hand")
	end)

	t.test("damage: any sequence of losses leaves a consistent fighter", function()
		local random = Random.new(11)
		local limbs = { "RightArm", "LeftArm", "RightLeg", "LeftLeg" }
		for trial = 1, 300 do
			local m, caps, now = CombatState.new(), body(), 0
			caps.weapon = ({ "Longsword", "Katana", "Hammer" })[random:NextInteger(1, 3)]
			CombatState.update(m, now, caps)
			for _ = 1, 40 do
				now += random:NextNumber(0.01, 0.4)
				local roll = random:NextNumber()
				if roll < 0.12 then
					lose(caps, limbs[random:NextInteger(1, 4)])
					if not caps.limbs.LeftLeg and not caps.limbs.RightLeg then caps.alive = false end
				elseif roll < 0.7 then
					local kinds = { "Attack", "Attack", "Feint", "GuardUp", "GuardDown", "Equip" }
					local moves = { "Slash", "Kick", "Chop", "Kesa", "Swing", "Longsword", "Katana", "Hammer" }
					local kind = kinds[random:NextInteger(1, #kinds)]
					local move = if kind == "Attack" then moves[random:NextInteger(1, 5)] elseif kind == "Equip" then moves[random:NextInteger(6, 8)] else nil
					local ok, why = CombatState.request(m, { kind = kind, move = move }, now, caps)
					expect.truthy(ok or why, "a refusal has a reason")
					if ok and kind == "Equip" then caps.weapon, caps.hand = move, m.action.limb end
				elseif roll < 0.75 then
					CombatState.interrupt(m, { kind = "Hit", duration = 0.3 }, now)
				end
				CombatState.update(m, now, caps)
				local a = m.action
				if not caps.alive then
					expect.truthy(m.dead and a == nil, "the dead do nothing")
				elseif a and a.kind ~= "Stagger" then
					expect.truthy(caps.limbs[a.limb], `{trial}: {a.kind} with a lost {a.limb}`)
					local w = Weapons.get(a.weapon)
					if w.hands > 0 then
						expect.equal(caps.weapon, a.weapon, "holds what it uses")
						expect.truthy(w.hands < 2 or (caps.limbs.RightArm and caps.limbs.LeftArm), "both arms for a heavy weapon")
					end
				end
			end
		end
	end)
end
