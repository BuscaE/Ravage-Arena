--!strict
-- A duel that somebody offers this player, and the one this player has offered: one line each, with what can be pressed about it. It
-- stands where nothing can be pressed: over the title of the menu, or in the shop above the figure. There is no fight it could lie
-- over: nobody can be asked while others have the arena. MenuModel.offers says what is in it, the server what becomes of it.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local VoxelNet = ReplicatedStorage:WaitForChild("VoxelNet")
local MenuModel = require(VoxelNet.MenuModel)
local SessionModel = require(VoxelNet.SessionModel)
local Look = require(script.Parent.Look)

local EMBER, NIGHT = Look.EMBER, Look.NIGHT
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local WIDE, EDGE, GAP = 552, 4, 4 -- points of the menu's canvas; the way into the shop begins at 560
local NO, YES = 104, 124 -- widths of the two buttons
local SHOP = { x = 340, y = 52, wide = 224, words = 52 } -- between its cards and its panel; words: how high they stand above the buttons
local LINES = 3 -- one that asks, one that is asked, and what became of the last one
local AWARE = 0.6 -- seconds after which a line can be pressed: it may have come under a finger that was after something else
local SAID = 4 -- seconds that is to be read what became of it

export type Options = {
	ask: (ask: SessionModel.Ask) -> (),
	play: ((sound: string) -> ())?, -- Asked, Pick or Press
	key: (() -> string?)?, -- what opens the menu on this device; on a gamepad it leads here first
}
type Line = { frame: Frame, name: TextLabel, says: TextLabel, clock: TextLabel, no: Look.Button, yes: Look.Button, offer: MenuModel.Offer?, of: string, since: number }
type Fields = {
	options: Options, gui: ScreenGui, canvas: Frame, scale: UIScale, lines: { Line }, press: number,
	shop: boolean, -- where they stand
	mine: { who: number, name: string }?, -- whom this player has asked, as long as that waits
	back: boolean, -- it is this player who has taken it back
	told: { name: string, says: string, left: number }?,
	before: GuiObject?, -- what a gamepad had selected before it came here
}
local CombatOffer = {}
CombatOffer.__index = CombatOffer
export type CombatOffer = typeof(setmetatable({} :: Fields, CombatOffer))

local function lineView(self: () -> CombatOffer, parent: Instance, i: number): Line
	local frame = Look.box(parent, `Line{i}`, UDim2.new(), UDim2.fromOffset(WIDE, 52), NIGHT, 0.04)
	frame.Active = true
	Look.edge(frame, EMBER, 1.5)
	local line: Line
	local function pressed(yes: boolean)
		local offer = line.offer
		local ask = if not offer then nil elseif yes then offer.yes else offer.no
		if offer and ask then
			self():answer(offer, ask)
		end
	end
	line = {
		frame = frame, name = Look.text(frame, "Name", UDim2.new(), UDim2.new(), 21, LEFT), says = Look.text(frame, "Says", UDim2.new(), UDim2.new(), 16, LEFT),
		clock = Look.text(frame, "Clock", UDim2.new(), UDim2.fromOffset(34, 30), 24, RIGHT),
		no = Look.button(frame, "No", UDim2.new(), UDim2.new(), 20, function()
			pressed(false)
		end),
		yes = Look.button(frame, "Yes", UDim2.new(), UDim2.new(), 20, function()
			pressed(true)
		end),
		offer = nil :: MenuModel.Offer?, of = "", since = 0,
	}
	line.name.TextTruncate, line.says.TextTransparency = Enum.TextTruncate.AtEnd, 0.15
	frame.Visible = false
	return line
end

-- Puts everything where it belongs on this screen. Lines lie in the points of what is behind them.
local function place(self: CombatOffer)
	local screen = self.gui.AbsoluteSize
	local press, high = MenuModel.measure(screen, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	local shop, tall = self.shop, press + 2 * EDGE + (if self.shop then SHOP.words else 0)
	local wide = if shop then SHOP.wide else WIDE
	self.press, self.scale.Scale = press, MenuModel.scale(screen)
	self.canvas.Size = UDim2.fromOffset(MenuModel.CANVAS.X, high)
	for i, line in self.lines do
		local alone = not (line.offer and line.offer.yes)
		local yes = if shop then (wide - 2 * EDGE - GAP) / 2 else YES
		local no = if not shop then NO elseif alone then wide - 2 * EDGE else yes
		local x = if shop then EDGE else wide - EDGE - no - (if alone then 0 else YES + GAP)
		local y = tall - EDGE - press
		local words = if shop then wide - 14 - 44 else WIDE - NO - YES - 2 * GAP - EDGE - 44 - 14
		line.frame.Position = UDim2.fromOffset(if shop then SHOP.x else 0, (if shop then SHOP.y + press - MenuModel.PRESS else 0) + (i - 1) * (tall + GAP))
		line.frame.Size = UDim2.fromOffset(wide, tall)
		line.name.Position, line.name.Size = UDim2.fromOffset(14, 4), UDim2.fromOffset(words, 24)
		line.says.Position, line.says.Size = UDim2.fromOffset(14, 27), UDim2.fromOffset(if shop then wide - 20 else words, 20)
		line.clock.Position = if shop then UDim2.fromOffset(wide - 14 - 34, 1) else UDim2.fromOffset(x - 44, tall / 2 - 15)
		line.no.frame.Position, line.no.frame.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(no, press)
		line.yes.frame.Position, line.yes.frame.Size = UDim2.fromOffset(wide - EDGE - yes, y), UDim2.fromOffset(yes, press)
	end
end

function CombatOffer.new(parent: Instance, options: Options): CombatOffer
	local offers: CombatOffer
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatOffer", false, 7, false
	gui.ZIndexBehavior, gui.ScreenInsets = Enum.ZIndexBehavior.Sibling, Enum.ScreenInsets.DeviceSafeInsets
	local canvas = Look.box(gui, "Canvas", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(MenuModel.CANVAS.X, MenuModel.CANVAS.Y))
	canvas.AnchorPoint = Vector2.one / 2
	local lines: { Line } = {}
	for i = 1, LINES do
		lines[i] = lineView(function()
			return offers
		end, canvas, i)
	end
	offers = setmetatable({
		options = options, gui = gui, canvas = canvas, scale = Look.scaler(canvas), lines = lines, press = MenuModel.PRESS, shop = false,
		mine = nil, back = false, told = nil, before = nil,
	} :: Fields, CombatOffer)
	gui.Parent = parent
	local function fit()
		place(offers)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return offers
end

local function sound(self: CombatOffer, name: string)
	if self.options.play then
		self.options.play(name)
	end
end

function CombatOffer.answer(self: CombatOffer, offer: MenuModel.Offer, ask: SessionModel.Ask)
	self.back = self.back or offer.mine
	sound(self, "Press")
	self.options.ask(ask)
end

-- Whether the pointer is on something here that can be pressed: then a click is no blow.
function CombatOffer.over(self: CombatOffer): boolean
	for _, line in self.lines do
		if self.gui.Enabled and line.frame.Visible and ((line.no.over and line.no.frame.Visible) or (line.yes.over and line.yes.frame.Visible)) then
			return true
		end
	end
	return false
end

-- A gamepad comes here with the key of the menu, and goes back to what it had when nothing is left to answer. False: there is
-- nothing, or it is here already.
function CombatOffer.take(self: CombatOffer): boolean
	local line, now = self.lines[1], GuiService.SelectedObject
	if UserInputService.PreferredInput ~= Enum.PreferredInput.Gamepad or not self.gui.Enabled or not line.offer or not line.no.can
		or (now and now:IsDescendantOf(self.canvas)) then
		return false
	end
	self.before = now
	GuiService.SelectedObject = line.no.frame -- the one that costs nothing
	return true
end

-- What became of the one this player has asked. A No and an offer that has run out are the same: nobody is shown up.
local function follow(self: CombatOffer, state: SessionModel.State?, me: number, now: number, offers: { MenuModel.Offer })
	local was, mine = self.mine, nil :: { who: number, name: string }?
	for _, offer in offers do
		mine = if offer.mine then { who = offer.who, name = offer.name } else mine
	end
	if was and state and not (mine and mine.who == was.who) then
		if not self.back and (SessionModel.duels(state, me, now)) then -- else it has begun, or there is nothing to begin any more
			self.told = { name = was.name, says = if SessionModel.person(state, was.who) then "would rather not just now" else "has gone", left = SAID }
			sound(self, "Pick")
		end
		self.back = false
	end
	self.mine = mine
end

-- Each frame. state: nil as long as there is nothing that could be offered, or it is not to be shown. shop: that is open.
function CombatOffer.frame(self: CombatOffer, state: SessionModel.State?, me: number, now: number, dt: number, shop: boolean?)
	local moved = self.shop ~= (shop == true)
	self.shop = shop == true
	local offers = if state then MenuModel.offers(state, me, now) else {}
	follow(self, state, me, now, offers)
	local told = self.told
	if told then
		told.left -= dt
		self.told = if told.left > 0 and state then told else nil
	end
	local pad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	local key = if pad and self.options.key then self.options.key() else nil
	local any = false
	for i, line in self.lines do
		local offer = offers[i]
		local last = if i == #offers + 1 then self.told else nil
		local of = if offer then `{offer.who} {offer.mine}` elseif last then "told" else ""
		if of ~= line.of then
			line.of, line.since, moved = of, 0, true
			if offer and not offer.mine then
				sound(self, "Asked")
			end
		end
		line.since += dt
		line.offer, line.frame.Visible = offer, of ~= ""
		any = any or of ~= ""
		line.no.frame.Visible, line.yes.frame.Visible = offer ~= nil, offer ~= nil and offer.yes ~= nil
		if offer then
			local aware = line.since >= AWARE
			line.name.Text = string.upper(offer.name)
			line.says.Text = offer.says .. (if key and key ~= "" and i == 1 then `  ({key})` else "")
			line.clock.Text = tostring(offer.seconds)
			Look.show(line.no, if offer.mine then "TAKE BACK" else "REFUSE", aware, false, false)
			Look.show(line.yes, "ACCEPT", aware and offer.can, false, true)
		elseif last then
			line.name.Text, line.says.Text, line.clock.Text = string.upper(last.name), last.says, ""
		end
	end
	if moved then
		place(self)
	end
	self.gui.Enabled = any
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(self.canvas) and not Look.seen(selected) then
		GuiService.SelectedObject = if Look.seen(self.before) then self.before else nil
		self.before = nil
	end
end

return CombatOffer
