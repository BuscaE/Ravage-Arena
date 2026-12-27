--!nocheck
-- A head cut in two is a dead head: what counts is the largest piece of the skull that hangs together by itself. An ordinary notch does
-- not kill, and the first blow into a skull that is still whole leaves a cleft.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)
	local Kit, VoxelGrid, Weapons = require(Core.Kit), require(Core.VoxelGrid), require(Core.Weapons)
	local World, Character, Arena, Legs = require(Lab.World), require(Lab.Character), require(Lab.Arena), require(Lab.Legs)
	local expect = t.expect

	local PEOPLE = { "Player", "Raider", "Assassin", "Gladiator", "Sentinel", "Champion", "Executioner", "Brute" }
	local BEASTS = { "Ravager", "Stalker" }

	-- One body, and its skull: flesh and plates of the bone Head, with the box around the flesh.
	local function lab(name)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false })
		local c = Character.new(w, Kit.get(name), CFrame.new(1500, 0, 1500), 1)
		local s, flesh, plates = c.structure, {}, {}
		local low, high = Vector3.one * 1e6, Vector3.one * -1e6
		for _, cell in Support.boneCells(c, "Head") do
			local plate = buffer.readu8(s.grid.region, s.grid:index(cell[1], cell[2], cell[3])) >= VoxelGrid.PLATE
			table.insert(if plate then plates else flesh, cell)
			if not plate then local p = Vector3.new(cell[1], cell[2], cell[3]); low, high = low:Min(p), high:Max(p) end
		end
		return { w = w, s = s, flesh = flesh, plates = plates, low = low, high = high, middle = (low + high) / 2, folder = folder }
	end
	local function done(b) b.w:clear(); b.folder:Destroy() end
	-- Takes away the cells that `which` names (x, y from the middle of the skull), and says what has become of the body.
	local function cut(b, cells, which)
		local list = {}
		for _, c in cells do if which(c[1] - b.middle.X, c[2] - b.middle.Y, c[2]) then table.insert(list, c) end end
		if #list > 0 then Support.cutCells(b.w, b.s, list) end
		return if b.s.status.alive then "alive" else b.s.status.cause
	end
	local function middle(x) return math.abs(x) < 0.6 end

	local function each(names, cells, which, want)
		for _, name in names do
			local b = lab(name)
			expect.equal(cut(b, b[cells], which), want, name)
			done(b)
		end
	end

	t.test("skull: cut down the middle, everybody whose head is their life is dead, and the halves fall apart", function()
		local told = {}
		for _, name in table.move(BEASTS, 1, #BEASTS, #PEOPLE + 1, table.clone(PEOPLE)) do
			local b = lab(name)
			expect.equal(cut(b, b.flesh, middle), "HeadSplit", name)
			local skull, left = b.s.grid, 0
			for _, c in b.flesh do left += if skull:isOccupied(skull:index(c[1], c[2], c[3])) then 1 else 0 end
			table.insert(told, string.format("%s %d of %d", name, left, #b.flesh))
			if #b.plates == 0 then -- under a helmet that is still whole they stay where they are
				expect.truthy(left < 0.6 * #b.flesh, `{name}: both halves are still on the neck, {left} of {#b.flesh}`)
			end
			done(b)
		end
		return "still on the neck: " .. table.concat(told, ", ")
	end)

	t.test("skull: the Colossus lives in its chest, a split head is not its death", function()
		local b = lab("Colossus")
		expect.equal(cut(b, b.flesh, middle), "alive")
		done(b)
	end)

	t.test("skull: slanted cuts kill as well", function()
		each(PEOPLE, "flesh", function(x, y) return math.abs(x * math.cos(math.rad(20)) + y * math.sin(math.rad(20))) < 0.75 end, "HeadSplit")
	end)

	t.test("skull: a cut beside the middle, one that ends halfway or before the jaw, and a hole do not kill", function()
		each(PEOPLE, "flesh", function(x) return math.abs(x - 1) < 0.5 end, "alive")
		each(PEOPLE, "flesh", function(x) return math.abs(x + 1) < 0.5 end, "alive")
		each(PEOPLE, "flesh", function(x, y) return middle(x) and y > 0 end, "alive")
		for _, name in PEOPLE do
			local b = lab(name)
			expect.equal(cut(b, b.flesh, function(x, _, y) return middle(x) and y > b.low.Y end), "alive", `{name}: all but the lowest row`)
			done(b)
			b = lab(name)
			expect.equal(cut(b, b.flesh, function(x, y, at) return middle(x) and math.abs(y) < 1.1 and at > b.low.Y and at < b.high.Y end), "alive", `{name}: a hole`)
			done(b)
		end
	end)

	t.test("skull: a whole helmet does not save a split head, and a split helmet does not kill a whole one", function()
		for _, name in { "Gladiator", "Sentinel", "Champion", "Executioner", "Brute" } do
			local b = lab(name)
			expect.truthy(#b.plates > 50, `{name} wears no helmet`)
			expect.equal(cut(b, b.flesh, middle), "HeadSplit", `{name}, the skull under it`)
			done(b)
			b = lab(name)
			expect.equal(cut(b, b.plates, middle), "alive", `{name}, only the helmet`)
			done(b)
		end
	end)

	t.test("skull: a notch today and the rest tomorrow is a head cut in two, and nobody comes back to life", function()
		local b = lab("Player")
		expect.equal(cut(b, b.flesh, function(x, y) return middle(x) and y > 0 end), "alive")
		expect.equal(cut(b, b.flesh, function(x, y) return middle(x) and y <= 0 end), "HeadSplit")
		cut(b, b.flesh, function(x) return x < -1.5 end)
		expect.equal(b.s.status.alive, false)
		done(b)
	end)

	-- A player with a Longsword against one who stands still, as in the table of blows (tools of combat): blows until death.
	local function chops(gap, side)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false, hidden = Instance.new("Folder") })
		local a = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword" }, frame = CFrame.new(0, 0, gap) })
		local v = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword" }, frame = CFrame.Angles(0, math.pi, 0) })
		local stand, look = v.character.now.frame, math.atan2(side, gap)
		v.character.drive = function() return stand, 0 end
		local legs = Legs.new(a.character, { exclude = arena.walls, group = arena.group, others = function() return { a.character, v.character } end })
		local function step(n) for _ = 1, n do legs:steer(Vector3.zero, look); arena:step(1 / 60) end end
		local grid, taken, stuck = v.character.structure.grid, {}, {}
		arena.listener = { impact = function(e) if e.kind == "Stuck" then stuck[#taken + 1] = (stuck[#taken + 1] or 0) + 1 end end }
		step(6)
		while #taken < 3 and v.status.alive do
			for _ = 1, 240 do if a.machine.action or v.machine.action then step(1) end end
			a.character.now.frame = CFrame.new(0, 0, gap) * CFrame.Angles(0, look, 0); step(10)
			a.character.now.frame = CFrame.new(0, 0, gap) * CFrame.Angles(0, look, 0)
			local before = grid.count
			expect.truthy(arena:request(a, { kind = "Attack", move = "Chop", pitch = 0 }))
			repeat step(1) until not a.machine.action or a.machine.action.kind ~= "Attack"
			step(1)
			table.insert(taken, before - grid.count)
		end
		local dead, cause = not v.status.alive, v.status.cause
		arena:clear(); folder:Destroy()
		return taken, dead, cause, stuck
	end
	t.test("skull: the first Chop into the head leaves a cleft, the second one kills", function()
		local told = {}
		for _, at in { { 2.4, 0.35 }, { 3.1, 0.35 }, { 3.1, 0.5 }, { 4, 0.2 }, { 4, 0.35 } } do
			local taken, dead, cause, stuck = chops(at[1], at[2])
			-- everybody is told when the skull holds the blade; from 2.4 studs it comes down beside it, through the shoulder
			expect.equal(stuck[1], if at[1] > 3 then 1 else nil, `{at[1]} studs, {at[2]} beside: told as stuck`); expect.equal(stuck[2], nil, "the second goes through")
			expect.truthy(dead and #taken == 2, `{at[1]} studs, {at[2]} beside: dead {dead} after {#taken} blows ({table.concat(taken, ", ")})`)
			expect.truthy(taken[1] >= 37, `{at[1]} studs: a wound of {taken[1]} voxels is not seen`)
			table.insert(told, `{at[1]}/{at[2]}: {table.concat(taken, " + ")} {cause}`)
		end
		return table.concat(told, "; ")
	end)
end
