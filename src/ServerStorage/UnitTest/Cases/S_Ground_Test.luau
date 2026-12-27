--!native
-- Dangerous ground, made up: a square that rests, warns or strikes. Do opponents walk round it, get out of it in time, each
-- as well as they are able to, and use it?
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Arena = require(Lab.Arena)
	local Director = require(Lab.AI.Director)
	local World = require(Lab.World)
	local Bouts = require(script.Parent.Parent.Bouts)
	local expect = t.expect

	local DT = 1 / 60
	local FLAT = Vector3.new(1, 0, 1)

	-- A square trap as Hazards describes one. due: seconds until it strikes, or nil while it rests.
	local function square(middle: Vector3, half: number, due: () -> number?, giants: boolean?): any
		local trap = { kind = { giants = giants } }
		local function gap(at: Vector3): (number, Vector3)
			local off = (at - middle) * FLAT
			local x, z = math.abs(off.X) - half, math.abs(off.Z) - half
			local way = if x > z then Vector3.new(if off.X < 0 then -1 else 1, 0, 0) else Vector3.new(0, 0, if off.Z < 0 then -1 else 1)
			return math.max(x, z), way
		end
		return function(at: Vector3, radius: number, seconds: number)
			local away, way = gap(at)
			if away >= radius then return nil end
			local left = due()
			return { level = if not left then 0.15 elseif left <= seconds then 1 else 0.5, way = way, out = radius - away, due = left, trap = trap }
		end, gap
	end

	-- Runs one scene. each: called every step with the clock, the opponent and the target.
	local function scene(o: any, each: (clock: number, foe: any, target: any) -> boolean?)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena: any = Arena.new(folder, {})
		local requests = {}
		local director: any = Director.new(arena, { seed = o.seed, visible = function() return true end, danger = o.danger, guide = o.guide, rouse = not o.alone, onRequest = function(_, intent, ok)
			if ok then requests[intent.move or intent.kind] = (requests[intent.move or intent.kind] or 0) + 1 end
		end })
		local foe = director:add({ kind = o.kind, skill = o.skill, personality = o.personality, frame = CFrame.lookAt(o.from, o.to) })
		local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.lookAt(o.to, o.from), weapon = "Longsword" })
		target.character.drive = function()
			local at = target.character.now.frame.Position
			return CFrame.lookAt(at, at + (foe.fighter.character.now.frame.Position - at) * FLAT)
		end
		local clock = 0
		while clock < o.seconds do
			clock += DT
			director:step(DT)
			arena:step(DT)
			if each(clock, foe, target) then break end
		end
		director:clear(); arena:clear(); folder:Destroy()
		return requests
	end

	t.test("ground: walks round a trap that rests on its way, whoever it is", function()
		local rows = {}
		for _, kind in { "Raider", "Executioner", "Assassin" } do
			local inside = {}
			for i, aware in { true, false } do
				local danger, gap = square(Vector3.new(0, 0, 12), 3, function() return nil end)
				inside[i] = 0
				local arrived = false
				scene({ kind = kind, seed = 1, from = Vector3.new(0.4, 0, 22), to = Vector3.zero, seconds = 12, danger = if aware then danger else nil }, function(_, foe)
					local at = foe.fighter.character.now.frame.Position
					inside[i] += if gap(at) < 0 then DT else 0
					arrived = arrived or at.Z < 8
					return arrived
				end)
				expect.truthy(arrived, `{kind} never got to the other`)
			end
			table.insert(rows, string.format("%s %.1f s in it, %.1f if nobody tells him", kind, inside[1], inside[2]))
			expect.truthy(inside[1] < 0.05 and inside[2] > 0.2, rows[#rows])
		end
		return table.concat(rows, "; ")
	end)

	-- What the map says where the trap fills the only opening: through it.
	local function opening(fighter: any, wish: Vector3): Vector3
		local at = fighter.character.now.frame.Position
		return if at.Z < 20 or math.abs(at.X) < 1 then wish else (Vector3.new(0, 0, 28) - at * FLAT).Unit * wish.Magnitude
	end
	-- In its way lies a trap that rests, as large as a press; behind it the other. walls: boxes on the ground, for whoever knows them.
	local function past(kind: string, seed: number, giants: boolean, walls: { any }?): (number?, number)
		local danger, gap = square(Vector3.new(0, 0, 24), 4.5, function() return nil end, giants)
		local inside, took = 0, nil :: number?
		for _, wall in walls or {} do table.insert(t.here.walls, wall) end
		scene({ kind = kind, seed = seed, from = Vector3.new(0.4, 0, 42), to = Vector3.zero, seconds = 18, danger = danger, guide = if walls and #walls > 1 then opening else nil }, function(clock, foe)
			local at = foe.fighter.character.now.frame.Position
			inside += if gap(at) < 0 then DT else 0
			took = if at.Z < 15 then clock else nil
			return took ~= nil
		end)
		if walls then table.clear(t.here.walls) end
		return took, inside
	end

	t.test("ground: a giant walks over what costs him little, and round what costs him as much as a man, without turning back", function()
		local rows = {}
		local took, inside = past("Colossus", 1, false)
		expect.truthy(took and inside > 0.5, `{took} s, {inside} s in it`)
		for _, kind in { "Colossus", "Ravager", "Gladiator" } do
			local slowest = 0
			for seed = 1, 4 do
				took, inside = past(kind, seed, true)
				expect.truthy(took and took < 9 and inside < 0.05, `{kind} {seed}: past it after {took} s, {inside} s in it`)
				slowest = math.max(slowest, took :: number)
			end
			table.insert(rows, string.format("%s %.1f s", kind, slowest))
		end
		return table.concat(rows, ", ")
	end)

	-- The square warns as soon as it stands before it, and strikes after as many seconds as a high press takes down to a head: how far
	-- is the head over it then?
	local MEETS = 1.6
	t.test("ground: whose head is far before the body gets it out as well", function()
		local rows = {}
		for _, kind in { "Ravager", "Stalker" } do
			for seed = 1, 3 do
				local due: number? = nil
				local danger, gap = square(Vector3.new(0, 0, 12), 4.5, function() return due end, true)
				local deepest, struck = nil :: number?, false
				scene({ kind = kind, skill = 1, seed = seed, from = Vector3.new(0.4, 0, 30), to = Vector3.zero, seconds = 12, danger = danger }, function(_, foe)
					local s, at = foe.fighter.character.structure, foe.fighter.character.now.frame.Position
					if due then
						due -= DT
						struck = due <= 0
					elseif gap(at) < 3.5 then
						due = MEETS
					end
					if struck then
						for _, idx in s.grid:occupied() do
							if buffer.readu8(s.grid.region, idx) == 1 then
								deepest = math.max(deepest or -math.huge, -gap(World.cellPosition(s, idx)))
							end
						end
					end
					return struck
				end)
				expect.truthy(deepest and deepest < 0, `{kind} {seed}: head {deepest} studs over it when it strikes`)
				table.insert(rows, string.format("%s %.1f", kind, deepest :: number))
			end
		end
		return table.concat(rows, ", ")
	end)

	t.test("ground: a wall beside a trap: round it on the other side; walls on both: over it, as long as it rests", function()
		local rows = {}
		local function wall(side: number): any -- from the trap outwards
			return { CFrame = CFrame.new(side * 14, 5, 24), Size = Vector3.new(19, 10, 9) }
		end
		for _, kind in { "Colossus", "Gladiator" } do
			for _, side in { -1, 1 } do
				local took, inside = past(kind, 1, true, { wall(side) })
				expect.truthy(took and inside < 0.05, `{kind}, wall at {side}: past it after {took} s, {inside} s in it`)
				table.insert(rows, string.format("%s %.1f s", kind, took :: number))
			end
			for seed = 1, 3 do
				local took, inside = past(kind, seed, true, { wall(-1), wall(1) })
				expect.truthy(took and took < 16 and inside > 0.2, `{kind}, walls on both sides: past it after {took} s, {inside} s in it`)
				table.insert(rows, string.format("%s over it %.1f s", kind, took :: number))
			end
		end
		return table.concat(rows, ", ")
	end)

	-- A map that says: round by the right. Whom is it asked about, and does the opponent go that way?
	t.test("ground: goes the way a map of the place shows, to the other and to a lost weapon", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena: any = Arena.new(folder, {})
		local asked, turned = {}, true
		local director: any = Director.new(arena, { seed = 1, visible = function() return true end, guide = function(fighter, wish, to, now)
			table.insert(asked, to)
			return if turned then CFrame.Angles(0, math.rad(-90), 0) * wish else wish
		end })
		local foe = director:add({ kind = "Gladiator", frame = CFrame.lookAt(Vector3.new(0, 0, 25), Vector3.zero) })
		local target = arena:spawn({ kit = Bouts.hardened("Player"), frame = CFrame.lookAt(Vector3.zero, Vector3.zAxis), weapon = "Longsword" })
		for _ = 1, 90 do director:step(DT) arena:step(DT) end
		local at = foe.fighter.character.now.frame.Position
		expect.truthy(at.X > 4 and math.abs(at.Z - 25) < at.X, `went to {at}`)
		expect.truthy(#asked >= 4 and (asked[#asked] - target.character.now.frame.Position).Magnitude < 1, "asked for the way to the other")
		-- and now to a weapon on the ground, on the other side of it
		local lost = at + Vector3.new(6, 0, 6)
		table.clear(asked)
		foe.brain.goal = nil
		require(Lab.AI.Body).fetch(foe.brain, lost, 0)
		expect.equal(foe.brain.goal, lost)
		director:clear(); arena:clear(); folder:Destroy()
	end)

	t.test("ground: gets out from under a trap that warns, a master nearly always, a beginner less often", function()
		local stood = {}
		for i, skill in { 0, 0.5, 1 } do
			stood[i] = 0
			for seed = 1, 10 do
				-- it begins to warn right under it, with nobody about who would call it away, and strikes 1.1 s later
				local clock, danger, gap = 0, nil :: any, nil :: any
				scene({ kind = "Raider", skill = skill, seed = seed, from = Vector3.zero, to = Vector3.new(0, 0, -90), alone = true, seconds = 2.1,
					danger = function(...) return if danger then danger(...) else nil end }, function(now, foe)
					clock = now
					local at = foe.fighter.character.now.frame.Position
					if now >= 1 and not danger then danger, gap = square(at * FLAT, 3.5, function() return math.max(2.1 - clock, 0) end) end
					if now >= 2.1 - DT * 1.5 then
						stood[i] += if gap(at) < 0.5 then 1 else 0
						return true
					end
					return false
				end)
			end
		end
		local report = string.format("still in it when it strikes: %d, %d and %d of 10", stood[1], stood[2], stood[3])
		expect.truthy(stood[3] <= 1 and stood[1] >= stood[2] and stood[2] >= stood[3] and stood[1] >= 2, report)
		return report
	end)

	t.test("ground: the tactical ones stand so that the other has the trap at their back, and shove", function()
		local behind, shoves, n = { 0, 0 }, { 0, 0 }, { 0, 0 }
		for i, personality in { "Tactical", "Aggressive" } do
			for seed = 1, 7 do
				-- at the side of the target, as seen from where it comes
				local danger, gap = square(Vector3.new(if seed % 2 == 0 then 6 else -6, 0, 0), 2.5, function() return nil end)
				local requests = scene({ kind = "Gladiator", personality = personality, seed = seed, from = Vector3.new(0, 0, 9), to = Vector3.zero, seconds = 14, danger = danger }, function(clock, foe, target)
					local at = target.character.now.frame.Position
					local to = ((at - foe.fighter.character.now.frame.Position) * FLAT)
					if clock > 3 then
						n[i] += 1
						behind[i] += if gap(at + to.Unit * 5) < 0 then 1 else 0
					end
				end)
				shoves[i] += (requests.Kick or 0) + (requests.Bash or 0)
			end
		end
		local report = string.format("behind the other: Tactical %.0f%% of the time and %d shoves, Aggressive %.0f%% and %d", 100 * behind[1] / n[1], shoves[1], 100 * behind[2] / n[2], shoves[2])
		expect.truthy(behind[1] / n[1] > 1.5 * behind[2] / n[2] and behind[1] / n[1] > 0.25, report)
		expect.truthy(shoves[1] >= 2 and shoves[1] > shoves[2], report)
		return report
	end)
end
