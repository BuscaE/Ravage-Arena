--!native
-- Opponents go round what stands in the arena.
return function(t)
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Arena = require(Lab.Arena)
	local Director = require(Lab.AI.Director)
	local Paths = require(Lab.AI.Paths)
	local expect = t.expect

	local BODY, SPEED, DT = 1.1, 7, 1 / 60

	-- Walks from one point to another; returns the seconds it took (nil: never came) and the least room it left to a solid.
	local function walk(from: Vector3, to: Vector3, solids: { any }, ring: number?): (number?, number)
		local here, side, room = from, 0, math.huge
		for step = 1, 20 * 60 do
			local off = (to - here) * Vector3.new(1, 0, 1)
			if off.Magnitude < 0.5 then return step * DT, room end
			local move
			move, side = Paths.around(here, off.Unit, BODY, solids, ring, side, off.Magnitude)
			here += move * SPEED * DT
			for _, s in solids do room = math.min(room, (here - s.position).Magnitude - s.radius) end
		end
		return nil, room
	end

	t.test("paths: whoever would walk into a pillar takes the way round it, from any direction", function()
		local pillar = { position = Vector3.zero, radius = 5 }
		local longest, least = 0, math.huge
		for i = 0, 23 do
			local angle = i * math.pi / 12
			local from = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 16
			for _, off in { -4, 0, 4 } do
				local to = -from + Vector3.new(-from.Z, 0, from.X).Unit * off
				local time, room = walk(from, to, { pillar })
				expect.truthy(time, `never came round from {i * 15} degrees`)
				longest, least = math.max(longest, (time :: number) * SPEED / (to - from).Magnitude), math.min(least, room)
			end
		end
		expect.truthy(least >= BODY and longest < 1.25, `least room {least}, longest way {longest} times the straight one`)
		return string.format("%.2f studs left at least, at most %.0f%% further than straight", least - BODY, (longest - 1) * 100)
	end)

	t.test("paths: between two that stand close, out of the inside of one, and along the edge of the ring", function()
		local pair = { { position = Vector3.new(0, 0, -4), radius = 2 }, { position = Vector3.new(0, 0, 4), radius = 2 } }
		expect.truthy((walk(Vector3.new(-12, 0, 0), Vector3.new(12, 0, 0.5), pair)), "through the gap")
		expect.truthy((walk(Vector3.new(-12, 0, -5), Vector3.new(12, 0, 5), pair)), "past both")
		expect.truthy((walk(Vector3.new(-1, 0, -4), Vector3.new(12, 0, -4), pair)), "from within")
		local here, farthest = Vector3.new(0, 0, 40), 0
		for _ = 1, 600 do
			here += (Paths.around(here, Vector3.new(0.6, 0, 0.8), BODY, {}, 47, 0)) * SPEED * DT
			farthest = math.max(farthest, here.Magnitude)
		end
		expect.truthy(farthest <= 47.2, `it left the ring: {farthest}`)
		local straight, side = Paths.around(Vector3.zero, Vector3.xAxis, BODY, { { position = Vector3.new(8, 0, 0), radius = 2 } }, nil, 0, 3)
		expect.truthy(straight == Vector3.xAxis and side == 0, "what stands behind the goal is in nobody's way")
	end)

	t.test("paths: a Raider comes round a pillar to somebody who stands behind it", function()
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena: any = Arena.new(folder, {})
		local pillar = { position = Vector3.zero, radius = 5 }
		local director: any = Director.new(arena, { seed = 1, visible = function() return true end, solids = { pillar }, radius = 47 })
		local target = arena:spawn({ kitName = "Player", frame = CFrame.new(0, 0, 9), weapon = "Longsword" })
		local foe = director:add({ kind = "Raider", frame = CFrame.lookAt(Vector3.new(0, 0, -20), Vector3.zero) })
		local least, came = math.huge, nil :: number?
		for step = 1, 12 * 60 do
			director:step(DT)
			arena:step(DT)
			local at = foe.fighter.character.now.frame.Position * Vector3.new(1, 0, 1)
			least = math.min(least, at.Magnitude - pillar.radius)
			came = came or if (at - target.character.now.frame.Position * Vector3.new(1, 0, 1)).Magnitude < 9 then step * DT else nil
		end
		director:clear(); arena:clear(); folder:Destroy()
		expect.truthy(came and least >= BODY, `came after {came}, least room {least}`)
		return string.format("there after %.1f s, %.1f studs from the stone at least", came :: number, least)
	end)
end
