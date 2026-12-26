--!native
-- Players who strike while they run: their body reaches the server later than their swing (Lead).
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Arena = require(Lab.Arena)
	local Lead = require(Lab.Lead)
	local Legs = require(Lab.Legs)
	local Obstacles = require(Lab.Obstacles)
	local Locomotion = require(Core.Locomotion)
	local Weapons = require(Core.Weapons)
	local CombatState = require(Core.CombatState)
	local Config = require(Core.Config)
	local expect = t.expect

	-- What the server has seen of somebody: path(time) -> position, yaw. Guessed at `time`, `late` seconds behind.
	local function guess(path, time, late, most)
		local seen = {}
		for i = 0, 2 do
			local at, yaw = path(time - i * Lead.SPAN)
			seen[i + 1] = { at = at, yaw = yaw or 0 }
		end
		return Lead.guess(seen[1], seen[2], seen[3], late, most or 14.4)
	end

	t.test("late: whoever runs on is guessed where they are, and never far", function()
		local function run(speed)
			return function(time) return Vector3.new(speed * time, 2, 0), 3 * time end
		end
		local l = guess(run(12), 1, 0.1)
		expect.near(l.offset.X, 1.2, 1e-3); expect.near(l.offset.Y, 0, 1e-6); expect.near(l.yaw, 0.3, 1e-3)
		expect.near(guess(run(12), 1, 0.15).offset.Magnitude, Lead.MOST, 1e-3, "no more than that")
		expect.near(guess(run(60), 1, 0.05).offset.Magnitude, 14.4 * 0.05, 1e-3, "no faster than it can walk")
		expect.near(guess(function(time) return Vector3.new(0, 5 * time, 0), 0 end, 1, 0.1).offset.Magnitude, 0, 1e-6, "nobody is guessed up or down")
		expect.near(guess(function(time) return Vector3.zero, (2 * time) % (2 * math.pi) - math.pi end, math.pi + 0.02, 0.1).yaw, 0.2, 1e-3, "across the back")
		expect.near(Lead.time(0), Lead.ARRIVES, 1e-6); expect.near(Lead.time(1), Lead.MOST_TIME, 1e-6)
		expect.equal(Lead.NONE.offset, Vector3.zero)
	end)

	t.test("late: whoever stops or turns round is guessed less far, and nobody is guessed on after it", function()
		local function stops(time) return Vector3.new(12 * math.min(time, 1), 0, 0), 0 end
		local function turns(time) return Vector3.new(12 * (1 - math.abs(time - 1)), 0, 0), 0 end
		for name, path in { stops = stops, turns = turns } do
			local before = guess(path, 1, 0.12).offset.X
			expect.near(before, Lead.MOST, 0.05, name)
			-- As soon as the change has arrived, no guess leads on where they went.
			expect.truthy(guess(path, 1 + Lead.SPAN, 0.12).offset.X < 0.2, `{name}: {guess(path, 1 + Lead.SPAN, 0.12).offset.X}`)
		end
		-- The guess goes there step by step: a blade that cuts does not jump.
		local from, to = Lead.NONE, { offset = Vector3.new(1.4, 0, 0), yaw = 0.5 }
		local steps = 0
		while (from.offset - to.offset).Magnitude > 1e-6 or math.abs(from.yaw - to.yaw) > 1e-6 do
			local after = Lead.ease(from, to, 1 / 60)
			expect.truthy((after.offset - from.offset).Magnitude < 0.34 and math.abs(after.yaw - from.yaw) < 0.14, "a small step")
			from, steps = after, steps + 1
			assert(steps < 60, "it arrives")
		end
		local at = CFrame.new(10, 0, 5)
		local moved = Lead.shift(at, { offset = Vector3.new(1, 0, 0), yaw = math.pi / 2 }) * (at * CFrame.new(0, 3, -2))
		expect.near((moved.Position - Vector3.new(9, 3, 5)).Magnitude, 0, 1e-4, "it turns about the body")
	end)

	-- Two run side by side at 12 studs/s, one chops at the other. On that one's screen the other is straight ahead all the
	-- time: shown half a round trip and Config.ViewDelay late, as the server rewinds it. The own capsule arrives 0.1 s late.
	-- stops: seconds after the key at which both stand still, on the screen. blind: without the guess. Returns the voxels cut out.
	local function abreast(move, stops, blind)
		local RTT, PRESS = 0.08, 0.3
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local a = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = "Longsword" })
		local v = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = "Longsword" })
		a.character.drive = function()
			return CFrame.new(12 * math.min(arena.clock - RTT / 2 - 0.06, PRESS + (stops or 99)), 0, 0), 0
		end
		v.character.drive = function()
			local x = 12 * math.min(arena.clock + RTT / 2 + Config.ViewDelay, PRESS + (stops or 99) + RTT / 2 + Config.ViewDelay)
			return CFrame.new(x, 0, -3.4) * CFrame.Angles(0, -math.pi / 2, 0), 0
		end
		local lost, guess = 0, Lead.guess
		arena.listener = { damaged = function(f, cells) lost += if f == v then #cells else 0 end }
		if blind then
			Lead.guess = function() return { offset = Vector3.zero, yaw = 0 } end
		end
		local ok, why = pcall(function()
			for i = 1, 75 do
				if i == math.round((PRESS + RTT / 2) * 60) then
					assert(arena:request(a, { kind = "Attack", move = move, pitch = -0.1 }, RTT))
				end
				arena:step(1 / 60)
			end
		end)
		Lead.guess = guess
		arena:clear(); folder:Destroy()
		assert(ok, why)
		return lost
	end

	t.test("late: a chop at somebody who runs alongside lands where the player saw it land", function()
		local with, without = abreast("Chop"), abreast("Chop", nil, true)
		expect.truthy(with > 60, `{with} voxels`)
		expect.truthy(without < with / 3, `without the guess {without}, with it {with}`)
		return `{with} voxels, {without} without the guess`
	end)

	t.test("late: whoever stops in the middle of the blow does not strike worse for the guess", function()
		local rows = {}
		for _, stops in { 0.2, 0.3, 0.36, 0.42, 0.48, 0.54 } do
			local with, without = abreast("Chop", stops), abreast("Chop", stops, true)
			table.insert(rows, `{stops} s: {with}, {without} without it`)
			expect.truthy(with > 60 or with >= without, rows[#rows])
		end
		return table.concat(rows, "; ")
	end)

	-- One who runs along +X at 12 studs/s, seen 0.1 s late, and strikes after PRESS seconds. solid(from, to): what is in the world.
	local function runner(o)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local f = arena:spawn({ kitName = "Player", frame = CFrame.new(), weapon = o.weapon or "Longsword" })
		f.character.drive = function() return CFrame.new(12 * (arena.clock - 0.1), 0, 0), 0 end
		local old = Obstacles.hit
		Obstacles.hit = o.solid or old
		local PRESS = o.press or 0.4
		local most, live, frames, first = 0, 0, true, nil
		local ok, why = pcall(function()
			if o.start then o.start(f, arena) end
			for i = 1, math.round((PRESS + 0.8) * 60) do
				if i == math.round(PRESS * 60) then
					assert(arena:request(f, { kind = "Attack", move = o.move or "Slash", pitch = 0 }, o.rtt))
				end
				arena:step(1 / 60)
				local lead = f.character.lead
				most = math.max(most, if lead then lead.to.offset.X else 0)
				live = math.max(live, if lead and f.character.attack and f.character.attack.live then lead.to.offset.X else 0)
				first = first or (if most > 0 then arena.clock else nil)
				frames = frames and math.abs(f.character.now.frame.Position.X - 12 * (arena.clock - 0.1)) < 1e-3
			end
		end)
		Obstacles.hit = old
		arena:clear(); folder:Destroy()
		assert(ok, why)
		return { most = most, live = live, frames = frames, first = first, after = f.character.lead }
	end

	t.test("late: only the swing of a player is guessed on, and the body stays where it was seen", function()
		local r = runner({ rtt = 0.08 })
		expect.near(r.most, 1.2, 0.01, "0.1 s at 12 studs/s"); expect.near(r.live, 1.2, 0.01); expect.truthy(r.frames, "the body")
		expect.equal(r.after, nil, "over with the swing")
		expect.near(runner({ rtt = 0.3 }).most, Lead.MOST, 0.05)
		expect.equal(runner({ rtt = 0 }).most, 0, "opponents run by the server are where they are")
	end)

	t.test("late: nobody is guessed into a wall or over an edge", function()
		local WALL = 7.5
		local r = runner({ rtt = 0.08, solid = function(from, to)
			return if to.Y == from.Y and from.X <= WALL and to.X > WALL then Vector3.new(WALL, from.Y, 0) else nil
		end })
		expect.truthy(r.most > 1.1, "before it")
		-- The body itself is let through here: what counts is that the guess never crosses.
		for _, x in { 3, 4.7, 5.6 } do
			local far
			local s = runner({ rtt = 0.08, solid = function(from, to)
				if to.Y ~= from.Y then return nil end
				local wall = from.X + x / 4
				far = x / 4
				return if to.X > wall then Vector3.new(wall, from.Y, 0) else nil
			end })
			expect.truthy(s.most <= math.max(0, far - Locomotion.RADIUS) + 1e-3, `a wall {far} studs ahead: {s.most}`)
		end
		local EDGE = 6
		local past = 0
		runner({ rtt = 0.08, solid = function(from, to)
			if to.Y == from.Y then return nil end
			past = math.max(past, from.X)
			return if from.X < EDGE then Vector3.new(from.X, 0, 0) else nil
		end })
		expect.truthy(past > EDGE, "it was felt for")
		local under = false -- ground under the body, which is asked for first, and none where it is guessed to be
		local edge = runner({ rtt = 0.08, solid = function(from, to)
			if to.Y == from.Y then return nil end
			under = not under
			return if under then Vector3.new(from.X, 0, 0) else nil
		end })
		expect.equal(edge.most, 0, "over an edge")
	end)

	t.test("late: nothing is guessed in a dash, nor just after a roll or a stagger", function()
		local dash = Weapons.get("Katana").ultimate
		local r = runner({ rtt = 0.08, weapon = "Katana", move = dash, start = function(f) f.vitals.meters.Katana = 1 end })
		expect.equal(r.most, 0, "a dash has its path from the server")
		local ends = Locomotion.ROLL.time
		r = runner({ rtt = 0.08, press = ends + 0.03, start = function(f, arena)
			assert(arena:request(f, { kind = "Roll", yaw = math.pi }, 0.001))
		end })
		expect.truthy(r.most > 1.1 and r.first >= ends + 2 * Lead.SPAN - 1 / 60, `after a roll: from {r.first}`)
		r = runner({ rtt = 0.08, press = 0.33, start = function(f, arena)
			CombatState.interrupt(f.machine, { kind = "Hit", duration = 0.3 }, arena.clock)
		end })
		expect.truthy(r.most > 1.1 and r.first >= 0.3 + 2 * Lead.SPAN - 1 / 60, `after a stagger: from {r.first}`)
	end)

	t.test("late: who comes nearer is met early, but nobody is pushed by a guess", function()
		local here = Vector3.zero
		expect.near(Lead.nearer(Vector3.new(5, 0, 0), Vector3.new(-1, 0, 3), here, 2.2).X, 4, 1e-6, "only what brings it nearer")
		expect.near(Lead.nearer(Vector3.new(5, 0, 0), Vector3.new(-4, 0, 0), here, 2.2).X, 2.2, 1e-6, "up to the gap")
		expect.near(Lead.nearer(Vector3.new(5, 0, 0), Vector3.new(2, 0, 0), here, 2.2).X, 5, 1e-6, "who goes away is where it is")
		expect.near(Lead.nearer(Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), here, 2.2).X, 1, 1e-6, "inside already")
	end)

	-- Both sides as they are: the player's own body moves at once and keeps off the opponent as last heard of; the server has
	-- the player half a round trip and ARRIVES later.
	t.test("late: a Dart at a player who walks into it ends at their chest, not inside them, and cuts", function()
		local DT = 1 / 60
		local function sampled(log, time)
			local x = math.clamp(time / DT, 0, #log - 1)
			local i = math.floor(x)
			return log[i + 1]:Lerp(log[math.min(i + 2, #log)], x - i)
		end
		local rows = {}
		for _, rtt in { 0.02, 0.12 } do
			for _, far in { 4, 5.5 } do
				local folder = Instance.new("Folder")
				folder.Parent = workspace
				local arena = Arena.new(folder, { looseCubes = false })
				local a = arena:spawn({ kitName = "Assassin", frame = CFrame.new(), weapon = "TwinBlades" })
				local v = arena:spawn({ kitName = "Player", frame = CFrame.lookAt(Vector3.new(0, 0, -far), Vector3.zero), weapon = "Longsword" })
				local legs = Legs.new(a.character, { others = function() return { v.character } end })
				legs:steer(Vector3.zero, 0)
				local own, other = { Vector3.new(0, 0, -far) }, { Vector3.zero }
				local params, state = Locomotion.params("Player"), Locomotion.new(math.pi)
				v.character.drive = function()
					return CFrame.new(sampled(own, arena.clock - rtt / 2 - Lead.ARRIVES)) * CFrame.Angles(0, math.pi, 0), 0
				end
				local touched = 0
				arena.world.commitAll = function(world, ended, running) -- contacts are counted and nothing is harmed
					for i, list in { ended, running or {} } do
						for _, attack in list do
							local hits = world.contacts[attack] and world.contacts[attack][v.character.structure]
							touched = math.max(touched, if hits then #hits.order else 0)
							if i == 1 then world:cancel(attack) end
						end
					end
					return {}
				end
				assert(arena:request(v, { kind = "GuardUp" }, rtt)); assert(arena:request(v, { kind = "GuardDown" }, rtt)) -- so its delay is known
				local nearest = math.huge
				for i = 1, 70 do
					if i == 18 then assert(arena:request(a, { kind = "Attack", move = "Dart", pitch = -0.1 })) end
					arena:step(DT)
					table.insert(other, a.character.now.frame.Position)
					local at = own[#own]
					local travel = Locomotion.step(state, params, { wish = if i >= 20 then Vector3.zAxis else Vector3.zero, face = math.pi, mode = "Normal", action = nil, actionT = 0 }, DT)
					at += Locomotion.separate(at, travel, { sampled(other, arena.clock - rtt / 2) }, DT, true, -Locomotion.facing(math.pi))
					table.insert(own, at)
					nearest = math.min(nearest, (at - sampled(other, arena.clock - rtt / 2 - Config.ViewDelay)).Magnitude)
				end
				arena:clear()
				folder:Destroy()
				table.insert(rows, string.format("%d ms from %.1f: %.2f studs, %d voxels", rtt * 1000, far, nearest, touched))
				expect.truthy(nearest > 1.7, rows[#rows])
				expect.truthy(touched >= 20, rows[#rows])
			end
		end
		return table.concat(rows, ", ")
	end)
end
