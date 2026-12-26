--!strict
-- Draws what HudModel says: stamina and weapons at the lower edge, the own body as a silhouette, a great opponent with its
-- parts at the top, and how the game stands in the middle and above. Bone white for what is there, ember for what is spent, ready or hurt, iron for what is gone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)

local BONE, EMBER, IRON, NIGHT = Color3.fromRGB(233, 225, 208), Color3.fromRGB(255, 122, 42), Color3.fromRGB(92, 94, 100), Color3.fromRGB(16, 15, 17)
local BLOOD, STEEL = Color3.fromRGB(176, 44, 30), Color3.fromRGB(168, 176, 190)
local FACE = Enum.Font.Oswald
local BAR = Vector2.new(312, 10)
local FOLLOW, GHOST = 18, 3.5 -- per second: how fast the bar follows, and what was spent fades behind it
local SHAKE = 0.35 -- seconds
local MAX_PARTS = 16
local MARKS, LINTEL = 4, 21 -- marks for gates, and studs above the ground at which a gate's hangs

-- Silhouette of a biped seen from behind, in points: x, y, width, height.
local FIGURE: { [string]: { number } } = {
	Head = { 25, 0, 14, 15 }, Torso = { 21, 17, 22, 32 }, LeftArm = { 10, 17, 9, 34 }, RightArm = { 45, 17, 9, 34 },
	LeftLeg = { 21, 51, 10, 38 }, RightLeg = { 33, 51, 10, 38 },
}

export type Controls = { key: (action: string) -> string?, glow: (action: string, amount: number) -> () }
export type Input = {
	own: any, -- the own fighter as ClientWorld keeps it, nil without one
	fighters: { [number]: any }, vitals: OwnVitals.OwnVitals, cost: number, -- of a roll
	loadout: { [number]: string }, weapons: { [string]: any }, now: number,
	course: HudModel.Course?,
	gates: { Vector3 }, eye: CFrame, fov: number, -- where they come from, and how the camera sees it
}
type SlotView = { frame: Frame, name: TextLabel, key: TextLabel, edge: UIStroke, track: Frame, fill: Frame }
type PartView = { frame: Frame, bar: Frame, edge: UIStroke, label: TextLabel }
type Fields = {
	model: HudModel.HudModel, controls: Controls, gui: ScreenGui, scales: { UIScale },
	lower: Frame, stamina: Frame, spent: Frame, slots: { SlotView },
	figure: Frame, limbs: { [string]: { frame: Frame, edge: UIStroke } },
	foe: Frame, title: TextLabel, parts: { PartView },
	word: Frame, loud: TextLabel, below: TextLabel, counter: Frame, count: TextLabel, top: number, -- scale of what is at the top
	marks: { { frame: Frame, bars: { Frame } } }, viewport: Vector2, -- one for each gate that opens
	shown: number, ghost: number, shaking: { [string]: number }, small: boolean, middle: number, -- of the lower edge's bar
}
local CombatHud = {}
CombatHud.__index = CombatHud
export type CombatHud = typeof(setmetatable({} :: Fields, CombatHud))

local function box(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Name, f.Position, f.Size, f.BorderSizePixel = name, position, size, 0
	f.BackgroundColor3, f.BackgroundTransparency = color or NIGHT, if color then transparency or 0 else 1
	f.Parent = parent
	return f
end
local function edge(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness, s.ApplyStrokeMode = color, thickness, Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end
local function text(parent: Instance, name: string, position: UDim2, size: UDim2, points: number, align: Enum.TextXAlignment): TextLabel
	local l = Instance.new("TextLabel")
	l.Name, l.Position, l.Size, l.BackgroundTransparency = name, position, size, 1
	l.Font, l.TextSize, l.TextColor3, l.TextXAlignment = FACE, points, BONE, align
	l.TextStrokeColor3, l.TextStrokeTransparency = NIGHT, 0.55
	l.Text = ""
	l.Parent = parent
	return l
end

-- Puts everything where it belongs on a screen of this size.
function CombatHud.layout(self: CombatHud, viewport: Vector2, touch: boolean)
	local scale = HudModel.scale(viewport)
	for _, s in self.scales do
		s.Scale = scale
	end
	self.small, self.viewport = math.min(viewport.X, viewport.Y) < 500, viewport
	self.middle = HudModel.middle(viewport, BAR.X * scale, touch)
	self.lower.Position = UDim2.new(0, self.middle, 1, -18)
	self.top = scale
	self.word.Position = UDim2.new(0.5, 0, 0, math.max(viewport.Y * 0.2, 98 * scale))
	-- the left thumb steers where the silhouette would stand
	self.figure.AnchorPoint = if touch then Vector2.zero else Vector2.new(0, 1)
	self.figure.Position = if touch then UDim2.fromOffset(12, 8) else UDim2.new(0, 22, 1, -22)
end

function CombatHud.new(parent: Instance, controls: Controls): CombatHud
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatHud", false, 1, false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local lower = box(gui, "Lower", UDim2.new(0.5, 0, 1, -18), UDim2.fromOffset(BAR.X, 52))
	lower.AnchorPoint = Vector2.new(0.5, 1)
	local track = box(lower, "Stamina", UDim2.new(0, 0, 1, -BAR.Y), UDim2.fromOffset(BAR.X, BAR.Y), NIGHT, 0.35)
	edge(track, NIGHT, 1.5)
	local spent = box(track, "Spent", UDim2.new(), UDim2.fromScale(1, 1), EMBER, 0.35)
	local stamina = box(track, "Left", UDim2.new(), UDim2.fromScale(1, 1), BONE)
	stamina.ZIndex = 2

	local slots: { SlotView } = {}
	local width = (BAR.X - 8 * (HudModel.SLOTS - 1)) / HudModel.SLOTS
	for i = 1, HudModel.SLOTS do
		local frame = box(lower, `Slot{i}`, UDim2.fromOffset((i - 1) * (width + 8), 0), UDim2.fromOffset(width, 32), NIGHT, 0.4)
		local meter = box(frame, "Meter", UDim2.new(0, 0, 1, -4), UDim2.new(1, 0, 0, 4), IRON, 0.6)
		slots[i] = {
			frame = frame, edge = edge(frame, IRON, 1.5), track = meter, fill = box(meter, "Fill", UDim2.new(), UDim2.fromScale(0, 1), EMBER),
			name = text(frame, "Weapon", UDim2.fromOffset(7, 2), UDim2.new(1, -14, 1, -6), 16, Enum.TextXAlignment.Left),
			key = text(frame, "Key", UDim2.fromOffset(7, 2), UDim2.new(1, -14, 1, -6), 14, Enum.TextXAlignment.Right),
		}
	end

	local figure = box(gui, "Body", UDim2.new(0, 22, 1, -22), UDim2.fromOffset(64, 90))
	local limbs: { [string]: { frame: Frame, edge: UIStroke } } = {}
	for name, r in FIGURE do
		local f = box(figure, name, UDim2.fromOffset(r[1], r[2]), UDim2.fromOffset(r[3], r[4]), BONE)
		limbs[name] = { frame = f, edge = edge(f, NIGHT, 1.5) }
	end

	local foe = box(gui, "Foe", UDim2.new(0.5, 0, 0, 10), UDim2.fromOffset(520, 58))
	foe.AnchorPoint, foe.Visible = Vector2.new(0.5, 0), false
	local title = text(foe, "Title", UDim2.new(), UDim2.new(1, 0, 0, 28), 24, Enum.TextXAlignment.Center)
	local row = box(foe, "Parts", UDim2.fromOffset(0, 32), UDim2.new(1, 0, 0, 24))
	local list = Instance.new("UIListLayout")
	list.FillDirection, list.HorizontalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center
	list.SortOrder, list.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 6)
	list.Parent = row
	local parts: { PartView } = {}
	for i = 1, MAX_PARTS do
		local frame = box(row, `Part{i}`, UDim2.new(), UDim2.fromOffset(46, 24))
		frame.LayoutOrder, frame.Visible = i, false
		local bar = box(frame, "Bar", UDim2.new(), UDim2.new(1, 0, 0, 7), BONE)
		parts[i] = { frame = frame, bar = bar, edge = edge(bar, NIGHT, 1.5), label = text(frame, "Name", UDim2.fromOffset(-10, 9), UDim2.new(1, 20, 0, 14), 11, Enum.TextXAlignment.Center) }
	end

	local word = box(gui, "Word", UDim2.new(0.5, 0, 0.2, 0), UDim2.fromOffset(560, 78))
	word.AnchorPoint, word.Visible = Vector2.new(0.5, 0), false
	local loud = text(word, "Title", UDim2.new(), UDim2.new(1, 0, 0, 48), 44, Enum.TextXAlignment.Center)
	local below = text(word, "Below", UDim2.fromOffset(0, 46), UDim2.new(1, 0, 0, 32), 30, Enum.TextXAlignment.Center)
	local counter = box(gui, "Counter", UDim2.new(0.5, 0, 0, 10), UDim2.fromOffset(300, 20))
	counter.AnchorPoint, counter.Visible = Vector2.new(0.5, 0), false
	local count = text(counter, "Count", UDim2.new(), UDim2.fromScale(1, 1), 16, Enum.TextXAlignment.Center)

	local marks, scaled = {}, { lower, figure, foe, word, counter }
	for i = 1, MARKS do
		local frame = box(gui, `Gate{i}`, UDim2.new(), UDim2.fromOffset(34, 34))
		frame.AnchorPoint, frame.Visible = Vector2.one / 2, false
		local bars: { Frame } = {}
		for k, y in { 10, 24 } do -- two strokes that meet at the right: >
			bars[k] = box(frame, `Bar{k}`, UDim2.fromOffset(17, y), UDim2.fromOffset(24, 6), EMBER)
			bars[k].AnchorPoint, bars[k].Rotation = Vector2.one / 2, if k == 1 then 38 else -38
			edge(bars[k], NIGHT, 1.5)
		end
		marks[i] = { frame = frame, bars = bars }
		table.insert(scaled, frame)
	end

	local scales: { UIScale } = {}
	for _, frame in scaled do
		local s = Instance.new("UIScale")
		s.Parent = frame
		table.insert(scales, s)
	end
	gui.Parent = parent
	local self: CombatHud = setmetatable({
		model = HudModel.new(), controls = controls, gui = gui, scales = scales, lower = lower, stamina = stamina, spent = spent, slots = slots,
		figure = figure, limbs = limbs, foe = foe, title = title, parts = parts,
		word = word, loud = loud, below = below, counter = counter, count = count, marks = marks, viewport = Vector2.new(1280, 720), top = 1, shown = 1, ghost = 1, shaking = {}, small = false, middle = 640,
	} :: Fields, CombatHud)
	local function follow()
		local camera = workspace.CurrentCamera
		self:layout(if camera then camera.ViewportSize else Vector2.new(1280, 720), UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(follow)
	local watching: RBXScriptConnection? = nil
	local function watch()
		if watching then
			watching:Disconnect()
		end
		local camera = workspace.CurrentCamera
		watching = if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(follow) else nil
		follow()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watch)
	watch()
	return self
end

-- Something was asked for and there was not enough for it.
function CombatHud.refuse(self: CombatHud, what: "stamina" | "meter")
	self.shaking[what] = SHAKE
end

local function shake(self: CombatHud, what: string, dt: number): number
	local left = math.max(0, (self.shaking[what] or 0) - dt)
	self.shaking[what] = left
	return if GuiService.ReducedMotionEnabled then 0 else math.sin(left * 60) * 7 * left / SHAKE
end

-- Colour and outline of one part.
local function paint(part: HudModel.Part, frame: Frame, outline: UIStroke)
	local sound = if part.kind == "Plate" then STEEL else BONE
	frame.BackgroundTransparency = if part.lost then 1 else 0
	frame.BackgroundColor3 = sound:Lerp(BLOOD, 0.85 * HudModel.hurt(part))
	outline.Color = if part.lost then IRON else NIGHT
end

function CombatHud.tell(self: CombatHud, word: HudModel.Word?, count: string?)
	self.word.Visible, self.counter.Visible = word ~= nil, count ~= nil
	if word then
		self.loud.Text, self.below.Text = word.title, word.below
		self.loud.TextColor3 = if word.grave then EMBER else BONE
		for _, label in { self.loud, self.below } do
			label.TextTransparency = 1 - word.strength
			label.TextStrokeTransparency = 1 - 0.45 * word.strength
		end
	end
	if count then
		self.count.Text = count
	end
end

-- Points to the gates they come through.
local function point(self: CombatHud, input: Input)
	local beat = if GuiService.ReducedMotionEnabled then 0 else math.abs(math.sin(input.now * 4 % (2 * math.pi)))
	for i, mark in self.marks do
		local gate = input.gates[i]
		mark.frame.Visible = gate ~= nil
		if gate then
			local at, angle, over = HudModel.pointer(input.eye, input.fov, self.viewport, gate + Vector3.yAxis * LINTEL, 56 * self.top)
			local push = (if over then -10 else 8) * beat * self.top
			mark.frame.Position = UDim2.fromOffset(at.X + (if over then 0 elseif angle == 0 then push else -push), at.Y + (if over then push else 0))
			mark.frame.Rotation = angle
			for _, bar in mark.bars do
				bar.BackgroundTransparency = if over then 0.35 else 0
			end
		end
	end
end

-- Once per frame.
function CombatHud.frame(self: CombatHud, input: Input, dt: number)
	local own = input.own
	point(self, input)
	self.gui.Enabled = own ~= nil or input.course ~= nil
	self:tell(self.model:word(input.course, if own then own.alive else nil, input.now))
	if not own then
		self.lower.Visible, self.figure.Visible, self.foe.Visible = false, false, false
		return
	end
	local alive = own.alive
	self.lower.Visible, self.figure.Visible = alive, alive

	if alive then
		local rules = input.vitals.rules
		local target = input.vitals:current(input.now) / rules.MAX
		self.shown += (target - self.shown) * (1 - math.exp(-FOLLOW * dt))
		self.ghost = math.max(self.shown, self.ghost - (self.ghost - self.shown) * (1 - math.exp(-GHOST * dt)))
		self.stamina.Size, self.spent.Size = UDim2.fromScale(self.shown, 1), UDim2.fromScale(self.ghost, 1)
		local short = not input.vitals:affords(input.cost, input.now)
		self.stamina.BackgroundColor3 = if short then EMBER else BONE
		self.lower.Position = UDim2.new(0, self.middle + shake(self, "stamina", dt), 1, -18)

		local pulse = 0.5 + 0.5 * math.sin(input.now * 7 % (2 * math.pi))
		local jolt = shake(self, "meter", dt)
		local held = nil :: HudModel.Slot?
		for i, slot in HudModel.slots(input.loadout, own.state.weapon, input.weapons, function(id)
			return input.vitals:meter(id)
		end) do
			local view = self.slots[i]
			if slot.held then
				held = slot
			end
			view.name.Text = slot.weapon or ""
			view.name.TextTransparency = if slot.held then 0 else 0.45
			view.frame.BackgroundTransparency = if slot.weapon then 0.4 else 0.8
			view.track.Visible = slot.ultimate
			view.fill.Size = UDim2.fromScale(slot.meter, 1)
			view.fill.Position = UDim2.fromOffset(if slot.held then jolt else 0, 0)
			local live = slot.held and slot.ready
			view.key.Text = (if live then self.controls.key("Ultimate") else self.controls.key(`Draw{i}`)) or ""
			view.key.TextColor3 = if live then EMBER else BONE
			view.key.TextTransparency = if live then 0 else 0.6
			view.edge.Color = if live then EMBER:Lerp(BONE, 0.6 * pulse) elseif slot.held then BONE elseif slot.ready then EMBER else IRON
			view.edge.Thickness = if live then 2 + pulse else 1.5
		end
		self.controls.glow("Ultimate", if held and held.ready then 0.4 + 0.6 * pulse else 0)

		for _, part in self.model:parts(own) do
			local view = self.limbs[part.name]
			if view then
				paint(part, view.frame, view.edge)
			end
		end
	end

	local foe = self.model:foeOf(input.fighters, own.state.frame.Position)
	self.foe.Visible = foe ~= nil
	self.counter.Position = UDim2.new(0.5, 0, 0, if foe then 72 * self.top else 10)
	if foe then
		self.title.Text = string.upper(foe.title)
		for i, view in self.parts do
			local part = foe.parts[i]
			view.frame.Visible = part ~= nil
			if part then
				paint(part, view.bar, view.edge)
				view.label.Visible = not self.small -- too small to read on a phone
				view.label.Text = HudModel.label(part.name)
				view.label.TextTransparency = if part.lost then 0.6 else 0.15
			end
		end
	end
	self.model:prune(input.fighters)
end

return CombatHud
