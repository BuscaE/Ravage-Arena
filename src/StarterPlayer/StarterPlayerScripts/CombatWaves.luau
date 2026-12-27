--!strict
-- What the ultimates look like: the wave that flies off the longsword and the images a dash leaves behind. A small fixed
-- number of parts that are moved about, never made during a fight. Everything here is light, not matter: nothing may look
-- like a piece of a body.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClientWorld = require(ReplicatedStorage.VoxelNet.ClientWorld)
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Styles = require(ReplicatedStorage.VoxelNet.Styles)
local Waves = require(ReplicatedStorage.VoxelNet.Waves)
local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)

local PLAIN: Styles.Wave = Styles.PLAIN.wave
local AWAY = CFrame.new(0, -5000, 0)
local WAVES, SEGMENTS = 3, 7 -- waves drawn at a time; parts that make the bow of one
local SWEEP = 1.5 -- studs its ends trail behind its middle
local GHOSTS, LIMBS = 5, 18 -- images of a dash at a time; boxes of one: a man has 16 bones with flesh on them, and a hood takes two
local GHOST_LIFE = 0.32
local GHOST_EVERY = 1.9 -- studs between two images
local HOOD, BRIM, TIP = 0.85, 0.12, math.rad(16) -- of an image that wears one: its height as a share of the head's, studs it stands over, how far it leans back
local FEET = 0.45 -- share of its life after which the feet of such an image have gone

type Blade = { parts: { Part }, trail: Trail, used: boolean, colors: Styles.Wave? }
type Ghost = { parts: { Part }, born: number, ends: { number } } -- ends: at which share of its life each part has gone
type Box = { bone: number, size: Vector3, middle: Vector3 }
type Boxes = { Box }
type Fields = {
	world: ClientWorld.ClientWorld, waves: Waves.Waves, blades: { Blade }, ghosts: { Ghost }, nextGhost: number,
	dashes: { [number]: { start: number, last: Vector3, boxes: Boxes } }, sent: number, -- startTime of your last wave
	colors: { [Waves.Wave]: Styles.Wave }, -- of the waves in the air, by the look of whoever sent them
}

local CombatWaves = {}
CombatWaves.__index = CombatWaves
export type CombatWaves = typeof(setmetatable({} :: Fields, CombatWaves))

local function glowing(parent: Instance, name: string, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material, p.Color, p.Transparency = Enum.Material.Neon, color, 1
	p.CFrame = AWAY
	p.Parent = parent
	return p
end

local function paint(blade: Blade, colors: Styles.Wave)
	if blade.colors == colors then
		return
	end
	blade.colors = colors
	for i, part in blade.parts do
		local side = math.abs(i - (SEGMENTS + 1) / 2) / (SEGMENTS / 2)
		part.Color = colors.middle:Lerp(colors.ends, side ^ 1.5)
	end
	blade.trail.Color = ColorSequence.new(colors.middle, colors.ends)
end

local function bladeOf(parent: Instance): Blade
	local parts = {}
	for i = 1, SEGMENTS do
		parts[i] = glowing(parent, "Wave", PLAIN.middle)
	end
	local ends = {}
	for i, part in { parts[1], parts[SEGMENTS] } do
		local at = Instance.new("Attachment")
		at.Parent = part
		ends[i] = at
	end
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = ends[1], ends[2]
	trail.Lifetime, trail.MinLength = 0.16, 0.1
	trail.LightEmission, trail.LightInfluence = 0.8, 0
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	trail.Enabled = false
	trail.Parent = parts[1]
	local blade: Blade = { parts = parts, trail = trail, used = false, colors = nil }
	paint(blade, PLAIN)
	return blade
end

-- Of a wave: settled when it is first drawn, because whoever sent it may lie there without a weapon before it has gone its way.
local function colorsOf(self: CombatWaves, wave: Waves.Wave): Styles.Wave
	local colors = self.colors[wave]
	if not colors then
		local f = self.world.fighters[wave.by]
		local style = f and Styles.of(f.look, f.state.weapon, f.state.weapon)
		colors = style and style.wave or PLAIN
		self.colors[wave] = colors
	end
	return colors
end

function CombatWaves.new(world: ClientWorld.ClientWorld, parent: Instance): CombatWaves
	local blades: { Blade }, ghosts: { Ghost } = {}, {}
	for i = 1, WAVES do
		blades[i] = bladeOf(parent)
	end
	for i = 1, GHOSTS do
		local parts = {}
		for n = 1, LIMBS do
			parts[n] = glowing(parent, "Image", PLAIN.ends)
		end
		ghosts[i] = { parts = parts, born = -math.huge, ends = {} }
	end
	return setmetatable({ world = world, waves = Waves.new(), blades = blades, ghosts = ghosts, nextGhost = 1, dashes = {}, sent = -1, colors = setmetatable({}, { __mode = "k" }) :: any } :: Fields, CombatWaves)
end

local function ultimateOf(weapon: string?, move: string?): Weapons.Ultimate?
	local w = weapon and Weapons.all[weapon]
	local m = w and w.moves[move or w.ultimate or ""]
	return m and m.ultimate
end

-- The server's word on a blow, when it is due.
function CombatWaves.told(self: CombatWaves, e: Protocol.Impact, now: number)
	local what = ultimateOf(e.weapon)
	self.waves:told(e, if what and what.kind == "Wave" then what else nil, e.by == self.world.yourId, now)
end

-- Your own wave leaves the blade as you see it swing, from where the server will let it begin.
local function send(self: CombatWaves, id: number, f: any, now: number)
	local a = f.state.action
	if a and a.kind == "Attack" and not a.stopAt and f.startTime ~= self.sent and now >= f.startTime + a.startup then
		local what = ultimateOf(a.weapon, a.move)
		if what and what.kind == "Wave" then
			self.sent = f.startTime
			local from = Weapons.muzzle(f.state.frame, f.grid.sy * f.grid.voxelSize, a.pitch)
			self.waves:launch(id, nil, from.Position, from.LookVector, f.startTime + a.startup, what)
		end
	end
end

-- The bodies' limbs as boxes, as they are now: an arm that is gone leaves no image either.
local function boxesOf(grid: any): Boxes
	local low: { [number]: Vector3 }, high: { [number]: Vector3 } = {}, {}
	for _, idx in grid:occupied() do
		local bone, at = buffer.readu8(grid.bone, idx), grid:center(idx)
		low[bone] = if low[bone] then low[bone]:Min(at) else at
		high[bone] = if high[bone] then high[bone]:Max(at) else at
	end
	local boxes: Boxes = {}
	for bone, from in low do
		table.insert(boxes, { bone = bone, size = high[bone] - from + Vector3.one * grid.voxelSize, middle = (from + high[bone]) / 2 })
	end
	table.sort(boxes, function(x: Box, y: Box)
		return x.size.X * x.size.Y * x.size.Z > y.size.X * y.size.Y * y.size.Z
	end)
	return boxes
end

-- style: of an Epic look. Its images go out from the feet upwards, never later than the usual ones, and wear a pointed hood where
-- there is a head: two wedges back to back, of the parts that are left.
local function image(self: CombatWaves, f: any, boxes: Boxes, now: number, style: Styles.Ghost?)
	local ghost = self.ghosts[self.nextGhost]
	self.nextGhost = self.nextGhost % #self.ghosts + 1
	ghost.born = now
	local head: Box? = nil
	for i, box in if style and #boxes <= #ghost.parts - 2 then boxes else {} do
		head = if box.bone == f.rig.index.Head and f.poses[box.bone] then box else head
	end
	local ground, height = f.state.frame.Position.Y, f.grid.sy * f.grid.voxelSize
	for i, part in ghost.parts do
		local side = i - #ghost.parts + 1 -- of the hood: 0 left, 1 right
		local hood = head ~= nil and side >= 0
		local shape = if hood then Enum.PartType.Wedge else Enum.PartType.Block
		if part.Shape ~= shape then
			part.Shape = shape
		end
		if head and hood then
			local size = head.size + Vector3.one * BRIM
			part.Color = (style :: Styles.Ghost).hood
			part.Size = Vector3.new(size.Z, head.size.Y * HOOD, size.X / 2)
			-- its high side is its back: that of each looks at the other
			part.CFrame = f.corner * f.poses[head.bone] * CFrame.new(head.middle) * CFrame.Angles(TIP, 0, 0)
				* CFrame.new((side - 0.5) * size.X / 2, head.size.Y * (1 + HOOD) / 2 - BRIM, 0) * CFrame.Angles(0, math.rad(if side == 0 then 90 else -90), 0)
			ghost.ends[i] = 1
			continue
		end
		local box = boxes[i]
		local pose = box and f.poses[box.bone]
		if pose then
			part.Size = box.size * 0.96
			part.CFrame = f.corner * pose * CFrame.new(box.middle)
			part.Color = if not style then PLAIN.ends elseif box == head then style.hood else style.body
			ghost.ends[i] = if style then FEET + (1 - FEET) * math.clamp((part.CFrame.Y - ground) / height, 0, 1) else 1
		else
			part.CFrame = AWAY
		end
	end
end

local function follow(self: CombatWaves, id: number, f: any, now: number)
	local s = f.state
	local a = s.action
	local what = a and a.kind == "Attack" and ultimateOf(a.weapon, a.move)
	if not a or not what or what.kind ~= "Dash" or not select(3, Locomotion.carried(a, s.actionT)) then
		self.dashes[id] = nil
		return
	end
	local at = s.frame.Position
	local dash = self.dashes[id]
	local style = Styles.of(f.look, s.weapon, a.weapon)
	local ghost = style and style.ghost
	if not dash then
		dash = { start = f.startTime, last = at, boxes = boxesOf(f.grid) }
		self.dashes[id] = dash
		image(self, f, dash.boxes, now, ghost)
	elseif (at - dash.last).Magnitude >= GHOST_EVERY then
		dash.last = at
		image(self, f, dash.boxes, now, ghost)
	end
end

-- Once per frame, after ClientWorld:render.
function CombatWaves.frame(self: CombatWaves, now: number)
	for id, f in self.world.fighters do
		if f.view then
			if id == self.world.yourId then
				send(self, id, f, now)
			end
			follow(self, id, f, now)
		end
	end
	for id in self.dashes do
		if not self.world.fighters[id] then
			self.dashes[id] = nil
		end
	end

	local n = 0
	self.waves:frame(now, function(frame: CFrame, share: number, wave: Waves.Wave)
		local blade = self.blades[n + 1]
		if not blade then
			return
		end
		n += 1
		paint(blade, colorsOf(self, wave))
		local size = wave.shape.size
		local width = size.X / SEGMENTS
		for i, part in blade.parts do
			local side = (i - (SEGMENTS + 1) / 2) / (SEGMENTS / 2) -- -1..1 across
			local lean = math.atan2(2 * SWEEP * side, size.X / 2)
			part.Size = Vector3.new(width / math.cos(lean) + 0.05, size.Y, size.Z * (1 - 0.6 * side * side))
			part.CFrame = frame * CFrame.new(side * size.X / 2, 0, SWEEP * side * side) * CFrame.Angles(0, -lean, 0)
			part.Transparency = 0.1 + 0.9 * math.max(0, share - 0.75) * 4 -- it thins out where its way ends
		end
		-- not on the first frame of a wave: the ribbon would reach to where the last one ended
		blade.trail.Enabled = blade.used
		blade.used = true
	end)
	for i = n + 1, #self.blades do
		local blade = self.blades[i]
		if blade.used then
			blade.used, blade.trail.Enabled = false, false
			blade.trail:Clear()
			for _, part in blade.parts do
				part.CFrame = AWAY
			end
		end
	end
	for _, ghost in self.ghosts do
		local age = now - ghost.born
		if age < GHOST_LIFE then
			for i, part in ghost.parts do
				part.Transparency = 0.45 + 0.55 * math.min(1, age / GHOST_LIFE / (ghost.ends[i] or 1))
			end
		elseif ghost.born > 0 then
			ghost.born = -math.huge
			for _, part in ghost.parts do
				part.CFrame, part.Transparency = AWAY, 1
			end
		end
	end
end

return CombatWaves
