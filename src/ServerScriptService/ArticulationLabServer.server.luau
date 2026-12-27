--!strict
-- Moving-target lab, next to the static one: an armed character and a walking target. Built at run time, server-owned.
--   workspace.ArticulationLab.Command:Invoke("attack", "Slash" | "Chop")
--   workspace.ArticulationLab.Command:Invoke("walk", speed)          -- target speed, studs/s; 0 = stand
--   workspace.ArticulationLab.Command:Invoke("reset", resolution?)
--   workspace.ArticulationLab.Command:Invoke("stats")

-- Not in the game: only where the workspace's attribute Labs is true.
if workspace:GetAttribute("Labs") ~= true then
	return
end

local RunService = game:GetService("RunService")
local Lab = game:GetService("ServerStorage").VoxelLab
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Attack = require(Core.Attack)
local BladeSweep = require(Core.BladeSweep)
local Character = require(Lab.Character)
local Humanoid = require(Core.Humanoid)
local World = require(Lab.World)

local CENTER = CFrame.new(70, 0.02, -30)
local TARGET_LINE = CENTER * CFrame.new(0, 0, -3) -- the target walks along X here, through the attacker's reach
local HALF_PATH = 6

local folder = Instance.new("Folder")
folder.Name = "ArticulationLab"
folder.Parent = workspace

local function part(name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Anchored = name, size, cf, color, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = folder
	return p
end
part("Floor", Vector3.new(60, 1, 40), CENTER * CFrame.new(0, -0.5, 0), Color3.fromRGB(75, 80, 90))
local board = part("Board", Vector3.new(16, 7, 0.4), CENTER * CFrame.new(0, 6, -16), Color3.fromRGB(20, 22, 28))
local gui = Instance.new("SurfaceGui")
gui.Face = Enum.NormalId.Back
gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
gui.PixelsPerStud = 50
gui.Parent = board
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.Font = Enum.Font.Code
label.TextSize = 22
label.TextColor3 = Color3.new(1, 1, 1)
label.TextXAlignment, label.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
label.Parent = gui

local structures = Instance.new("Folder")
structures.Name = "Structures"
structures.Parent = folder
local world = World.new(structures)

local resolution, targetSpeed = 1, 8
local attacker: Character.Character, target: Character.Character
local last: World.Report? = nil
local lastSwing, stepMs = "none", 0

local function reset(newResolution: number?)
	resolution = newResolution or resolution
	world:clear()
	if attacker then
		attacker:destroy()
	end
	last, lastSwing = nil, "none"
	attacker = Character.new(world, Humanoid :: any, CENTER, resolution, "Sword")
	target = Character.new(world, Humanoid :: any, TARGET_LINE * CFrame.new(-HALF_PATH, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), resolution)
end
reset()

-- Walk to the end of the line, turn round on the spot, walk back.
local function steerTarget()
	local at = TARGET_LINE:ToObjectSpace(target.now.frame)
	local heading = at.LookVector.X
	local outward = (at.X > HALF_PATH and heading > -0.999) or (at.X < -HALF_PATH and heading < 0.999)
	target.turn = if outward and targetSpeed > 0 then 5 else 0
	target.speed = if outward then 0 else targetSpeed
	if not outward and math.abs(heading) > 0.99 then
		-- remove the leftover angle of the last turning step
		local yaw = if heading > 0 then -math.pi / 2 else math.pi / 2
		target.now = table.clone(target.now)
		target.now.frame = TARGET_LINE * CFrame.new(at.X, 0, 0) * CFrame.Angles(0, yaw, 0)
	end
end

local function start(swing: string): boolean
	local ok = attacker:startAttack(swing)
	if ok then
		lastSwing = swing
		world.sweepStats = BladeSweep.newStats()
	end
	return ok
end
local function stats()
	local parts, bodies = 0, #world.looseCubes:GetChildren()
	for _, s in world.structures do
		parts += s.view.boxCount
		bodies += if s.view.root.Anchored then 0 else 1
	end
	return {
		resolution = resolution, structures = #world.structures, parts = parts, bodies = bodies, destroyed = world.destroyedTotal,
		targetVoxels = target.structure.grid.count, targetWalking = target.active, phase = if attacker.attack then attacker.attack:phase() else "Idle",
		swing = lastSwing, report = last, stepMs = stepMs, targetAt = target.now.frame.Position,
	}
end

local command = Instance.new("BindableFunction")
command.Name = "Command"
command.OnInvoke = function(name: string, value: any): any
	if name == "attack" then
		return start(value)
	elseif name == "walk" then
		targetSpeed = value
	elseif name == "reset" then
		reset(value)
	elseif name == "stats" then
		return stats()
	end
	return true
end
command.Parent = folder

for i, pad in {
	{ "Slash", function() start("Slash") end }, { "Chop", function() start("Chop") end },
	{ "Walk", function() targetSpeed = if targetSpeed > 0 then 0 else 8 end }, { "Reset", function() reset() end },
	{ "Resolution", function() reset(resolution % 3 + 1) end },
} :: { { any } } do
	local p = part("Pad_" .. pad[1], Vector3.new(1.6, 1, 1.6), CENTER * CFrame.new(-10.2 + i * 3.4, 0.5, 14), Color3.fromRGB(210, 130, 60))
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText, prompt.ObjectText = pad[1], "Articulation lab"
	prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0, 5, false
	prompt.Parent = p
	prompt.Triggered:Connect(pad[2])
end

local clock = 0
RunService.Heartbeat:Connect(function(dt)
	steerTarget()
	debug.profilebegin("VoxelCharacters")
	local t0 = os.clock()
	for _, r in Character.updateAll(world, { attacker, target }, dt) do
		last = r
	end
	stepMs = stepMs * 0.95 + (os.clock() - t0) * 1000 * 0.05
	debug.profileend()
	world:endStep()
	clock += dt
	if clock > 0.25 then
		clock = 0
		local s = stats()
		local lines = {
			`articulated target: resolution {s.resolution}, {s.targetVoxels} voxels, {if s.targetWalking then "walking" else "released to physics"}`,
			`structures {s.structures}   moving bodies {s.bodies}   parts {s.parts}   destroyed {s.destroyed}`,
			string.format("update of both characters %.2f ms (average)", s.stepMs),
			"",
			`attack {s.swing}   phase {s.phase}   active window {Attack.ACTIVE * 1000} ms`,
		}
		if last then
			table.insert(lines, `contacts {last.contacts}, destroyed {last.destroyed}, snapped {last.snapped}, split into {last.components}`)
			table.insert(lines, string.format("  ms: damage %.2f connect %.2f bridge %.2f parts %.2f split %.2f", last.ms.mutate, last.ms.connect, last.ms.bridge, last.ms.view, last.ms.split))
		end
		local integrity = World.integrity(target.structure)
		local text = {}
		for r, name in { "head", "torso", "L arm", "R arm", "L leg", "R leg" } do
			table.insert(text, string.format("%s %d%%", name, math.round((integrity[r] or 0) * 100)))
		end
		table.insert(lines, "attached voxels: " .. table.concat(text, "  "))
		label.TextWrapped = true
		label.Text = table.concat(lines, "\n")
	end
end)
