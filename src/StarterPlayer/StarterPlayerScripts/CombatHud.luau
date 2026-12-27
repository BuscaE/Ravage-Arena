--!strict
-- Draws what HudModel says: stamina and weapons at the lower edge, the own body as a silhouette, a great opponent with its
-- parts at the top, how the match stands above and in the middle, who plays at the left, who fell at the right, and for those
-- who watch, whom.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
local OwnVitals = require(ReplicatedStorage.VoxelNet.OwnVitals)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Look = require(script.Parent.Look)

local BONE, EMBER, IRON, NIGHT = Look.BONE, Look.EMBER, Look.IRON, Look.NIGHT
local LEFT, RIGHT, MIDDLE = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center
local box, edge, text = Look.box, Look.edge, Look.text
local BAR = Vector2.new(312, 10)
local FOLLOW, GHOST = 18, 3.5 -- per second: how fast the bar follows, and what was spent fades behind it
local SHAKE = 0.35 -- seconds
local MAX_PARTS = 16
local MARKS, LINTEL = 4, 21 -- marks for gates, and studs above the ground at which a gate's hangs
local PIPS = 3 -- rounds a duel can take to win
local ROW, MINI = Vector2.new(200, 30), 0.29 -- one of those who play, and the size of the silhouette in it
local KILL = Vector2.new(300, 20) -- one line of who felled whom
local WIDTH, WIDER = 290, 500 -- of the plate at the top, and in a duel
local SMALL = 500 -- points of the shorter side below which a screen has no room for what one can do without

export type Controls = {
	key: (action: string) -> string?, glow: (action: string, amount: number) -> (),
	menu: () -> (), watch: (turn: number) -> (), ready: () -> (), -- what the plates here do that can be pressed
}
export type Input = {
	own: any, -- the own fighter as ClientWorld keeps it, nil without one
	fighters: { [number]: any }, vitals: OwnVitals.OwnVitals, cost: number, -- of a roll
	loadout: { [number]: string }, weapons: { [string]: any }, now: number,
	state: SessionModel.State?, me: number, -- UserId
	watched: number?, several: boolean, fell: number?, -- the fighter the camera follows, whether there are others, and seconds since the own body fell
	strip: string?, -- what the menu has to offer now
	covered: boolean, -- something else fills the screen
	gates: { Vector3 }, eye: CFrame, fov: number, -- where they come from, and how the camera sees it
}
type Limbs = { [string]: { frame: Frame, edge: UIStroke } }
type SlotView = { frame: Frame, name: TextLabel, key: TextLabel, edge: UIStroke, track: Frame, fill: Frame }
type PartView = { frame: Frame, bar: Frame, edge: UIStroke, label: TextLabel }
type SideView = { name: TextLabel, pips: { Frame } }
type RowView = { frame: Frame, figure: Frame, limbs: Limbs, name: TextLabel, note: TextLabel, mark: Frame }
type KillView = { frame: Frame, line: TextLabel, mark: Frame, plate: UIGradient }
type Fields = {
	model: HudModel.HudModel, controls: Controls, gui: ScreenGui, scales: { UIScale },
	lower: Frame, stamina: Frame, spent: Frame, slots: { SlotView },
	figure: Frame, limbs: Limbs,
	foe: Frame, title: TextLabel, parts: { PartView },
	word: Frame, loud: TextLabel, below: TextLabel, top: number, -- scale of what is at the top
	ready: Look.Button, readyNote: TextLabel, readyScale: UIScale,
	header: Frame, back: Frame, line: TextLabel, place: TextLabel, sides: { SideView },
	list: Frame, rows: { RowView }, news: Frame, kills: { KillView }, coins: KillView,
	watch: Frame, who: TextLabel, wait: TextLabel, before: Look.Button, next: Look.Button,
	menu: Look.Button, strip: Look.Button, menuScales: { UIScale },
	marks: { { frame: Frame, bars: { Frame } } }, viewport: Vector2, area: Vector2, from: Vector2, -- marks: one for each gate that opens; the rest: see layout
	shown: number, ghost: number, shaking: { [string]: number }, small: boolean, touch: boolean, middle: number, -- of the lower edge's bar
}
local CombatHud = {}
CombatHud.__index = CombatHud
export type CombatHud = typeof(setmetatable({} :: Fields, CombatHud))

-- Puts everything where it belongs on a screen of this size. area: what of it is free of notches and of Roblox's own bar, and
-- from: where that begins. All of the HUD is in there; only what points at the world has to know of the rest.
function CombatHud.layout(self: CombatHud, viewport: Vector2, area: Vector2, from: Vector2, touch: boolean)
	local scale = HudModel.scale(viewport)
	for _, s in self.scales do
		s.Scale = scale
	end
	self.small, self.touch, self.viewport, self.area, self.from = math.min(viewport.X, viewport.Y) < SMALL, touch, viewport, area, from
	self.middle = HudModel.middle(viewport, area.X, BAR.X * scale, touch)
	self.lower.Position = UDim2.new(0, self.middle, 1, -18)
	self.top = scale
	-- the left thumb steers where the silhouette would stand
	self.figure.AnchorPoint = if touch then Vector2.zero else Vector2.new(0, 1)
	self.figure.Position = if touch then UDim2.fromOffset(12, 8) else UDim2.new(0, 22, 1, -22)
	self.list.Position = UDim2.fromOffset(12, if touch then 8 + 98 * scale else 8)
	-- what a thumb has to hit does not get as small as what is only read
	local press = if touch then math.max(scale, 1.1) else scale
	for _, s in self.menuScales do
		s.Scale = press
	end
	self.readyScale.Scale = press
	self.ready.frame.Size = if touch then UDim2.fromOffset(126, 38) else UDim2.fromOffset(150, 38)
	self.ready.frame.AnchorPoint = if touch then Vector2.one else Vector2.new(0.5, 0)
	self.strip.frame.Position = if self.small then UDim2.new(1, -12, 0, 8 + 46 * press) else UDim2.new(1, -12 - 46 * press, 0, 8)
	self.strip.frame.Size = if self.small then UDim2.fromOffset(190, 37) else UDim2.fromOffset(230, 40)
end

local function bodyOf(parent: Instance, at: UDim2, scale: number): (Frame, Limbs)
	local figure = box(parent, "Body", at, UDim2.fromOffset(64 * scale, 90 * scale))
	local limbs: Limbs = {}
	for name, r in Look.FIGURE do
		local f = box(figure, name, UDim2.fromOffset(r[1] * scale, r[2] * scale), UDim2.fromOffset(r[3] * scale, r[4] * scale), BONE)
		limbs[name] = { frame = f, edge = edge(f, NIGHT, if scale < 1 then 1 else 1.5) }
	end
	return figure, limbs
end

local function lowerEdge(gui: Instance): (Frame, Frame, Frame, { SlotView })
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
			name = text(frame, "Weapon", UDim2.fromOffset(7, 2), UDim2.new(1, -14, 1, -6), 17, LEFT),
			key = text(frame, "Key", UDim2.fromOffset(7, 2), UDim2.new(1, -14, 1, -6), 16, RIGHT),
		}
	end
	return lower, stamina, spent, slots
end

local function foeLine(gui: Instance): (Frame, TextLabel, { PartView })
	local foe = box(gui, "Foe", UDim2.new(0.5, 0, 0, 10), UDim2.fromOffset(520, 58))
	foe.AnchorPoint, foe.Visible = Vector2.new(0.5, 0), false
	local title = text(foe, "Title", UDim2.new(), UDim2.new(1, 0, 0, 28), 24, MIDDLE)
	local row = box(foe, "Parts", UDim2.fromOffset(0, 32), UDim2.new(1, 0, 0, 24))
	local flow = Instance.new("UIListLayout")
	flow.FillDirection, flow.HorizontalAlignment = Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center
	flow.SortOrder, flow.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 6)
	flow.Parent = row
	local parts: { PartView } = {}
	for i = 1, MAX_PARTS do
		local frame = box(row, `Part{i}`, UDim2.new(), UDim2.fromOffset(46, 24))
		frame.LayoutOrder, frame.Visible = i, false
		local bar = box(frame, "Bar", UDim2.new(), UDim2.new(1, 0, 0, 7), BONE)
		parts[i] = { frame = frame, bar = bar, edge = edge(bar, NIGHT, 1.5), label = text(frame, "Name", UDim2.fromOffset(-10, 9), UDim2.new(1, 20, 0, 14), 13, MIDDLE) }
	end
	return foe, title, parts
end

-- How far it is. In a duel one name on each side of the clock, and under it a square for every round that wins it.
local function headerOf(gui: Instance): (Frame, Frame, TextLabel, TextLabel, { SideView })
	local header = box(gui, "Header", UDim2.new(0.5, 0, 0, 8), UDim2.fromOffset(460, 44))
	header.AnchorPoint, header.Visible = Vector2.new(0.5, 0), false
	local back = box(header, "Back", UDim2.fromScale(0.5, 0), UDim2.fromOffset(WIDTH, 46), NIGHT, 0.45)
	back.AnchorPoint = Vector2.new(0.5, 0)
	local sides: { SideView } = {}
	for i = 1, 2 do
		local side = box(header, `Side{i}`, UDim2.fromOffset(if i == 1 then -16 else 306, 1), UDim2.fromOffset(170, 44))
		local name = text(side, "Name", UDim2.new(), UDim2.fromOffset(170, 26), 21, if i == 1 then RIGHT else LEFT)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local pips: { Frame } = {}
		for k = 1, PIPS do
			pips[k] = box(side, `Pip{k}`, UDim2.fromOffset(if i == 1 then 170 - k * 17 + 5 else (k - 1) * 17, 29), UDim2.fromOffset(12, 7), EMBER)
			edge(pips[k], NIGHT, 1.5)
		end
		sides[i] = { name = name, pips = pips }
	end
	return header, back, text(header, "Line", UDim2.fromOffset(0, 1), UDim2.new(1, 0, 0, 27), 24, MIDDLE), text(header, "Place", UDim2.fromOffset(0, 25), UDim2.new(1, 0, 0, 18), 16, MIDDLE), sides
end

local function rowsOf(gui: Instance): (Frame, { RowView })
	local list = box(gui, "People", UDim2.fromOffset(12, 8), UDim2.fromOffset(ROW.X, HudModel.ROWS * (ROW.Y + 4)))
	local rows: { RowView } = {}
	for i = 1, HudModel.ROWS do
		local frame = box(list, `Row{i}`, UDim2.fromOffset(0, (i - 1) * (ROW.Y + 4)), UDim2.fromOffset(ROW.X, ROW.Y), NIGHT, 0.45)
		local figure, limbs = bodyOf(frame, UDim2.fromOffset(8, 2), MINI)
		local name = text(frame, "Name", UDim2.new(), UDim2.fromOffset(100, ROW.Y), 19, LEFT)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		rows[i] = {
			frame = frame, figure = figure, limbs = limbs, name = name, note = text(frame, "Note", UDim2.fromOffset(ROW.X - 74, 0), UDim2.fromOffset(66, ROW.Y), 18, RIGHT),
			mark = box(frame, "Mark", UDim2.new(), UDim2.new(0, 3, 1, 0), EMBER),
		}
	end
	return list, rows
end

-- At the right, under what can be pressed there: lines that end at the edge, on plates that fade to the left, for no two are as long.
local function rowAt(row: number): UDim2
	return UDim2.fromOffset(0, (row - 1) * (KILL.Y + 2))
end
local function killsOf(gui: Instance): (Frame, { KillView }, KillView)
	local news = box(gui, "News", UDim2.new(1, -12, 0, 54), UDim2.fromOffset(KILL.X, (HudModel.KILLS + 1) * (KILL.Y + 2)))
	news.AnchorPoint = Vector2.new(1, 0)
	local kills: { KillView } = {}
	for i = 1, HudModel.KILLS + 1 do -- the last one is that of the coins
		local frame = box(news, if i > HudModel.KILLS then "Coins" else `Kill{i}`, rowAt(i), UDim2.fromOffset(KILL.X, KILL.Y), NIGHT, 0)
		local plate = Instance.new("UIGradient")
		plate.Parent = frame
		kills[i] = {
			frame = frame, plate = plate, mark = box(frame, "Mark", UDim2.new(1, -3, 0, 0), UDim2.new(0, 3, 1, 0), EMBER),
			line = text(frame, "Line", UDim2.new(), UDim2.new(1, -9, 1, 0), 17, RIGHT),
		}
	end
	return news, kills, assert(table.remove(kills))
end

function CombatHud.new(parent: Instance, controls: Controls): CombatHud
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatHud", false, 1, false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local lower, stamina, spent, slots = lowerEdge(gui)
	local figure, limbs = bodyOf(gui, UDim2.new(0, 22, 1, -22), 1)
	local foe, title, parts = foeLine(gui)
	local header, back, line, place, sides = headerOf(gui)
	local list, rows = rowsOf(gui)
	local news, kills, coins = killsOf(gui)

	local word = box(gui, "Word", UDim2.new(0.5, 0, 0.2, 0), UDim2.fromOffset(560, 78))
	word.AnchorPoint, word.Visible = Vector2.new(0.5, 0), false
	local loud = text(word, "Title", UDim2.new(), UDim2.new(1, 0, 0, 48), 44, MIDDLE)
	local below = text(word, "Below", UDim2.fromOffset(0, 46), UDim2.new(1, 0, 0, 32), 30, MIDDLE)

	local ready = Look.button(gui, "Ready", UDim2.new(), UDim2.fromOffset(150, 38), 20, controls.ready)
	ready.frame.AnchorPoint, ready.frame.Visible = Vector2.new(0.5, 0), false
	local readyNote = text(gui, "ReadyNote", UDim2.new(), UDim2.fromOffset(300, 24), 20, MIDDLE)
	readyNote.AnchorPoint = Vector2.new(0.5, 0)

	local watch = box(gui, "Watch", UDim2.new(0.5, 0, 1, -18), UDim2.fromOffset(440, 60), NIGHT, 0.3)
	watch.AnchorPoint, watch.Visible = Vector2.new(0.5, 1), false
	edge(watch, IRON, 1.5)
	local who, wait = text(watch, "Who", UDim2.fromOffset(96, 5), UDim2.fromOffset(248, 30), 26, MIDDLE), text(watch, "Wait", UDim2.fromOffset(96, 34), UDim2.fromOffset(248, 20), 18, MIDDLE)
	who.TextTruncate, wait.TextTransparency = Enum.TextTruncate.AtEnd, 0.2
	local function turn(name: string, x: number, by: number): Look.Button
		return Look.button(watch, name, UDim2.fromOffset(x, 5), UDim2.fromOffset(80, 50), 20, function()
			controls.watch(by)
		end)
	end

	local marks, scaled = {}, { lower, figure, foe, word, header, list, news, watch, readyNote }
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

	local menu = Look.button(gui, "Menu", UDim2.new(1, -12, 0, 8), UDim2.fromOffset(40, 40), 17, controls.menu)
	for k = 1, 3 do
		box(menu.frame, `Stroke{k}`, UDim2.fromOffset(10, 5 + k * 7), UDim2.fromOffset(20, 3), BONE)
	end
	local strip = Look.button(gui, "Strip", UDim2.new(1, -58, 0, 8), UDim2.fromOffset(230, 40), 20, controls.menu)
	local menuScales: { UIScale } = {}
	for i, b in { menu, strip } do
		b.frame.AnchorPoint, b.frame.Visible = Vector2.new(1, 0), false
		menuScales[i] = Look.scaler(b.frame)
	end

	local scales: { UIScale } = {}
	for i, frame in scaled do
		scales[i] = Look.scaler(frame)
	end
	gui.Parent = parent
	local self: CombatHud = setmetatable({
		model = HudModel.new(), controls = controls, gui = gui, scales = scales, lower = lower, stamina = stamina, spent = spent, slots = slots,
		figure = figure, limbs = limbs, foe = foe, title = title, parts = parts, word = word, loud = loud, below = below,
		ready = ready, readyNote = readyNote, readyScale = Look.scaler(ready.frame),
		header = header, back = back, line = line, place = place, sides = sides, list = list, rows = rows, news = news, kills = kills, coins = coins,
		watch = watch, who = who, wait = wait, before = turn("Before", 8, -1), next = turn("Next", 352, 1),
		menu = menu, strip = strip, menuScales = menuScales, marks = marks,
		viewport = Vector2.new(1280, 720), area = Vector2.new(1280, 662), from = Vector2.new(0, 58), top = 1, shown = 1, ghost = 1, shaking = {}, small = false, touch = false, middle = 640,
	} :: Fields, CombatHud)
	local function follow()
		local camera = workspace.CurrentCamera
		local free, whole = GuiService:GetInsetArea(Enum.ScreenInsets.CoreUISafeInsets), GuiService:GetInsetArea(Enum.ScreenInsets.None)
		self:layout(
			if camera then camera.ViewportSize else Vector2.new(1280, 720), free.Max - free.Min, free.Min - whole.Min,
			UserInputService.PreferredInput == Enum.PreferredInput.Touch
		)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(follow)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(follow)
	local watching: RBXScriptConnection? = nil
	local function look()
		if watching then
			watching:Disconnect()
		end
		local camera = workspace.CurrentCamera
		watching = if camera then camera:GetPropertyChangedSignal("ViewportSize"):Connect(follow) else nil
		follow()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(look)
	look()
	return self
end

-- The mouse is on something of the HUD that can be pressed: that press is not a blow. Actions do not know what lies under them.
function CombatHud.over(self: CombatHud): boolean
	if not self.gui.Enabled or UserInputService.PreferredInput ~= Enum.PreferredInput.KeyboardAndMouse then
		return false
	end
	for _, b in { self.menu, self.strip, self.ready } do
		if b.over and b.frame.Visible then
			return true
		end
	end
	return false
end

-- Somebody has fallen, as the server says it.
function CombatHud.fell(self: CombatHud, fell: SessionModel.Fell, now: number)
	self.model:told(fell, now)
end

function CombatHud.paid(self: CombatHud, line: string, now: number)
	self.model:paid(line, now)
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
	local sound = if part.kind == "Plate" then Look.STEEL else BONE
	frame.BackgroundTransparency = if part.lost then 1 else 0
	frame.BackgroundColor3 = sound:Lerp(Look.BLOOD, 0.85 * HudModel.hurt(part))
	outline.Color = if part.lost then IRON else NIGHT
end

-- What is left of a body, in its silhouette.
local function figures(self: CombatHud, limbs: Limbs, f: any)
	for _, part in self.model:parts(f) do
		local view = limbs[part.name]
		if view then
			paint(part, view.frame, view.edge)
		end
	end
end

local function tell(self: CombatHud, word: HudModel.Word?)
	self.word.Visible = word ~= nil
	if word then
		self.loud.Text, self.below.Text = word.title, word.below
		self.loud.TextColor3 = if word.grave then EMBER else BONE
		for _, label in { self.loud, self.below } do
			label.TextTransparency = 1 - word.strength
			label.TextStrokeTransparency = 1 - 0.45 * word.strength
		end
	end
end

local function showHeader(self: CombatHud, header: HudModel.Header?, foe: boolean, fighting: boolean)
	self.header.Visible = header ~= nil
	if not header then
		return
	end
	self.header.Position = UDim2.new(0.5, 0, 0, if foe then 72 * self.top else 8)
	self.line.Text, self.place.Text = header.line, header.below
	self.line.TextColor3 = if header.hurry then EMBER else BONE
	-- where one fights is known by then
	self.place.Visible = not (foe or (fighting and self.small))
	self.place.TextTransparency = if fighting then 0.4 else 0.1
	self.back.Size = UDim2.fromOffset(if header.sides then WIDER else WIDTH, if self.place.Visible or header.sides then 46 else 29)
	self.line.Position = UDim2.fromOffset(0, if self.place.Visible or not header.sides then 1 else 9)
	for i, view in self.sides do
		local side = if header.sides then header.sides[i] else nil
		view.name.Text = if side then side.name else ""
		for k, pip in view.pips do
			pip.Visible = side ~= nil and k <= header.goal
			pip.BackgroundTransparency = if side and k <= side.won then 0 else 1
		end
	end
end

local function showRows(self: CombatHud, input: Input)
	local state = input.state
	local rows = HudModel.rows(state, input.me)
	local bodies = state ~= nil and state.match ~= nil and state.match.mode == "Endless"
	for i, view in self.rows do
		local row = rows[i]
		view.frame.Visible = row ~= nil
		if row then
			local f = if bodies then input.fighters[row.fighter] else nil
			view.figure.Visible = bodies
			if f and f.view then
				figures(self, view.limbs, f)
			end
			for _, limb in view.limbs do
				limb.frame.Visible = f ~= nil and f.alive
			end
			local x = if bodies then 34 else 10
			view.name.Position, view.name.Size = UDim2.fromOffset(x, 0), UDim2.fromOffset(ROW.X - x - (if row.note == "" then 8 elseif bodies then 78 else 46), ROW.Y)
			view.name.Text, view.note.Text = row.name, row.note
			local faint = not (row.alive or not bodies)
			view.name.TextTransparency, view.note.TextTransparency = if faint then 0.45 else 0, if faint then 0.2 else 0
			view.name.TextColor3 = if row.own or bodies then BONE else BONE:Lerp(IRON, 0.35)
			view.frame.BackgroundTransparency = if row.own then 0.2 else 0.45
			view.mark.Visible = row.first
		end
	end
end

local function showLine(view: KillView, kill: HudModel.Kill?)
	view.frame.Visible = kill ~= nil
	if kill then
		view.line.Text, view.mark.Visible = kill.line, kill.mine
		view.line.TextColor3 = if kill.own then BONE else BONE:Lerp(IRON, 0.2)
		view.line.TextTransparency, view.line.TextStrokeTransparency = 1 - kill.strength, 1 - 0.45 * kill.strength
		view.mark.BackgroundTransparency = 1 - kill.strength
		view.plate.Transparency = NumberSequence.new(1, 1 - (if kill.own then 0.9 else 0.7) * kill.strength)
	end
end

-- strip: what the menu offers stands there too.
local function showKills(self: CombatHud, input: Input, alive: boolean, strip: boolean)
	local press = self.menuScales[1].Scale
	local top = 8 + 46 * press + (if strip and self.small then 42 * press else 0)
	local room = HudModel.KILLS + 1
	if self.touch and alive then -- down to the round buttons
		room = math.clamp(math.floor((self.area.Y - HudModel.thumbs(self.viewport).Y - top) / ((KILL.Y + 2) * self.top)), 1, room)
	end
	self.news.Position = UDim2.new(1, -12, 0, top)
	local kills = self.model:kills(input.state, input.me, input.now, math.min(room, HudModel.KILLS))
	for i, view in self.kills do
		showLine(view, kills[i])
	end
	local coins, row = self.model:gain(input.now, #kills, room)
	showLine(self.coins, coins)
	if coins then
		self.coins.frame.Position = rowAt(row)
	end
end

local function showWatch(self: CombatHud, watch: HudModel.Watch?)
	self.watch.Visible = watch ~= nil and (watch.title ~= "" or watch.below ~= "")
	if watch then
		self.who.Text, self.wait.Text = watch.title, watch.below
		for i, b in { self.before, self.next } do
			local key = self.controls.key(if i == 1 then "WatchBefore" else "WatchNext")
			local sign = if i == 1 then "Before" else "Next"
			b.frame.Visible = watch.several
			Look.show(b, if self.touch or not key or key == "" then sign else `{sign}  {key}`, watch.several, false, false)
			b.frame.Selectable = false
		end
	end
end

-- Points to the gates they come through. A mark lies on nothing that is to be read: it goes under it. under: where the line or
-- the bar at the top ends; from, to: where what is announced begins and ends, with the button below it.
local function point(self: CombatHud, input: Input, under: number, from: number, to: number)
	local beat = if GuiService.ReducedMotionEnabled then 0 else math.abs(math.sin(input.now * 4 % (2 * math.pi)))
	local room = 30 * self.top -- from its middle to what it must not touch, wherever its beat takes it
	for i, mark in self.marks do
		local gate = input.gates[i]
		mark.frame.Visible = gate ~= nil
		if gate then
			local margin = 56 * self.top
			local at, angle, over = HudModel.pointer(input.eye, input.fov, self.viewport, gate + Vector3.yAxis * LINTEL, margin)
			at -= self.from
			at = Vector2.new(math.clamp(at.X, margin, self.area.X - margin), math.clamp(at.Y, math.max(margin, under + room), self.area.Y - margin))
			if at.Y > from - room and at.Y < to + room and math.abs(at.X - self.area.X / 2) < 280 * self.top + room then
				at = Vector2.new(at.X, to + room)
			end
			local push = (if over then -10 else 8) * beat * self.top
			mark.frame.Position = UDim2.fromOffset(at.X + (if over then 0 elseif angle == 0 then push else -push), at.Y + (if over then push else 0))
			mark.frame.Rotation = angle
			for _, bar in mark.bars do
				bar.BackgroundTransparency = if over then 0.35 else 0
			end
		end
	end
end

-- The lower edge: what the own body can do.
local function showOwn(self: CombatHud, input: Input, own: any, dt: number)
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
end

local function showFoe(self: CombatHud, foe: HudModel.Foe?)
	self.foe.Visible = foe ~= nil
	if not foe then
		return
	end
	self.title.Text = string.upper(foe.title)
	for i, view in self.parts do
		local part = foe.parts[i]
		view.frame.Visible = part ~= nil
		if part then
			paint(part, view.bar, view.edge)
			view.label.Visible = self.top >= 1 -- too small to read on less
			view.label.Text = HudModel.label(part.name)
			view.label.TextTransparency = if part.lost then 0.6 else 0.15
		end
	end
end

-- Once per frame.
function CombatHud.frame(self: CombatHud, input: Input, dt: number)
	local own, state = input.own, input.state
	local known = state ~= nil and SessionModel.person(state, input.me) ~= nil
	local word = self.model:word(state, input.me, if own then own.alive else nil, input.now)
	self.gui.Enabled = (own ~= nil or known) and not input.covered
	self.model:prune(input.fighters)
	if not self.gui.Enabled then
		return
	end
	tell(self, word)
	local alive = own ~= nil and own.alive
	local watched = if input.watched then input.fighters[input.watched] else nil
	-- the silhouette is of whoever the camera is with
	local body = if alive then own elseif watched and watched.kit.name == "Player" then watched else nil
	self.lower.Visible, self.figure.Visible = alive, body ~= nil
	if alive then
		showOwn(self, input, own, dt)
	end
	if body then
		figures(self, self.limbs, body)
	end
	local eyes = if alive then own elseif watched then watched else own
	local foe = self.model:foeOf(input.fighters, if eyes then eyes.state.frame.Position else nil)
	showFoe(self, foe)
	-- The own body stands a little below the middle. On a phone there is only just room above it, so what is announced begins
	-- right under what the top already says, or in its place while a great opponent has a bar there.
	-- What it says already is not said twice there.
	local header = HudModel.header(state, input.now)
	local twice = self.small and word ~= nil and header ~= nil and header.line == word.title
	local crowded = twice or (self.small and foe ~= nil and word ~= nil)
	local words = if not self.small then math.max(self.viewport.Y * 0.2, 118 * self.top) elseif foe then 72 * self.top elseif twice then 8 else 58 * self.top
	local below = UDim2.new(0.5, 0, 0, words + 88 * self.top)
	self.word.Position = UDim2.new(0.5, 0, 0, words)
	self.ready.frame.Position = if self.touch then UDim2.new(1, -12, 1, -22) else below
	showHeader(self, if crowded then nil else header, foe ~= nil, state ~= nil and state.course ~= nil and state.course.phase == "Fight")
	showRows(self, input)
	showWatch(self, if alive or (own ~= nil and not watched) then nil else HudModel.watch(state, input.me, input.watched, if watched then HudModel.names({ watched.kit.name }) else nil, input.several, input.fell))
	local ready = HudModel.ready(state, input.me, input.now)
	-- a finger has a round one for it, see CombatInput; whoever has fallen has none, and room where they are
	local plate = ready ~= nil and ready.offer and not (self.touch and alive)
	self.ready.frame.Visible, self.readyNote.Visible = plate, ready ~= nil and ready.note ~= ""
	if ready then
		local key = self.controls.key("Ready")
		Look.show(self.ready, if key and key ~= "" and not self.touch then `READY  {key}` else "READY", true, false, false)
		self.readyNote.Text = ready.note
		self.readyNote.Position = below + UDim2.fromOffset(0, if plate and not self.touch then 44 * self.readyScale.Scale else 0)
	end
	local foot = words + 78 * self.top
	if self.readyNote.Visible then
		foot = self.readyNote.Position.Y.Offset + 24 * self.top
	elseif plate and not self.touch then
		foot = below.Y.Offset + 38 * self.readyScale.Scale
	end
	point(self, input, if self.header.Visible then self.header.Position.Y.Offset + self.back.Size.Y.Offset * self.top elseif foe then 68 * self.top else 0, if word then words else 0, if word then foot else 0)
	self.menu.frame.Visible = known
	if known then
		Look.show(self.menu, "", true, false, false)
	end
	self.strip.frame.Visible = known and input.strip ~= nil
	if known and input.strip then
		local key = self.controls.key("Menu")
		Look.show(self.strip, if key and key ~= "" and not self.touch then `{input.strip}  {key}` else input.strip, true, true, false)
	end
	showKills(self, input, alive, self.strip.frame.Visible)
	for _, b in { self.menu, self.strip, self.ready } do
		b.frame.Selectable = false -- a gamepad has a button for it
	end
end

return CombatHud
