--!nocheck
-- Where everything of a ScreenGui lies on a screen, outside Studio: enough of the engine's layout for the interfaces here
-- (UDim2, anchors, UIScale, clipping, a horizontal UIListLayout, ZIndex among siblings, TextWrapped). For tests that ask whether things
-- fit and stand apart, and for pictures (tools/look.sh).

local Screen = {}

-- Advance of the letters 32 to 126 of Oswald, in thousandths of its em, and the height of a line in ems: TextSize is a line.
local WIDTHS = {
	229, 208, 266, 486, 491, 891, 606, 127, 298, 260, 398, 415, 187, 321, 188, 369, 517, 396, 478, 477, 483, 476, 503, 386, 499, 502, 197, 215, 373, 415, 373, 487,
	904, 492, 524, 515, 527, 407, 391, 535, 561, 248, 301, 495, 397, 660, 528, 539, 480, 541, 519, 473, 413, 543, 505, 729, 482, 481, 417, 340, 369, 310, 443, 344,
	278, 426, 447, 411, 442, 421, 287, 435, 445, 229, 230, 429, 229, 680, 439, 425, 446, 443, 321, 374, 308, 440, 385, 588, 389, 392, 347, 300, 239, 321, 447,
}
Screen.LINE = 1.482

-- Points a text takes from left to right.
function Screen.width(text, size)
	local sum = 0
	for _, code in utf8.codes(text) do sum += WIDTHS[code - 31] or 600 end
	return sum / 1000 * size / Screen.LINE
end

-- The lines of a text as they are broken where a label is `room` points wide.
function Screen.lines(text, size, room)
	local lines, line = {}, ""
	for word in string.gmatch(text, "%S+") do
		local longer = if line == "" then word else `{line} {word}`
		if line ~= "" and Screen.width(longer, size) > room then table.insert(lines, line); line = word else line = longer end
	end
	table.insert(lines, line)
	return lines
end

local function overlap(a, b)
	return { x0 = math.max(a.x0, b.x0), y0 = math.max(a.y0, b.y0), x1 = math.min(a.x1, b.x1), y1 = math.min(a.y1, b.y1) }
end

-- What of the screen the gui has: its upper left corner and its size.
function Screen.area(gui)
	local GuiService = game:GetService("GuiService")
	local area = GuiService:GetInsetArea(gui.ScreenInsets)
	return area.Min - GuiService:GetInsetArea(Enum.ScreenInsets.None).Min, area.Max - area.Min
end

-- Every GuiObject in the order in which it is drawn: { instance, name (path), x0, y0, x1, y1 (before it is turned), scale,
-- clip = the rectangle it is seen through, shown = whether any of it is }.
function Screen.lay(gui)
	local out = {}
	local from, size = Screen.area(gui)
	local function visit(parent, x, y, w, h, scale, clip, path, visible)
		local list = {}
		local flow
		for i, child in parent:GetChildren() do
			if child:IsA("GuiObject") then table.insert(list, { child = child, order = i }) end
			if child.ClassName == "UIListLayout" then flow = child end
		end
		if flow then
			local shown, gap = {}, flow.Padding.Offset * scale
			for _, one in list do if one.child.Visible then table.insert(shown, one) end end
			table.sort(shown, function(a, b) return a.child.LayoutOrder < b.child.LayoutOrder end)
			local total = -gap
			for _, one in shown do total += one.child.Size.X.Offset * scale + gap end
			local at = x + (w - total) / 2
			for _, one in shown do one.at = at; at += one.child.Size.X.Offset * scale + gap end
		end
		table.sort(list, function(a, b) return if a.child.ZIndex == b.child.ZIndex then a.order < b.order else a.child.ZIndex < b.child.ZIndex end)
		for _, one in list do
			local c = one.child
			local own = c:FindFirstChildOfClass("UIScale")
			local s = scale * (if own then own.Scale else 1)
			local cw, ch = (c.Size.X.Scale * w / scale + c.Size.X.Offset) * s, (c.Size.Y.Scale * h / scale + c.Size.Y.Offset) * s
			local cx = one.at or x + c.Position.X.Scale * w + c.Position.X.Offset * scale - c.AnchorPoint.X * cw
			local cy = y + c.Position.Y.Scale * h + c.Position.Y.Offset * scale - c.AnchorPoint.Y * ch
			local item = {
				instance = c, name = `{path}.{c.Name}`, x0 = cx, y0 = cy, x1 = cx + cw, y1 = cy + ch, scale = s, clip = clip, shown = visible and c.Visible,
			}
			local seen = overlap(item, clip)
			item.inside = seen.x1 > seen.x0 and seen.y1 > seen.y0
			table.insert(out, item)
			visit(c, cx, cy, cw, ch, s, if c.ClipsDescendants then seen else clip, item.name, item.shown)
		end
	end
	visit(gui, from.X, from.Y, size.X, size.Y, 1, { x0 = from.X, y0 = from.Y, x1 = from.X + size.X, y1 = from.Y + size.Y }, gui.Name, gui.Enabled)
	return out
end

-- The letters of a label as a rectangle of its own; nil when it says nothing.
function Screen.letters(item)
	local l = item.instance
	if not (l:IsA("TextLabel") or l:IsA("TextButton")) or l.Text == "" or l.TextTransparency >= 1 then return nil end
	local lines = if l.TextWrapped then Screen.lines(l.Text, l.TextSize, (item.x1 - item.x0) / item.scale) else { l.Text }
	local wide, high = 0, l.TextSize * item.scale
	for _, line in lines do wide = math.max(wide, Screen.width(line, l.TextSize) * item.scale) end
	local free = item.x1 - item.x0 - wide
	local x = item.x0 + (if l.TextXAlignment == Enum.TextXAlignment.Left then 0 elseif l.TextXAlignment == Enum.TextXAlignment.Right then free else free / 2)
	local tall = high * #lines
	local top = if l.TextYAlignment == Enum.TextYAlignment.Top then item.y0 elseif l.TextYAlignment == Enum.TextYAlignment.Bottom then item.y1 - tall else (item.y0 + item.y1 - tall) / 2
	return { x0 = x, y0 = top, x1 = x + wide, y1 = top + tall, name = item.name, text = l.Text, high = high, lines = lines }
end

local function css(c, transparency)
	return string.format("rgba(%d,%d,%d,%.3f)", c.R * 255 + 0.5, c.G * 255 + 0.5, c.B * 255 + 0.5, 1 - transparency)
end
local ALIGN = { Left = "flex-start", Right = "flex-end", Center = "center" }

-- The same as a page, for a browser to make a picture of.
function Screen.html(items)
	local out = {}
	for _, i in items do
		local g = i.instance
		if not i.shown or not i.inside then continue end
		local style = {
			string.format("left:%.2fpx;top:%.2fpx;width:%.2fpx;height:%.2fpx", i.x0, i.y0, i.x1 - i.x0, i.y1 - i.y0),
			`background:{css(g.BackgroundColor3, g.BackgroundTransparency)}`,
		}
		if g.Rotation ~= 0 then table.insert(style, `transform:rotate({g.Rotation}deg)`) end
		if g.Rotation == 0 then
			local c = i.clip
			table.insert(style, string.format("clip-path:inset(%.2fpx %.2fpx %.2fpx %.2fpx)", c.y0 - i.y0, i.x1 - c.x1, i.y1 - c.y1, c.x0 - i.x0))
		end
		local fades = g:FindFirstChildOfClass("UIGradient")
		if fades then
			local keys = fades.Transparency.Keypoints
			local function at(key) return css(g.BackgroundColor3, 1 - (1 - g.BackgroundTransparency) * (1 - key.Value)) end
			table.insert(style, `background:linear-gradient(to right,{at(keys[1])},{at(keys[#keys])})`)
		end
		local corner, stroke = g:FindFirstChildOfClass("UICorner"), g:FindFirstChildOfClass("UIStroke")
		if corner then table.insert(style, string.format("border-radius:%.2fpx", corner.CornerRadius.Scale * math.min(i.x1 - i.x0, i.y1 - i.y0) + corner.CornerRadius.Offset * i.scale)) end
		if stroke then table.insert(style, string.format("box-shadow:0 0 0 %.2fpx %s", stroke.Thickness * i.scale, css(stroke.Color, stroke.Transparency))) end
		local inner = ""
		if (g:IsA("TextLabel") or g:IsA("TextButton")) and g.Text ~= "" then
			table.insert(style, string.format("font-size:%.2fpx;color:%s;justify-content:%s", g.TextSize * i.scale / Screen.LINE, css(g.TextColor3, g.TextTransparency), ALIGN[g.TextXAlignment.Name]))
			if g.TextStrokeTransparency < 1 then
				local edge = css(g.TextStrokeColor3, 1 - (1 - g.TextStrokeTransparency) * (1 - g.TextTransparency))
				table.insert(style, `text-shadow:-1px -1px {edge},1px -1px {edge},-1px 1px {edge},1px 1px {edge}`)
			end
			if g.TextWrapped then table.insert(style, string.format("line-height:%.2fpx;align-items:%s", g.TextSize * i.scale, if g.TextYAlignment == Enum.TextYAlignment.Top then "flex-start" elseif g.TextYAlignment == Enum.TextYAlignment.Bottom then "flex-end" else "center")) end
			local said = if g.TextWrapped then table.concat(Screen.lines(g.Text, g.TextSize, (i.x1 - i.x0) / i.scale), "\n") else g.Text
			inner = said:gsub("&", "&amp;"):gsub("<", "&lt;")
		end
		table.insert(out, `<div title="{i.name}" style="{table.concat(style, ";")}">{inner}</div>`)
	end
	return table.concat(out, "\n")
end

return Screen
