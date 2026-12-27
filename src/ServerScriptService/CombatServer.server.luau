--!strict
-- The game server: brings together the arena, the players, the network and the session, and steps them in order. What a match
-- is, when it begins and who comes is not decided here but in VoxelLab/Modes.
--
-- Attributes of the workspace, set before the game starts:
--   Auto       "Endless", "Endless:Hard" ...: this match begins by itself for whoever is there, without a menu; "Free": no
--              session at all, everybody has a body and can be hurt; "Menu": nothing begins until somebody asks for it.
--   PlainFloor true: a bare floor in place of the arena.
--   Layout     the name of a layout, of any arena (Arenas/Layouts): every match is played in it as it was drawn, the first
--              without a change.
--   Labs       true: the two labs of the first days (VoxelLabServer, ArticulationLabServer) are built as well.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Lab = ServerStorage.VoxelLab
local CounterModel = require(ReplicatedStorage.VoxelNet.CounterModel)
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Arena = require(Lab.Arena)
local Archetypes = require(Lab.AI.Archetypes)
local Host = require(Lab.Modes.Host)
local Records = require(Lab.Modes.Records)
local Scene = require(Lab.Modes.Scene)
local Venue = require(Lab.Modes.Venue)
local PlayerBinding = require(Lab.Net.PlayerBinding)
local Replicator = require(Lab.Net.Replicator)
local RequestGuard = require(Lab.Net.RequestGuard)
local Developer = require(Lab.Shop.Developer)
local Shop = require(Lab.Shop.Shop)

-- Before anything else: a purchase that nobody answers counts as granted, and is lost (V_Shop_Test).
local shop = Shop.open()

local CENTER = CFrame.new(0, 20, 120) -- of the arena, on the ground; clear of the labs
local LOADOUT = { "Longsword", "Katana", "Hammer" }
local AUTO = "Menu" -- the players choose; "Endless", "FreeForAll", "Duel": it begins by itself, for tests

Players.CharacterAutoLoads = false

-- Under the arenas there is nothing but the dark: the floor that every new place comes with, 20 studs below, would catch
-- whoever falls. The place itself keeps it, and so do the labs, which stand on it (attribute Labs).
local template = workspace:FindFirstChild("Baseplate")
if template and workspace:GetAttribute("Labs") ~= true then
	template:Destroy()
end

-- Automated multiplayer tests bring dummies whose behaviour is the same every time, and want a floor with nothing on it.
local args: any = if RunService:IsStudio() then (game:GetService("StudioTestService") :: any):GetTestArgs() else nil
args = if type(args) == "table" then args else {}
local matches = args.combat ~= nil and args.match ~= nil -- real clients play whole matches: the game as it is, with its menu's asks
local testing = args.combat ~= nil and not args.opponents and not matches
local plain = testing or workspace:GetAttribute("PlainFloor") == true
local asked: any = workspace:GetAttribute("Auto")
local auto: string = if matches then "Menu" elseif testing then "Free" elseif args.combat then "Endless" elseif type(asked) == "string" then asked else AUTO

-- The arena that stands when the server starts. Whoever measures wants the same one every time.
local layout: any = if matches then args.layout elseif args.combat then "OldRing" else workspace:GetAttribute("Layout")
local first = Venue.drawn(layout)

-- What everybody gets to see ---------------------------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = Protocol.PIECES[1]
folder.Parent = workspace
if plain then
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Size = Vector3.new(80, 1, 80)
	floor.CFrame = CENTER * CFrame.new(0, -0.5, 0)
	floor.Color = Color3.fromRGB(75, 80, 90)
	floor.Anchored = true
	floor.Parent = folder
end
local structures = Instance.new("Folder")
structures.Name = Protocol.PIECES[2]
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
local sessionRemote: RemoteEvent = remote("RemoteEvent", SessionModel.REMOTE)
local shopRemote: RemoteEvent = remote("RemoteEvent", CounterModel.REMOTE)
local developerRemote: RemoteEvent = remote("RemoteEvent", Developer.REMOTE)
net.Parent = ReplicatedStorage

-- Studio traffic control: args.combat = false runs no game at all, only the measurement of what Studio itself sends.
if args.combat == false then
	(require :: any)(ServerStorage.UnitTest.Multiplayer)(nil, nil, args)
	return
end

-- The parts of the game --------------------------------------------------------------------------------------------
PlayerBinding.setupCollisions()
local arena: any = Arena.new(structures, { hidden = hidden, collisionGroup = PlayerBinding.VOXEL_GROUP, looseCubes = false, spread = true })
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

local binding: PlayerBinding.PlayerBinding
local scene = Scene.new({
	arena = arena, center = CENTER, folder = folder, net = net, group = PlayerBinding.VOXEL_GROUP,
	fence = PlayerBinding.FENCE_GROUP,
	isPlayer = function(f: any): boolean
		return binding.byId[f.id] ~= nil
	end,
	awake = function(f: any): boolean
		return binding:awake(f, os.clock())
	end,
})
if not plain then
	scene:build(first)
end
Scene.warm("Player")

local host: Host.Host? = nil
if auto ~= "Free" then
	local mode, difficulty = string.match(auto, "^(%a+):?(%a*)$")
	host = Host.new({
		arena = arena, scene = scene, net = net, remote = sessionRemote, records = Records.open(),
		report = function(report)
			shop:over(report)
		end,
		fixed = if layout then first else nil,
		auto = if SessionModel.mode(mode) then { kind = "open", mode = mode, difficulty = if difficulty ~= "" then difficulty else nil } else nil,
	})
	task.spawn(function()
		for _, archetype in Archetypes do
			task.wait(0.3)
			Scene.warm(archetype.kit)
		end
	end)
end

local groundRay = RaycastParams.new()
groundRay.RespectCanCollide = true
local function groundAt(position: Vector3): number?
	if arena.ground then
		groundRay.FilterType = Enum.RaycastFilterType.Include
		groundRay.FilterDescendantsInstances = arena.ground
	else -- bodies, fragments, dropped weapons and capsules are not ground
		local ignore: { Instance } = table.clone(arena.walls)
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignore, player.Character)
			end
		end
		groundRay.FilterType = Enum.RaycastFilterType.Exclude
		groundRay.FilterDescendantsInstances = ignore
	end
	local hit = workspace:Raycast(position, Vector3.new(0, -6, 0), groundRay)
	return if hit then hit.Position.Y else nil
end

binding = PlayerBinding.new({
	arena = arena, replicator = replicator, kit = "Player", loadout = LOADOUT, groundAt = groundAt,
	spawnFrame = function(player: Player): CFrame
		return if host then host:start(player) else scene:start()
	end,
	holds = function(at: Vector3): boolean
		return scene:holds(at)
	end,
	body = if host then function(player: Player): boolean
		return (host :: Host.Host):body(player)
	end else nil,
	returns = if host then function(fallen: number, player: Player): boolean
		return (host :: Host.Host):returns(fallen, player)
	end else nil,
	stance = if host then function(player: Player): (string?, boolean, boolean)
		return (host :: Host.Host):stance(player)
	end else nil,
})
if host then
	host.binding = binding
	game:BindToClose(function()
		(host :: Host.Host):close()
	end)
end
game:BindToClose(function()
	shop:close()
end)
shop:serve(shopRemote, binding, function(player: Player): string?
	return if host then host:plays(player) else "Free"
end)
Developer.serve(shop.accounts, developerRemote)

arena.listener = {
	dropped = function(f: any, model: Model)
		replicator:dropped(f, model)
	end,
	spawned = function(f: any)
		replicator:spawned(f)
	end,
	removed = function(f: any)
		replicator:removed(f)
	end,
	damaged = function(f: any, cells: { number }, velocity: Vector3, by: number?, what: string?)
		replicator:damaged(f, cells, velocity, by)
		scene:damaged(f, by)
		if host then
			host:damaged(f, by, what)
		end
	end,
	died = function(f: any, _: string, by: any?, what: string?)
		if host then
			host:died(f, by, what)
		end
	end,
	shove = function(f: any, velocity: Vector3)
		binding:shove(f, velocity)
	end,
	impact = function(e: any)
		replicator:impact(e)
		scene:struck(e)
		if host then
			host:impact(e)
		end
	end,
	vitals = function(f: any)
		replicator:vitals(f)
	end,
}

-- Remotes ------------------------------------------------------------------------------------------------------
local MOVES = { Attack = true, Roll = true, Pickup = true } -- what takes a body from its place, or is no use there
local guard = RequestGuard.new()
intentRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	local intent = guard:accept(player, payload, os.clock())
	local fighter = intent and binding:fighterOf(player)
	if not intent or not fighter then
		return
	end
	if intent.facing then
		binding:turned(player, intent.facing, os.clock())
	end
	local ok, why = false, "still" :: string?
	if not (MOVES[intent.kind] and binding:still(player)) then
		ok, why = arena:request(fighter, RequestGuard.toRequest(intent), binding:latency(player))
	end
	if ok and intent.kind == "Attack" then
		binding:struck(player, os.clock())
		if host then
			host:struck(player)
		end
	end
	-- Only what a client shows before it is told needs a no.
	if not ok and (intent.kind == "Attack" or intent.kind == "Roll") then
		replicator:refused(player, intent.seq, why or "")
	end
end)
helloRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if Protocol.decodeHello(payload) == Protocol.VERSION then
		replicator:ready(player)
		if host then
			host:hears(player)
		end
	end
	local id = Protocol.decodeSeen(payload)
	if id then
		binding:seen(player, id, os.clock())
	end
end)
sessionRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if host then
		host:asked(player, payload, os.clock())
	end
end)
Players.PlayerRemoving:Connect(function(player)
	guard:forget(player)
	if host then
		host:forget(player)
	end
end)
binding:start()

-- Tests --------------------------------------------------------------------------------------------------------
local dummies: ((dt: number, now: number) -> ())? = if testing then (require :: any)(ServerStorage.UnitTest.Dummies)(arena, CENTER) else nil
local calm = false -- the opponents are held by the probe

-- Studio only: game.ServerStorage.CombatProbe:Invoke(seconds) reports what every client receives and shows.
if RunService:IsStudio() then
	local probe = Instance.new("BindableFunction")
	probe.Name = "CombatProbe"
	probe.OnInvoke = function(what: any, id: number?, bone: string?): string
		local Probe = (require :: any)(Lab.Net.Probe)
		if what == "calm" then
			calm = not calm
			for _, o in scene.director.opponents do
				if o.legs then
					o.legs:steer(Vector3.zero, nil)
				end
			end
			return `opponents {if calm then "stand still" else "fight"}`
		end
		if what == "charge" then
			return Probe.charge(arena, id)
		end
		if what == "bring" then
			return Probe.bring(arena, scene.director, id :: any, bone)
		end
		if what == "wear" then
			return Probe.wear(binding, id :: any, bone)
		end
		if what == "model" then
			return Probe.model(arena, id, bone)
		end
		if what == "fell" then
			return Probe.fell(arena, id :: number)
		end
		if what == "page" then
			return Probe.page(id, bone)
		end
		if what == "still" then
			return Probe.still(id, bone)
		end
		if what == "weaken" then
			return Probe.weaken(arena, id :: number)
		end
		if what == "blows" then
			return Probe.blows(arena)
		end
		if what == "order" then
			return Probe.order(arena, id, bone)
		end
		return if what == "cut" then Probe.cut(arena, id, bone) else Probe.run(arena, what)
	end
	probe.Parent = ServerStorage
	if args.combat then
		task.spawn((require :: any)(if matches then ServerStorage.UnitTest.MatchSession else ServerStorage.UnitTest.Multiplayer), arena, binding, args, scene, shop)
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()
	if host then
		host:step(dt)
	end
	shop:step()
	if dummies then
		dummies(dt, now)
	end
	scene:step(dt, calm) -- before the bodies move: whoever charges is not held up by what they break
	arena:step(dt)
	binding:step(now)
	replicator:mark(structures, arena.world.structures)
	replicator:step(dt)
end)
