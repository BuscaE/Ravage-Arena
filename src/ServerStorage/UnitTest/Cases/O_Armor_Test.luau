--!native
-- Toughness: what a voxel's paint makes of a blow, and what a weapon makes of armour.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Kit = require(Core.Kit)
	local Kits = Core.Kits
	local VoxelGrid = require(Core.VoxelGrid)
	local Weapons = require(Core.Weapons)
	local Attack = require(Core.Attack)
	local World = require(game:GetService("ServerStorage").VoxelLab.World)
	local Support = require(game:GetService("ServerStorage").UnitTest.Support)
	local Protocol = require(game:GetService("ReplicatedStorage").VoxelNet.Protocol)
	local expect = t.expect

	-- A copy of a generated character whose paints of that index are armour: { [index] = { toughness, plate? } }.
	local function armored(name: string, paints)
		local data = table.clone(require(Kits:FindFirstChild(name)))
		data.palette = table.clone(data.palette)
		for i, extra in paints do
			local p = data.palette[i]
			data.palette[i] = { p[1], p[2], p[3], p[4], extra[1], extra[2] }
		end
		return data
	end
	local function cellsOf(grid, paint: number): { number }
		local list = {}
		for _, idx in grid:occupied() do
			if buffer.readu8(grid.paint, idx) == paint then table.insert(list, idx) end
		end
		return list
	end
	local BLADE = Weapons.get("Longsword").moves.Slash.profile.damage

	t.test("toughness: a blade takes flesh at once, cracks armour of 200 and destroys it with the second cut", function()
		local grid = Kit.load(armored("Brute", { [3] = { 200 }, [6] = { 130 } })).build(1, 0.3, 100)
		local iron, thin, flesh = cellsOf(grid, 3), cellsOf(grid, 6), cellsOf(grid, 1)
		expect.truthy(#iron > 50 and #thin > 10 and #flesh > 50, `{#iron} {#thin} {#flesh}`)
		for _, idx in flesh do expect.equal(grid:damage(idx, BLADE), true, "flesh") end
		for _, idx in thin do expect.equal(grid:damage(idx, BLADE), true, "as tough as the blade is sharp") end
		for _, idx in iron do
			expect.equal(grid:damage(idx, BLADE), false, "first cut")
			expect.truthy(buffer.readu8(grid.mark, idx) >= VoxelGrid.CRACKED, "cracked")
		end
		for _, idx in iron do expect.equal(grid:damage(idx, BLADE), true, "second cut") end
	end)

	t.test("toughness: a voxel is weak when it has lost half of its own toughness, also in a fragment", function()
		local g = VoxelGrid.new(3, 1, 1, 1)
		g:fill(0, 0, 0, 1, 100); g:fill(1, 0, 0, 1, 200); g:fill(2, 0, 0, 1, 255)
		local function mark(grid, x) return buffer.readu8(grid.mark, grid:index(x, 0, 0)) end
		for x = 0, 2 do g:damage(g:index(x, 0, 0), 60) end
		expect.truthy(mark(g, 0) >= VoxelGrid.WEAK, "60 of 100")
		expect.equal(mark(g, 1), VoxelGrid.CRACKED, "60 of 200"); expect.equal(mark(g, 2), VoxelGrid.CRACKED, "60 of 255")
		local piece = g:extract({ g:index(1, 0, 0), g:index(2, 0, 0) })
		piece:damage(piece:index(0, 0, 0), 39)
		expect.equal(mark(piece, 0), VoxelGrid.CRACKED, "99 of 200")
		piece:damage(piece:index(0, 0, 0), 1)
		expect.truthy(mark(piece, 0) >= VoxelGrid.WEAK, "100 of 200")
	end)

	t.test("toughness: the client sees the cracks the server has", function()
		local kit = Kit.load(armored("Brute", { [3] = { 200 }, [6] = { 160 } }))
		local server, client = kit.build(1, 0.3, 100), kit.build(1, 0.3, 100)
		for i, idx in server:occupied() do
			if i % 3 == 0 then server:damage(idx, if i % 2 == 0 then BLADE else 45) end
		end
		expect.truthy(Protocol.applyOccupancy(client, Protocol.packOccupancy(server)))
		Protocol.applyCracks(client, Protocol.packCracks(server))
		for idx = 0, server.cells - 1 do
			expect.equal(client:isOccupied(idx), server:isOccupied(idx), "occupancy")
			if server:isOccupied(idx) then
				expect.equal(buffer.readu8(client.mark, idx) >= 2, buffer.readu8(server.mark, idx) >= 2, "crack")
			end
		end
	end)

	t.test("toughness: a palette entry without it is flesh, a bad one is refused", function()
		local plain, same = Kit.load(require(Kits.Raider)).build(1, 0.3, 100), Kit.load(armored("Raider", { [1] = { 100 } })).build(1, 0.3, 100)
		expect.equal(buffer.tostring(plain.durability), buffer.tostring(same.durability))
		for _, bad in { 0, 256, 1.5 } do
			expect.equal(pcall(Kit.load, armored("Raider", { [1] = { bad } })), false, `toughness {bad}`)
		end
	end)

	-- ARMOUR STOPS A BLADE ---------------------------------------------------------------------------------------
	-- A post of flesh, 8 x 30 x 8 cells of 0.2, standing in front of a level swing that comes from its -X side.
	-- iron(x, y, z) says which cells are armour of 200.
	local SIZE, U = 8, 0.2
	local AT = CFrame.new(2000, 0, 2000)
	local function post(iron, x0: number?, w: number?)
		local g = VoxelGrid.new(SIZE, 30, w or SIZE, U)
		for z = 0, (w or SIZE) - 1 do for y = 0, 29 do for x = x0 or 0, SIZE - 1 do
			g:fill(x, y, z, 2, if iron and iron(x, y, z) then 200 else 100)
		end end end
		return g
	end
	local function lab(grid, x: number?)
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local w = World.new(folder, "Greedy", { looseCubes = false })
		return w, w:spawn(grid, AT * CFrame.new(x or 0, 0, 0), true), folder
	end
	local SWING = { roll = 0, height = 3.05, startAngle = 1.1, endAngle = -1.1 }
	-- One swing, as the arena runs it. Its owner stands behind the post (+Z) and looks at it.
	local function swing(w, move: string, rate: number?, distance: number?, weapon: string?)
		local spec = Weapons.get(weapon or "Longsword")
		local a = Attack.new(1, SWING, AT * CFrame.new(0.8, 0, distance or 2.6))
		a.boxes, a.profile = spec.boxes, spec.moves[move].profile
		while true do
			local segments, done = a:advance(1 / (rate or 60))
			w:sweep(a, segments)
			local over, why = w:spent(a)
			if over or done then
				a.stoppedAt = over
				return w:commit(a), over, why
			end
		end
	end
	local function marksOf(reports): string
		local kinds = {}
		for _, r in reports do
			for _, m in r.marks do
				expect.truthy(m.volume > 0 and m.point == m.point and m.direction.Magnitude < 1.001, m.kind)
				table.insert(kinds, m.kind)
			end
		end
		table.sort(kinds)
		return table.concat(kinds, " ")
	end
	local function close(w, folder) w:clear(); folder:Destroy() end

	t.test("armour: a plate broadside to the blade holds it; nothing behind it is touched, and cuts at the same place get through", function()
		local plate = function(x) return x == 0 end
		local w, s, folder = lab(post(plate))
		local whole = s.grid.count
		local reports, over, why = swing(w, "Slash")
		expect.truthy(over, "stopped"); expect.equal(why, "Armor")
		expect.equal(s.grid.count, whole, "no voxel lost")
		expect.equal(reports[1].destroyed, 0); expect.truthy(reports[1].cracked >= 4, `cracked {reports[1].cracked}`)
		expect.equal(marksOf(reports), "Armor")
		local cuts = 1
		while whole - s.grid.count < 56 and cuts < 12 do -- the post is 64 voxels thick
			swing(w, "Slash"); cuts += 1
		end
		close(w, folder)
		expect.truthy(cuts >= 2 and cuts <= 3, `through with cut {cuts}`)
		return `first cut cracks {reports[1].cracked}, cut {cuts} goes through`
	end)

	t.test("armour: one stray voxel does not stop a full swing, wherever it is", function()
		local flesh = lab(post())
		local plain = swing(flesh, "Slash")[1].destroyed
		flesh:clear()
		for _, at in { { 0, 7 }, { 0, 0 }, { 4, 4 }, { 7, 7 } } do
			local w, s, folder = lab(post(function(x, y, z) return x == at[1] and z == at[2] end))
			local reports, over = swing(w, "Slash")
			expect.equal(over, nil, `held at {at[1]},{at[2]}`)
			expect.truthy(reports[1].destroyed >= plain - 3, `{reports[1].destroyed} of {plain}`)
			expect.truthy(reports[1].cracked >= 1 and reports[1].cracked <= 2, "only the stray one stays")
			expect.truthy(s.grid.count + reports[1].destroyed <= 8 * 30 * 8)
			close(w, folder)
		end
	end)

	t.test("armour: what the blade cut before it was held stays cut, on the same body and on another one", function()
		-- An arm of another body first, then a post whose far half is iron.
		local w, s, folder = lab(post(function(x) return x >= 4 end))
		local arm = w:spawn(post(nil, 6), AT * CFrame.new(-2, 0, 0), true)
		local reports, over = swing(w, "Slash", 60, 2.3)
		expect.truthy(over, "held in the end")
		local cutArm = false
		for _, r in reports do if r.structure == arm.id then cutArm = r.components == 2 end end
		expect.truthy(cutArm, "the arm is cut through")
		local lost, iron = 0, 0
		for z = 0, 7 do for y = 0, 29 do for x = 0, 7 do
			local idx = s.grid:index(x, y, z)
			if not s.grid:isOccupied(idx) then
				lost += 1
				iron += if x >= 4 then 1 else 0
			end
		end end end
		expect.truthy(lost >= 12, `{lost} voxels of flesh in front of the iron`); expect.equal(iron, 0)
		close(w, folder)
		return `{lost} voxels cut before the iron`
	end)

	t.test("armour: the voxels a held blade harms do not depend on the frame rate", function()
		local wanted: string? = nil
		for _, rate in { 20, 60, 97, 240 } do
			local w, s, folder = lab(post(function(x, _, z) return x >= 2 and z >= 5 end))
			local _, over = swing(w, "Slash", rate)
			expect.truthy(over, "held")
			local state = buffer.tostring(s.grid.state) .. buffer.tostring(s.grid.durability)
			expect.truthy(not wanted or wanted == state, `{rate} Hz differs`)
			wanted = state
			close(w, folder)
		end
	end)

	t.test("armour: a loose piece of iron holds no blade", function()
		local w, s, folder = lab(post(function() return true end))
		s.standing = false
		local reports, over = swing(w, "Slash")
		expect.equal(over, nil); expect.truthy(reports[1].cracked > 8)
		close(w, folder)
	end)

	t.test("armour: the hammer breaks iron and reaches the flesh behind it, far better than a blade", function()
		-- Iron broken and flesh harmed behind it, after each of four blows at the same height.
		local function blows(weapon, move, distance)
			local w, s, folder = lab(post(function(x) return x == 0 end))
			local iron, flesh = {}, {}
			for n = 1, 4 do
				local reports = swing(w, move, 60, distance, weapon)
				if n == 1 then expect.truthy(string.find(marksOf(reports), "Armor"), "it rings") end
				iron[n], flesh[n] = 0, 0
				for z = 0, 7 do for y = 0, 29 do
					local front, back = s.grid:index(0, y, z), s.grid:index(1, y, z)
					iron[n] += if s.grid:isOccupied(front) then 0 else 1
					flesh[n] += if s.grid:isOccupied(back) and buffer.readu8(s.grid.mark, back) < 2 then 0 else 1
				end end
			end
			close(w, folder)
			return iron, flesh
		end
		local iron, flesh = blows("Hammer", "Swing", 2.9)
		local cut, behind = blows("Longsword", "Slash", 2.6)
		expect.truthy(iron[1] >= 8 and flesh[1] >= 8, `first blow: {iron[1]} iron, {flesh[1]} flesh behind it`)
		expect.equal(cut[1], 0); expect.equal(behind[1], 0)
		expect.truthy(iron[4] >= 4 * cut[4], `hammer {iron[4]}, sword {cut[4]}`)
		return `iron broken by four blows: hammer {table.concat(iron, ", ")}, sword {table.concat(cut, ", ")}; flesh behind {table.concat(flesh, ", ")} and {table.concat(behind, ", ")}`
	end)
end
