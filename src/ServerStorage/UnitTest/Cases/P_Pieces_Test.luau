-- The arena's set pieces: they build, stand on the ground, let the right bodies through and collide with few plain boxes.
return function(t)
	local Kits = game:GetService("ReplicatedStorage").VoxelCore.Kits
	local Lab = game:GetService("ServerStorage").VoxelLab
	local ArenaPiece = require(Lab.ArenaPiece)
	local expect = t.expect

	local SOLID = 13 -- so many boxes a piece may set against bodies and blades; the gate needs most of them
	-- What does not stand on the ground: studs from it to the lowest point, from and to. Dangers rest below it, others hang.
	local ELSEWHERE = {
		Banner = { -14, 0 }, BannerTorn = { -14, 0 }, GreatWheel = { 18, 26 }, HallCeiling = { 15, 26 }, Hoist = { 8, 10 }, -- they hang
		Scaffold = { 0, 1 }, HallUpperDoor = { -6.1, -5.9 }, -- on slabs, on a gallery
		Spikes = { -4, 0 }, SpikePit = { -20, 0 }, RingGate = { -20, 0 }, FallingPillar = { -3.5, 0 }, -- out of the ground
		LyingColumn = { -2.5, 0 }, Cliff = { -2.5, 0 }, SlagFall = { -2.5, 0 }, Cleft = { -2.5, 0 }, CraterRim = { -2.5, 0 }, CrumblingGround = { -2.5, 0 }, -- sunk in at a slant
		Core = { -51, 0 }, CoreDeck = { -8, 0 }, TwinDeck = { -8, 0 }, GridDeck = { -8, 0 }, ShaftEnds = { -51, 0 }, ShaftGlass = { -51, 0 }, ShaftLanding = { -51, 0 }, ShaftSide = { -51, 0 }, -- down the shaft
	}
	-- A box that lies flat under everybody's feet may reach so far into the ground, so that no other face lies in the same plane.
	local SUNK = 1.05

	local function parts(model: Instance): { BasePart }
		local list = {}
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Name ~= "Origin" then table.insert(list, d) end
		end
		return list
	end

	-- Half extents along the world's axes.
	local function reach(part: BasePart): Vector3
		local cf, s = part.CFrame, part.Size / 2
		local function along(axis: Vector3): number
			return math.abs(cf.RightVector:Dot(axis)) * s.X + math.abs(cf.UpVector:Dot(axis)) * s.Y + math.abs(cf.LookVector:Dot(axis)) * s.Z
		end
		return Vector3.new(along(Vector3.xAxis), along(Vector3.yAxis), along(Vector3.zAxis))
	end

	for _, script in Lab.ArenaPieces:GetChildren() do
		local name = script.Name
		t.test(`pieces: {name} builds from few anchored parts and stands on the ground`, function()
			local data = ArenaPiece.data(name)
			local at = CFrame.new(30, 5, -12) * CFrame.Angles(0, math.pi / 2, 0)
			local model = ArenaPiece.build(name, at)
			local list, solid, lowest = parts(model), 0, math.huge
			for _, part in list do
				expect.truthy(part.Anchored, `{part.Name} is not anchored`)
				expect.equal(part.CanQuery, part.CanCollide, `{part.Name}: a ray must meet what a foot meets`)
				expect.truthy(not part.Name:find("%.%d%d%d$"), `{part.Name}: a name with a number out of Blender`)
				solid += if part.CanCollide then 1 else 0
				lowest = math.min(lowest, part.CFrame.Y - reach(part).Y)
			end
			expect.truthy(#list <= 41, `{#list} parts`)
			if data.body then
				expect.equal(solid, 1, "nothing but its body is solid")
			else
				expect.truthy(solid <= SOLID, `{solid} solid parts`)
			end
			for group, move in data.moves or {} do -- what moves takes nobody along and stops nobody: whoever moves it puts a box there
				local moving = model:FindFirstChild(group)
				expect.truthy(moving and moving:GetAttribute("by") or moving and moving:GetAttribute("axis"), `{group} does not say how it moves`)
			end
			local from, to = -SUNK, 0.05
			if ELSEWHERE[name] then from, to = ELSEWHERE[name][1], ELSEWHERE[name][2] end
			expect.truthy(lowest - 5 >= from - 1e-3 and lowest - 5 <= to + 1e-3, `the lowest point is {lowest - 5} above the ground`)
			expect.truthy(((model.PrimaryPart :: BasePart).CFrame.Position - at.Position).Magnitude < 1e-3, "origin")
			model:Destroy()
		end)
	end

	t.test("pieces: the Colossus fits through the gate once the grille is up", function()
		local kit = require(Kits.Colossus)
		local half, high = kit.size[1] * kit.voxel / 2, kit.size[2] * kit.voxel
		local model = ArenaPiece.build("Gate", CFrame.identity)
		local grille = (model :: any).Grille
		expect.equal(#parts(grille), 8, "parts of the grille")
		for _, part in parts(model) do
			if part.CanCollide and not part:IsDescendantOf(grille) then
				local r, p = reach(part), part.CFrame.Position
				local clear = math.abs(p.X) - r.X >= half or p.Y - r.Y >= high
				expect.truthy(clear, `{part.Name} stands in the way`)
			end
		end
		model:Destroy()
	end)

	t.test("pieces: the pillar is one plain box with room on top for the Stalker's four paws", function()
		local kit = require(Kits.Stalker)
		local model = ArenaPiece.build("Pillar", CFrame.identity)
		local shaft = (model :: any).Shaft :: BasePart
		local front, back
		for _, bone in kit.bones do
			front = if bone[1] == "FrontLeftPaw" then bone[5] else front
			back = if bone[1] == "BackLeftPaw" then bone[5] else back
		end
		expect.truthy(shaft.Size.X >= kit.size[1] * kit.voxel + 1, "too narrow")
		expect.truthy(shaft.Size.Z >= math.abs(front - back) * kit.voxel + 3, "too short") -- 3: the paws' own length
		for _, part in parts(model) do -- nothing sticks out so far that a climber would seem to sink in
			local r, p = reach(part), part.CFrame.Position
			expect.truthy(math.max(math.abs(p.X) + r.X, math.abs(p.Z) + r.Z) <= shaft.Size.X / 2 + 0.35, `{part.Name} sticks out`)
		end
		model:Destroy()
	end)

	t.test("pieces: a barricade comes apart into loose parts, a brazier says where its flame is", function()
		local barricade = ArenaPiece.build("Barricade", CFrame.identity)
		local loose = ArenaPiece.release(barricade, "Breaks")
		expect.equal(#loose, #parts(barricade) - 1, "every part flies, except the unseen body")
		for _, part in loose do
			expect.truthy(not part.Anchored and part.CanCollide, `{part.Name} is still fixed`)
		end
		barricade:Destroy()
		local brazier = ArenaPiece.build("Brazier", CFrame.new(3, 0, 0))
		local flame = (brazier.PrimaryPart :: any).Flame :: Attachment
		expect.truthy(flame.Position.Y > 5, "the flame belongs above the coals")
		brazier:Destroy()
	end)
end
