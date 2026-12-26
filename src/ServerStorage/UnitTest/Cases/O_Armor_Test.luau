--!native
-- Toughness: what a voxel's paint makes of a blow, and what a weapon makes of armour.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Kit = require(Core.Kit)
	local Kits = Core.Kits
	local VoxelGrid = require(Core.VoxelGrid)
	local Weapons = require(Core.Weapons)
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
end
