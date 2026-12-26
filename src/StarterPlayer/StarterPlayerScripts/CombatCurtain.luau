--!strict
-- While the arena changes a gate falls over the whole screen. On it stands which arena comes next, as soon as that is known,
-- and it rises when the own body stands there. What happens behind it (bodies vanish, everybody is put elsewhere) is not seen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local MenuModel = require(ReplicatedStorage.VoxelNet.MenuModel)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Look = require(script.Parent.Look)

local BONE, EMBER, IRON, NIGHT = Look.BONE, Look.EMBER, Look.IRON, Look.NIGHT
local LEFT = Enum.TextXAlignment.Left
local FALL, RISE = 0.38, 0.8 -- seconds
local TEETH = 0.09 -- how far the points of the bars stand out below it, in heights of the screen
local BARS = 13
local HOLD = 1.6 -- seconds for which the name can be read at least
local LIMIT = 6 -- seconds after the change at which it rises whatever is missing
local STEP = 0.07 -- seconds between two lines of the plan

type Fields = {
	gui: ScreenGui, gate: Frame, scale: UIScale, note: TextLabel, title: TextLabel, below: TextLabel, line: Frame, plan: Frame, lines: { Frame },
	play: ((sound: string) -> ())?,
	changing: boolean, was: string, known: number?, -- the arena it fell on, and seconds for which the next one stands there
	over: number, -- seconds since the change is through
	at: number, speed: number, -- 0: up and out of sight, 1: down
}
local CombatCurtain = {}
CombatCurtain.__index = CombatCurtain
export type CombatCurtain = typeof(setmetatable({} :: Fields, CombatCurtain))

-- play: Fall or Rise.
function CombatCurtain.new(parent: Instance, play: ((sound: string) -> ())?): CombatCurtain
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "CombatCurtain", false, 8, false
	gui.ZIndexBehavior, gui.ScreenInsets = Enum.ZIndexBehavior.Sibling, Enum.ScreenInsets.None
	local gate = Look.box(gui, "Gate", UDim2.fromScale(0, -1 - TEETH), UDim2.fromScale(1, 1), NIGHT, 0)
	gate.Active = true
	local iron = NIGHT:Lerp(IRON, 0.32)
	for i = 1, BARS do
		local x = (i - 0.5) / BARS
		Look.box(gate, `Bar{i}`, UDim2.new(x, -5, 0, 0), UDim2.new(0, 10, 1 + TEETH, -12), iron, 0)
		local point = Look.box(gate, `Point{i}`, UDim2.new(x, 0, 1 + TEETH, -12), UDim2.fromOffset(16, 16), iron, 0)
		point.AnchorPoint, point.Rotation = Vector2.one / 2, 45
	end
	for i, y in { 0.13, 0.87 } do
		Look.box(gate, `Cross{i}`, UDim2.new(0, 0, y, -7), UDim2.new(1, 0, 0, 14), iron, 0)
	end
	local canvas = Look.box(gate, "Canvas", UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(700, 200), NIGHT, 0.04)
	canvas.AnchorPoint = Vector2.one / 2
	local plan = Look.box(canvas, "Plan", UDim2.fromOffset(20, 20), UDim2.fromOffset(160, 160))
	local note = Look.text(canvas, "Note", UDim2.fromOffset(214, 24), UDim2.fromOffset(470, 24), 21, LEFT)
	note.TextColor3 = EMBER
	local self: CombatCurtain = setmetatable({
		gui = gui, gate = gate, scale = Look.scaler(canvas), note = note, plan = plan, lines = {},
		title = Look.text(canvas, "Title", UDim2.fromOffset(212, 50), UDim2.fromOffset(480, 66), 62, LEFT),
		below = Look.text(canvas, "Below", UDim2.fromOffset(214, 130), UDim2.fromOffset(470, 34), 28, LEFT),
		line = Look.box(canvas, "Line", UDim2.fromOffset(214, 121), UDim2.fromOffset(0, 3), BONE, 0.3),
		play = play, changing = false, was = "", known = nil, over = 0, at = 0, speed = 0,
	} :: Fields, CombatCurtain)
	gui.Parent = parent
	local function fit()
		self.scale.Scale = MenuModel.scale(gui.AbsoluteSize)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return self
end

-- Whether nothing of the arena is to be seen.
function CombatCurtain.shut(self: CombatCurtain): boolean
	return self.at >= 1
end

local function sound(self: CombatCurtain, name: string)
	if self.play then
		self.play(name)
	end
end

local function show(self: CombatCurtain, arena: string, layout: string)
	self.known = 0
	self.title.Text = string.upper(MenuModel.titled(arena))
	self.below.Text = layout
	self.lines = Look.plan(self.plan, MenuModel.plan(arena))
end

local function eased(t: number): number
	local u = 1 - math.clamp(t, 0, 1)
	return 1 - u * u * u
end

-- Each frame. ready: what is behind it may be seen.
function CombatCurtain.frame(self: CombatCurtain, state: SessionModel.State?, ready: boolean, dt: number)
	local note = if state then MenuModel.change(state) else nil
	if state and note and not self.changing then
		self.changing, self.was, self.known, self.over = true, `{state.arena}\n{state.layout}`, nil, 0
		self.title.Text, self.below.Text = "", ""
		self.lines = Look.plan(self.plan, {})
		sound(self, "Fall")
	end
	if self.changing then
		if note then
			self.note.Text, self.over = string.upper(note), 0
		else
			self.over += dt
		end
		-- as long as it changes, the name may still be that of the last one
		if state and not self.known and (not note or `{state.arena}\n{state.layout}` ~= self.was) and state.arena ~= "" then
			show(self, state.arena, state.layout)
		end
		self.known = if self.known and self.at >= 1 then self.known + dt else self.known
		if not note and ((ready and ((self.known or 0) >= HOLD or (state ~= nil and state.arena == "" and self.at >= 1))) or self.over > LIMIT or not state or state.stage ~= "Match") then
			self.changing = false
			sound(self, "Rise")
		end
	end
	if GuiService.ReducedMotionEnabled then
		self.at, self.speed = if self.changing then 1 else 0, 0
	elseif self.changing and self.at < 1 then
		self.speed = math.max(self.speed, 0) + 2 / (FALL * FALL) * dt -- like anything that is let go of
		self.at = math.min(1, self.at + self.speed * dt)
	elseif not self.changing and self.at > 0 then
		self.speed = 0
		self.at = math.max(0, self.at - dt / RISE)
	end
	self.gui.Enabled = self.at > 0
	if self.at <= 0 then
		return
	end
	local way = if self.changing then self.at else self.at * self.at * (3 - 2 * self.at)
	self.gate.Position = UDim2.fromScale(0, -(1 + TEETH) * (1 - way))
	local known = if GuiService.ReducedMotionEnabled then math.huge else self.known or 0
	self.line.Size = UDim2.fromOffset(if self.known then 440 * eased(known / 0.6) else 0, 3)
	for _, label in { self.title, self.below } do
		label.TextTransparency = 1 - eased(known / 0.4)
		label.TextStrokeTransparency = 1
	end
	for i, line in self.lines do
		line.Visible = known >= i * STEP
	end
end

return CombatCurtain
