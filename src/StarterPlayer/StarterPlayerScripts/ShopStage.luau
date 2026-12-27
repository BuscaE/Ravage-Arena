--!strict
-- What stands behind the shop page: a niche with a gate, far above the arena, and in it the body as the game draws it, with
-- the same kit, skin, ornaments, weapon and poses (a second ClientWorld with one fighter, which the server knows nothing of).
-- It has its own lamps and walls all round, so that it looks the same whatever hour the arena has.
-- As long as nobody looks, nothing of it is in the world.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Config = require(ReplicatedStorage.VoxelCore.Config)
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local Pose = require(ReplicatedStorage.VoxelCore.Pose)
local WeaponModel = require(ReplicatedStorage.VoxelCore.WeaponModel)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local ShopModel = require(ReplicatedStorage.VoxelNet.ShopModel)
local CombatEffects = require(script.Parent.CombatEffects)
local CombatFeel = require(script.Parent.CombatFeel)
local CombatSound = require(script.Parent.CombatSound)

type Lamp = { place: { number }, color: { number }, bright: number, range: number, shadows: boolean?, epic: { number }? }
type Fields = {
	folder: Folder, parent: Instance, world: ClientWorld.ClientWorld, feel: CombatFeel.CombatFeel,
	shown: ShopModel.Shown?, alone: Model?, middle: number, length: number, -- alone: the weapon by itself, and how much of it there is
	turned: number, idle: number, strikes: number, open: boolean, lights: { Light }, since: number, seen: boolean, -- seconds since it was opened, for the lamps; and whether it ever was before
	tip: Vector3?, -- where the weapon ends while it rests, from the body
	ambient: Color3?, -- what the arena has, while this has its own
	body: { occupancy: buffer, cracks: buffer }?,
}
local ShopStage = {}
ShopStage.__index = ShopStage
export type ShopStage = typeof(setmetatable({} :: Fields, ShopStage))

local AT = CFrame.new(0, 3000, 0) -- where the feet are; the front is towards -Z
ShopStage.AT = AT
ShopStage.FIELD = 40 -- degrees: narrower than in the fight, so that a body is seen as it is and not from close by
local FARTHEST = 26 -- studs from the body: behind that there is a wall. On a window higher than wide the lens gets wider instead
local PLAYER, ID = "Player", 1
local BODY, BODY_MIDDLE = 7.6, 3.1 -- studs: so much is to be seen of a body with its weapon, and the height of its middle
-- A weapon held far to one side is as much of the picture as the body. So the picture is centred on both: SIDE studs belong to the
-- body on the side where the weapon is not, and then neither goes farther than REACH from the middle, whichever way it is turned.
local SIDE, REACH = 2.2, 4.35
local LEANS = 6 -- per second: how fast the picture follows another weapon; a blow does not move it
local MARGIN = 1.12 -- around a weapon by itself
local FIRST, SPIN, WAITS = 0.35, 0.35, 3 -- radians it stands turned at first, so that its weapon is seen whole; radians/s it turns by itself; and how long after a hand has let go
local HAND = 1.7 -- radians/s with the stick
local STRIKES = { "Primary", "Secondary", "Heavy" }

local STONE, DARK, IRON = Color3.fromRGB(74, 70, 68), Color3.fromRGB(44, 42, 44), Color3.fromRGB(58, 58, 62)
-- x, y, z of the middle, then the size.
local WALLS: { { number } } = {
	{ 0, -1.5, -6, 56, 2, 44 }, { -16, 8, 9, 20, 20, 3 }, { 16, 8, 9, 20, 20, 3 }, { 0, 14.5, 9, 12, 7, 3 }, -- floor, and the wall with its gate
	{ 0, 8, 17, 16, 22, 1 }, { -28, 8, -6, 1, 22, 48 }, { 28, 8, -6, 1, 22, 48 }, { 0, 19, -6, 58, 1, 48 }, { 0, 8, -29, 58, 22, 1 }, -- shut all round
	{ -6.6, 5, 7.2, 1.6, 12, 1.2 }, { 6.6, 5, 7.2, 1.6, 12, 1.2 },
}
-- One has to see what one gets: what falls on the body is white, and no more of it than in an arena. In Studio strong
-- lamps behind the body coloured its face as well, as if nobody asked which way a surface looks; so whatever has a colour is
-- weak, and the glow behind the gate ends before it reaches the body (Q_Shop_Test adds all of it up).
local LAMPS: { Lamp } = {
	{ place = { -9, 12, -13 }, color = { 255, 253, 249 }, bright = 2.4, range = 40, shadows = true }, -- from the left above
	{ place = { 11, 6, -11 }, color = { 226, 232, 244 }, bright = 0.5, range = 34 },
	{ place = { 5, 10, 6 }, color = { 255, 150, 84 }, bright = 0.1, range = 26, epic = { 170, 146, 255 } }, -- from behind, along the outline
	{ place = { -5, 9, 6 }, color = { 255, 150, 84 }, bright = 0.1, range = 26, epic = { 170, 146, 255 } },
}
local GLOW: Lamp = { place = { 0, 4, 13.5 }, color = { 255, 122, 42 }, bright = 4, range = 10, epic = { 150, 120, 255 } }
-- What is in the shade, as grey as under the open sky by day. It is there with the first picture, whatever the lamps do. No arena
-- has just this one: that is how one that the server sets meanwhile is told from it.
local AMBIENT = Color3.fromRGB(113, 112, 114)
ShopStage.AMBIENT = AMBIENT
-- At the first opening Roblox shows no lamp for half a second and more, it seems because it works out the light of a place only once the
-- camera is there. So it opens in the shade and somebody lights the fire: that flares up behind the gate, and then the lamps come up.
-- Each: seconds after which it begins, and how long it takes. Whoever has seen it before waits for AGAIN of that.
local FIRE, LAMP, AGAIN = { 0.15, 0.6 }, { 0.4, 0.8 }, 0.5
local FLARE = 0.35 -- by how much more than it stays the fire burns on its way up; none of that reaches the body

local function part(parent: Instance, name: string, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, AT * frame, color, material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = parent
	return p
end

local function build(folder: Instance): { Light }
	for _, w in WALLS do
		part(folder, "Wall", CFrame.new(w[1], w[2], w[3]), Vector3.new(w[4], w[5], w[6]), if w[3] < 9 then DARK else STONE, Enum.Material.Slate)
	end
	for i, radius in { 3.9, 3.2 } do
		local step = part(folder, "Step", CFrame.new(0, -0.55 + i * 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)), Vector3.new(0.3, radius * 2, radius * 2), STONE, Enum.Material.Slate)
		step.Shape = Enum.PartType.Cylinder
	end
	for i = -3, 3 do
		part(folder, "Bar", CFrame.new(i * 1.7, 5, 9.4), Vector3.new(0.35, 13, 0.35), IRON, Enum.Material.Metal)
	end
	for _, y in { 3, 7.5 } do
		part(folder, "Cross", CFrame.new(0, y, 9.4), Vector3.new(12, 0.35, 0.3), IRON, Enum.Material.Metal)
	end
	local lights: { Light } = {}
	for i, lamp in LAMPS do
		local from = Vector3.new(lamp.place[1], lamp.place[2], lamp.place[3])
		local holder = part(folder, `Lamp{i}`, CFrame.lookAt(from, Vector3.new(0, 2.8, 0)), Vector3.one * 0.1, DARK, Enum.Material.Slate)
		holder.Transparency = 1
		local light = Instance.new("SpotLight")
		light.Face, light.Angle, light.Range, light.Brightness, light.Shadows = Enum.NormalId.Front, 60, lamp.range, 0, lamp.shadows == true
		light.Parent = holder
		table.insert(lights, light)
	end
	local glow = Instance.new("PointLight")
	glow.Brightness, glow.Range = 0, GLOW.range
	glow.Parent = part(folder, "Glow", CFrame.new(GLOW.place[1], GLOW.place[2], GLOW.place[3]), Vector3.one * 0.1, DARK, Enum.Material.Slate)
	table.insert(lights, glow)
	return lights
end

-- How far they have come up by now. Returns whether there is nothing more to do.
local function kindle(lights: { Light }, since: number): boolean
	for i, light in lights do
		local lamp = LAMPS[i]
		local when = if lamp then LAMP else FIRE
		local up = math.clamp((since - when[1]) / when[2], 0, 1)
		local smooth = up * up * (3 - 2 * up)
		light.Brightness = if lamp then lamp.bright * smooth else GLOW.bright * (smooth + FLARE * math.sin(math.pi * up))
	end
	return since >= math.max(FIRE[1] + FIRE[2], LAMP[1] + LAMP[2])
end

-- The lamps in their colours, and those that have two in the one for what is Epic.
local function paint(lights: { Light }, epic: boolean)
	for i, light in lights do
		local lamp = LAMPS[i] or GLOW
		local c = if epic and lamp.epic then lamp.epic else lamp.color
		light.Color = Color3.fromRGB(c[1], c[2], c[3])
	end
end

-- parent: where the bodies of the fight are too, so that rays which pass by those pass by this.
function ShopStage.new(parent: Instance, sound: CombatSound.CombatSound): ShopStage
	local folder = Instance.new("Folder")
	folder.Name = "ShopStage"
	local world = ClientWorld.new({ parent = folder, pose = Pose, kit = Kit.get, weapons = Weapons, baseVoxelSize = Config.BaseVoxelSize, durability = Config.VoxelDurability })
	world:receive({ type = "welcome", yourId = ID }) -- as one's own body it runs on this clock and needs no packets
	return setmetatable({
		folder = folder, parent = parent, world = world, feel = CombatFeel.new(world, CombatEffects.new(folder), sound), shown = nil, alone = nil, middle = 0, length = 1,
		turned = FIRST, idle = 0, strikes = 0, open = false, lights = build(folder), since = 0, seen = false, tip = nil, ambient = nil, body = nil,
	} :: Fields, ShopStage)
end

local function dressed(self: ShopStage, skin: string?, now: number)
	local body = self.body
	if not body then -- the same cells in every skin
		local grid = Kit.get(PLAYER).build(1, Config.BaseVoxelSize, Config.VoxelDurability)
		body = { occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid) }
		self.body = body
	end
	self.world:receive({
		type = "spawn", id = ID, rev = 0, kit = PLAYER, skin = skin, resolution = 1, occupancy = (body :: any).occupancy, cracks = (body :: any).cracks,
		supports = {}, missing = {}, alive = true, time = now, startTime = now,
		motion = { pos = AT.Position, yaw = 0, time = 0, phase = 0, walk = 0, vel = Vector3.zero, turn = 0, air = 0 },
	})
	local f = self.world.fighters[ID]
	f.state.supports = f.rig.supports
	table.clear(f.samples) -- nobody has told this body anything: it is where it is put
end

-- How much of the weapon there is along itself, from the hand: the nearest and the farthest.
local function extent(model: Model): (number, number)
	local handle = assert(model.PrimaryPart, "a weapon without a handle")
	local near, far = math.huge, -math.huge
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= handle then
			local at = handle.CFrame:ToObjectSpace(p.CFrame)
			local half = (math.abs(at.XVector.Z) * p.Size.X + math.abs(at.YVector.Z) * p.Size.Y + math.abs(at.ZVector.Z) * p.Size.Z) / 2
			near = math.min(near, -at.Position.Z - half)
			far = math.max(far, -at.Position.Z + half)
		end
	end
	return near, far
end

-- Puts that on the stage. Costs nothing as long as it is the same.
function ShopStage.show(self: ShopStage, what: ShopModel.Shown, now: number)
	local was = self.shown
	if was and was.skin == what.skin and was.weapon == what.weapon and was.look == what.look and was.near == what.near and was.epic == what.epic then
		return
	end
	self.shown = what
	if not was or was.skin ~= what.skin or not self.world.fighters[ID] then
		dressed(self, what.skin, now)
	end
	local f = self.world.fighters[ID]
	local other = not was or was.weapon ~= what.weapon
	f.state.weapon, f.state.hand, f.look = what.weapon, Weapons.get(what.weapon).limbs[1], what.look
	if other then
		f.state.action, f.predicted, self.strikes = nil, nil, 0
	end
	if self.alone then
		self.alone:Destroy()
		self.alone = nil
	end
	if what.near then
		local model = WeaponModel.build(what.weapon, nil, what.look)
		local near, far = extent(model)
		self.middle, self.length = (near + far) / 2, far - near
		model.Parent = self.folder
		self.alone = model
	end
	paint(self.lights, what.epic)
end

-- Somebody turns it by hand; by itself it goes on a while later.
function ShopStage.turn(self: ShopStage, radians: number)
	self.turned += radians
	self.idle = 0
end

-- The next one of the blows that the three keys of the fight give with this weapon.
function ShopStage.strike(self: ShopStage, now: number)
	local f = self.world.fighters[ID]
	local weapon = f and f.state.weapon and Weapons.all[f.state.weapon]
	if not weapon or not weapon.slots or (self.shown and self.shown.near) then
		return
	end
	local a = f.state.action
	if a and f.state.actionT < a.duration * 0.6 then
		return -- let it be seen first
	end
	f.state.action = nil
	local move = (weapon.slots :: { [string]: string })[STRIKES[self.strikes % #STRIKES + 1]]
	if self.world:predict(move, 0, now) then
		self.strikes += 1
		f.predicted, f.ownClock = nil, true -- there is nobody who would confirm it: it runs to its end
	end
end

-- Nothing of it is in the world any more.
function ShopStage.close(self: ShopStage)
	self.open, self.folder.Parent, self.seen = false, nil, true
	if self.ambient then
		Lighting.Ambient, self.ambient = self.ambient, nil
	end
end

-- The light of the shade is one for the whole world. The server may set another while this is open: then that one is given back.
local function shade(self: ShopStage)
	local is = Lighting.Ambient
	if is:ToHex() ~= AMBIENT:ToHex() then
		self.ambient, Lighting.Ambient = is, AMBIENT
	end
end

-- One frame. screen: of the whole picture; at: where the middle of what is shown belongs, from the middle of that; high: how much
-- room it has, and wide: how much of it is at the right of its middle, all in pixels; stick: of a gamepad, -1 to 1.
-- Returns where the camera stands, and its field of view.
function ShopStage.frame(self: ShopStage, dt: number, now: number, screen: Vector2, at: Vector2, high: number, wide: number, stick: number): (CFrame, number)
	if not self.open then
		self.open, self.folder.Parent, self.turned, self.idle, self.tip = true, self.parent, FIRST, 0, nil
		self.since = 0
		kindle(self.lights, 0)
	end
	shade(self)
	if self.since < math.huge then
		self.since += dt / (if self.seen then AGAIN else 1)
		self.since = if kindle(self.lights, self.since) then math.huge else self.since
	end
	if math.abs(stick) > 0.15 then
		self:turn(stick * HAND * dt)
	end
	self.idle += dt
	local f = self.world.fighters[ID]
	local striking = f ~= nil and f.state.action ~= nil
	if self.idle > WAITS and not striking and not GuiService.ReducedMotionEnabled then
		self.turned += SPIN * dt
	end
	local shown = self.shown
	local near = shown ~= nil and shown.near
	if f then
		-- It is turned like a thing on a disc: its feet do not step for it.
		f.state.frame = AT
		self.world:moveOwn(AT, dt, 0)
		f.state.rested = 0 -- ready, as it stands before an opponent
		f.state.frame = AT * CFrame.new(0, if near then -60 else 0, 0) * CFrame.Angles(0, self.turned, 0)
		self.world:render(now)
		self.feel:frame(dt)
		local weapon, held = f.state.weapon and Weapons.all[f.state.weapon], f.weapon and f.weapon.PrimaryPart
		if weapon and held and not f.state.action then
			local _, far = Weapons.reach(weapon, 0)
			local tip = f.state.frame:PointToObjectSpace(held.CFrame * Vector3.new(0, 0, -far))
			self.tip = if self.tip then self.tip:Lerp(tip, 1 - math.exp(-LEANS * dt)) else tip
		end
	end
	local model = self.alone
	if model and model.PrimaryPart then
		model.PrimaryPart.CFrame = AT * CFrame.new(0, BODY_MIDDLE, 0) * CFrame.Angles(0, self.turned, 0) * CFrame.Angles(math.pi / 2, 0, 0) * CFrame.new(0, 0, self.middle)
	end
	-- The picture is moved, not the camera turned: a body beside the middle stands as straight as one in it.
	local each = if near then high / (math.max(self.length, 2.4) * MARGIN) else math.min(high / BODY, wide / REACH) -- pixels for a stud
	local tall = screen.Y / 2 / each -- half the picture, in studs
	local away = math.min(tall / math.tan(math.rad(ShopStage.FIELD / 2)), FARTHEST)
	local tip, lean = self.tip, 0
	if tip and not near then
		local out = Vector3.new(tip.X, 0, tip.Z)
		lean = CFrame.Angles(0, self.turned, 0):VectorToWorldSpace(out).X * math.max(0, 1 - SIDE / math.max(out.Magnitude, 0.1)) / 2
	end
	local eye = Vector3.new(at.X / each + lean, BODY_MIDDLE + at.Y / each, -away)
	return AT * CFrame.lookAlong(eye, Vector3.zAxis), math.deg(2 * math.atan(tall / away))
end

return ShopStage
