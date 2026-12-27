--!nocheck
-- The interfaces on screens of every size and with every kind of input: whether all of it can be read and pressed. Outside
-- Studio, with the layout of UnitTest/Screen.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Screen, Pages = require(UnitTest.Screen), require(UnitTest.Pages)
	local HudModel = require(game:GetService("ReplicatedStorage").VoxelNet.HudModel)
	local PHONES = { Vector2.new(667, 375), Vector2.new(740, 360), Vector2.new(844, 390), Vector2.new(932, 430) }
	local OTHERS = { Vector2.new(1024, 768), Vector2.new(1280, 720), Vector2.new(1366, 768), Vector2.new(1920, 1080), Vector2.new(2560, 1080), Vector2.new(3840, 2160) }
	local FINGER, READ = 39, 8.5 -- points: what a finger hits, and letters (capital and what hangs below) that can still be read
	-- Where the own body stands in the picture, with the camera as a round begins: nothing to read or to press lies on it.
	local Shoulder = require(game:GetService("ReplicatedStorage").VoxelNet.Shoulder)
	local function bodyOn(size)
		local focus = Vector3.new(0, 4.5, 0) + Vector3.new(Shoulder.OFFSET.X, Shoulder.OFFSET.Y, 0)
		local look = CFrame.Angles(math.rad(-Shoulder.TILT), 0, 0).LookVector
		local eye, out = CFrame.lookAlong(focus - look * 12.5, look), { x0 = 1e9, y0 = 1e9, x1 = 0, y1 = 0 }
		for _, at in { Vector3.new(-0.8, 5.2, 0), Vector3.new(0.8, 5.2, 0), Vector3.new(-1.2, 3, 0), Vector3.new(1.2, 3, 0), Vector3.zero } do
			local p = eye:PointToObjectSpace(at)
			local k = size.Y / 2 / math.tan(math.rad(Shoulder.FIELD) / 2) / -p.Z
			local x, y = size.X / 2 + p.X * k, size.Y / 2 - p.Y * k
			out = { x0 = math.min(out.x0, x), y0 = math.min(out.y0, y), x1 = math.max(out.x1, x), y1 = math.max(out.y1, y) }
		end
		return out
	end
	local AIR = 6 -- points between letters and the frame of a button beside them

	local function within(a, b, slack) return a.x0 >= b.x0 - slack and a.x1 <= b.x1 + slack and a.y0 >= b.y0 - slack and a.y1 <= b.y1 + slack end
	local function touch(a, b, slack) return a.x0 < b.x1 - slack and b.x0 < a.x1 - slack and a.y0 < b.y1 - slack and b.y0 < a.y1 - slack end
	-- What is wrong with a page, as a list.
	local function faults(name, size, gui, fingers)
		local out, texts, buttons = {}, {}, {}
		local from, free = Screen.area(gui)
		local whole = { x0 = from.X, y0 = from.Y, x1 = from.X + free.X, y1 = from.Y + free.Y }
		local function wrong(what) table.insert(out, `{name} {size.X}x{size.Y}: {what}`) end
		for _, item in Screen.lay(gui) do
			local g = item.instance
			if not item.shown or not item.inside then continue end
			local letters = Screen.letters(item)
			if letters and g.TextTransparency < 0.95 then
				local cut = g.TextTruncate == Enum.TextTruncate.AtEnd
				if cut then letters.x0, letters.x1 = math.max(letters.x0, item.x0), math.min(letters.x1, item.x1) end
				if not within({ x0 = letters.x0, x1 = letters.x1, y0 = 0, y1 = 0 }, { x0 = item.x0, x1 = item.x1, y0 = 0, y1 = 0 }, 1) then wrong(`"{letters.text}" is wider than its place`) end
				if not within(letters, whole, 1) then wrong(`"{letters.text}" is not on the screen`) end
				if not within(letters, item.clip, 1) and touch(letters, item.clip, 0) then wrong(`"{letters.text}" is cut off`) end
				if letters.high / Screen.LINE < READ then wrong(`"{letters.text}" is {letters.high / Screen.LINE} points small`) end
				-- letters are lower than their line
				if #letters.lines > 1 and not within(letters, item, 1) then wrong(`"{letters.text}" is higher than its place`) end
				local air = (letters.high - letters.high / Screen.LINE) / 2
				letters.y0, letters.y1, letters.of = letters.y0 + air, letters.y1 - air, g
				table.insert(texts, letters)
			end
			if g:IsA("TextButton") and g.Name ~= "Pick" and g.Name ~= "Grip" then -- these two are nothing to see: a word may stand on them
				if not within(item, whole, 1) then wrong(`{g.Name} is not on the screen`) end
				if fingers and math.min(item.x1 - item.x0, item.y1 - item.y0) < FINGER then wrong(`{g.Name} is {math.min(item.x1 - item.x0, item.y1 - item.y0)} small for a finger`) end
				table.insert(buttons, item)
			end
		end
		for i, a in texts do
			for k = i + 1, #texts do
				if touch(a, texts[k], 0.5) then wrong(`"{a.text}" and "{texts[k].text}" lie over each other`) end
			end
		end
		for _, a in texts do
			for _, b in buttons do
				if a.of ~= b.instance and not a.of:IsDescendantOf(b.instance) and touch(a, { x0 = b.x0 - AIR, x1 = b.x1 + AIR, y0 = b.y0, y1 = b.y1 }, 0) then wrong(`"{a.text}" touches {b.instance.Name}`) end
			end
		end
		-- the marks of the gates, the line at the top, and what is announced
		local marks, plates = {}, {}
		for _, item in Screen.lay(gui) do
			if gui.Name == "CombatHud" and item.shown and item.inside then
				local n = item.instance.Name
				if string.match(n, "^Gate%d$") then table.insert(marks, item) elseif n == "Back" or n == "Bar" then table.insert(plates, item) end
			end
		end
		for _, a in marks do
			for _, group in { plates, texts } do for _, b in group do if touch(a, b, 1) then wrong(`{a.name} lies on {b.text or b.name}`) end end end
		end
		local head, word = gui:FindFirstChild("Header"), gui:FindFirstChild("Word")
		if fingers and head and word and head.Visible and word.Visible and head.Line.Text == word.Title.Text then wrong(`"{word.Title.Text}" is said twice`) end
		for i, a in buttons do
			for k = i + 1, #buttons do
				if touch(a, buttons[k], 0.5) then wrong(`{a.name} and {buttons[k].name} lie over each other`) end
			end
		end
		return out, texts, buttons
	end
	local function all(screens, fingers, pad)
		local list, pages = {}, 0
		local offers, behind = {}, {} -- the lines of an offered duel, by the size of the screen; the buttons they may lie over
		Pages.each(here, screens, function() return fingers end, function(name, size, gui)
			pages += 1
			local wrong, texts, buttons = faults(name, size, gui, fingers)
			table.move(wrong, 1, #wrong, #list + 1, list)
			if name == "offer-both" or name == "offer-shop" then
				for _, item in Screen.lay(gui) do
					local which = string.match(item.instance.Name, "^Line(%d)$")
					if which and item.shown then table.insert(offers, { size = size, item = item, name = name, second = which ~= "1" }) end
				end
			elseif string.find(name, "^choose") or string.find(name, "^gather") or string.find(name, "^shop") then
				table.insert(behind, { size = size, buttons = buttons, name = name })
			end
			-- the round buttons of the fight are there as long as the own body is
			local lower = gui:FindFirstChild("Lower")
			if lower and lower.Visible then
				local body = bodyOn(size)
				for _, group in { texts, buttons } do for _, one in group do
					if touch(one, body, 1) then table.insert(list, string.format("%s %dx%d: %s lies on the body, by %d points", name, size.X, size.Y, one.text or one.name, math.min(one.y1, body.y1) - math.max(one.y0, body.y0))) end
				end end
			end
			if fingers and lower and lower.Visible then
				local from, free = Screen.area(gui)
				local k, right, foot = HudModel.touchScale(size), from.X + free.X, from.Y + free.Y
				for what, b in HudModel.TOUCH do
					local round = { x0 = right - (b.x + b.size / 2) * k, x1 = right - (b.x - b.size / 2) * k, y0 = foot - (b.y + b.size / 2) * k, y1 = foot - (b.y - b.size / 2) * k }
					for _, group in { texts, buttons } do for _, one in group do
						if touch(one, round, 1) then table.insert(list, `{name} {size.X}x{size.Y}: {one.text or one.name} lies under the button {what}`) end
					end end
				end
			end
		end, pad)
		-- the second one stands there only while one asks and is asked: over the terms of a match that gathers, for these seconds
		for _, o in offers do
			for _, b in behind do
				if b.size == o.size and (string.find(b.name, "^shop") ~= nil) == (o.name == "offer-shop") and not (o.second and string.find(b.name, "^gather")) then
					for _, one in b.buttons do
						if touch(o.item, one, 0.5) then table.insert(list, `{b.name} {b.size.X}x{b.size.Y}: an offered duel lies over {one.instance.Name}`) end
					end
				end
			end
		end
		return pages, list
	end

	t.test("screens: on a phone every line can be read, nothing lies over anything else, and a finger hits every button", function()
		local pages, wrong = all(PHONES, true)
		expect.truthy(#wrong == 0, `{#wrong} faults: {table.concat(wrong, "; ", 1, math.min(#wrong, 12))}`)
		return `{pages} pages`
	end)
	t.test("screens: on tablets and monitors, with keys and with a gamepad, the same", function()
		local pages, wrong = all(OTHERS, false)
		local more, others = all({ Vector2.new(1280, 720), Vector2.new(1920, 1080) }, false, true)
		table.move(others, 1, #others, #wrong + 1, wrong)
		expect.truthy(#wrong == 0, `{#wrong} faults: {table.concat(wrong, "; ", 1, math.min(#wrong, 12))}`)
		return `{pages + more} pages`
	end)
end
