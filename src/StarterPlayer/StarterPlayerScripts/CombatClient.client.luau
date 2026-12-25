--!strict
-- Client wiring: listen to the server, draw the fight, turn input into intentions. Draws no HUD and decides nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local Core = ReplicatedStorage:WaitForChild("VoxelCore")
local Protocol = require(ReplicatedStorage:WaitForChild("VoxelNet").Protocol)
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local Config = require(Core.Config)
local Pose = require(Core.Pose)
local Weapons = require(Core.Weapons)
local CombatInput = require(script.Parent.CombatInput)

local net = ReplicatedStorage:WaitForChild(Protocol.FOLDER)
local intentRemote = net:WaitForChild("Intent") :: RemoteEvent
local helloRemote = net:WaitForChild("Hello") :: RemoteEvent
local worldRemote = net:WaitForChild("World") :: RemoteEvent
local motionRemote = net:WaitForChild("Motion") :: UnreliableRemoteEvent

local player = Players.LocalPlayer

local root = Instance.new("Folder")
root.Name = "CombatView"
root.Parent = workspace
local bodies = Instance.new("Folder")
bodies.Name = "Bodies"
bodies.Parent = root
local particles = Instance.new("Folder")
particles.Name = "Effects"
particles.Parent = root

-- The server keeps its hit-test bodies in a Camera so that they are not replicated. That is engine behaviour rather
-- than a documented promise: if they ever arrive, hide them and say so.
local function guardAgainst(container: Instance)
	if not container:IsA("Camera") or container == workspace.CurrentCamera then
		return
	end
	local warned = false
	local function hide(d: Instance)
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
			d.CanCollide = false
			d.CanQuery = false
			if not warned then
				warned = true
				warn(`server-only bodies replicated to this client through {container:GetFullName()}`)
			end
		end
	end
	for _, d in container:GetDescendants() do
		hide(d)
	end
	container.DescendantAdded:Connect(hide)
end
for _, child in workspace:GetChildren() do
	guardAgainst(child)
end
workspace.ChildAdded:Connect(guardAgainst)

local random = Random.new()
local function particle(position: Vector3, size: number, color: Color3, velocity: Vector3, life: number, neon: boolean)
	local p = Instance.new("Part")
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = if neon then Enum.Material.Neon else Enum.Material.Plastic
	p.CanTouch, p.CanQuery = false, false
	p.CFrame = CFrame.new(position)
	p.Parent = particles
	p.AssemblyLinearVelocity = velocity
	Debris:AddItem(p, life)
end

local function jitter(speed: number): Vector3
	return Vector3.new(random:NextNumber(-speed, speed), random:NextNumber(0, speed), random:NextNumber(-speed, speed))
end

local function effects(positions: { Vector3 }, colors: { Color3 }, velocity: Vector3)
	local alive = #particles:GetChildren()
	local cubes = math.min(#positions, Config.MaxLooseCubesPerCut, Config.MaxLooseCubes - alive)
	for i = 1, cubes do
		local at = math.ceil(i * #positions / cubes)
		particle(positions[at], Config.BaseVoxelSize * 0.9, colors[at], velocity * 0.3 + jitter(6), Config.LooseCubeLifetime, false)
	end
	for _ = 1, math.min(6, #positions) do
		particle(positions[random:NextInteger(1, #positions)], 0.12, Color3.fromRGB(255, 210, 120), jitter(20), 0.25, true)
	end
end

local world = ClientWorld.new({
	parent = bodies,
	pose = Pose,
	kit = function(name: string): any
		return (require :: any)(Core:WaitForChild(name))
	end,
	weapons = Weapons,
	baseVoxelSize = Config.BaseVoxelSize,
	durability = Config.VoxelDurability,
	effects = effects,
})

local function ownRoot(): (BasePart?, Humanoid?)
	local character = player.Character
	local part = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return part :: BasePart?, humanoid
end

worldRemote.OnClientEvent:Connect(function(payload: unknown)
	local message = Protocol.decode(payload)
	if not message then
		warn("unreadable message from the server")
		return
	end
	if message.type == "shove" then
		local part = ownRoot()
		if part then
			part.AssemblyLinearVelocity += message.velocity
		end
		return
	end
	world:receive(message)
end)
motionRemote.OnClientEvent:Connect(function(payload: unknown)
	local packet = Protocol.decodeMotion(payload)
	if packet then
		world:motion(packet, workspace:GetServerTimeNow())
	end
end)
helloRemote:FireServer(Protocol.encodeHello())

local groundRay = RaycastParams.new()
groundRay.FilterType = Enum.RaycastFilterType.Exclude

-- The camera sets the facing; the capsule follows it, and the body follows the capsule at once.
RunService:BindToRenderStep("CombatView", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local now = workspace:GetServerTimeNow()
	local part, humanoid = ownRoot()
	local camera = workspace.CurrentCamera
	if part and humanoid and camera then
		if camera.CameraSubject ~= humanoid then
			camera.CameraSubject = humanoid
		end
		humanoid.CameraOffset = Vector3.new(0, 1.5, 0)
		humanoid.AutoRotate = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
		local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude > 1e-3 then
			part.CFrame = CFrame.lookAlong(part.Position, look.Unit)
		end
		groundRay.FilterDescendantsInstances = { player.Character :: Instance, root }
		local hit = workspace:Raycast(part.Position, Vector3.new(0, -6, 0), groundRay)
		local ground = Vector3.new(part.Position.X, if hit then hit.Position.Y else part.Position.Y - 3, part.Position.Z)
		world:moveOwn(CFrame.lookAlong(ground, part.CFrame.LookVector * Vector3.new(1, 0, 1)), dt)
	end
	world:render(now)
end)

-- Aim: the camera's elevation. A third-person camera looks slightly down when the player means "level".
local CAMERA_TILT = 12 -- degrees
local function aim(): number
	local camera = workspace.CurrentCamera
	local elevation = if camera then math.deg(math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))) else 0
	return math.clamp(math.round(elevation + CAMERA_TILT), -55, 35)
end

local sequence = 0
local function nextSequence(): number
	sequence = (sequence + 1) % 65536
	return sequence
end
local function send(kind: Protocol.IntentKind, move: number)
	intentRemote:FireServer(Protocol.encodeIntent({ seq = nextSequence(), kind = kind, move = move, pitch = aim() }))
end

local actions = {
	attack = function(move: string)
		local index = table.find(Protocol.MOVES, move)
		if not index then
			return
		end
		send("Attack", index)
		-- Kicks are not predicted: only the held weapon's moves are.
		world:predict(move, math.rad(aim()), workspace:GetServerTimeNow())
	end,
	feint = function()
		send("Feint", 0)
	end,
	guard = function(raised: boolean)
		send(if raised then "GuardUp" else "GuardDown", 0)
	end,
	pickup = function()
		send("Pickup", 0)
	end,
}
CombatInput(actions)

-- Studio only: the server's probe asks what this client has received and is showing, and in automated tests drives a
-- bot through the same handlers the keys use.
if RunService:IsStudio() then
	local function attach(child: Instance)
		if child.Name == "Probe" and child:IsA("RemoteEvent") then
			(require :: any)(ReplicatedStorage.VoxelNet.ProbeClient)(child, {
				world = world, worldRemote = worldRemote, motionRemote = motionRemote, intentRemote = intentRemote,
				helloRemote = helloRemote, actions = actions, sequence = nextSequence,
			})
		end
	end
	net.ChildAdded:Connect(attach)
	for _, child in net:GetChildren() do
		attach(child)
	end
end
