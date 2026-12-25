--!strict
-- The game server: makes the arena, binds players to fighters, puts out three training dummies and steps everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Lab = ServerStorage.VoxelLab
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Humanoid = require(ReplicatedStorage.VoxelCore.Humanoid)
local Arena = require(Lab.Arena)
local PlayerBinding = require(Lab.Net.PlayerBinding)
local Replicator = require(Lab.Net.Replicator)
local RequestGuard = require(Lab.Net.RequestGuard)

local CENTER = CFrame.new(0, 20, 120) -- a platform of its own, clear of the labs
local DUMMY_RESPAWN = 8

Players.CharacterAutoLoads = false

local folder = Instance.new("Folder")
folder.Name = "Combat"
folder.Parent = workspace
local floor = Instance.new("Part")
floor.Name = "Floor"
floor.Size = Vector3.new(80, 1, 80)
floor.CFrame = CENTER * CFrame.new(0, -0.5, 0)
floor.Color = Color3.fromRGB(75, 80, 90)
floor.Anchored = true
floor.Parent = folder
local structures = Instance.new("Folder")
structures.Name = "Structures"
structures.Parent = folder
-- Standing bodies exist as parts on the server only: the engine does not replicate what is inside a server-made Camera.
-- Clients draw their own (and warn if that ever changes).
local hidden = Instance.new("Camera")
hidden.Name = "ServerBodies"
hidden.Parent = workspace

local net = Instance.new("Folder")
net.Name = Protocol.FOLDER
local function remote(class: string, name: string): any
	local r = Instance.new(class)
	r.Name = name
	r.Parent = net
	return r
end
local intentRemote: RemoteEvent = remote("RemoteEvent", "Intent")
local helloRemote: RemoteEvent = remote("RemoteEvent", "Hello")
local worldRemote: RemoteEvent = remote("RemoteEvent", "World")
local motionRemote: UnreliableRemoteEvent = remote("UnreliableRemoteEvent", "Motion")
net.Parent = ReplicatedStorage

-- Studio traffic control: args.combat = false runs no game at all, only the measurement of what Studio itself sends.
if RunService:IsStudio() then
	local args: any = (game:GetService("StudioTestService") :: any):GetTestArgs()
	if type(args) == "table" and args.combat == false then
		(require :: any)(ServerStorage.UnitTest.Multiplayer)(nil, nil, args)
		return
	end
end

PlayerBinding.setupCollisions()

local arena: any = Arena.new(structures, { hidden = hidden, collisionGroup = PlayerBinding.VOXEL_GROUP, looseCubes = false })
local replicator = Replicator.new({
	send = function(client: any, payload: buffer)
		worldRemote:FireClient(client, payload)
	end,
	sendMotion = function(client: any, payload: buffer)
		motionRemote:FireClient(client, payload)
	end,
}, function()
	return workspace:GetServerTimeNow()
end)

local groundRay = RaycastParams.new()
groundRay.FilterType = Enum.RaycastFilterType.Exclude
groundRay.RespectCanCollide = true
local function groundAt(position: Vector3): number?
	-- Bodies, fragments, dropped weapons and capsules are not ground.
	local ignore: { Instance } = { arena.world.folder, arena.world.hidden }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	groundRay.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position, Vector3.new(0, -6, 0), groundRay)
	return if hit then hit.Position.Y else nil
end

local spawned = 0
local binding = PlayerBinding.new({
	arena = arena, replicator = replicator, kit = Humanoid, weapon = "Sword", groundAt = groundAt,
	spawnFrame = function()
		spawned += 1
		local angle = spawned * 2.4
		local at = CENTER * CFrame.new(math.sin(angle) * 14, 0, math.cos(angle) * 14)
		return CFrame.lookAt(at.Position, CENTER.Position)
	end,
})

arena.listener = {
	spawned = function(f: any)
		replicator:spawned(f)
	end,
	removed = function(f: any)
		replicator:removed(f)
	end,
	damaged = function(f: any, cells: { number }, velocity: Vector3)
		replicator:damaged(f, cells, velocity)
	end,
	shove = function(f: any, velocity: Vector3)
		binding:shove(f, velocity)
	end,
}

-- Training dummies ---------------------------------------------------------------------------------------------
type Dummy = { fighter: any, make: () -> any, respawnAt: number?, clock: number }
local dummies: { Dummy } = {}

local function dummy(offset: CFrame, weapon: string?, drive: ((dt: number) -> CFrame)?): Dummy
	local function make(): any
		local f = arena:spawn({ kit = Humanoid, frame = CENTER * offset, weapon = weapon })
		if drive then
			f.character.drive = drive
		end
		return f
	end
	local d: Dummy = { fighter = make(), make = make, respawnAt = nil, clock = 0 }
	table.insert(dummies, d)
	return d
end

local walked = 0
dummy(CFrame.new(-8, 0, -6), nil, nil) -- idle
dummy(CFrame.new(0, 0, -12), nil, function(dt: number) -- walks a line
	walked += dt * 6
	local span = 16
	local u = walked % (2 * span)
	local outward = u < span
	local x = (if outward then u else 2 * span - u) - span / 2
	return CENTER * CFrame.new(x, 0, -12) * CFrame.Angles(0, if outward then -math.pi / 2 else math.pi / 2, 0)
end)
local attacker = dummy(CFrame.new(8, 0, -6) * CFrame.Angles(0, math.pi, 0), "Sword", nil)

-- Remotes ------------------------------------------------------------------------------------------------------
local guard = RequestGuard.new()
intentRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	local intent = guard:accept(player, payload, os.clock())
	local fighter = intent and binding:fighterOf(player)
	if not intent or not fighter then
		return
	end
	arena:request(fighter, RequestGuard.toRequest(intent), binding:latency(player))
end)
helloRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if Protocol.decodeHello(payload) == Protocol.VERSION then
		replicator:ready(player)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	guard:forget(player)
end)
binding:start()

-- Studio only: game.ServerStorage.CombatProbe:Invoke(seconds) reports what every client receives and shows.
if RunService:IsStudio() then
	local probe = Instance.new("BindableFunction")
	probe.Name = "CombatProbe"
	probe.OnInvoke = function(seconds: number?): string
		return (require :: any)(Lab.Net.Probe).run(arena, seconds)
	end
	probe.Parent = ServerStorage

	local args: any = (game:GetService("StudioTestService") :: any):GetTestArgs()
	if type(args) == "table" and args.combat then
		task.spawn((require :: any)(ServerStorage.UnitTest.Multiplayer), arena, binding, args)
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()
	attacker.clock += dt
	if attacker.clock >= 1.5 then
		attacker.clock = 0
		arena:request(attacker.fighter, { kind = "Attack", move = "Slash", pitch = 0 }, 0)
	end
	arena:step(dt)
	for _, d in dummies do
		if d.fighter.status and not d.fighter.status.alive then
			if not d.respawnAt then
				d.respawnAt = now + DUMMY_RESPAWN
			elseif now >= d.respawnAt then
				arena:remove(d.fighter)
				d.fighter, d.respawnAt = d.make(), nil
			end
		end
	end
	binding:step(now)
	replicator:step(dt)
end)
