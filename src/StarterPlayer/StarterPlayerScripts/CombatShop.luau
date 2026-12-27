--!strict
-- The shop page: cards at the left, what is chosen in the middle, on the stage that ShopStage has behind it, what can be done
-- with it at the right. ShopModel says what there is to say; nothing is decided here.
--
-- What one has is a light plate, what one wears an ember one, what one could buy a dark one with a ring; what costs too much is
-- faded. So a glance is enough, and it does not hang on the colours alone.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local VoxelNet = ReplicatedStorage.VoxelNet
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local Catalogue = require(VoxelNet.Catalogue)
local CounterModel = require(VoxelNet.CounterModel)
local MenuModel = require(VoxelNet.MenuModel)
local Portrait = require(VoxelNet.Portrait)
local ShopModel = require(VoxelNet.ShopModel)
local Look = require(script.Parent.Look)

local OVER, GOES = 5, 3 -- seconds that it says so when a match is over, and after which it shuts for whoever was in it
local BONE, EMBER, IRON, NIGHT = Look.BONE, Look.EMBER, Look.IRON, Look.NIGHT
local DUSK = Color3.fromRGB(150, 128, 226) -- the band of what is Epic; nowhere else
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local WIDE = MenuModel.CANVAS.X
local TOP = 52 -- of what is below the row of tabs
local SIDE, STAGE, PANEL = 328, 336, 568 -- width of the cards; where the stage begins, and what is at the right of it
local GAP = 8
local BESIDE = 8 -- so much nearer to the cards than to the panel: a tip may touch those, the panel is read
local LINE = 20 -- the one below what stands there
local TABS = { 96, 106, 82, 72, 62 }
local CHOICES = 7 -- weapons whose looks can be chosen from, three beside each other
local ACTIONS, PLACES, TASKS = 2, CounterModel.CARRIED, 3
local PLAYER = "Player" -- the kit that players have
local FADE = 5 -- per second: the dark at the beginning
local TURN = 0.012 -- radians for each point that the finger moves

export type Options = {
	ask: (ask: CounterModel.Ask) -> (),
	pay: (pack: Catalogue.Pack) -> (), -- opens Roblox's own window
	price: ((pack: Catalogue.Pack) -> number?)?, -- asks Roblox, which takes a while
	play: ((sound: string) -> ())?, -- Pick or Press
	key: (() -> string?)?, -- what leads back on this device
	turn: (radians: number) -> (), strike: () -> (),
	closed: () -> (), -- the player has gone back
}
type CardView = { button: Look.Button, icon: Frame, title: TextLabel, note: TextLabel, mark: Frame, ring: UIStroke, band: Frame, of: string, faint: boolean }
type PurseView = { title: TextLabel, amount: TextLabel }
type TaskView = { frame: Frame, title: TextLabel, note: TextLabel, bar: Frame, fill: Frame }
type Fields = {
	options: Options, model: ShopModel.ShopModel, view: ShopModel.View?, open: boolean, held: boolean, dimmed: number, tab: string, pricedAt: number, handled: boolean, -- handled: somebody has turned it
	ended: number?, goes: boolean, -- ended: seconds since a match was over; goes: the shop shuts for that
	press: number, tall: number, top: number, scaled: number,
	gui: ScreenGui, dark: Frame, canvas: Frame, scale: UIScale, tabs: { Look.Button }, purses: { PurseView }, leave: Look.Button,
	choices: { Look.Button }, cards: { CardView }, icons: { [string]: Frame }, banner: TextLabel, instead: TextLabel, empty: TextLabel,
	grip: TextButton, strike: Look.Button, near: Look.Button, notice: TextLabel,
	panel: Frame, title: TextLabel, tier: TextLabel, about: TextLabel, source: TextLabel, said: TextLabel, actions: { Look.Button }, places: { Look.Button },
	today: TextLabel, tasks: { TaskView },
}
local CombatShop = {}
CombatShop.__index = CombatShop
export type CombatShop = typeof(setmetatable({} :: Fields, CombatShop))

local function wrapped(l: TextLabel): TextLabel
	l.TextWrapped, l.TextYAlignment = true, Enum.TextYAlignment.Top
	return l
end

-- Draws a picture into the middle of a frame that has a size in points.
local function draw(frame: Frame, picture: Portrait.Picture)
	for _, r in picture.rects do
		-- a point more than it is, under the next one: else hair lines shine through where it falls between two pixels
		Look.box(frame, "Cell", UDim2.fromScale(r.x / picture.wide, r.y / picture.high), UDim2.new(r.w / picture.wide, 1, r.h / picture.high, 1), r.color)
	end
	frame:SetAttribute("Shape", picture.wide / picture.high)
end

local function pictureOf(tab: string, weapon: string, id: string): Portrait.Picture?
	if tab == "Body" then
		local kit = Kit.get(PLAYER, if id ~= "" then id else nil)
		local dress = if id ~= "" then Kit.dress(id) else nil
		return Portrait.body(if dress then dress.whole else (kit.build(1, 1, 1)), if dress then dress.ornaments else nil)
	elseif tab == "Look" then
		return Portrait.weapon(weapon, if id ~= "" then id else nil)
	elseif tab == "Weapon" then
		return Portrait.weapon(id)
	end
	return nil
end

local function cardView(parent: Instance, i: number, pressed: (i: number) -> ()): CardView
	local button = Look.button(parent, `Card{i}`, UDim2.new(), UDim2.new(), 17, function()
		pressed(i)
	end)
	local b = button.frame
	local mark = Look.box(b, "State", UDim2.new(), UDim2.fromOffset(9, 9), BONE)
	local view: CardView = {
		button = button, icon = Look.box(b, "Icon", UDim2.new(), UDim2.new()), title = Look.text(b, "Title", UDim2.new(), UDim2.new(), 19, LEFT),
		note = Look.text(b, "Note", UDim2.new(), UDim2.new(), 17, LEFT), mark = mark, ring = Look.edge(mark, BONE, 1.5),
		band = Look.box(b, "Epic", UDim2.new(1, -4, 0, 0), UDim2.new(0, 4, 1, 0), DUSK), of = "", faint = false,
	}
	view.title.ZIndex, view.note.ZIndex = 2, 2
	view.icon.ClipsDescendants = true
	return view
end

-- Where the parts of a card stand: a body at the left of its name, a weapon between that and what it costs.
local function placeCard(card: CardView, x: number, y: number, w: number, h: number, body: boolean, plain: boolean)
	card.button.frame.Position, card.button.frame.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
	local left = if body then 48 else 10
	local middle = if body or plain then h / 2 else 14
	card.title.Position, card.title.Size = UDim2.fromOffset(left, if body or plain then middle - 21 else 4), UDim2.fromOffset(w - left - 8, 22)
	local note = if body or plain then middle else h - 24
	card.mark.Position = UDim2.fromOffset(left + 1, note + 7)
	card.note.Position, card.note.Size = UDim2.fromOffset(left + 17, note), UDim2.fromOffset(w - left - 25, 22)
	local wide, high = if body then 40 else w - 24, if body then h - 6 else h - 50
	card.icon.AnchorPoint = if body then Vector2.new(0.5, 1) else Vector2.new(1, 1)
	card.icon.Position = if body then UDim2.new(0, 26, 1, -3) else UDim2.new(1, -14, 1, -25)
	card.icon.Size = UDim2.fromOffset(wide, high)
end

-- Puts everything where it belongs on this screen, with what a finger can hit.
local function place(self: CombatShop)
	local screen = self.gui.AbsoluteSize
	self.scaled = MenuModel.scale(screen)
	self.scale.Scale = self.scaled
	local press, high = MenuModel.measure(screen, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		press = math.max(press, MenuModel.FINGER / self.scaled) -- here the cards are what gives way
	end
	self.press, self.top = press, TOP + press - MenuModel.PRESS
	self.tall = high - self.top
	local top, tall = self.top, self.tall
	self.canvas.Size = UDim2.fromOffset(WIDE, high)
	local x = 0
	for i, tab in self.tabs do
		tab.frame.Position, tab.frame.Size = UDim2.fromOffset(x, 4), UDim2.fromOffset(TABS[i], press)
		x += TABS[i] + 4
	end
	for i, purse in self.purses do
		purse.title.Position, purse.amount.Position = UDim2.fromOffset(444 + i * 90 - 90, 2), UDim2.fromOffset(444 + i * 90 - 90, 21)
	end
	self.leave.frame.Position, self.leave.frame.Size = UDim2.fromOffset(WIDE - 136, 4), UDim2.fromOffset(136, press)
	for i, choice in self.choices do
		local each = (SIDE - 2 * 4) / 3
		choice.frame.Position, choice.frame.Size = UDim2.fromOffset((i - 1) % 3 * (each + 4), top + (i - 1) // 3 * (press + 4)), UDim2.fromOffset(each, press)
	end
	self.banner.Position, self.instead.Position = UDim2.fromOffset(0, top), UDim2.fromOffset(0, top + 32)
	self.grip.Position, self.grip.Size = UDim2.fromOffset(STAGE, top), UDim2.fromOffset(PANEL - STAGE - GAP, tall - press - GAP - LINE)
	self.strike.frame.Position, self.strike.frame.Size = UDim2.fromOffset(STAGE + 4, high - press), UDim2.fromOffset(104, press)
	self.near.frame.Position, self.near.frame.Size = UDim2.fromOffset(STAGE + 116, high - press), UDim2.fromOffset(104, press)
	self.notice.Position = UDim2.fromOffset(STAGE + 4, high - press - GAP / 2 - LINE)
	self.panel.Position, self.panel.Size = UDim2.fromOffset(PANEL, top), UDim2.fromOffset(WIDE - PANEL, tall)
	local wide = WIDE - PANEL - 28
	for i, action in self.actions do -- the first at the very bottom
		action.frame.Position, action.frame.Size = UDim2.new(0, 14, 1, -14 - press - (i - 1) * (press + GAP)), UDim2.fromOffset(wide, press + 2)
	end
	for i, button in self.places do
		local each = (wide - (PLACES - 1) * 4) / PLACES
		button.frame.Position, button.frame.Size = UDim2.new(0, 14 + (i - 1) * (each + 4), 1, -14 - 2 * press - GAP), UDim2.fromOffset(each, press)
	end
	self.said.Position = UDim2.new(0, 14, 1, -14 - 2 * press - GAP - 48)
end

function CombatShop.new(parent: Instance, options: Options): CombatShop
	local shop: CombatShop
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatShop", false, 6, false
	gui.ZIndexBehavior, gui.ScreenInsets = Enum.ZIndexBehavior.Sibling, Enum.ScreenInsets.DeviceSafeInsets
	local dark = Look.box(gui, "Dark", UDim2.fromScale(-0.5, -0.5), UDim2.fromScale(2, 2), NIGHT, 1)
	dark.Active = true -- a press beside the page is not a blow
	local canvas = Look.box(gui, "Canvas", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDE, MenuModel.CANVAS.Y))
	canvas.AnchorPoint = Vector2.one / 2
	local function button(under: Instance, name: string, points: number, pressed: () -> ()): Look.Button
		return Look.button(under, name, UDim2.new(), UDim2.new(), points, pressed)
	end
	local model = ShopModel.new()

	local tabs: { Look.Button } = {}
	for i, tab in ShopModel.TABS do
		tabs[i] = button(canvas, `Tab{i}`, 19, function()
			model:open(tab.id)
			shop:sound("Pick")
		end)
	end
	local purses: { PurseView } = {}
	for i = 1, 2 do
		purses[i] = {
			title = Look.text(canvas, `Purse{i}`, UDim2.new(), UDim2.fromOffset(86, 20), 16, RIGHT),
			amount = Look.text(canvas, `Coins{i}`, UDim2.new(), UDim2.fromOffset(86, 24), 24, RIGHT),
		}
		purses[i].title.TextTransparency = 0.3
	end
	local choices: { Look.Button } = {}
	for i = 1, CHOICES do
		choices[i] = button(canvas, `Weapon{i}`, 18, function()
			local one = shop.view and shop.view.weapons[i]
			if one then
				model:of(one.id)
				shop:sound("Pick")
			end
		end)
	end
	local cards: { CardView } = {}
	for i = 1, ShopModel.CARDS do
		cards[i] = cardView(canvas, i, function()
			local one = shop.view and shop.view.cards[i]
			if one then
				model:choose(one.id)
				shop:sound("Pick")
			end
		end)
	end

	-- The body is turned by whoever drags across it.
	local grip = Instance.new("TextButton")
	grip.Name, grip.BackgroundTransparency, grip.Text, grip.AutoButtonColor, grip.Selectable = "Grip", 1, "", false, false
	grip.Parent = canvas
	local drag: InputObject?, last = nil, 0
	grip.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			drag, last = input, input.Position.X
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if drag and (input == drag or (drag.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
			options.turn((input.Position.X - last) * TURN)
			shop.handled = true
			last = input.Position.X
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input == drag then
			drag = nil
		end
	end)

	local panel = Look.box(canvas, "Panel", UDim2.new(), UDim2.new(), NIGHT, 0.12)
	Look.edge(panel, IRON, 1.5)
	local wide = WIDE - PANEL - 28
	local function text(name: string, y: number, height: number, points: number): TextLabel
		return Look.text(panel, name, UDim2.fromOffset(14, y), UDim2.fromOffset(wide, height), points, LEFT)
	end
	local function act(action: ShopModel.Action?)
		if action and action.press.kind == "pay" and action.press.pack then
			options.pay(action.press.pack)
			shop:sound("Press")
		elseif action then
			local ask = model:press(action.press, os.clock())
			shop:sound(if ask then "Press" else "Pick")
			if ask then
				options.ask(ask)
			end
		end
	end
	local actions: { Look.Button }, places: { Look.Button } = {}, {}
	for i = 1, ACTIONS do
		actions[i] = button(panel, `Action{i}`, 21, function()
			act(shop:action(i))
		end)
	end
	for i = 1, PLACES do
		places[i] = button(panel, `Place{i}`, 17, function()
			act(shop:carries(i))
		end)
	end
	local tasks: { TaskView } = {}
	for i = 1, TASKS do
		local frame = Look.box(panel, `Task{i}`, UDim2.fromOffset(14, 124 + (i - 1) * 46), UDim2.fromOffset(wide, 40))
		local bar = Look.box(frame, "Bar", UDim2.fromOffset(0, 28), UDim2.new(1, 0, 0, 5), IRON, 0.5)
		tasks[i] = {
			frame = frame, title = Look.text(frame, "Title", UDim2.new(), UDim2.fromOffset(wide - 56, 24), 17, LEFT),
			note = Look.text(frame, "Note", UDim2.fromOffset(wide - 56, 0), UDim2.fromOffset(56, 24), 17, RIGHT),
			bar = bar, fill = Look.box(bar, "Fill", UDim2.new(), UDim2.new(0, 0, 1, 0), BONE),
		}
	end

	shop = setmetatable({
		options = options, model = model, view = nil, open = false, held = false, dimmed = 0, tab = "", pricedAt = -math.huge, handled = false, ended = nil, goes = false, press = MenuModel.PRESS, tall = 320, top = TOP, scaled = 1,
		gui = gui, dark = dark, canvas = canvas, scale = Look.scaler(canvas), tabs = tabs, purses = purses,
		leave = button(canvas, "Back", 18, function()
			shop:back()
		end),
		choices = choices, cards = cards, icons = {}, banner = Look.text(canvas, "Banner", UDim2.new(), UDim2.fromOffset(SIDE, 34), 26, LEFT),
		instead = Look.text(canvas, "Instead", UDim2.new(), UDim2.fromOffset(SIDE, 22), 17, LEFT), empty = Look.text(canvas, "Empty", UDim2.new(), UDim2.fromOffset(SIDE, 30), 19, LEFT),
		grip = grip, strike = button(canvas, "Strike", 19, function()
			options.strike()
		end),
		near = button(canvas, "Near", 19, function()
			shop.held = not shop.held
			shop:sound("Pick")
		end),
		notice = Look.text(canvas, "Notice", UDim2.new(), UDim2.fromOffset(PANEL - STAGE - 2 * GAP, LINE), 16, Enum.TextXAlignment.Center),
		panel = panel, title = text("Title", 10, 34, 29), tier = text("Tier", 43, 22, 17), about = wrapped(text("About", 68, 40, 18)), source = wrapped(text("Source", 114, 38, 17)),
		said = wrapped(text("Said", 0, 40, 18)), actions = actions, places = places, today = text("Today", 98, 22, 17), tasks = tasks,
	} :: Fields, CombatShop)
	shop.source.TextTransparency, shop.today.TextTransparency = 0.35, 0.35
	shop.today.Text = "TODAY"
	shop.said.TextYAlignment = Enum.TextYAlignment.Bottom
	gui.Parent = parent
	local function fit()
		place(shop)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return shop
end

function CombatShop.sound(self: CombatShop, name: string)
	if self.options.play then
		self.options.play(name)
	end
end

-- Weapons are carried in places, and those buttons stand beside each other; everything else is one of the wide ones.
local function carrying(action: ShopModel.Action): boolean
	local ask = action.press.ask
	return ask ~= nil and ask.kind == "carry"
end
function CombatShop.carries(self: CombatShop, i: number): ShopModel.Action?
	local n = 0
	for _, action in if self.view then self.view.actions else {} do
		n += if carrying(action) then 1 else 0
		if n == i and carrying(action) then
			return action
		end
	end
	return nil
end
function CombatShop.action(self: CombatShop, i: number): ShopModel.Action?
	for _, action in if self.view then self.view.actions else {} do
		if not carrying(action) then
			i -= 1
			if i == 0 then
				return action
			end
		end
	end
	return nil
end

function CombatShop.receive(self: CombatShop, message: CounterModel.Message)
	self.model:receive(message, os.clock())
end

function CombatShop.set(self: CombatShop, open: boolean)
	if open == self.open then
		return
	end
	self.open, self.dimmed, self.tab, self.ended = open, 1, "", nil
	if open then
		self.options.ask({ kind = "account" })
	else
		GuiService.SelectedObject = nil
	end
end

-- The match is over: the shop says so. own: it was theirs, and the page about it waits, so the shop goes by itself then.
function CombatShop.over(self: CombatShop, own: boolean)
	if self.open then
		self.ended, self.goes = 0, own
	end
end

-- The player goes back to where they came from.
function CombatShop.back(self: CombatShop)
	if self.open then
		self:set(false)
		self.options.closed()
	end
end

-- Prices in Robux are asked of Roblox when somebody looks at the packs, each once in a while until there is an answer.
local AGAIN = 10 -- seconds
local function prices(self: CombatShop, now: number)
	local price = self.options.price
	if price and now >= self.pricedAt + AGAIN then
		for _, pack in self.model:unpriced() do
			self.pricedAt = now
			task.spawn(function()
				self.model.prices[pack.id] = price(pack) :: any
			end)
		end
	end
end

-- The pictures are worked out one in a frame, for each costs some milliseconds.
local function icon(self: CombatShop, card: CardView, says: ShopModel.Card, busy: boolean): boolean
	local tab = self.model.tab
	local key = if tab == "Look" then `Look/{self.model.weapon}/{says.id}` else `{tab}/{says.id}`
	if card.of ~= key then
		for _, child in card.icon:GetChildren() do
			child.Parent = nil
		end
		card.of = ""
		local frame = self.icons[key]
		if not frame then
			if busy then
				return true
			end
			busy = true
			frame = Look.box(card.icon, "Picture", UDim2.new(), UDim2.new())
			local picture = pictureOf(tab, self.model.weapon, says.id)
			if picture then
				draw(frame, picture)
			end
			self.icons[key] = frame
		end
		frame.Parent = card.icon
		card.of, card.faint = key, false
		local shape = frame:GetAttribute("Shape")
		if type(shape) == "number" then
			local room = Vector2.new(card.icon.Size.X.Offset, card.icon.Size.Y.Offset)
			local wide = math.min(room.X, room.Y * shape)
			local at = card.icon.AnchorPoint
			frame.AnchorPoint, frame.Position, frame.Size = at, UDim2.fromScale(at.X, at.Y), UDim2.fromOffset(wide, wide / shape)
		end
	end
	local faint = says.state == "Beyond" or says.state == "Closed"
	local frame = self.icons[key]
	if frame and frame:GetAttribute("Faint") ~= faint then
		frame:SetAttribute("Faint", faint)
		for _, cell in frame:GetChildren() do
			(cell :: Frame).BackgroundTransparency = if faint then 0.5 else 0
		end
	end
	return busy
end

local function showCard(card: CardView, says: ShopModel.Card)
	Look.show(card.button, "", true, says.on, false)
	local state, b = says.state, card.button.frame
	local faint = state == "Beyond" or state == "Closed"
	local lit = if card.button.over then 0.08 else 0
	b.BackgroundColor3 = NIGHT:Lerp(if state == "Worn" then EMBER else BONE, (if state == "Worn" then 0.3 elseif state == "Yours" then 0.2 else 0) + lit)
	b.BackgroundTransparency = if faint then 0.3 else 0.08
	card.button.mark.Visible = false
	card.button.edge.Color, card.button.edge.Thickness = if says.on then BONE else IRON, if says.on then 3 else 1.5
	card.title.Text, card.note.Text = says.title, says.note
	card.title.TextTransparency, card.note.TextTransparency = if faint then 0.3 else 0, if faint then 0.3 else 0
	local color = if state == "Worn" then EMBER elseif faint then IRON:Lerp(BONE, 0.3) else BONE
	card.note.TextColor3 = if state == "Worn" then EMBER:Lerp(BONE, 0.25) else BONE
	card.mark.Visible = state ~= "Closed"
	if state == "Closed" then
		card.note.Position = card.title.Position + UDim2.fromOffset(0, 21)
	end
	card.mark.BackgroundColor3, card.mark.BackgroundTransparency, card.ring.Color = color, if state == "Worn" or state == "Yours" then 0 else 1, color
	card.band.Visible = says.epic
end

local function showCards(self: CombatShop, view: ShopModel.View)
	local tab, top = self.model.tab, self.top
	local chooses = #view.weapons > 0
	for i, choice in self.choices do
		local one = view.weapons[i]
		choice.frame.Visible = one ~= nil
		if one then
			Look.show(choice, string.upper(one.title), true, one.on, false)
		end
	end
	if chooses then
		top += math.ceil(#view.weapons / 3) * (self.press + 4) + 6
	end
	self.banner.Text, self.instead.Text = string.upper(view.banner), view.instead
	top += if view.banner ~= "" then 60 else 0
	self.empty.Text = view.empty
	local body, plain = tab == "Body", tab == "Emote" or tab == "Coins"
	local rows = math.max(1, math.ceil(#view.cards / 2))
	local room = self.top + self.tall - top
	local high = math.min((room - (rows - 1) * GAP) / rows, if body then 58 elseif plain then 56 else 84)
	high = if body then math.min(high, (self.tall - 5 * GAP) / 6) else high -- as many as there will be: they do not move for a new one
	self.empty.Position = UDim2.fromOffset(0, if #view.cards == 0 then top else top + rows * (high + GAP))
	local wide = (SIDE - GAP) / 2
	local busy = false
	for i, card in self.cards do
		local says = view.cards[i]
		card.button.frame.Visible = says ~= nil
		if says then
			placeCard(card, (i - 1) % 2 * (wide + GAP), top + (i - 1) // 2 * (high + GAP), wide, high, body, plain)
			showCard(card, says)
			busy = icon(self, card, says, busy)
		end
	end
end

local function showPanel(self: CombatShop, view: ShopModel.View)
	local sure, coins = view.sure, self.model.tab == "Coins"
	self.panel.Visible = view.title ~= ""
	self.title.Text = if sure then sure.title else string.upper(view.title)
	self.title.TextSize = if sure then 24 else 29
	self.tier.Text = if sure then "" else string.upper(view.tier)
	self.tier.TextColor3 = if view.epic then DUSK:Lerp(BONE, 0.25) else BONE:Lerp(IRON, 0.5)
	self.about.Text = if sure then sure.below else view.about
	self.about.Position = UDim2.fromOffset(14, if sure or coins then 46 else 68)
	self.source.Text = if sure or coins then "" else view.source
	self.said.Text = view.said
	self.said.TextColor3 = if view.grave then EMBER else BONE
	local n = 0
	for i, button in self.actions do
		local action = self:action(i)
		button.frame.Visible = action ~= nil
		if action then
			n += 1
			Look.show(button, string.upper(action.text), action.can, action.on, action.loud)
		end
	end
	local carried = self:carries(1) ~= nil
	for i, button in self.places do
		local action = self:carries(i)
		button.frame.Visible = action ~= nil
		if action then
			Look.show(button, string.upper(action.text), action.can, action.on, false)
			button.frame.Position = UDim2.new(0, button.frame.Position.X.Offset, 1, -14 - self.press - (if n > 0 then self.press + GAP else 0))
		end
	end
	local rows = n + if carried then 1 else 0
	self.said.Position = UDim2.new(0, 14, 1, -14 - rows * (self.press + GAP) - 40)
	self.today.Visible = #view.tasks > 0
	for i, task in self.tasks do
		local says = view.tasks[i]
		task.frame.Visible = says ~= nil
		if says then
			task.title.Text, task.note.Text = says.title, says.note
			task.note.TextColor3 = if says.done then EMBER else BONE
			task.fill.Size, task.fill.BackgroundColor3 = UDim2.fromScale(says.share, 1), if says.done then EMBER else BONE
		end
	end
end

-- What a gamepad begins with on this tab: the card that is chosen.
local function select(self: CombatShop, view: ShopModel.View)
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad then
		return
	end
	local object: GuiObject = self.leave.frame
	for i, card in view.cards do
		object = if card.on then self.cards[i].button.frame else object
	end
	GuiService.SelectedObject = object
end

-- Where on the screen what is shown stands, in pixels from its middle, how high it may be, and how far to the right it may go.
function CombatShop.window(self: CombatShop): (Vector2, number, number)
	local alone = self.model.tab == "Look" and not self.held -- a weapon by itself stands upright
	local x, high = (STAGE + PANEL - GAP) / 2 - (if alone then 0 else BESIDE), self.tall - self.press - GAP - LINE
	local middle = Vector2.new(x - WIDE / 2, self.top + high / 2 - self.canvas.Size.Y.Offset / 2)
	-- the page keeps clear of a notch, the picture behind it does not
	local free, whole = GuiService:GetInsetArea(self.gui.ScreenInsets), GuiService:GetInsetArea(Enum.ScreenInsets.None)
	return middle * self.scaled + (free.Min + free.Max - whole.Min - whole.Max) / 2, high * self.scaled, (PANEL - GAP - x) * self.scaled
end

-- Each frame. resting: the player is in no match that has begun. Returns what is to be seen on the stage; nil: the page is shut.
function CombatShop.frame(self: CombatShop, resting: boolean, dt: number): ShopModel.Shown?
	local now = os.clock()
	local ask = self.model:step(now)
	if ask then
		self.options.ask(ask)
	end
	local ended = self.ended
	if ended then
		ended += dt
		self.ended = if ended < OVER or self.goes then ended else nil
		if self.goes and ended >= GOES and not self.model.sure and not self.model.asking then -- not under a purchase
			self:set(false)
		end
	end
	self.dimmed = math.max(0, self.dimmed - FADE * dt)
	self.gui.Enabled = self.open or self.dimmed > 0
	self.canvas.Visible, self.dark.Active = self.open, self.open
	self.dark.BackgroundTransparency = 1 - self.dimmed
	if not self.open then
		self.view = nil
		return nil
	end
	prices(self, now)
	local view = self.model:view(resting, now)
	self.view = view
	for i, tab in view.tabs do
		Look.show(self.tabs[i], string.upper(tab.title), true, tab.on, false)
	end
	for i, purse in self.purses do
		local says = view.purses and view.purses[i]
		purse.title.Visible, purse.amount.Visible = says ~= nil, says ~= nil
		if says then
			purse.title.Text, purse.amount.Text = string.upper(says.title), says.amount
		end
	end
	local key = if self.options.key then self.options.key() else nil
	Look.show(self.leave, "Back" .. (if key and key ~= "" then `  {key}` else ""), true, false, false)
	showCards(self, view)
	showPanel(self, view)
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	self.notice.TextColor3 = if ended then EMBER else BONE
	self.notice.Text = if ended then "The match is over" elseif view.brief ~= "" then view.brief elseif self.handled then "" elseif pad then "The right stick turns it" else "Drag to turn it"
	self.notice.TextTransparency = if ended or view.brief ~= "" then 0 else 0.35
	local look = self.model.tab == "Look"
	self.near.frame.Visible, self.strike.frame.Visible = look, not look or self.held
	Look.show(self.near, if self.held then "CLOSE UP" else "IN HAND", true, false, false)
	Look.show(self.strike, "STRIKE", true, false, false)
	self.strike.frame.Position = UDim2.fromOffset(if look then STAGE + 4 else STAGE + 60, self.strike.frame.Position.Y.Offset)
	self.near.frame.Position = UDim2.fromOffset(if self.held then STAGE + 116 else STAGE + 60, self.near.frame.Position.Y.Offset)
	-- a gamepad always has something selected, also when what it had is gone
	local selected = GuiService.SelectedObject
	if self.tab ~= self.model.tab or (pad and not (selected and selected.Visible and selected:IsDescendantOf(self.canvas))) then
		self.tab = self.model.tab
		select(self, view)
	end
	return self.model:shown(self.held)
end

return CombatShop
