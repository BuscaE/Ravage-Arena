--!strict
-- The sign of danger: it lies round the place that bites, neither inside nor beyond it, and costs little, because ten of them may lie there at
-- once. Everything flat has its own height, or it flickers: what is painted on the ground, the plates of the traps on it, the sign on top.
return function(t)
	local ArenaSign = require(game:GetService("ReplicatedStorage").VoxelNet.ArenaSign)
	local ArenaPiece = require(game:GetService("ServerStorage").VoxelLab.ArenaPiece)
	local expect = t.expect

	local SIZES = { Vector3.new(6, 7, 6), Vector3.new(8, 3, 5), Vector3.new(10, 1, 10), Vector3.new(16, 8, 1), Vector3.new(14, 7, 14), Vector3.new(20, 5, 24) }
	local PAINT, TOP = 0.0555, 0.115 -- paint ends here, traps begin above it and end here, the sign's teeth lie at 0.13
	local TRAPS = { "Spikes", "SpikePit", "RingGate", "ElectricFloor", "FireVent", "Steam", "Barrier", "Sweep", "Press", "HighPress", "Crusher", "Bulkhead" }
	local FLOORS = { "RingFloor", "BrokenFloor", "FallenFloor", "ExecutionFloor", "HallFloor", "CoreDeck", "TwinDeck", "GridDeck", "AshFloor" }

	-- Lowest and highest point of a part along the world's axes.
	local function box(p: BasePart): (Vector3, Vector3)
		local cf, s = p.CFrame, p.Size / 2
		local r, u, l = cf.RightVector * s.X, cf.UpVector * s.Y, cf.LookVector * s.Z
		local half = Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
		return cf.Position - half, cf.Position + half
	end

	-- The upper face of the teeth.
	local function face(): number
		local highest = 0
		for _, tooth in (ArenaSign.build(SIZES[1]) :: any).Teeth:GetChildren() do
			local _, high = box(tooth)
			highest = math.max(highest, high.Y)
		end
		return highest
	end

	for _, size in SIZES do
		t.test(`sign: {size.X} x {size.Z} is framed on all four sides, and nothing of it lies outside`, function()
			local sign: any = ArenaSign.build(size)
			local low, high, count = Vector3.zero, Vector3.zero, 0
			for _, p in sign:GetDescendants() do
				if not p:IsA("BasePart") then continue end
				count += 1
				expect.equal(p.Anchored, true); expect.equal(p.CanCollide, false); expect.equal(p.CanQuery, false); expect.equal(p.CastShadow, false)
				local a, b = box(p)
				low, high = low:Min(a), high:Max(b)
			end
			expect.near(low.X, -size.X / 2, 0.01); expect.near(high.X, size.X / 2, 0.01)
			expect.near(low.Z, -size.Z / 2, 0.01); expect.near(high.Z, size.Z / 2, 0.01)
			expect.truthy(high.Y < 0.25, `it rises {high.Y} above the ground`)
			expect.truthy(count <= 32, `{count} parts`)
			for _, plate in sign.Fill:GetChildren() do expect.equal(plate.Transparency, 1, "at rest the clock is not seen") end
			return `{count} parts`
		end)
	end

	for _, name in FLOORS do
		t.test(`sign: what is painted in {name} lies under every trap`, function()
			local model, highest = ArenaPiece.build(name, CFrame.identity), -math.huge
			for _, p in model:GetDescendants() do
				if p:IsA("BasePart") and p.Name ~= "Origin" then
					local _, high = box(p)
					highest = math.max(highest, high.Y)
				end
			end
			model:Destroy()
			expect.truthy(highest <= PAINT, `its highest face is {highest}: it would flicker with a trap`)
			return string.format("%.3f above the ground", highest)
		end)
	end

	for _, name in TRAPS do
		t.test(`sign: what of {name} lies on the ground is over the paint and under the teeth`, function()
			local model, low, high = ArenaPiece.build(name, CFrame.identity), math.huge, -math.huge
			for _, p in model:GetDescendants() do
				if p:IsA("BasePart") and p.Name ~= "Origin" and p.Transparency < 1 and p.Size.Y <= 0.31 then
					local _, top = box(p)
					if top.Y > 0 and top.Y < 0.3 then low, high = math.min(low, top.Y), math.max(high, top.Y) end
				end
			end
			model:Destroy()
			if low == math.huge then return "nothing of it lies flat" end
			expect.truthy(low > PAINT, `its lowest plate is at {low}`)
			expect.truthy(high <= TOP and high < face(), `its highest plate is at {high}, the teeth at {face()}`)
			return string.format("%.3f to %.3f", low, high)
		end)
	end
end
