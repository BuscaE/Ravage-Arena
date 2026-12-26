-- The arena's set pieces: they build, stand on the ground, let the right bodies through and collide with few plain boxes.
return function(t)
	local Kits = game:GetService("ReplicatedStorage").VoxelCore.Kits
	local Lab = game:GetService("ServerStorage").VoxelLab
	local ArenaPiece = require(Lab.ArenaPiece)
	local expect = t.expect

	local PIECES = { Wall = 5, Gate = 13, Pillar = 1, Barricade = 7, Brazier = 4, Banner = 0 } -- name -> solid parts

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

	for name, solids in PIECES do
		t.test(`pieces: {name} builds from few anchored parts and stands on the ground`, function()
			local at = CFrame.new(30, 5, -12) * CFrame.Angles(0, math.pi / 2, 0)
			local model = ArenaPiece.build(name, at)
			local list, solid, lowest = parts(model), 0, math.huge
			for _, part in list do
				expect.truthy(part.Anchored, `{part.Name} is not anchored`)
				expect.equal(part.CanQuery, part.CanCollide, `{part.Name}: a ray must meet what a foot meets`)
				solid += if part.CanCollide then 1 else 0
				lowest = math.min(lowest, part.CFrame.Y - reach(part).Y)
			end
			expect.truthy(#list <= 32, `{#list} parts`)
			expect.equal(solid, solids, "solid parts")
			if name ~= "Banner" then -- it hangs
				expect.truthy(math.abs(lowest - 5) < 0.05, `the lowest point is {lowest - 5} above the ground`)
			end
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
		expect.equal(#loose, #parts(barricade), "every part flies")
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
