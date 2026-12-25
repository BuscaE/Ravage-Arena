--!strict
-- What does a severed limb cost as a physical object? Compares, with the same limbs falling the same way:
--   Loose   every voxel its own body (what "a cloud of cubes" would be)
--   Voxel   one rigid body per component, one part per voxel
--   Greedy  one rigid body per component, voxels that look alike merged into boxes
--   Merged  one rigid body per component, voxels merged regardless of colour (collision without the looks)
-- Run on the server of a playtest: (require)(ServerStorage.VoxelLab.FragmentBench).run(). Takes about a minute.

local RunService = game:GetService("RunService")
local Stats: any = game:GetService("Stats")
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Kit = require(Core.Kit)
local VoxelGrid = require(Core.VoxelGrid)
local VoxelView = require(Core.VoxelView)
local Connectivity = require(Core.Connectivity)

local FragmentBench = {}

local AT = CFrame.new(0, 20, 500)
local REGIONS = { VoxelGrid.Region.RightArm, VoxelGrid.Region.LeftLeg, VoxelGrid.Region.LeftArm, VoxelGrid.Region.RightLeg }

export type Row = {
	variant: string, limbs: number, voxels: number, parts: number, bodies: number, buildMs: number,
	frame50: number, frame95: number, frameMax: number, physicsMs: number, moving: number,
	dataKB: number, physicsKB: number, memoryKB: number, from: number, to: number,
}

local function percentile(list: { number }, p: number): number
	return if #list == 0 then 0 else list[math.clamp(math.ceil(#list * p), 1, #list)]
end

local function memory(): number
	local total = 0
	for _, name in { "Instances", "PhysicsParts", "PhysicsCollision" } do
		total += Stats:GetMemoryUsageMbForTag((Enum.DeveloperMemoryTag :: any)[name])
	end
	return total
end

local function limb(kit: any, region: number): VoxelGrid.VoxelGrid
	local grid = kit.build(1, 0.3, 100)
	local cells = {}
	for _, idx in grid:occupied() do
		if buffer.readu8(grid.region, idx) == region then
			table.insert(cells, idx)
		end
	end
	return (grid:extract(cells))
end

local function throw(part: BasePart, i: number)
	part:SetNetworkOwner(nil)
	part.AssemblyLinearVelocity = Vector3.new(math.sin(i * 2.4) * 8, 6, math.cos(i * 2.4) * 8)
	part.AssemblyAngularVelocity = Vector3.new(i % 3, 2, i % 5)
end

function FragmentBench.case(variant: string, limbs: number, seconds: number, kitName: string?): Row
	local kit = Kit.get(kitName or "Player")
	local folder = Instance.new("Folder")
	folder.Name = "FragmentBench"
	local floor = Instance.new("Part")
	floor.Size, floor.CFrame, floor.Anchored = Vector3.new(60, 1, 60), AT * CFrame.new(0, -0.5, 0), true
	floor.Parent = folder
	folder.Parent = workspace
	local grids = {}
	for i = 1, limbs do
		grids[i] = limb(kit, REGIONS[(i - 1) % #REGIONS + 1])
	end
	task.wait(1)
	local before = memory()
	local row: Row = {
		variant = variant, limbs = limbs, voxels = 0, parts = 0, bodies = 0, buildMs = 0, frame50 = 0, frame95 = 0, frameMax = 0,
		physicsMs = 0, moving = 0, dataKB = 0, physicsKB = 0, memoryKB = 0, from = workspace:GetServerTimeNow(), to = 0,
	}
	local t0 = os.clock()
	for i, grid in grids do
		local corner = AT * CFrame.new((i % 4 - 1.5) * 5, 3, (i // 4 - 1.5) * 5) * CFrame.Angles(i, i * 2, 0)
		row.voxels += grid.count
		if variant == "Loose" then
			local look = grid.look
			for _, idx in grid:occupied() do
				local p = Instance.new("Part")
				p.Size = Vector3.one * (grid.voxelSize * 0.98)
				p.Color = VoxelView.cellColor(grid, idx)
				p.Material = if look then look.palette[buffer.readu8(grid.paint, idx)].material else Enum.Material.Plastic
				p.CanTouch = false
				p.CFrame = corner * CFrame.new(grid:center(idx))
				p.Parent = folder
				throw(p, i)
				row.parts += 1
				row.bodies += 1
			end
		else
			if variant == "Merged" then
				grid.look = nil
			end
			local view = VoxelView.new(`Limb{i}`, corner, if variant == "Voxel" then "Voxel" else "Greedy", false, folder, {})
			view:cover(grid, grid:occupied())
			view.root.Anchored = false
			throw(view.root, i)
			row.parts += view.boxCount
			row.bodies += 1
		end
	end
	row.buildMs = (os.clock() - t0) * 1000

	local frames, physics, moving, n = {}, 0, 0, 0
	local started = os.clock()
	while os.clock() - started < seconds do
		local dt = RunService.Heartbeat:Wait()
		table.insert(frames, dt * 1000)
		physics += Stats.PhysicsStepTimeMs
		moving = math.max(moving, Stats.MovingPrimitivesCount)
		row.dataKB += Stats.DataSendKbps * dt / 8
		row.physicsKB += Stats.PhysicsSendKbps * dt / 8
		n += 1
	end
	row.memoryKB = (memory() - before) * 1024
	row.to = workspace:GetServerTimeNow()
	table.sort(frames)
	row.frame50, row.frame95, row.frameMax = percentile(frames, 0.5), percentile(frames, 0.95), frames[#frames]
	row.physicsMs, row.moving = physics / n, moving
	folder:Destroy()
	task.wait(1)
	return row
end

function FragmentBench.connectivity(): string
	local out = {}
	for _, name in { "Humanoid", "Player", "Raider", "Brute" } do
		local grid = Kit.get(name).build(1, 0.3, 100)
		local t0 = os.clock()
		for _ = 1, 10 do
			Connectivity.label(grid)
		end
		table.insert(out, string.format("%s %d voxels: %.2f ms", name, grid.count, (os.clock() - t0) * 100))
		task.wait()
	end
	return "connected components, one pass: " .. table.concat(out, "; ")
end

function FragmentBench.run(cases: { { any } }?, seconds: number?): string
	local out = { FragmentBench.connectivity() }
	table.insert(out, "variant limbs voxels parts bodies | build ms | server frame ms p50 p95 max | physics ms | moving | sent KB data physics | memory KB | from to")
	for _, c in cases or { { "Loose", 1 }, { "Voxel", 1 }, { "Greedy", 1 }, { "Merged", 1 }, { "Loose", 8 }, { "Voxel", 8 }, { "Greedy", 8 }, { "Merged", 8 } } do
		local r = FragmentBench.case(c[1], c[2], seconds or 4)
		table.insert(out, string.format("%-6s %2d %5d %5d %5d | %6.1f | %5.1f %5.1f %6.1f | %5.2f | %5d | %6.1f %6.1f | %6.0f | %.2f %.2f",
			r.variant, r.limbs, r.voxels, r.parts, r.bodies, r.buildMs, r.frame50, r.frame95, r.frameMax, r.physicsMs, r.moving, r.dataKB, r.physicsKB, r.memoryKB, r.from, r.to))
	end
	return table.concat(out, "\n")
end

return FragmentBench
