--!strict
-- What everything on the screen is made of: bone white for what is there, one orange (ember) for what matters now, iron for
-- what is gone or not to be had, on plates of night. Narrow type, square corners. Used by the HUD, the menu and the results.

local Look = {}

Look.BONE, Look.EMBER, Look.IRON, Look.NIGHT = Color3.fromRGB(233, 225, 208), Color3.fromRGB(255, 122, 42), Color3.fromRGB(92, 94, 100), Color3.fromRGB(16, 15, 17)
Look.BLOOD, Look.STEEL = Color3.fromRGB(176, 44, 30), Color3.fromRGB(168, 176, 190)
Look.FACE = Enum.Font.Oswald

-- Silhouette of a biped seen from behind, in points of a figure 64 wide and 90 high: x, y, width, height.
Look.FIGURE = {
	Head = { 25, 0, 14, 15 }, Torso = { 21, 17, 22, 32 }, LeftArm = { 10, 17, 9, 34 }, RightArm = { 45, 17, 9, 34 },
	LeftLeg = { 21, 51, 10, 38 }, RightLeg = { 33, 51, 10, 38 },
} :: { [string]: { number } }

function Look.box(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Name, f.Position, f.Size, f.BorderSizePixel = name, position, size, 0
	f.BackgroundColor3, f.BackgroundTransparency = color or Look.NIGHT, if color then transparency or 0 else 1
	f.Parent = parent
	return f
end

function Look.edge(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness, s.ApplyStrokeMode = color, thickness, Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function letters(l: TextLabel | TextButton, points: number, align: Enum.TextXAlignment)
	l.BorderSizePixel = 0
	l.Font, l.TextSize, l.TextColor3, l.TextXAlignment = Look.FACE, points, Look.BONE, align
	l.TextStrokeColor3, l.TextStrokeTransparency = Look.NIGHT, 0.55
	l.Text = ""
end

function Look.text(parent: Instance, name: string, position: UDim2, size: UDim2, points: number, align: Enum.TextXAlignment): TextLabel
	local l = Instance.new("TextLabel")
	l.Name, l.Position, l.Size, l.BackgroundTransparency = name, position, size, 1
	letters(l, points, align)
	l.Parent = parent
	return l
end

-- A plate that can be pressed. Its state is set by what it stands for: loud is the one thing to do next, on is what is chosen.
export type Button = { frame: TextButton, edge: UIStroke, mark: Frame, over: boolean, can: boolean }

function Look.button(parent: Instance, name: string, position: UDim2, size: UDim2, points: number, pressed: () -> ()): Button
	local b = Instance.new("TextButton")
	b.Name, b.Position, b.Size, b.AutoButtonColor = name, position, size, false
	b.BackgroundColor3, b.BackgroundTransparency = Look.NIGHT, 0.3
	letters(b, points, Enum.TextXAlignment.Center)
	b.SelectionImageObject = Look.selection()
	local button: Button = {
		frame = b, edge = Look.edge(b, Look.IRON, 1.5),
		mark = Look.box(b, "Mark", UDim2.new(0, 0, 1, -3), UDim2.new(1, 0, 0, 3), Look.EMBER), over = false, can = true,
	}
	button.mark.Visible = false
	b.Activated:Connect(function()
		if button.can then
			pressed()
		end
	end)
	for signal, over in { MouseEnter = true, MouseLeave = false, SelectionGained = true, SelectionLost = false } :: { [string]: boolean } do
		(b :: any)[signal]:Connect(function()
			button.over = over
		end)
	end
	b.Parent = parent
	return button
end

function Look.show(b: Button, text: string, can: boolean, on: boolean, loud: boolean)
	b.can = can
	b.frame.Text, b.frame.Active, b.frame.Selectable = text, can, can
	local lit = can and b.over
	if loud and can then
		b.frame.BackgroundColor3, b.frame.BackgroundTransparency = if lit then Look.EMBER:Lerp(Look.BONE, 0.25) else Look.EMBER, 0
		b.frame.TextColor3, b.frame.TextStrokeTransparency, b.edge.Color = Look.NIGHT, 1, Look.NIGHT
	else
		b.frame.BackgroundColor3, b.frame.BackgroundTransparency = Look.NIGHT:Lerp(Look.BONE, if lit then 0.16 elseif on then 0.1 else 0), 0.25
		b.frame.TextColor3, b.frame.TextStrokeTransparency = if on or lit then Look.BONE else Look.BONE:Lerp(Look.IRON, 0.45), 0.55
		b.edge.Color = if on then Look.BONE else Look.IRON
	end
	b.frame.TextTransparency = if can or on then 0 else 0.45
	b.mark.Visible = on
end

-- Whether it is on the screen, with everything it is in. A gamepad that has selected something else is lost.
function Look.seen(object: Instance?): boolean
	local at: Instance? = object
	while at and at:IsA("GuiObject") do
		if not at.Visible then
			return false
		end
		at = at.Parent
	end
	return at ~= nil and at:IsA("ScreenGui") and at.Enabled
end

-- What a gamepad has selected, instead of the engine's blue frame.
local selection: Frame? = nil
function Look.selection(): Frame
	if not selection then
		local f = Instance.new("Frame")
		f.Name, f.Size, f.Position, f.BackgroundTransparency, f.BorderSizePixel = "Selection", UDim2.new(1, 8, 1, 8), UDim2.fromOffset(-4, -4), 1, 0
		Look.edge(f, Look.EMBER, 2.5)
		selection = f
	end
	return selection :: Frame
end

-- A ground plan (MenuModel.plan) in the middle of a frame that has a size in points. Returns its lines, in their order.
function Look.plan(frame: Frame, shapes: { any }): { Frame }
	for _, child in frame:GetChildren() do
		child:Destroy()
	end
	local size = math.min(frame.Size.X.Offset, frame.Size.Y.Offset)
	local out: { Frame } = {}
	for i, s in shapes do
		local f = Look.box(frame, `Shape{i}`, UDim2.new(0.5, (s.x - 0.5) * size, 0.5, (s.y - 0.5) * size), UDim2.fromOffset(s.w * size, s.h * size), Look.BONE, if s.line then 1 else 0.25)
		f.AnchorPoint, f.Rotation = Vector2.one / 2, s.turn or 0
		if s.line then
			Look.edge(f, Look.BONE, 1.5).Transparency = 0.25
		end
		if s.round then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(s.round, 0)
			corner.Parent = f
		end
		out[i] = f
	end
	return out
end

-- A figure in one colour, standing with its feet at `at`. scale: 1 is 90 points high; wide: how much broader than a man.
function Look.shadow(parent: Instance, name: string, at: UDim2, scale: number, wide: number, color: Color3, transparency: number): Frame
	local frame = Look.box(parent, name, at, UDim2.fromOffset(64 * scale * wide, 90 * scale))
	frame.AnchorPoint = Vector2.new(0.5, 1)
	for part, r in Look.FIGURE do
		Look.box(frame, part, UDim2.fromScale(r[1] / 64, r[2] / 90), UDim2.fromScale(r[3] / 64, r[4] / 90), color, transparency)
	end
	return frame
end

function Look.scaler(frame: Instance): UIScale
	local s = Instance.new("UIScale")
	s.Parent = frame
	return s
end

return Look
