--!strict
-- The game server: makes the arena, binds players to fighters, runs the encounters and steps everything.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Lab = ServerStorage.VoxelLab
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Config = require(ReplicatedStorage.VoxelCore.Config)
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local Arena = require(Lab.Arena)
local ArenaPlace = require(Lab.ArenaPlace)
local Colosseum = require(Lab.Arenas.Colosseum)
local Configure = require(Lab.Arenas.Configure)
local PlayerBinding = require(Lab.Net.PlayerBinding)
local Replicator = require(Lab.Net.Replicator)
local RequestGuard = require(Lab.Net.RequestGuard)
local Archetypes = require(Lab.AI.Archetypes)
local Director = require(Lab.AI.Director)
local Acts = require(Lab.Encounters.Acts)
local Encounters = require(Lab.Encounters.Encounters)
local Gates = require(Lab.Encounters.Gates)
local Places = require(Lab.Encounters.Places)

local CENTER = CFrame.new(0, 20, 120) -- of the arena, on the ground; clear of the labs
local RESPAWN = 8 -- of the dummies in automated tests
local ABYSS = 40 -- studs under the middle of the arena at which somebody is out of the game
local LOADOUT = { "Longsword", "Katana", "Hammer" }

local INSIDE, STEP_IN = 4, 9 -- studs beyond its threshold at which somebody is through a gate, and to which they walk
local BARS = 3.5 -- studs behind it at which they wait for the bars to rise
local GIANT = 2 -- Kit.weight of a body that goes through barricades instead of round them, as ArenaPlace has it

Players.CharacterAutoLoads = false

-- Automated multiplayer tests bring dummies whose behaviour is the same every time, and want a floor with nothing on it.
-- For everything else the attribute PlainFloor of the workspace, set before the game starts, gives the same floor.
local testing, calm = false, false
if RunService:IsStudio() then
	local args: any = (game:GetService("StudioTestService") :: any):GetTestArgs()
	testing = type(args) == "table" and args.combat ~= nil and not args.opponents
end
local plain = testing or workspace:GetAttribute("PlainFloor") == true

local folder = Instance.new("Folder")
folder.Name = Protocol.PIECES[1]
folder.Parent = workspace
local place: ArenaPlace.Place? = nil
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
if not plain then
	place = ArenaPlace.build(Configure.of(Colosseum), CENTER, folder, { fence = PlayerBinding.FENCE_GROUP, group = PlayerBinding.VOXEL_GROUP })
end
-- The first use of a kit takes a good part of a second; not in the middle of a fight.
local function prepare(kit: string)
	Kit.get(kit).build(1, Config.BaseVoxelSize, Config.VoxelDurability)
end
prepare("Player")

local arena: any = Arena.new(structures, { hidden = hidden, collisionGroup = PlayerBinding.VOXEL_GROUP, looseCubes = false })
if place then
	table.insert(arena.walls, place.loose) -- splinters stop neither blades nor eyes
end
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
	if place then
		table.insert(ignore, place.loose)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	groundRay.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position, Vector3.new(0, -6, 0), groundRay)
	return if hit then hit.Position.Y else nil
end

-- Where players and opponents enter: at the parts the arena has for it, else on two circles. gate: only those behind it.
local function placesOf(tag: string, radius: number, count: number, turn: number, gate: number?): { Places.Place }
	local out: { Places.Place } = {}
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and (gate == nil or part:GetAttribute(Places.GATE) == gate) then
			local flat = part.CFrame.LookVector * Vector3.new(1, 0, 1)
			local foot = part.CFrame.Position - Vector3.yAxis * (part.Size.Y / 2)
			table.insert(out, {
				frame = CFrame.lookAlong(foot, if flat.Magnitude > 0.1 then flat else Vector3.zAxis), large = part:GetAttribute(Places.LARGE) == true,
			})
		end
	end
	return if #out > 0 then out else Places.ring(CENTER, radius, count, turn)
end

local encounters: Encounters.Encounters? = nil
local binding: PlayerBinding.PlayerBinding

-- Where the fighters stand that `of` picks.
local function standing(of: (f: any) -> boolean): { Vector3 }
	local out: { Vector3 } = {}
	for _, f in arena.fighters do
		if f.status.alive and of(f) then
			table.insert(out, f.character.now.frame.Position)
		end
	end
	return out
end
local function isPlayer(f: any): boolean
	return binding.byId[f.id] ~= nil
end
local function isOpponent(f: any): boolean
	return not isPlayer(f)
end

binding = PlayerBinding.new({
	holds = if place then function(at: Vector3): boolean
		return (place :: ArenaPlace.Place):holds(at)
	end else nil,
	arena = arena, replicator = replicator, kit = "Player", loadout = LOADOUT, groundAt = groundAt,
	spawnFrame = function()
		return Places.choose(placesOf(Places.PLAYER, 30, 12, 0), standing(isOpponent), standing(isPlayer))
	end,
	returns = function(fallen: number): boolean
		return if encounters then encounters:returns(fallen) else fallen >= PlayerBinding.RESPAWN
	end,
})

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
	damaged = function(f: any, cells: { number }, velocity: Vector3, by: number?)
		replicator:damaged(f, cells, velocity, by)
	end,
	shove = function(f: any, velocity: Vector3)
		binding:shove(f, velocity)
	end,
	impact = function(e: any)
		replicator:impact(e)
		if place then
			place:struck(e)
		end
	end,
	vitals = function(f: any)
		replicator:vitals(f)
	end,
}

-- Opponents ----------------------------------------------------------------------------------------------------
local director = Director.new(arena, {
	isTarget = function(f: any): boolean
		return binding:awake(f, os.clock())
	end,
	within = if place then function(at: Vector3): boolean
		return (place :: ArenaPlace.Place):within(at)
	end else nil,
	through = if place then function(f: any): { Instance }
		local out: { Instance } = {}
		if (f.character.kit.weight or 1) >= GIANT then
			for _, b in (place :: ArenaPlace.Place).barricades do
				if b.model then
					table.insert(out, b.model)
				end
			end
		end
		return out
	end else nil,
	rouse = place ~= nil,
})

-- Gates --------------------------------------------------------------------------------------------------------
local gates: Gates.Gates? = nil
if place then
	local at = place
	local frames: { CFrame } = {}
	for i, gate in at.gates do
		frames[i] = gate.frame
	end
	gates = Gates.new({
		frames = frames,
		open = function(i: number)
			at:open(i)
		end,
		close = function(i: number)
			at:close(i)
		end,
		tell = function(called: { number })
			for i = 1, #frames do -- where the clients point to
				local gate = called[i]
				net:SetAttribute(`Gate{i}`, if gate then frames[gate].Position else nil)
			end
		end,
	})
end
-- Players as a gate is chosen for them.
local function eyes(): { CFrame }
	local out: { CFrame } = {}
	for _, f in arena.fighters do
		if f.status.alive and isPlayer(f) then
			table.insert(out, f.character.now.frame)
		end
	end
	return out
end
-- How many still have to come out of each gate.
local function waiting(): { [number]: number }
	local out: { [number]: number } = {}
	for _, o in director.opponents do
		if o.entrance and o.fighter and o.fighter.status.alive then
			local gate = (o.entrance :: any).gate
			out[gate] = (out[gate] or 0) + 1
		end
	end
	return out
end

type Dummy = { fighter: any, make: () -> any, respawnAt: number? }
local dummies: { Dummy } = {}
local walked, waited = 0, 0

local sweeping = false -- what lies about is being taken away
local function sweep()
	local world, most = arena.world, 4 -- a few at a time: neither a jerk nor an empty floor from one frame to the next
	for i = #world.structures, 1, -1 do
		local s = world.structures[i]
		if s.isFragment and most > 0 then
			most -= 1
			world:remove(s)
		end
	end
	while most > 0 and #world.drops > 0 do
		most -= 1;
		(table.remove(world.drops) :: any).model:Destroy()
	end
	sweeping = most == 0
end

if not testing then
	local introduction = false
	encounters = Encounters.new({
		exists = function(kind: string): boolean
			return Archetypes[kind] ~= nil
		end,
		enter = function(kind: string): any
			local large = (Kit.get(Archetypes[kind].kit).radius or 0) > 1.5
			local gate = if gates then gates:next(eyes()) else nil
			local frame = Places.choose(placesOf(Places.OPPONENT, 24, 8, 0.4, gate), standing(isPlayer), standing(isOpponent), large)
			local entrance: any = nil
			if place and gate then
				local through = place.gates[gate]
				entrance = {
					gate = gate,
					to = (through.frame * CFrame.new(through.frame:PointToObjectSpace(frame.Position).X, 0, -STEP_IN)).Position,
					bars = function(): Vector3?
						return if through.up
							then (through.frame * CFrame.new(through.frame:PointToObjectSpace(frame.Position).X, 0, if large then BARS + 3 else BARS)).Position
							else nil
					end,
					passes = function(): boolean
						return through.up and not through.bar.CanCollide
					end,
					inside = function(at: Vector3): boolean
						return through.frame:PointToObjectSpace(at).Z < -INSIDE
					end,
					runs = not introduction, -- the very first one walks in, to be looked at
				}
			end
			return director:add({ kind = kind, frame = frame, entrance = entrance })
		end,
		call = if gates then function(fight: any, kinds: { string }, round: number)
			introduction = round == 0 and fight.act == 1 and fight.wave == 1;
			(gates :: Gates.Gates):call(Gates.many(fight.act, round, #kinds), eyes())
		end else nil,
		begin = if gates then function()
			(gates :: Gates.Gates):begin()
		end else nil,
		stands = function(o: any): boolean
			local f = o.fighter
			return f ~= nil and f.status.alive and f.character.now.frame.Position.Y > CENTER.Y - ABYSS
		end,
		leave = function(o: any)
			director:remove(o)
		end,
		players = function(): (number, number)
			return binding:count()
		end,
		mend = function()
			binding:mend()
			if place then
				place:mend()
			end
		end,
		clean = function()
			sweeping = true
			if gates then
				gates:shut()
			end
		end,
		tell = function(state: Encounters.State)
			local fight = state.fight
			for name, value in {
				Phase = state.phase, Title = fight.title, Wave = fight.wave, Waves = fight.waves, Left = state.left, Kinds = table.concat(state.kinds, ","),
				Boss = fight.boss, Return = Encounters.RETURN, Until = if state.seconds then workspace:GetServerTimeNow() + state.seconds else 0,
			} :: { [string]: any } do
				net:SetAttribute(name, value)
			end
		end,
	})
	task.spawn(function()
		for _, kind in Acts.kinds(Acts.LIST) do
			if Archetypes[kind] then
				task.wait(0.3)
				prepare(Archetypes[kind].kit)
			end
		end
	end)
else
	local function dummy(offset: CFrame, weapon: string?, drive: ((dt: number) -> CFrame)?)
		local function make(): any
			local f = arena:spawn({ kitName = "Player", frame = CENTER * offset, weapon = weapon })
			if drive then
				f.character.drive = drive
			end
			return f
		end
		table.insert(dummies, { fighter = make(), make = make, respawnAt = nil })
	end
	dummy(CFrame.new(-8, 0, -6), nil, nil) -- idle
	dummy(CFrame.new(0, 0, -12), nil, function(dt: number) -- walks a line
		walked += dt * 6
		local span = 16
		local u = walked % (2 * span)
		local outward = u < span
		local x = (if outward then u else 2 * span - u) - span / 2
		return CENTER * CFrame.new(x, 0, -12) * CFrame.Angles(0, if outward then -math.pi / 2 else math.pi / 2, 0)
	end)
	dummy(CFrame.new(8, 0, -6) * CFrame.Angles(0, math.pi, 0), "Longsword", nil) -- swings
end

local function stepDummies(dt: number, now: number)
	waited += dt
	if waited >= 1.5 then
		waited = 0
		arena:request(dummies[3].fighter, { kind = "Attack", move = "Slash", pitch = 0 }, 0)
	end
	for _, d in dummies do
		if not d.fighter.status.alive then
			if not d.respawnAt then
				d.respawnAt = now + RESPAWN
			elseif now >= d.respawnAt then
				arena:remove(d.fighter)
				d.fighter, d.respawnAt = d.make(), nil
			end
		end
	end
end

-- Remotes ------------------------------------------------------------------------------------------------------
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
	local ok, why = arena:request(fighter, RequestGuard.toRequest(intent), binding:latency(player))
	if ok and intent.kind == "Attack" then
		binding:struck(player, os.clock())
	end
	-- Only what a client shows before it is told needs a no.
	if not ok and (intent.kind == "Attack" or intent.kind == "Roll") then
		replicator:refused(player, intent.seq, why or "")
	end
end)
helloRemote.OnServerEvent:Connect(function(player: Player, payload: unknown)
	if Protocol.decodeHello(payload) == Protocol.VERSION then
		replicator:ready(player)
	end
	local id = Protocol.decodeSeen(payload)
	if id then
		binding:seen(player, id, os.clock())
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
	probe.OnInvoke = function(what: any, id: number?, bone: string?): string
		local Probe = (require :: any)(Lab.Net.Probe)
		if what == "calm" then
			calm = not calm
			for _, o in director.opponents do
				if o.legs then
					o.legs:steer(Vector3.zero, nil)
				end
			end
			return `opponents {if calm then "stand still" else "fight"}`
		end
		if what == "charge" then
			return Probe.charge(arena, id)
		end
		return if what == "cut" then Probe.cut(arena, id, bone) else Probe.run(arena, what)
	end
	probe.Parent = ServerStorage

	local args: any = (game:GetService("StudioTestService") :: any):GetTestArgs()
	if type(args) == "table" and args.combat then
		task.spawn((require :: any)(ServerStorage.UnitTest.Multiplayer), arena, binding, args)
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()
	if encounters then
		encounters:step(dt)
	end
	if calm then
		-- the opponents are held by the probe
	elseif testing then
		stepDummies(dt, now)
	else
		director:step(dt)
	end
	if sweeping then
		sweep()
	end
	if gates then
		gates:step(waiting())
	end
	if place then
		place:step(dt, arena.fighters) -- before the bodies move: whoever charges is not held up by what they break
	end
	arena:step(dt)
	binding:step(now)
	replicator:mark(structures, arena.world.structures)
	replicator:step(dt)
end)
