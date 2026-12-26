--!strict
-- Client wiring: listen to the server, draw the fight, turn input into intentions. Decides nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = ReplicatedStorage:WaitForChild("VoxelCore")
local Protocol = require(ReplicatedStorage:WaitForChild("VoxelNet").Protocol)
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
local Config = require(Core.Config)
local Pose = require(Core.Pose)
local Vitals = require(Core.Vitals)
local Locomotion = require(Core.Locomotion)
local Weapons = require(Core.Weapons)
local Kit = require(Core.Kit)
local ArenaView = require(script.Parent.ArenaView)
local HazardView = require(script.Parent.HazardView)
local FallEye = require(script.Parent.FallEye)
local CombatInput = require(script.Parent.CombatInput)
local CombatEffects = require(script.Parent.CombatEffects)
local CombatFeel = require(script.Parent.CombatFeel)
local CombatHud = require(script.Parent.CombatHud)
local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Shoulder = require(ReplicatedStorage.VoxelNet.Shoulder)
local Spectate = require(ReplicatedStorage.VoxelNet.Spectate)
local CombatSound = require(script.Parent.CombatSound)
local CombatVeil = require(script.Parent.CombatVeil)
local CombatWaves = require(script.Parent.CombatWaves)
local Mover = require(script.Parent.Mover)
local Pieces = require(script.Parent.Pieces)

local net = ReplicatedStorage:WaitForChild(Protocol.FOLDER)
local intentRemote = net:WaitForChild("Intent") :: RemoteEvent
local helloRemote = net:WaitForChild("Hello") :: RemoteEvent
local worldRemote = net:WaitForChild("World") :: RemoteEvent
local motionRemote = net:WaitForChild("Motion") :: UnreliableRemoteEvent

local player = Players.LocalPlayer
-- Nearer than this the own body fills the picture, and from farther away one would see more than others do.
player.CameraMinZoomDistance, player.CameraMaxZoomDistance = 8, 20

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

local shown = CombatEffects.new(particles)

local vitals = OwnVitals.new(Vitals)
local loadout: { [number]: string } = {} -- place -> weapon, as the server last said
local hud: CombatHud.CombatHud? = nil
local mover: Mover.Mover
local feel: CombatFeel.CombatFeel
local waves: CombatWaves.CombatWaves
local world = ClientWorld.new({
	parent = bodies,
	shove = function(velocity: Vector3)
		mover:shove(velocity)
	end,
	impact = function(e: Protocol.Impact)
		feel:blow(e)
		waves:told(e, workspace:GetServerTimeNow())
	end,
	pose = Pose,
	kit = Kit.get,
	weapons = Weapons,
	baseVoxelSize = Config.BaseVoxelSize,
	durability = Config.VoxelDurability,
	effects = function(wound: ClientWorld.Wound)
		shown:wound(wound.positions, wound.velocity, wound.flesh or wound.colors[1], wound.power)
	end,
})

task.spawn(function()
	local folder: Instance = workspace
	for _, name in Protocol.PIECES do
		folder = folder:WaitForChild(name)
	end
	Pieces(folder, {
		wait = function(stamp: number, of: number?, by: number?): number
			return world:wait(stamp, of, by, workspace:GetServerTimeNow())
		end,
		arrived = function(stamp: number, of: number?, weapon: boolean)
			world.remains:arrived(of, stamp, if weapon then "Weapon" else "Piece", workspace:GetServerTimeNow())
		end,
	})
end)

local sound = CombatSound.new(particles)
feel = CombatFeel.new(world, shown, sound)
waves = CombatWaves.new(world, particles)
local scenery = ArenaView.new(shown, sound)
local dangers = HazardView.new(shown, sound)

local function ownHumanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

mover = Mover.new(function(): Mover.Self?
	local own = world.fighters[world.yourId]
	if not own then
		return nil
	end
	local s = own.state
	-- not s.actionT: that hangs for a moment in what the weapon struck, the feet do not
	local since = math.max(0, workspace:GetServerTimeNow() - own.startTime)
	return { kit = own.kit.name, missing = s.missing, action = s.action, actionT = since }
end, { root }, function(): ({ Vector3 }, { number })
	local at: { Vector3 }, gaps: { number } = {}, {}
	for id, f in world.fighters do
		local action = f.state.action
		if id ~= world.yourId and f.alive and not (action and action.kind == "Death") then
			table.insert(at, f.samples[#f.samples].pos) -- where it was last heard of, not where it is drawn: that is later still
			table.insert(gaps, Locomotion.RADIUS + (f.kit.radius or Locomotion.RADIUS))
		end
	end
	return at, gaps
end, function(root: BasePart)
	-- The camera turns the body, so it has to look where a new one looks before the mover asks it. (Afterwards, one long frame had
	-- turned the body all the way round to where the last one had looked.)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CFrame = Shoulder.behind(root.CFrame)
	end
end)

worldRemote.OnClientEvent:Connect(function(payload: unknown)
	local message = Protocol.decode(payload)
	if not message then
		warn("unreadable message from the server")
		return
	end
	if message.type == "vitals" then
		vitals:receive(message, Protocol.unstamp(message.stamp, workspace:GetServerTimeNow()))
		return
	elseif message.type == "refused" then
		vitals:refused(message.seq)
		if hud and (message.reason == "stamina" or message.reason == "meter") then
			hud:refuse(message.reason)
		end
	elseif message.type == "loadout" then
		loadout = message.places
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

-- How the game stands, as the server last said.
local course, gates = HudModel.course(net:GetAttributes()), HudModel.gates(net:GetAttributes())
-- Before a fight against others nobody leaves their place, and that goes for what this client shows before it is told.
local rooted = SessionModel.still(SessionModel.read(net:GetAttributes()), player.UserId)
local CALL = 22 -- studs from the ear at which a gate is heard, on its side: at the gate itself it would be lost
net.AttributeChanged:Connect(function()
	local before = #gates
	local attributes = net:GetAttributes()
	course, gates = HudModel.course(attributes), HudModel.gates(attributes)
	rooted = SessionModel.still(SessionModel.read(attributes), player.UserId)
	local camera = workspace.CurrentCamera
	if before == 0 and #gates > 0 and camera then -- somebody is behind the bars
		for _, gate in gates do
			local from = camera.CFrame.Position
			sound:play("snap", from + (gate - from).Unit * CALL, 1, 0.45)
			sound:play("clash", from + (gate - from).Unit * CALL, 0.7, 0.4)
		end
	end
end)

-- Tells the server once that a new own body is in sight: opponents wait for that.
local seen = 0
local function tellSeen(camera: Camera?)
	local own = world.fighters[world.yourId]
	if own and own.id ~= seen and own.view and own.alive and camera and game:IsLoaded() then
		seen = own.id
		helloRemote:FireServer(Protocol.encodeSeen(own.id))
	end
end

-- level: where the camera script has it; lens: where the player's eye is, without the jolts; tilted: with them.
local level, lens, tilted = CFrame.identity, CFrame.identity, CFrame.identity
local shoulder = Shoulder.new()
local veil = CombatVeil.new()
local faced: Model? = nil -- the last own capsule the camera was put behind

-- Who has fallen watches the others. The camera follows a part that goes where the watched one goes.
local eye = Instance.new("Part")
eye.Name, eye.Size, eye.Transparency = "Eye", Vector3.one, 1
eye.Anchored, eye.CanCollide, eye.CanQuery, eye.CanTouch = true, false, false, false
eye.Parent = particles
local fallEye = FallEye.new()
local watched: number? = nil
local fell: number? = nil
local function watch(turn: number, now: number): BasePart?
	local own = world.fighters[world.yourId]
	fell = if own and not own.alive then fell or now else nil
	watched = if fell and now - fell > Spectate.AFTER then Spectate.choose(world.fighters, world.yourId, watched, turn) else nil
	if not watched then
		return nil
	end
	eye.CFrame = CFrame.new(world.fighters[watched].state.frame.Position + Vector3.new(0, 4.5, 0))
	return eye
end

-- The share of a way that the camera can go before it stands in something.
local function free(from: Vector3, way: Vector3, through: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local left: { Instance } = table.clone(through)
	table.insert(left, root)
	if player.Character then
		table.insert(left, player.Character)
	end
	params.FilterDescendantsInstances = left
	params.RespectCanCollide = true
	local hit = workspace:Raycast(from, way, params)
	return if hit then Shoulder.share(way, hit.Distance, hit.Normal) else 1
end
local function open(from: Vector3, way: Vector3): number
	return free(from, way, {})
end
-- The same for what the player cannot see through: walls.
local function room(from: Vector3, way: Vector3): number
	return free(from, way, veil.models)
end

-- The middle of the nearest one who still fights.
local function nearestTo(own: any): Vector3?
	local best, least = nil, math.huge
	for _, f in world.fighters do
		if f ~= own and f.alive then
			local away = (f.state.frame.Position - own.state.frame.Position).Magnitude
			if away < least then
				best, least = f.state.frame.Position, away
			end
		end
	end
	return best
end

-- The camera sets the facing; the capsule follows it, and the body follows the capsule at once.
RunService:BindToRenderStep("CombatView", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local now = workspace:GetServerTimeNow()
	local humanoid = ownHumanoid()
	local camera = workspace.CurrentCamera
	if humanoid and camera then
		local subject = watch(0, now) or humanoid
		if camera.CameraSubject ~= subject then
			camera.CameraSubject = subject
		end
		local capsule = player.Character
		if capsule ~= faced and capsule and capsule.PrimaryPart then
			-- The camera turns the body, so it has to begin where the body looks: to the gate.
			faced = capsule
			camera.CFrame = Shoulder.behind(capsule.PrimaryPart.CFrame)
		end
		if capsule and capsule.PrimaryPart then
			humanoid.CameraOffset = Shoulder.step(shoulder, capsule.PrimaryPart.CFrame, camera.CFrame.LookVector, room, dt)
		end
		humanoid.AutoRotate = false
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	end
	mover.still = rooted
	local frame, air = mover:read()
	if frame then
		world:moveOwn(frame, dt, air)
	end
	world:render(now)
	local loose = world:loose()
	if loose then
		mover:loose(loose.frame, loose.air)
	else
		mover:hang(world:hung())
	end
	if camera then
		local own = world.fighters[world.yourId]
		fallEye:frame(camera, player.Character, if own then (own.state.frame * CFrame.new(0, own.state.air + 2.5, 0)).Position else nil,
			mover:plunges(), fell ~= nil and not watched, dt)
	end
	tellSeen(if humanoid then camera else nil)
	feel:frame(dt)
	waves:frame(now)
	scenery:frame(now)
	dangers:frame(now)
	if hud then
		hud:frame({
			own = world.fighters[world.yourId], fighters = world.fighters, vitals = vitals, cost = Vitals.ROLL,
			loadout = loadout, weapons = Weapons.all, now = now, course = course,
			gates = gates, eye = lens, fov = if camera then camera.FieldOfView else 70,
		}, dt)
	end
	-- The camera script goes on from where the camera is, so it must find it without the tilt.
	if camera then
		level = camera.CFrame
		local own = world.fighters[watched or world.yourId]
		-- a camera that something else holds has no focus of its own
		local held = camera.CameraType ~= Enum.CameraType.Custom
		if held then
			lens = level
		else
			-- the only place that sets the field of view; what else wants to change it adds to this
			lens, camera.FieldOfView = Shoulder.lens(shoulder, level, camera.Focus.Position, room, open, dt)
		end
		veil:frame(lens.Position, if own then own.state.frame.Position else nil, if own then nearestTo(own) else nil, dt)
		if own and own.view and not watched and not held then
			local head = camera.Focus.Position - Vector3.yAxis * Shoulder.OFFSET.Y
			veil:own(own.view.model, Shoulder.NEAR + 0.5 - (lens.Position - head).Magnitude)
		end
		camera.CFrame = lens * feel:view(lens, room)
		tilted = camera.CFrame
	end
end)
RunService:BindToRenderStep("CombatViewLevel", Enum.RenderPriority.Camera.Value - 1, function()
	local camera = workspace.CurrentCamera
	if camera and camera.CFrame == tilted then
		camera.CFrame = level
	end
end)

-- Aim: the camera's elevation, without the jolts of the fight.
local function aim(): number
	return Shoulder.aim(level.LookVector)
end

local sequence = 0
local function nextSequence(): number
	sequence = (sequence + 1) % 65536
	return sequence
end
local function send(kind: Protocol.IntentKind, move: number): number
	local seq = nextSequence()
	intentRemote:FireServer(Protocol.encodeIntent({ seq = seq, kind = kind, move = move, pitch = aim() }))
	return seq
end

local function attack(move: string)
	local index = table.find(Protocol.MOVES, move)
	if not index or rooted then
		return
	end
	local seq = send("Attack", index)
	-- Kicks are not predicted: only the held weapon's moves are.
	world:predict(move, math.rad(aim()), workspace:GetServerTimeNow(), seq)
end

local function roll()
	local now = workspace:GetServerTimeNow()
	if rooted or not world:canRoll() then
		return
	elseif not vitals:affords(Vitals.ROLL, now) then
		if hud then
			hud:refuse("stamina")
		end
		return
	end
	local seq, yaw = nextSequence(), mover:rollYaw()
	intentRemote:FireServer(Protocol.encodeIntent({ seq = seq, kind = "Roll", move = 0, pitch = 0, yaw = yaw, facing = mover:facing() }))
	if world:roll(yaw, now, seq) then
		vitals:spend(seq, Vitals.ROLL, now)
	end
end

-- A guard is held, not pressed: while the key is down it comes up again after a roll, a swing or a stagger.
local RAISE_AGAIN = 0.25 -- seconds between requests, so that a slow answer does not cost the budget of intents
local guarding, raisedAt = false, 0
local function raise()
	raisedAt = os.clock()
	world:raise(math.rad(aim()), workspace:GetServerTimeNow(), send("GuardUp", 0))
end
local function keepGuard()
	local own = world.fighters[world.yourId]
	if guarding and own and own.alive and own.state.hand and not own.state.action and os.clock() - raisedAt > RAISE_AGAIN then
		raise()
	end
end
RunService.Heartbeat:Connect(keepGuard)

local actions = {
	attack = attack,
	-- An attack button names a move of whatever is in hand; during a swing, one that can follow it.
	strike = function(slot: string)
		local own = world.fighters[world.yourId]
		if own and not own.alive then
			watch(if slot == "Secondary" then -1 else 1, workspace:GetServerTimeNow())
			return
		end
		local weapon = own and own.state.weapon and Weapons.all[own.state.weapon]
		if not weapon then
			return
		end
		local slots: { [string]: string } = weapon.slots or { Primary = "Slash", Secondary = "Backslash", Heavy = "Chop" } :: any
		local move = slots[slot]
		local running = own.state.action
		local current = if running and running.kind == "Attack" then weapon.moves[running.move] else nil
		if current and #current.next > 0 and not table.find(current.next, move) then
			move = current.next[1]
		end
		-- a move of an arm that is gone: whatever the rest can still do
		local wanted = weapon.moves[move]
		if wanted then
			local limbs: { [string]: boolean } = {}
			for name in own.kit.limbs do
				limbs[name] = not own.state.missing[name]
			end
			if not Weapons.usable(wanted, limbs) then
				for _, opener in weapon.openers do
					if Weapons.usable(weapon.moves[opener], limbs) then
						move = opener
						break
					end
				end
			end
		end
		attack(move)
	end,
	draw = function(wanted: number?)
		local own = world.fighters[world.yourId]
		local place = wanted or HudModel.after(loadout, own and own.state.weapon)
		if place then
			send("Equip", place)
		end
	end,
	feint = function()
		send("Feint", 0)
	end,
	guard = function(raised: boolean)
		guarding = raised
		if raised then
			raise()
		else
			send("GuardDown", 0)
			world:lower(workspace:GetServerTimeNow())
		end
	end,
	pickup = function()
		if not rooted then
			send("Pickup", 0)
		end
	end,
	roll = roll,
	ultimate = function()
		local own = world.fighters[world.yourId]
		local weapon = own and own.state.weapon and Weapons.all[own.state.weapon]
		if own and weapon and weapon.ultimate then
			if vitals:meter(own.state.weapon) >= 1 then
				attack(weapon.ultimate)
			elseif hud then
				hud:refuse("meter")
			end
		end
	end,
}
hud = CombatHud.new(player:WaitForChild("PlayerGui"), CombatInput(actions))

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
