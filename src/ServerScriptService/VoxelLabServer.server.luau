--!strict
-- Feasibility lab: arena, mannequin, scripted sword, control pads and debug board. Everything is created at
-- run time and owned by the server. Pads only send an attack NAME; the server decides what is hit.
-- Scripts and the command bar can drive it too:
--   workspace.VoxelLab.Command:Invoke("attack", "Waist" | "Neck" | "Vertical" | "Diagonal" | "Arm" | "Legs" | "Miss")
--   workspace.VoxelLab.Command:Invoke("reset", resolution?, "Greedy" | "Voxel" | nil)
--   workspace.VoxelLab.Command:Invoke("stats")
--   workspace.VoxelLab.Command:Invoke("voxel", x, y, z)   -- original-model coordinates

-- Not in the game: only where the workspace's attribute Labs is true.
if workspace:GetAttribute("Labs") ~= true then
	return
end

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Lab = ServerStorage.VoxelLab
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local Mannequin = require(Core.Mannequin)
local BladeSweep = require(Core.BladeSweep)
local Attack = require(Core.Attack)
local World = require(Lab.World)
local VoxelGrid = require(Core.VoxelGrid)

local CENTER = CFrame.new(0, 0.02, -30) -- floor top sits just above the Baseplate to avoid z-fighting
local ATTACK_FRAME = CENTER * CFrame.new(0, 0, 2.6)
local ORDER = { "Waist", "Neck", "Vertical", "Diagonal", "Arm", "Legs", "Miss" }

local folder = Instance.new("Folder")
folder.Name = "VoxelLab"
folder.Parent = workspace

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local scene = Instance.new("Folder")
scene.Name = "Scene"
scene.Parent = folder
part("Floor", Vector3.new(60, 1, 40), CENTER * CFrame.new(0, -0.5, 0), Color3.fromRGB(75, 80, 90), scene)
local sword = Instance.new("Folder")
sword.Name = "Sword"
sword.Parent = folder
local bladePart = part("Blade", Attack.BLADE.size, CFrame.identity, Color3.fromRGB(230, 240, 255), sword)
local handlePart = part("Handle", Vector3.new(0.2, 0.2, 0.6), CFrame.identity, Color3.fromRGB(90, 60, 40), sword)
for _, p in { bladePart, handlePart } do
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
end

local markers = Instance.new("Folder")
markers.Name = "ContactMarkers"
markers.Parent = folder
local boardPart = part("Board", Vector3.new(16, 9, 0.4), CENTER * CFrame.new(0, 6, -14), Color3.fromRGB(20, 22, 28), scene)
local gui = Instance.new("SurfaceGui")
gui.Face = Enum.NormalId.Back
gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
gui.PixelsPerStud = 50
gui.Parent = boardPart
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.Font = Enum.Font.Code
label.TextSize = 23
label.TextColor3 = Color3.new(1, 1, 1)
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextYAlignment = Enum.TextYAlignment.Top
label.Parent = gui

local worldFolder = Instance.new("Folder")
worldFolder.Name = "Structures"
worldFolder.Parent = folder
local world = World.new(worldFolder)

local resolution = Config.Resolution
local initialVoxels, createMs = 0, 0
local attack: Attack.Attack? = nil
local attackName, attackId = "none", 0
local lastReports: { World.Report } = {}
local sweepMs = 0

local function reset(newResolution: number?, mode: ("Greedy" | "Voxel")?)
	resolution = newResolution or resolution
	world:clear()
	markers:ClearAllChildren()
	world.mode = mode or world.mode
	attack = nil
	attackName = "none"
	lastReports = {}
	local t0 = os.clock()
	local grid = Mannequin.build(resolution, Config.BaseVoxelSize, Config.VoxelDurability)
	local size = Vector3.new(grid.sx, 0, grid.sz) * grid.voxelSize
	world:spawn(grid, CENTER * CFrame.new(-size / 2), true)
	createMs = (os.clock() - t0) * 1000
	initialVoxels = grid.count
end

local function start(name: string): boolean
	local swing = Attack.SWINGS[name]
	if not swing or attack then
		return false -- unknown attack, or one is already running
	end
	attackId += 1
	attackName = name
	attack = Attack.new(attackId, swing, ATTACK_FRAME)
	world.sweepStats = BladeSweep.newStats()
	sweepMs = 0
	markers:ClearAllChildren()
	return true
end

-- Red outlines on the voxels the blade actually touched (first 80), drawn where they were at commit time.
local function markContacts(current: Attack.Attack)
	local contacts = world.contacts[current]
	if not contacts then
		return
	end
	local n = 0
	for s, hits in contacts do
		for _, idx in hits.order do
			n += 1
			if n > 80 then
				return
			end
			local box = Instance.new("BoxHandleAdornment")
			box.Size = Vector3.one * (s.grid.voxelSize * 0.35)
			box.CFrame = s.view.root.CFrame * CFrame.new(s.grid:center(idx))
			box.Color3 = Color3.fromRGB(255, 40, 40)
			box.Adornee = workspace.Terrain
			box.Parent = markers
		end
	end
end

local function stats()
	local active, detached, bodies, parts = 0, 0, #world.looseCubes:GetChildren(), #world.looseCubes:GetChildren()
	for _, s in world.structures do
		active += s.grid.count
		detached += if s.isFragment then 1 else 0
		bodies += if s.view.root.Anchored then 0 else 1
		parts += s.view.boxCount
	end
	return {
		resolution = resolution, mode = world.mode, initial = initialVoxels, active = active, destroyed = world.destroyedTotal,
		components = #world.structures, detached = detached, bodies = bodies, parts = parts, createMs = createMs,
		attack = attackName, attackId = attackId, phase = if attack then attack:phase() else "Idle", sweepMs = sweepMs,
		sweep = world.sweepStats, reports = lastReports, looseOmitted = world.looseOmitted, culled = world.culled,
	}
end

local function describe(x: number, y: number, z: number): string
	local id = x + 1024 * y + 1048576 * z
	for _, s in world.structures do
		for _, idx in s.grid:occupied() do
			if s.grid:voxelId(idx) == id then
				local region = "?"
				for name, r in VoxelGrid.Region :: { [string]: number } do
					if r == buffer.readu8(s.grid.region, idx) then region = name end
				end
				return `voxel {x},{y},{z}: {region}, durability {buffer.readu8(s.grid.durability, idx)}, in {s.view.model.Name}, at {s.view.root.CFrame * s.grid:center(idx)}`
			end
		end
	end
	return `voxel {x},{y},{z}: destroyed or never existed`
end

local command = Instance.new("BindableFunction")
command.Name = "Command"
command.OnInvoke = function(name: string, ...: any): any
	if name == "attack" then
		return start(...)
	elseif name == "reset" then
		reset(...)
		return true
	elseif name == "voxel" then
		return describe(...)
	end
	return stats()
end
command.Parent = folder

local function pad(i: number, text: string, run: () -> ())
	local p = part("Pad_" .. text, Vector3.new(1.6, 1, 1.6), CENTER * CFrame.new(-18 + i * 3.4, 0.5, 14), Color3.fromRGB(60, 130, 210), scene)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = text
	prompt.ObjectText = "Voxel lab"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 5
	prompt.RequiresLineOfSight = false
	prompt.Parent = p
	prompt.Triggered:Connect(function()
		run()
	end)
end
for i, name in ORDER do
	pad(i, name, function() start(name) end)
end
pad(8, "Reset", function() reset() end)
pad(9, "Resolution", function() reset(resolution % 3 + 1) end)
pad(10, "Parts mode", function() reset(nil, if world.mode == "Greedy" then "Voxel" else "Greedy") end)

local function drawBoard()
	local s = stats()
	local lines = {
		`resolution {s.resolution} ({s.mode})   voxel {string.format("%.2f", Config.BaseVoxelSize / s.resolution)} studs`,
		`voxels: {s.active} active / {s.destroyed} destroyed / {s.initial} initial`,
		`components: {s.components}   detached: {s.detached}   moving bodies: {s.bodies}   parts: {s.parts}`,
		`created in {string.format("%.1f", s.createMs)} ms   cubes not shown: {s.looseOmitted}   culled: {s.culled}`,
		"",
		`attack #{s.attackId} {s.attack}   phase {s.phase}   active window {Attack.ACTIVE * 1000} ms`,
		`sweep {string.format("%.2f", s.sweepMs)} ms   substeps {s.sweep.substeps}   candidates {s.sweep.candidates}`,
	}
	if s.phase == "Idle" and s.attack ~= "none" and #s.reports == 0 then
		table.insert(lines, "result: MISS, no voxels changed")
	end
	for i, r in s.reports do
		if i > 3 then
			break
		end
		table.insert(lines, `structure {r.structure} rev {r.revision}: contacts {r.contacts}, destroyed {r.destroyed}, snapped {r.snapped}, split into {r.components}`)
		table.insert(lines, string.format("  ms: damage %.2f connect %.2f bridge %.2f parts %.2f split %.2f = %.2f", r.ms.mutate, r.ms.connect, r.ms.bridge, r.ms.view, r.ms.split, r.ms.total))
		local ids = {}
		for k = 1, math.min(6, #r.ids) do
			local id = r.ids[k]
			table.insert(ids, `({id % 1024},{id // 1024 % 1024},{id // 1048576})`)
		end
		table.insert(lines, `  hit voxels: {table.concat(ids, " ")}{if #r.ids > 6 then " ..." else ""}`)
	end
	label.Text = table.concat(lines, "\n")
end

reset()
local boardClock = 0
RunService.Heartbeat:Connect(function(dt)
	local current = attack
	if current then
		local segments, done = current:advance(dt)
		debug.profilebegin("VoxelSweep")
		local t0 = os.clock()
		world:sweep(current, segments)
		sweepMs += (os.clock() - t0) * 1000
		debug.profileend()
		if done then
			markContacts(current)
			lastReports = world:commit(current)
		end
		local grip = current:pose(current:progress())
		bladePart.CFrame = grip * Attack.BLADE.offset
		handlePart.CFrame = grip
		if current:phase() == "Idle" then
			attack = nil
		end
	else
		local rest = ATTACK_FRAME * CFrame.new(3, 1.2, 0.6) * CFrame.Angles(math.rad(80), 0, 0)
		bladePart.CFrame = rest * Attack.BLADE.offset
		handlePart.CFrame = rest
	end
	world:endStep()
	boardClock += dt
	if boardClock > 0.25 then
		boardClock = 0
		drawBoard()
	end
end)
