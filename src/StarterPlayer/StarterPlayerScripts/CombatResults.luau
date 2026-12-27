--!strict
-- What became of a match (MenuModel.results): how far it went in one large line, the numbers beside it, who did what below,
-- and what to do next. Whoever was alone gets the numbers large instead of a table with one line.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local MenuModel = require(ReplicatedStorage.VoxelNet.MenuModel)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Look = require(script.Parent.Look)

local BONE, EMBER, IRON, NIGHT = Look.BONE, Look.EMBER, Look.IRON, Look.NIGHT
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local WIDE, HIGH = MenuModel.CANVAS.X, MenuModel.CANVAS.Y
local LINE = 520 -- the one about coins, beside a table
local FIGURES, COLUMNS = 6, 5
local ROW, FIRST = 24.5, 122 -- height of a line of the table, and where the first one stands
local COLUMN = 80 -- width of one
local DARK, DIM = 0.34, 7 -- transparency of what lies over the arena, and how fast it comes, per second
local STEP = 0.07 -- seconds between two lines that appear

type FigureView = { frame: Frame, value: TextLabel, title: TextLabel }
type RowView = { frame: Frame, mark: Frame, name: TextLabel, note: TextLabel, cells: { TextLabel } }
export type Options = { ask: (ask: SessionModel.Ask) -> (), play: ((sound: string) -> ())? }
type Fields = {
	options: Options, gui: ScreenGui, dark: Frame, canvas: Frame, scale: UIScale, title: TextLabel, below: TextLabel, record: TextLabel, coins: TextLabel, for_: TextLabel, -- what it has paid, and for what
	figures: { FigureView }, plate: Frame, heads: { TextLabel }, rows: { RowView }, clock: TextLabel, why: TextLabel, actions: { Look.Button },
	result: MenuModel.Result?, open: boolean, since: number, shown: number, told: string, toldFor: number,
}
local CombatResults = {}
CombatResults.__index = CombatResults
export type CombatResults = typeof(setmetatable({} :: Fields, CombatResults))

function CombatResults.new(parent: Instance, options: Options): CombatResults
	local self: CombatResults
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatResults", false, 4, false
	gui.ZIndexBehavior, gui.ScreenInsets = Enum.ZIndexBehavior.Sibling, Enum.ScreenInsets.DeviceSafeInsets
	local dark = Look.box(gui, "Dark", UDim2.fromScale(-0.5, -0.5), UDim2.fromScale(2, 2), NIGHT, 1)
	dark.Active = true
	local canvas = Look.box(gui, "Canvas", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(WIDE, HIGH))
	canvas.AnchorPoint = Vector2.one / 2

	local figures: { FigureView } = {}
	for i = 1, FIGURES do
		local frame = Look.box(canvas, `Figure{i}`, UDim2.new(), UDim2.fromOffset(100, 60))
		figures[i] = { frame = frame, value = Look.text(frame, "Value", UDim2.new(), UDim2.new(), 34, RIGHT), title = Look.text(frame, "Title", UDim2.new(), UDim2.new(), 16, RIGHT) }
		figures[i].title.TextTransparency = 0.3
	end
	local plate = Look.box(canvas, "Table", UDim2.fromOffset(0, FIRST - 26), UDim2.fromOffset(WIDE, 26), NIGHT, 0.3)
	local heads: { TextLabel }, rows: { RowView } = {}, {}
	for k = 1, COLUMNS do
		heads[k] = Look.text(plate, `Head{k}`, UDim2.fromOffset(WIDE - 14 - (COLUMNS - k + 1) * COLUMN, 0), UDim2.fromOffset(COLUMN, 26), 16, RIGHT)
		heads[k].TextTransparency = 0.3
	end
	for i = 1, MenuModel.SEATS do
		local frame = Look.box(plate, `Row{i}`, UDim2.fromOffset(0, 26 + (i - 1) * ROW), UDim2.fromOffset(WIDE, ROW - 2), BONE, 0.92)
		local cells: { TextLabel } = {}
		for k = 1, COLUMNS do
			cells[k] = Look.text(frame, `Cell{k}`, UDim2.fromOffset(WIDE - 14 - (COLUMNS - k + 1) * COLUMN, 0), UDim2.new(0, COLUMN, 1, 0), 19, RIGHT)
		end
		local name = Look.text(frame, "Name", UDim2.fromOffset(16, 0), UDim2.new(0, 250, 1, 0), 19, LEFT)
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local note = Look.text(frame, "Note", UDim2.fromOffset(274, 0), UDim2.new(0, WIDE - 14 - COLUMNS * COLUMN - 274, 1, 0), 16, LEFT) -- of whoever went early
		rows[i] = { frame = frame, mark = Look.box(frame, "Mark", UDim2.new(), UDim2.new(0, 4, 1, 0), EMBER), name = name, note = note, cells = cells }
	end
	local actions: { Look.Button } = {}
	for i = 1, 2 do
		actions[i] = Look.button(canvas, `Action{i}`, UDim2.new(), UDim2.fromOffset(190, 42), 22, function()
			local act = self.result and self.result.actions[i]
			if act then
				if options.play then
					options.play("Press")
				end
				options.ask(act.ask)
			end
		end)
	end
	local below, record, why = Look.text(canvas, "Below", UDim2.fromOffset(2, 62), UDim2.fromOffset(400, 24), 19, LEFT), Look.text(canvas, "Record", UDim2.new(), UDim2.fromOffset(300, 24), 19, LEFT), Look.text(canvas, "Why", UDim2.new(0, 150, 1, -34), UDim2.fromOffset(248, 22), 17, RIGHT)
	record.TextColor3, why.TextColor3, below.TextTransparency = EMBER, EMBER, 0.15
	local clock = Look.text(canvas, "Clock", UDim2.new(0, 2, 1, -34), UDim2.fromOffset(150, 22), 17, LEFT)
	clock.TextTransparency = 0.3
	local coins, for_ = Look.text(canvas, "Coins", UDim2.new(), UDim2.new(), 19, LEFT), Look.text(canvas, "For", UDim2.new(), UDim2.new(), 17, LEFT)
	for_.TextTransparency = 0.25
	self = setmetatable({
		options = options, gui = gui, dark = dark, canvas = canvas, scale = Look.scaler(canvas),
		title = Look.text(canvas, "Title", UDim2.fromOffset(0, 0), UDim2.fromOffset(500, 62), 58, LEFT), below = below, record = record, coins = coins, for_ = for_,
		figures = figures, plate = plate, heads = heads, rows = rows, clock = clock, why = why, actions = actions,
		result = nil, open = false, since = 0, shown = 0, told = "", toldFor = 0,
	} :: Fields, CombatResults)
	self.title.TextTruncate = Enum.TextTruncate.AtEnd
	gui.Parent = parent
	local function fit()
		self.scale.Scale = MenuModel.scale(gui.AbsoluteSize)
		local press, high = MenuModel.measure(gui.AbsoluteSize, UserInputService.PreferredInput == Enum.PreferredInput.Touch)
		canvas.Size = UDim2.fromOffset(WIDE, high)
		for i, button in actions do
			button.frame.Position, button.frame.Size = UDim2.new(0, WIDE - i * 196 + 6, 1, -4 - press), UDim2.fromOffset(190, press + 2)
		end
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(fit)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return self
end

function CombatResults.refused(self: CombatResults, why: string)
	self.told, self.toldFor = SessionModel.REASONS[why] or "", 3
end

local function appear(self: CombatResults, order: number): number
	return if GuiService.ReducedMotionEnabled then 1 else math.clamp((self.since - 0.25 - order * STEP) / 0.2, 0, 1)
end

-- Each frame. result: nil as long as there is none to show. earned, parts, less: Earned.lines.
function CombatResults.frame(self: CombatResults, result: MenuModel.Result?, earned: string, parts: string, less: string, dt: number)
	self.result = result
	if (result ~= nil) ~= self.open then
		self.open = result ~= nil
		self.since, self.toldFor = 0, 0
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = if result and result.actions[1] then self.actions[1].frame else nil
		end
	end
	self.since += dt
	self.toldFor -= dt
	self.shown += ((if result then 1 else 0) - self.shown) * (1 - math.exp(-DIM * dt))
	self.gui.Enabled = result ~= nil or self.shown > 0.02
	self.canvas.Visible, self.dark.Active = result ~= nil, result ~= nil
	self.dark.BackgroundTransparency = 1 - (1 - DARK) * self.shown
	if not result then
		return
	end
	self.title.Text, self.below.Text = string.upper(result.title), result.below
	self.title.TextColor3 = if result.grave then EMBER else BONE
	self.record.Text = result.record or ""

	local alone = #result.rows == 0
	for i, view in self.figures do
		local says = result.figures[i]
		view.frame.Visible = says ~= nil and appear(self, i) > 0
		if says then
			view.value.Text, view.title.Text = says.value, says.title
			view.value.TextTransparency, view.title.TextTransparency = 1 - appear(self, i), 1 - 0.7 * appear(self, i)
			local align = if alone then LEFT else RIGHT
			view.value.TextXAlignment, view.title.TextXAlignment = align, align
			-- side by side: large in the middle, or small beside the title
			local each = if alone then WIDE / #result.figures else 98
			view.frame.Position = if alone then UDim2.fromOffset((i - 1) * each + 2, 140) else UDim2.fromOffset(WIDE - 14 - (#result.figures - i + 1) * each, 8)
			view.frame.Size = UDim2.fromOffset(each - 4, if alone then 110 else 60)
			view.value.TextSize, view.title.TextSize = if alone then (if #result.figures > 4 then 62 else 78) else 36, if alone then 20 else 16
			view.value.Size, view.title.Size = UDim2.new(1, 0, 0, if alone then 80 else 38), UDim2.new(1, 0, 0, if alone then 24 else 20)
			view.title.Position = UDim2.fromOffset(0, if alone then 82 else 38)
		end
	end
	self.record.Position = if alone then UDim2.fromOffset(2, 278) else UDim2.fromOffset(240, 62)

	-- Beside a table there is one line for all of it: how much, and why not more; for what is said to those who stood alone.
	local both = if earned ~= "" and less ~= "" then `{earned}. {less}` else earned .. less
	self.coins.Text, self.for_.Text = if alone then earned else "", if not alone then both elseif less ~= "" then less else parts
	local wide = if earned == "" then 0 else 130
	self.coins.Position, self.coins.Size = UDim2.fromOffset(2, 302), UDim2.fromOffset(wide, 24)
	self.for_.Position = if alone then UDim2.fromOffset(2 + wide, 302) else UDim2.fromOffset(WIDE - 14 - LINE, 70)
	self.for_.Size, self.for_.TextXAlignment = UDim2.fromOffset(if alone then WIDE - wide - 16 else LINE, 24), if alone then LEFT else RIGHT

	self.plate.Visible = not alone
	for k, head in self.heads do
		head.Text = result.columns[k - COLUMNS + #result.columns] or ""
	end
	for i, view in self.rows do
		local row, there = result.rows[i], appear(self, 3 + i)
		view.frame.Visible = row ~= nil and there > 0
		if row then
			view.frame.BackgroundTransparency = 1 - (if row.own then 0.2 else 0.07) * there
			view.mark.Visible = row.first
			view.name.Text, view.name.TextTransparency = row.name, 1 - there
			view.note.Text, view.note.TextTransparency = row.note, 1 - 0.65 * there
			view.name.TextColor3 = if row.own then BONE else BONE:Lerp(IRON, 0.3)
			for k, cell in view.cells do
				cell.Text, cell.TextTransparency = row.cells[k - COLUMNS + #row.cells] or "", 1 - there
				cell.TextColor3 = view.name.TextColor3
			end
		end
	end
	local why = if self.toldFor > 0 then self.told else ""
	for i, button in self.actions do
		local act = result.actions[i]
		button.frame.Visible = act ~= nil
		if act then
			Look.show(button, string.upper(act.text), act.can, false, act.loud)
			why = if why == "" and not act.can then act.why else why
		end
	end
	self.why.Text = why
	self.clock.Text = if result.clock then `The hall in {result.clock}` else ""
end

return CombatResults
