--!strict
-- Client wiring: listen to the server, draw the fight, turn input into intentions. Decides nothing.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Core = ReplicatedStorage:WaitForChild("VoxelCore")
local Protocol = require(ReplicatedStorage:WaitForChild("VoxelNet").Protocol)
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local Adorn = require(ReplicatedStorage.VoxelNet.Adorn)
local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
local Config = require(Core.Config)
local Pose = require(Core.Pose)
local Vitals = require(Core.Vitals)
local Locomotion = require(Core.Locomotion)
local Falling = require(Core.Falling)
local CombatState = require(Core.CombatState)
local Weapons = require(Core.Weapons)
local Kit = require(Core.Kit)
local ArenaView = require(script.Parent.ArenaView)
local HazardView = require(script.Parent.HazardView)
local FallEye = require(script.Parent.FallEye)
local CombatInput = require(script.Parent.CombatInput)
local CombatEffects = require(script.Parent.CombatEffects)
local CombatFeel = require(script.Parent.CombatFeel)
local CombatCurtain = require(script.Parent.CombatCurtain)
local CombatHud = require(script.Parent.CombatHud)
local CombatMenu = require(script.Parent.CombatMenu)
local CombatOffer = require(script.Parent.CombatOffer)
local CombatResults = require(script.Parent.CombatResults)
local CombatShop = require(script.Parent.CombatShop)
local CounterModel = require(ReplicatedStorage.VoxelNet.CounterModel)
local Earned = require(ReplicatedStorage.VoxelNet.Earned)
local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
local MenuModel = require(ReplicatedStorage.VoxelNet.MenuModel)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Shoulder = require(ReplicatedStorage.VoxelNet.Shoulder)
local Veil = require(ReplicatedStorage.VoxelNet.Veil)
local Spectate = require(ReplicatedStorage.VoxelNet.Spectate)
local CombatSound = require(script.Parent.CombatSound)
local CombatVeil = require(script.Parent.CombatVeil)
local CombatWaves = require(script.Parent.CombatWaves)
local Mover = require(script.Parent.Mover)
local Pieces = require(script.Parent.Pieces)
local ShopStage = require(script.Parent.ShopStage)

local net = ReplicatedStorage:WaitForChild(Protocol.FOLDER)
local intentRemote = net:WaitForChild("Intent") :: RemoteEvent
local helloRemote = net:WaitForChild("Hello") :: RemoteEvent
local worldRemote = net:WaitForChild("World") :: RemoteEvent
local motionRemote = net:WaitForChild("Motion") :: UnreliableRemoteEvent
local sessionRemote = net:WaitForChild(SessionModel.REMOTE) :: RemoteEvent
local shopRemote = net:WaitForChild(CounterModel.REMOTE) :: RemoteEvent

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
local ornaments = Instance.new("Folder") -- on the pieces that lie about; those of a fighter are with its body
ornaments.Name = "Ornaments"
ornaments.Parent = root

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

local veil = CombatVeil.new()
local remnants: { Instance } = {} -- where what bodies have left lies: the camera goes through it, and the veil clears it
task.spawn(function()
	local folder: Instance = workspace
	for _, name in Protocol.PIECES do
		folder = folder:WaitForChild(name)
	end
	table.insert(remnants, folder)
	Pieces(folder, {
		wait = function(stamp: number, of: number?, by: number?): number
			return world:wait(stamp, of, by, workspace:GetServerTimeNow())
		end,
		arrived = function(stamp: number, of: number?, weapon: boolean)
			world.remains:arrived(of, stamp, if weapon then "Weapon" else "Piece", workspace:GetServerTimeNow())
		end,
		lies = function(piece: Instance)
			veil:lies(piece)
		end,
		dress = function(piece: Instance)
			local skin = piece:GetAttribute(Protocol.PIECE.skin)
			local dress = if type(skin) == "string" then Kit.dress(skin) else nil
			if dress then
				veil:wears(piece, Adorn.follow(piece, dress, ornaments))
			end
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

-- What the arena has to stand on, as on the server (ArenaPlace.floor): its model and its ground lie in the folder of the game, everything
-- else in folders inside of that. nil: there is no arena.
local built: Instance? = nil
local function ground(): { Instance }?
	built = built or workspace:FindFirstChild(Protocol.PIECES[1])
	local list: { Instance }, arena = {}, false
	for _, one in if built then built:GetChildren() else {} do
		if one:IsA("Model") or one:IsA("BasePart") then
			table.insert(list, one)
			arena = arena or one:IsA("Model")
		end
	end
	return if arena then list else nil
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
end, ground)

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

-- The screens over the fight. Nothing on them is the engine's: its player list, bars and backpack would stand between them.
local SCREEN: { [string]: { { any } } } = { -- voice, volume, speed; heard right before the ear
	Pick = { { "snap", 0.16, 2.1 } }, Press = { { "draw", 0.3, 1.25 } },
	Asked = { { "draw", 0.34, 0.8 }, { "snap", 0.12, 1.4 } }, Fall = { { "crush", 0.8, 0.55 }, { "clash", 0.5, 0.4 } }, Rise = { { "snap", 0.6, 0.45 }, { "clash", 0.35, 0.35 } },
}
local function screenSound(name: string)
	local camera = workspace.CurrentCamera
	for _, one in SCREEN[name] do
		sound:play(one[1], if camera then camera.CFrame.Position + camera.CFrame.LookVector * 6 else Vector3.zero, one[2], one[3])
	end
end
local function ask(what: SessionModel.Ask)
	sessionRemote:FireServer(what)
end
local screens = player:WaitForChild("PlayerGui")
local curtain = CombatCurtain.new(screens, screenSound)
-- A page of results with made-up numbers, to look at it: Net.Probe asks for that ("page"), in Studio only.
type Made = { state: SessionModel.State, me: number, now: number, began: number, till: number, earned: Earned.Earned }
local made: Made? = nil
-- How the session stands, as the server last said: read again once in a frame in which something of it has changed.
local state: SessionModel.State = SessionModel.read({})
local results = CombatResults.new(screens, { ask = function(what)
	if not made then
		ask(what)
	end
end, play = screenSound })
local controls: CombatInput.Controls? = nil
local function menuKey(): string?
	return if controls then controls.key("Menu") else nil
end
local menu: CombatMenu.CombatMenu
local shop: CombatShop.CombatShop
menu = CombatMenu.new(screens, { ask = ask, play = screenSound, key = menuKey, shop = function()
	menu:set(false)
	menu.gift = 0
	shop:set(true)
end })
local offer = CombatOffer.new(screens, { ask = ask, play = screenSound, key = menuKey })
-- The shop has the camera as long as it is open, and stands on a stage of its own; that is built when it is first wanted.
local stage: ShopStage.ShopStage? = nil
shop = CombatShop.new(screens, {
	play = screenSound, key = menuKey,
	ask = function(what: CounterModel.Ask)
		shopRemote:FireServer(what)
	end,
	closed = function()
		menu:set(made == nil and state.stage ~= "Results") -- there is a page behind it already
	end,
	turn = function(radians: number)
		if stage then
			stage:turn(radians)
		end
	end,
	strike = function()
		if stage then
			stage:strike(workspace:GetServerTimeNow())
		end
	end,
	pay = function(pack)
		if pack.product then
			MarketplaceService:PromptProductPurchase(player, pack.product)
		end
	end,
	-- what this player would pay, by region; asked where the player is, so it is theirs
	price = function(pack): number?
		local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, pack.product :: number, Enum.InfoType.Product)
		local robux = if ok and type(info) == "table" then (info :: any).PriceInRobux else nil
		return if type(robux) == "number" then robux else nil
	end,
})
local earned = Earned.new()
shopRemote.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local message = payload :: CounterModel.Message
	shop:receive(message)
	local reward = message.reward
	if reward then
		local line = earned:take(reward)
		if line and hud then
			hud:paid(line, workspace:GetServerTimeNow())
		end
		menu.gift = if reward.kind == "Gift" then reward.coins else menu.gift
	end
end)
shopRemote:FireServer({ kind = "account" })
for _, kind in { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu } do
	StarterGui:SetCoreGuiEnabled(kind, false)
end
GuiService.AutoSelectGuiEnabled = false -- what a gamepad begins with is chosen by the menu

sessionRemote.OnClientEvent:Connect(function(payload: unknown)
	local why = if type(payload) == "table" then (payload :: any).why else nil
	if type(why) == "string" and not (why == "begun" and state.stage == "Match") then -- the wave was quicker than the key
		menu:refused(why)
		results:refused(why)
	end
	local gone = if type(payload) == "table" then (payload :: any).fell else nil
	if hud and type(gone) == "table" then
		hud:fell(gone, workspace:GetServerTimeNow())
	end
end)

local gates: { Vector3 } = {}
-- Before a fight against others nobody leaves their place, and that goes for what this client shows before it is told.
local canReady = false -- whether the server would hear now that one is ready for the next wave
local rooted = false
local changed = true
local CALL = 22 -- studs from the ear at which a gate is heard, on its side: at the gate itself it would be lost
net.AttributeChanged:Connect(function()
	changed = true
end)
-- A match is over, and the page about it comes. Nothing is torn away from somebody who is looking at something in the shop.
local function finished(own: boolean)
	menu:set(false)
	shop:over(own)
end

local phase: string? = nil -- the last stage in which this player was known
local function readSession()
	if not changed then
		return
	end
	changed = false
	local before, attributes = #gates, net:GetAttributes()
	state, gates = SessionModel.read(attributes), HudModel.gates(attributes)
	rooted = SessionModel.still(state, player.UserId)
	local camera = workspace.CurrentCamera
	if before == 0 and #gates > 0 and camera then -- somebody is behind the bars
		for _, gate in gates do
			local from = camera.CFrame.Position
			sound:play("snap", from + (gate - from).Unit * CALL, 1, 0.45)
			sound:play("clash", from + (gate - from).Unit * CALL, 0.7, 0.4)
		end
	end
	if SessionModel.person(state, player.UserId) then
		local open = MenuModel.turn(phase, state, player.UserId)
		if phase ~= state.stage and (state.stage == "Loading" or (state.stage == "Match" and phase ~= "Loading")) then
			earned:begin()
		end
		local other = phase ~= state.stage
		phase = state.stage
		shop.goes = shop.goes and not other -- the page it was to make room for is gone
		if other and state.stage == "Results" then
			local own = SessionModel.person(state, player.UserId)
			finished(own ~= nil and own.role == "In")
		elseif open ~= nil and not (open and shop.open) then
			menu:set(open) -- the shop goes only for those who are in the match, and that is looked at in every frame
		end
	end
end

-- Tells the server once that a new own body is in sight: opponents and the countdown wait for that. Behind the curtain it is not.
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
local faced: Model? = nil -- the last own capsule the camera was put behind

-- Who has fallen, or takes no part, watches the others. The camera follows a part that goes where the watched one goes.
local eye = Instance.new("Part")
eye.Name, eye.Size, eye.Transparency = "Eye", Vector3.one, 1
eye.Anchored, eye.CanCollide, eye.CanQuery, eye.CanTouch = true, false, false, false
eye.Parent = particles
local fallEye = FallEye.new()
local watched: number?, eyeOn: number? = nil, nil -- now; and the last one, who may only have been out of sight
local watchable = 0
local plunging: number? = nil -- the watched one, as long as they fall, and deep
local fell: number? = nil
local function watch(turn: number, now: number): BasePart?
	local own = world.fighters[world.yourId]
	fell = if own and own.alive then nil else fell or now
	watched, watchable = nil, 0
	if state.stage == "Match" or own then
		if not own or (fell and now - fell > Spectate.AFTER) then
			watched, watchable = Spectate.choose(world.fighters, world.yourId, eyeOn, turn)
		end
	end
	eyeOn = watched or eyeOn
	local shown = if watched then world.fighters[watched].state else nil
	local falls = shown ~= nil and shown.action ~= nil and shown.action.move == "Falling"
	plunging = if falls and plunging == watched then watched else nil
	if not shown then
		return nil
	end
	local at = shown.frame.Position + Vector3.new(0, 4.5, 0)
	if falls and mover:hollow(at, Falling.feet(shown).Y) then
		plunging = watched
	end
	if plunging then -- over an edge nobody goes after them
		at = Vector3.new(at.X, math.max(at.Y, eye.CFrame.Position.Y), at.Z)
	end
	eye.CFrame = CFrame.new(at)
	return eye
end

-- The share of a way that the camera can go before it stands in something.
local function free(from: Vector3, way: Vector3, through: { Instance }, more: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local left: { Instance } = table.clone(through)
	table.move(more, 1, #more, #left + 1, left)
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
	return free(from, way, {}, {}) -- the camera script knows of no veil
end
-- The same for what the player cannot see through: walls.
local function room(from: Vector3, way: Vector3): number
	return free(from, way, veil.models, remnants)
end

-- Where the nearest one stands who still fights.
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

-- The bones of the limb that a fighter strikes with now.
local limbBones: { [any]: { [number]: boolean } } = setmetatable({}, { __mode = "k" }) :: any
local function striking(f: any): { [number]: boolean }?
	local action = f.state.action
	local limb = if action and action.kind == "Attack" and f.kit.limbs then f.kit.limbs[action.limb] else nil
	if limb and not limbBones[limb] then
		limbBones[limb] = { [limb.upper] = true, [limb.lower] = true, [limb.tail or limb.lower] = true }
	end
	return if limb then limbBones[limb] else nil
end

-- The camera sets the facing; the capsule follows it, and the body follows the capsule at once.
RunService:BindToRenderStep("CombatView", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local now = workspace:GetServerTimeNow()
	local humanoid = ownHumanoid()
	local camera = workspace.CurrentCamera
	readSession()
	local subject = watch(0, now) or humanoid
	if camera and subject and camera.CameraSubject ~= subject then
		camera.CameraSubject = subject
	end
	if humanoid and camera then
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
		local with, capsule = world.fighters[watched or world.yourId], player.Character
		local stands = if capsule and capsule.PrimaryPart then capsule.PrimaryPart.CFrame else nil
		if watched and with then
			stands = with.state.frame + Vector3.yAxis * 3
		end
		fallEye:frame(camera, lens, room, watched or capsule, stands, if with then (with.state.frame * CFrame.new(0, with.state.air + 2.5, 0)).Position else nil,
			if watched then plunging ~= nil else mover:plunges(), fell ~= nil and not watched, dt)
	end
	feel:frame(dt)
	waves:frame(now)
	scenery:frame(now)
	dangers:frame(now)
	local own = world.fighters[world.yourId]
	local me = player.UserId
	local role = SessionModel.person(state, me)
	-- the curtain rises on a body that stands; who has none sees the others
	curtain:frame(state, not role or role.role ~= "In" or (own ~= nil and own.alive and own.view ~= nil), dt)
	tellSeen(if humanoid and not curtain.changing then camera else nil)
	local page = made
	if page and now > page.till then
		made, page = nil, nil
	end
	local paid, parts, why = (if page then page.earned else earned):lines()
	local of, who, when = state, me, now
	if page then
		of, who, when = page.state, page.me, page.now + now - page.began
	end
	local result: MenuModel.Result? = nil
	if not shop.open then
		result = MenuModel.results(of, who, when)
	end
	-- it waits as long as there is a page to read, and nobody can be asked while others have the arena
	offer:frame(if curtain:shut() or result then nil else of, who, when, dt, shop.open)
	results:frame(result, paid, parts, why, dt)
	menu:frame(of, who, when, dt)
	if shop.open and not MenuModel.idle(state, me) then
		shop:set(false) -- they stand in the arena again
	end
	local display = shop:frame(MenuModel.resting(state, me), dt)
	local busy = curtain.at > 0.5 or results.open or shop.open or (menu.open and menu.view ~= nil)
	mover.still, mover.away = busy or rooted, shop.open
	if GuiService.TouchControlsEnabled == shop.open then
		GuiService.TouchControlsEnabled = not shop.open -- Roblox's stick for walking lies where the cards are
	end
	if hud and controls then
		local ready = HudModel.ready(state, me, now)
		canReady = ready ~= nil and ready.offer and not busy
		controls.use(own ~= nil and own.alive and not busy, watched ~= nil and not busy, canReady, shop.open)
		hud:frame({
			own = own, fighters = world.fighters, vitals = vitals, cost = Vitals.ROLL,
			loadout = loadout, weapons = Weapons.all, now = now, state = state, me = me,
			watched = watched, several = watchable > 1, fell = if fell then now - fell else nil,
			strip = if menu.open or shop.open then nil else MenuModel.strip(state, me),
			covered = curtain:shut() or results.open or shop.open or (menu.open and menu.view ~= nil and menu.view.page ~= "Side"),
			gates = gates, eye = lens, fov = if camera then camera.FieldOfView else 70,
		}, dt)
	end
	-- The camera script goes on from where the camera is, so it must find it without the tilt.
	if camera then
		level = camera.CFrame
		local seen = world.fighters[watched or world.yourId]
		-- a camera that something else holds has no focus of its own
		local held = camera.CameraType ~= Enum.CameraType.Custom
		if held then
			lens = level
		else
			-- the only place that sets the field of view; what else wants to change it adds to this
			lens, camera.FieldOfView = Shoulder.lens(shoulder, level, camera.Focus.Position, room, open, dt)
		end
		local foe = if seen then nearestTo(seen) else nil
		veil:frame(lens.Position, if seen then Veil.stands(seen.state) + Veil.MIDDLE else nil, if foe then foe + Veil.MIDDLE else nil, dt)
		for _, left in world.remains.left do
			for _, model in left.models do
				veil:lies(model)
			end
		end
		veil:others(lens.Position, seen, world.fighters, striking, dt)
		if seen and seen.view and not watched then
			local head = camera.Focus.Position - Vector3.yAxis * Shoulder.OFFSET.Y
			veil:own(seen.view.model, if held then 0 else Shoulder.NEAR + 0.5 - (lens.Position - head).Magnitude)
		end
		camera.CFrame = lens * feel:view(lens, room)
		if display then
			local built = stage or ShopStage.new(root, sound)
			if not built.open then
				camera.CameraType = Enum.CameraType.Scriptable
			end
			stage = built
			built:show(display, now)
			local at, high, wide = shop:window()
			camera.CFrame, camera.FieldOfView = built:frame(dt, now, camera.ViewportSize, at, high, wide, if controls then controls.stick() else 0)
			camera.Focus = ShopStage.AT
		elseif stage and stage.open then
			stage:close()
			camera.CameraType = Enum.CameraType.Custom -- and it goes on from `level`, where it was
		end
		if not display then
			local soon = (menu.open or results.open) and MenuModel.idle(state, me) -- both pages have a way into the shop
			stage = stage or (if soon then ShopStage.new(root, sound) else nil)
			if stage then
				stage:wait(soon)
			end
		end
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

local function sayReady()
	if canReady then
		screenSound("Press")
		ask({ kind = "ready", yes = true })
	end
end

local actions = {
	attack = attack,
	-- An attack button names a move of whatever is in hand (CombatState.meant).
	strike = function(slot: string)
		local own = world.fighters[world.yourId]
		if (own and not own.alive) or (slot == "Primary" and ((hud and hud:over()) or offer:over())) then
			return
		end
		local weapon = own and own.state.weapon and Weapons.all[own.state.weapon]
		if not weapon then
			return
		end
		local move = CombatState.meant(weapon, slot, own.state.action)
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
		local own = world.fighters[world.yourId]
		if canReady and UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse and not (own and own.state.action) then
			sayReady() -- between two waves there is nothing to call off
		else
			send("Feint", 0)
		end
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
	menu = function()
		if offer:take() then
			return
		elseif shop.open then
			shop:back()
		elseif phase and curtain.at == 0 and not results.open then
			menu:set(not menu.open)
		end
	end,
	back = function()
		shop:back()
	end,
	watch = function(turn: number)
		if watched then
			watch(turn, workspace:GetServerTimeNow())
			screenSound("Pick")
		end
	end,
	ready = sayReady,
}
local keys = CombatInput(actions)
controls = keys
hud = CombatHud.new(screens, { key = keys.key, glow = keys.glow, menu = actions.menu, watch = actions.watch, ready = actions.ready })

-- Studio only: the server's probe asks what this client has received and is showing, and in automated tests drives a
-- bot through the same handlers the keys use.
if RunService:IsStudio() then
	local function attach(child: Instance)
		if child.Name == "Probe" and child:IsA("RemoteEvent") then
			(require :: any)(ReplicatedStorage.VoxelNet.ProbeClient)(child, {
				world = world, worldRemote = worldRemote, motionRemote = motionRemote, intentRemote = intentRemote,
				helloRemote = helloRemote, actions = actions, sequence = nextSequence,
				pretend = function(page: any)
					local now, own, list = workspace:GetServerTimeNow(), Earned.new(), hud
					local fades = now + page.seconds - HudModel.STANDS -- what it tells stands as long as it was asked for
					for _, reward in page.rewards do
						local line = own:take(reward)
						if line and list and not page.session then
							list:paid(line, fades)
						end
					end
					for _, fell in page.fell or {} do
						if list then
							list:fell(fell, fades)
						end
					end
					if page.session then
						made = { state = SessionModel.read(page.session), me = page.me, now = page.now, began = now, till = now + page.seconds, earned = own }
						finished(true)
					end
				end,
				feel = feel, waves = waves, roots = { bodies, particles },
			})
		end
	end
	net.ChildAdded:Connect(attach)
	for _, child in net:GetChildren() do
		attach(child)
	end
end
