--!strict
-- The menu: three gates to choose from, and the gathering of a match. MenuModel says what there is to say; this draws it over
-- the arena, which stays visible behind. The gate of the chosen mode stands open, the bars of the others are down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local MenuModel = require(ReplicatedStorage.VoxelNet.MenuModel)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Look = require(script.Parent.Look)

local BONE, EMBER, IRON, NIGHT = Look.BONE, Look.EMBER, Look.IRON, Look.NIGHT
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local WIDE = MenuModel.CANVAS.X
local PRESS = MenuModel.PRESS -- height of what can be pressed; more on a phone, see place
local TOP = 52 -- of the part below the title
local SHUT, GAP = 164, 8 -- width of a gate that is not chosen
local OPEN = WIDE - 2 * (SHUT + GAP)
local HALF = (OPEN - 36 - GAP) / 2 -- of what is in it
local FREE = 3 -- places for others to ask, under the seats
local BARS, TEETH = 7, 12 -- bars of a gate, and points of them that stay in sight when it is open
local MOVE, DIM = 12, 10 -- per second: gates, and the dark behind the menu
local DARK = 0.42 -- transparency of what lies over the arena
local SHOP = 96 -- width of the way into the shop
local FULL = UDim2.fromScale(1, 1)
-- Who waits behind the bars of a gate that is shut, the nearest one last: from the left in points, size, breadth.
local CROWDS: { [string]: { { number } } } = {
	Endless = { { 82, 2.3, 1.25 }, { 38, 1.15, 1 }, { 126, 1.2, 1 } },
	FreeForAll = { { 82, 1.3, 1 }, { 30, 1.4, 1 }, { 134, 1.4, 1 }, { 58, 1.55, 1 }, { 108, 1.55, 1 } },
	Duel = { { 42, 1.7, 1 }, { 122, 1.7, 1 } },
}

type RowView = { frame: Frame, title: TextLabel, buttons: { Look.Button }, about: TextLabel, row: MenuModel.Row? }
type AskView = { button: Look.Button, name: TextLabel, note: TextLabel }
type CardView = {
	asks: { AskView }, other: Look.Button?, -- Duel: whom to ask for one, and what shows them
	frame: Frame, bars: Frame, crowd: Frame, inner: Frame, title: TextLabel, about: TextLabel, rows: { RowView }, why: TextLabel, enter: Look.Button,
	foot: Frame, name: TextLabel, who: TextLabel, whole: TextButton, width: number, up: number,
}
type PlaceView = { button: Look.Button, plan: Frame, arena: string, title: TextLabel, votes: TextLabel }
type SeatView = { frame: Frame, name: TextLabel, note: TextLabel }
export type Options = {
	ask: (ask: SessionModel.Ask) -> (),
	play: ((sound: string) -> ())?, -- Pick or Press
	key: (() -> string?)?, -- what opens and shuts it on this device
	shop: (() -> ())?, -- opens the shop page
}
type Fields = {
	gift: number, -- coins that somebody new has been given: the way into the shop says so until it is taken
	press: number, high: number, tall: number, -- see MenuModel.measure; tall: of the part below the title
	options: Options, gui: ScreenGui, dark: Frame, canvas: Frame, scale: UIScale, title: TextLabel, below: TextLabel, shut: Look.Button, shop: Look.Button,
	choose: Frame, cards: { CardView }, gather: Frame, rows: { RowView }, rowsTitle: TextLabel, places: { PlaceView }, placesTitle: TextLabel, seats: { SeatView }, clock: TextLabel,
	asks: { AskView }, asksTitle: TextLabel, -- Gather: under the seats, as long as nobody has come
	side: Frame, sideTitle: TextLabel, sideBelow: TextLabel, actions: { Look.Button }, why: TextLabel,
	view: MenuModel.View?, pick: MenuModel.Pick, open: boolean, shown: number, page: string, told: string, toldFor: number,
}
local CombatMenu = {}
CombatMenu.__index = CombatMenu
export type CombatMenu = typeof(setmetatable({} :: Fields, CombatMenu))

-- A setting: its name, up to three plates to choose from, and a line about the one chosen. down: the plates stand under each
-- other instead of side by side.
local function rowView(parent: Instance, name: string, at: UDim2, width: number, down: boolean, chosen: (row: MenuModel.Row, option: MenuModel.Option) -> ()): RowView
	local frame = Look.box(parent, name, at, UDim2.fromOffset(width, if down then 154 else 62))
	local view: RowView = {
		frame = frame, title = Look.text(frame, "Title", if down then UDim2.new() else UDim2.fromOffset(0, 10), UDim2.fromOffset(if down then width else 84, 20), 17, LEFT),
		buttons = {}, about = Look.text(frame, "About", UDim2.new(), UDim2.fromOffset(100, 20), 16, LEFT), row = nil,
	}
	view.title.TextTransparency, view.about.TextTransparency = 0.35, 0.35
	view.about.Position, view.about.Size = UDim2.fromOffset(if down then 0 else 90, 42), UDim2.fromOffset(if down then width else width - 90, 20)
	view.about.Visible = not down
	for i = 1, 3 do
		view.buttons[i] = Look.button(frame, `Option{i}`, UDim2.new(), UDim2.fromOffset(10, PRESS), 19, function()
			local row = view.row
			if row and row.options[i] then
				chosen(row, row.options[i])
			end
		end)
	end
	return view
end

local function showRow(view: RowView, row: MenuModel.Row?, down: boolean, press: number)
	view.row, view.frame.Visible = row, row ~= nil
	if not row then
		return
	end
	view.title.Text, view.about.Text = string.upper(row.title), row.about
	local left = if down then 0 else 90
	local width = view.frame.Size.X.Offset - left
	local each = (width + 6) / #row.options - 6
	for i, button in view.buttons do
		local option = row.options[i]
		button.frame.Visible = option ~= nil
		if option then
			Look.show(button, option.title, row.can, option.on, false)
			button.frame.Position = if down then UDim2.fromOffset(0, 24 + (i - 1) * (press + 4)) else UDim2.fromOffset(left + (i - 1) * (each + 6), 0)
			button.frame.Size = UDim2.fromOffset(if down then width else each, press)
		end
	end
end

-- Somebody who can be asked for a duel: the whole plate is the button.
local function askView(self: () -> CombatMenu, parent: Instance, i: number, width: number): AskView
	local button = Look.button(parent, `Ask{i}`, UDim2.new(), UDim2.fromOffset(width, PRESS), 18, function()
		local menu = self()
		local row = menu.view and menu.view.asks[i]
		if row then
			menu:sound("Press")
			menu.options.ask(row.ask)
		end
	end)
	local view: AskView = {
		button = button, name = Look.text(button.frame, "Name", UDim2.new(0, 10, 0.5, -12), UDim2.fromOffset(width - 82, 24), 18, LEFT),
		note = Look.text(button.frame, "Note", UDim2.new(1, -70, 0.5, -12), UDim2.fromOffset(60, 24), 16, RIGHT),
	}
	view.name.TextTruncate = Enum.TextTruncate.AtEnd
	return view
end

local function showAsks(views: { AskView }, rows: { MenuModel.AskRow }): ()
	for i, view in views do
		local row = rows[i]
		view.button.frame.Visible = row ~= nil
		if row then
			Look.show(view.button, "", row.can, row.on, false)
			view.name.Text, view.note.Text = row.name, string.upper(row.note)
			view.name.TextTransparency = if row.can or row.on then 0 else 0.45
			view.note.TextColor3, view.note.TextTransparency = if row.can then EMBER else BONE, if row.can or row.on then 0 else 0.45
		end
	end
end

local function cardView(self: () -> CombatMenu, parent: Instance, i: number): CardView
	local frame = Look.box(parent, `Gate{i}`, UDim2.new(), UDim2.fromOffset(SHUT, 100), NIGHT, 0.12)
	frame.ClipsDescendants = true
	Look.edge(frame, IRON, 1.5)
	local inner = Look.box(frame, "Inside", UDim2.fromOffset(18, 0), UDim2.new(0, OPEN - 36, 1, 0))
	local width = OPEN - 36
	local bars = Look.box(frame, "Bars", UDim2.new(), FULL)
	bars.ZIndex = 2
	for k = 1, BARS do
		local bar = Look.box(bars, `Bar{k}`, UDim2.new((k - 0.5) / BARS, -2.5, 0, 0), UDim2.new(0, 5, 1, 0), IRON, 0.35)
		bar.ZIndex = 2
	end
	for k, y in { 0.3, 0.62 } do
		Look.box(bars, `Cross{k}`, UDim2.new(0, 0, y, 0), UDim2.new(1, 0, 0, 5), IRON, 0.35).ZIndex = 2
	end
	local crowd = Look.box(frame, "Crowd", UDim2.new(), FULL)
	for k, one in CROWDS[SessionModel.MODES[i].id] or {} do
		Look.shadow(crowd, `Shadow{k}`, UDim2.new(0, one[1], 1, -74), one[2], one[3], NIGHT:Lerp(BONE, 0.08 + 0.05 * k), 0)
	end
	local foot = Look.box(frame, "Foot", UDim2.new(0, 0, 1, -66), UDim2.new(1, 0, 0, 66), NIGHT, 0.08)
	foot.ZIndex = 3
	local whole = Instance.new("TextButton")
	whole.Name, whole.Size, whole.BackgroundTransparency, whole.Text, whole.ZIndex, whole.AutoButtonColor = "Pick", FULL, 1, "", 4, false
	whole.SelectionImageObject = Look.selection()
	whole.Parent = frame
	local view: CardView = {
		frame = frame, bars = bars, crowd = crowd, inner = inner, title = Look.text(inner, "Title", UDim2.fromOffset(0, 16), UDim2.fromOffset(width, 38), 36, LEFT),
		about = Look.text(inner, "About", UDim2.fromOffset(0, 54), UDim2.fromOffset(width, 22), 18, LEFT), rows = {},
		why = Look.text(inner, "Why", UDim2.new(), UDim2.fromOffset(width, 20), 17, LEFT),
		enter = Look.button(inner, "Enter", UDim2.new(), UDim2.fromOffset(width, 42), 24, function()
			local menu = self()
			local card = menu.view and menu.view.cards[i]
			if card then
				menu:ask(card.action)
			end
		end),
		foot = foot, name = Look.text(foot, "Name", UDim2.fromOffset(14, 8), UDim2.new(1, -20, 0, 28), 24, LEFT), who = Look.text(foot, "Who", UDim2.fromOffset(14, 35), UDim2.new(1, -20, 0, 20), 16, LEFT),
		whole = whole, width = SHUT, up = 0, asks = {}, other = nil,
	}
	if SessionModel.MODES[i].id == "Duel" then
		for k = 1, MenuModel.SEATS - 1 do
			view.asks[k] = askView(self, inner, k, HALF)
		end
		view.other = Look.button(inner, "Other", UDim2.new(), UDim2.fromOffset(HALF, 42), 21, function()
			local menu = self()
			menu.pick.asking = not menu.pick.asking
			menu:sound("Pick")
		end)
	end
	view.why.TextColor3, view.who.TextTransparency, view.about.TextTransparency = EMBER, 0.35, 0.15
	view.name.ZIndex, view.who.ZIndex = 3, 3
	for k = 1, 2 do
		view.rows[k] = rowView(inner, `Row{k}`, UDim2.new(), width, false, function(row, option)
			local menu = self()
			MenuModel.set(menu.pick, row.field, option.value)
			menu:sound("Pick")
		end)
	end
	whole.Activated:Connect(function()
		local menu = self()
		local mode = SessionModel.MODES[i]
		if mode and menu.pick.mode ~= mode.id then
			menu.pick.mode = mode.id
			menu:sound("Pick")
		end
	end)
	return view
end

-- Puts everything where it belongs on this screen, with what a finger can hit.
local function place(self: CombatMenu)
	local screen = self.gui.AbsoluteSize
	self.scale.Scale = MenuModel.scale(screen)
	self.press, self.high = MenuModel.measure(screen, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	local press, more = self.press, self.press - PRESS
	local top = TOP + more
	self.tall = self.high - top
	self.canvas.Size = UDim2.fromOffset(WIDE, self.high)
	self.below.Position = UDim2.fromOffset(WIDE - 136 - 8 - SHOP - 18 - 280, 4 + press / 2 - 12)
	for _, part in { self.choose, self.gather } do
		part.Position, part.Size = UDim2.fromOffset(0, top), UDim2.fromOffset(WIDE, self.tall)
	end
	for _, card in self.cards do
		card.enter.frame.Position, card.enter.frame.Size = UDim2.new(0, 0, 1, -18 - press), UDim2.fromOffset(OPEN - 36, press + 2)
		card.why.Position = UDim2.new(0, 0, 1, -42 - press)
		for k, row in card.rows do
			row.frame.Position, row.frame.Size = UDim2.fromOffset(0, 90 + (k - 1) * (press + 32)), UDim2.fromOffset(OPEN - 36, press + 22)
			row.about.Position = UDim2.fromOffset(90, press + 2)
			row.title.Position = UDim2.fromOffset(0, press / 2 - 10)
		end
		for k, one in card.asks do -- two and two, from below the title down to what is said over the buttons
			one.button.frame.Position = UDim2.fromOffset((k - 1) % 2 * (HALF + GAP), 56 + (k - 1) // 2 * (press + 4))
			one.button.frame.Size = UDim2.fromOffset(HALF, press)
		end
		if card.other then
			card.other.frame.Position, card.other.frame.Size = UDim2.new(0, HALF + GAP, 1, -18 - press), UDim2.fromOffset(HALF, press + 2)
		end
	end
	for k, one in self.asks do
		one.button.frame.Position, one.button.frame.Size = UDim2.fromOffset(562, 119 + (k - 1) * (press + 4)), UDim2.fromOffset(220, press)
	end
	local tile = (self.tall - press - 70) / 2 -- of an arena: two rows of them between the heading and the buttons
	for i, one in self.places do
		one.button.frame.Position = UDim2.fromOffset(250 + (i - 1) % 2 * 149, 36 + (i - 1) // 2 * (tile + 8))
		one.button.frame.Size = UDim2.fromOffset(141, tile)
	end
end

function CombatMenu.new(parent: Instance, options: Options): CombatMenu
	local menu: CombatMenu
	local function self(): CombatMenu
		return menu
	end
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatMenu", false, 5, false
	gui.ZIndexBehavior, gui.ScreenInsets = Enum.ZIndexBehavior.Sibling, Enum.ScreenInsets.DeviceSafeInsets
	local dark = Look.box(gui, "Dark", UDim2.fromScale(-0.5, -0.5), UDim2.fromScale(2, 2), NIGHT, 1)
	dark.Active = true -- a press beside the menu is not a blow
	local canvas = Look.box(gui, "Canvas", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDE, MenuModel.CANVAS.Y))
	canvas.AnchorPoint = Vector2.one / 2
	local title = Look.text(canvas, "Title", UDim2.new(), UDim2.fromOffset(460, 44), 42, LEFT)
	local below = Look.text(canvas, "Below", UDim2.new(), UDim2.fromOffset(280, 24), 18, RIGHT)
	below.TextTransparency = 0.25

	local choose = Look.box(canvas, "Choose", UDim2.new(), UDim2.new())
	local cards: { CardView } = {}
	for i = 1, #SessionModel.MODES do
		cards[i] = cardView(self, choose, i)
	end

	local gather = Look.box(canvas, "Gather", UDim2.new(), UDim2.new(), NIGHT, 0.12)
	Look.edge(gather, IRON, 1.5)
	local function part(name: string, x: number, width: number): TextLabel
		local l = Look.text(gather, name, UDim2.fromOffset(x, 12), UDim2.fromOffset(width, 20), 17, LEFT)
		l.TextTransparency = 0.35
		return l
	end
	local rowsTitle, placesTitle = part("Terms", 18, 210), part("Arenas", 250, 290)
	part("Players", 562, 220).Text = "WHO FIGHTS"
	local rows: { RowView } = {}
	for k = 1, 2 do
		rows[k] = rowView(gather, `Row{k}`, UDim2.fromOffset(18, 12), 210, true, function(row, option)
			menu:sound("Pick")
			if not option.on then
				local ask: any = { kind = "change" }
				ask[row.field] = option.value
				options.ask(ask)
			end
		end)
	end
	local places: { PlaceView } = {}
	for i = 1, MenuModel.PLACES do
		local button = Look.button(gather, `Arena{i}`, UDim2.new(), UDim2.new(), 17, function()
			local place = menu.view and menu.view.places[i]
			if place then
				options.ask(place.ask)
				menu:sound("Pick")
			end
		end)
		local plan = Look.box(button.frame, "Plan", UDim2.new(0.5, 0, 0, 8), UDim2.fromOffset(62, 62))
		plan.AnchorPoint = Vector2.new(0.5, 0)
		places[i] = {
			button = button, plan = plan, arena = "", title = Look.text(button.frame, "Title", UDim2.fromOffset(8, 76), UDim2.fromOffset(100, 24), 17, LEFT),
			votes = Look.text(button.frame, "Votes", UDim2.new(1, -38, 0, 76), UDim2.fromOffset(30, 24), 19, RIGHT),
		}
	end
	local seats: { SeatView } = {}
	for i = 1, MenuModel.SEATS do
		local frame = Look.box(gather, `Seat{i}`, UDim2.fromOffset(562, 36 + (i - 1) * 27.5), UDim2.fromOffset(220, 24), BONE, 0.92)
		seats[i] = {
			frame = frame, name = Look.text(frame, "Name", UDim2.fromOffset(8, 0), UDim2.fromOffset(142, 24), 18, LEFT),
			note = Look.text(frame, "Note", UDim2.fromOffset(150, 0), UDim2.fromOffset(62, 24), 16, RIGHT),
		}
		seats[i].name.TextTruncate = Enum.TextTruncate.AtEnd
	end
	local asks: { AskView } = {}
	for i = 1, FREE do
		asks[i] = askView(self, gather, i, 220)
	end
	local asksTitle = part("Asks", 562, 220)
	asksTitle.Position = UDim2.fromOffset(562, 95)
	local clock = Look.text(gather, "Clock", UDim2.new(0, 18, 1, -54), UDim2.fromOffset(210, 40), 22, LEFT)

	local side = Look.box(canvas, "Side", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(440, 168), NIGHT, 0.12)
	side.AnchorPoint = Vector2.one / 2
	Look.edge(side, IRON, 1.5)
	local sideTitle = Look.text(side, "Title", UDim2.fromOffset(20, 16), UDim2.fromOffset(400, 38), 36, LEFT)
	local sideBelow = Look.text(side, "Below", UDim2.fromOffset(20, 56), UDim2.fromOffset(400, 24), 18, LEFT)

	local actions: { Look.Button } = {}
	for i = 1, 3 do
		actions[i] = Look.button(canvas, `Action{i}`, UDim2.new(), UDim2.fromOffset(170, 40), 22, function()
			local act = menu.view and menu.view.actions[i]
			if act then
				menu:ask(act)
			end
		end)
		actions[i].frame.ZIndex = 2
	end
	local why = Look.text(canvas, "Why", UDim2.new(), UDim2.fromOffset(400, 22), 17, RIGHT)
	why.TextColor3, why.ZIndex = EMBER, 2

	menu = setmetatable({
		options = options, gui = gui, dark = dark, canvas = canvas, scale = Look.scaler(canvas), title = title, below = below,
		shut = Look.button(canvas, "Shut", UDim2.fromOffset(WIDE - 136, 4), UDim2.fromOffset(136, PRESS), 18, function()
			menu:set(false)
		end),
		shop = Look.button(canvas, "Shop", UDim2.new(), UDim2.new(), 18, function()
			if options.shop then
				options.shop()
			end
		end),
		choose = choose, cards = cards, gather = gather, rows = rows, rowsTitle = rowsTitle, places = places, placesTitle = placesTitle, seats = seats, clock = clock, asks = asks, asksTitle = asksTitle,
		side = side, sideTitle = sideTitle, sideBelow = sideBelow, actions = actions, why = why,
		view = nil, pick = MenuModel.pick(), open = false, shown = 0, page = "", told = "", toldFor = 0,
		gift = 0, press = PRESS, high = MenuModel.CANVAS.Y, tall = MenuModel.CANVAS.Y - TOP,
	} :: Fields, CombatMenu)
	gui.Parent = parent
	local function fit()
		place(menu)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return menu
end

function CombatMenu.sound(self: CombatMenu, name: string)
	if self.options.play then
		self.options.play(name)
	end
end

function CombatMenu.ask(self: CombatMenu, act: MenuModel.Action)
	self:sound("Press")
	self.options.ask(act.ask)
end

-- The server did not grant it.
function CombatMenu.refused(self: CombatMenu, why: string)
	self.told, self.toldFor = SessionModel.REASONS[why] or "", 3
end

-- What a gamepad begins with on this page.
local function first(self: CombatMenu): GuiObject?
	local view = self.view
	if not view then
		return nil
	elseif view.page == "Choose" then
		return self.cards[view.picked].enter.frame
	end
	return if view.actions[1] then self.actions[1].frame else self.shut.frame
end

local function select(self: CombatMenu)
	if self.open and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = first(self)
	elseif not self.open then
		GuiService.SelectedObject = nil
	end
end

function CombatMenu.set(self: CombatMenu, open: boolean)
	if open ~= self.open then
		self.open = open
		self.page = "" -- is looked at anew
		self:sound("Pick")
		select(self)
	end
end

local function showChoose(self: CombatMenu, view: MenuModel.View, dt: number)
	local x, near = 0, 1 - math.exp(-MOVE * dt)
	if GuiService.ReducedMotionEnabled then
		near = 1
	end
	for i, card in self.cards do
		local says, open = view.cards[i], i == view.picked
		card.width += ((if open then OPEN else SHUT) - card.width) * near
		card.up += ((if open then 1 else 0) - card.up) * near
		card.frame.Position, card.frame.Size = UDim2.fromOffset(x, 0), UDim2.fromOffset(card.width, self.tall)
		x += card.width + GAP
		card.bars.Position = UDim2.new(0, 0, 0, -(self.tall - TEETH) * card.up)
		card.foot.Position = UDim2.new(0, 0, 1, -66 + 70 * card.up)
		card.crowd.Visible = card.up < 0.35 -- they step back from a gate that opens
		card.foot.Visible, card.inner.Visible, card.whole.Visible = card.up < 0.98, card.up > 0.3, not open
		card.name.Text, card.who.Text = string.upper(says.title), says.who
		if card.inner.Visible then
			local other, asking = card.other, open and view.asking and card.other ~= nil
			card.title.Text, card.about.Text = if asking then "ASK FOR A DUEL" else string.upper(says.title), if asking then "" else says.about
			for k, row in card.rows do
				showRow(row, if asking then nil else says.rows[k], false, self.press)
			end
			showAsks(card.asks, if asking then view.asks else {})
			if other then
				other.frame.Visible = open and #view.asks > 0
				Look.show(other, if asking then "BACK" else "ASK SOMEBODY", open, false, false)
				card.enter.frame.Size = UDim2.fromOffset(if other.frame.Visible then HALF else OPEN - 36, self.press + 2)
			end
			card.why.Text = if self.toldFor > 0 then self.told else says.action.why
			Look.show(card.enter, string.upper(says.action.text), says.action.can and open, false, true)
		end
	end
end

local function showGather(self: CombatMenu, view: MenuModel.View)
	local y = 12
	for k, row in self.rows do
		showRow(row, view.rows[k], true, self.press)
		row.frame.Position = UDim2.fromOffset(18, y)
		y += if view.rows[k] then 24 + #view.rows[k].options * (self.press + 4) + 8 else 0
	end
	self.rowsTitle.Visible = #view.rows == 0
	self.placesTitle.Text = if #view.places > 0 then "WHERE" else ""
	for i, place in self.places do
		local says = view.places[i]
		place.button.frame.Visible = says ~= nil
		if says then
			Look.show(place.button, "", says.can, says.own, false)
			if place.arena ~= says.arena then
				place.arena = says.arena
				Look.plan(place.plan, MenuModel.plan(says.arena))
			end
			place.title.Text, place.votes.Text = string.upper(says.title), if says.votes > 0 then tostring(says.votes) else ""
			place.votes.TextColor3 = if says.leads then EMBER else BONE
		end
	end
	for i, seat in self.seats do
		local says = view.seats[i]
		seat.frame.Visible = says ~= nil or i <= #view.seats + view.empty
		seat.frame.BackgroundTransparency = if says then 0.88 else 0.96
		seat.name.Text, seat.note.Text = if says then says.name else "", if says then says.note else ""
		if says then
			seat.name.TextColor3 = if says.own then BONE else BONE:Lerp(IRON, 0.35)
			seat.note.TextColor3 = if says.ready then EMBER else IRON:Lerp(BONE, 0.4)
		end
	end
	showAsks(self.asks, view.asks)
	self.asksTitle.Text = if #view.asks > 0 then "OR ASK" else ""
	self.clock.Text = if view.clock then `Begins in {view.clock}` else ""
end

-- Each frame. state: SessionModel.read of what the server has written; nil as long as there is no session.
function CombatMenu.frame(self: CombatMenu, state: SessionModel.State?, me: number, now: number, dt: number)
	local view = if state then MenuModel.view(state, me, now, self.pick) else nil
	if view and view.page == "None" then
		view = nil
	end
	self.view = view
	local goal = if self.open and view then 1 else 0
	self.shown += (goal - self.shown) * (1 - math.exp(-DIM * dt))
	if goal == 0 and self.shown < 0.02 then
		self.shown = 0
	end
	self.toldFor -= dt
	self.gui.Enabled = goal == 1 or self.shown > 0
	self.canvas.Visible, self.dark.Active = goal == 1, goal == 1
	self.dark.BackgroundTransparency = 1 - (1 - DARK) * self.shown
	if not view or goal == 0 then
		return
	end
	local page = view.page
	self.choose.Visible, self.gather.Visible, self.side.Visible = page == "Choose", page == "Gather", page == "Side"
	self.title.Visible, self.below.Visible = page ~= "Side", page ~= "Side"
	self.title.Text, self.below.Text = string.upper(view.title), view.below
	local key = if self.options.key then self.options.key() else nil
	self.shut.frame.Position = if page == "Side" then UDim2.new(0.5, 94, 0.5, 26) else UDim2.fromOffset(WIDE - 136, 4)
	self.shut.frame.Size = if page == "Side" then UDim2.fromOffset(106, self.press) else UDim2.fromOffset(136, self.press)
	Look.show(self.shut, (if page == "Side" then "Back" else "Look around") .. (if key and key ~= "" then `  {key}` else ""), true, false, false)
	self.shut.frame.ZIndex = 2
	local shop = view.shop and self.options.shop ~= nil
	self.shop.frame.Visible, self.shop.frame.ZIndex = shop, 2
	self.shop.frame.Position = if page == "Side" then UDim2.new(0.5, 94 - 8 - SHOP, 0.5, 26) else UDim2.fromOffset(WIDE - 136 - 8 - SHOP, 4)
	self.shop.frame.Size = UDim2.fromOffset(SHOP, self.press)
	Look.show(self.shop, if self.gift > 0 then `Shop  +{self.gift}` else "Shop", shop, self.gift > 0, false)

	if page == "Choose" then
		showChoose(self, view, dt)
	elseif page == "Gather" then
		showGather(self, view)
	else
		self.sideTitle.Text, self.sideBelow.Text = string.upper(view.title), view.below
	end
	local why = if self.toldFor > 0 then self.told else ""
	for i, button in self.actions do
		local act = view.actions[i]
		button.frame.Visible = act ~= nil
		if act then
			Look.show(button, string.upper(act.text), act.can, false, act.loud)
			-- in the corner of the plate, the one thing to do next outermost
			button.frame.Position = if page == "Side" then UDim2.new(0.5, -200, 0.5, 26) else UDim2.fromOffset(WIDE - 18 - i * 160 + 6, self.high - 14 - self.press)
			button.frame.Size = UDim2.fromOffset(if page ~= "Side" then 154 elseif shop then 286 - 8 - SHOP else 286, self.press)
			why = if why == "" and not act.can then act.why else why
		end
	end
	self.why.Visible = page ~= "Choose"
	self.why.Text = why
	self.why.Position = if page == "Side" then UDim2.new(0.5, -200, 0.5, -2) else UDim2.fromOffset(WIDE - 18 - #view.actions * 160 - 214, self.high - 14 - self.press / 2 - 11)
	self.why.Size = UDim2.fromOffset(if page == "Side" then 400 else 210, 22)
	self.why.TextXAlignment = if page == "Side" then LEFT else RIGHT
	-- a gamepad always has something selected, also when it is only now in somebody's hands, or what it had is gone
	if self.page ~= page or (UserInputService.PreferredInput == Enum.PreferredInput.Gamepad and not Look.seen(GuiService.SelectedObject)) then
		self.page = page
		select(self)
	end
end

return CombatMenu
