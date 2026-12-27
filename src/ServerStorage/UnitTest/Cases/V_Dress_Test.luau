--!nocheck
-- A skin is paint and ornaments: whoever wears one is hit, cut and killed exactly like whoever does not, and looks like
-- themselves in every piece.
return function(t)
	local expect = t.expect
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Dress = require(Core.Dress)
	local Boxes = require(Core.Boxes)
	local WeaponModel = require(Core.WeaponModel)
	local Arena = require(Lab.Arena)
	local Protocol = require(game:GetService("ReplicatedStorage").VoxelNet.Protocol)

	local BOXES, ORNAMENTS = 160, 60 -- of a painted body; of an Epic
	local WOUND = { 255, 92, 36 }

	t.test("dress: every skin has the cells of its kit, and paint for all of them", function()
		local notes = {}
		for _, module in Core.Looks:GetChildren() do
			local data = require(module)
			expect.equal(data.id, module.Name)
			local plain, worn = Kit.get(data.kit), Kit.get(data.kit, data.id)
			expect.equal(worn.skin, data.id); expect.equal(worn.name, plain.name, "it is still that kit"); expect.equal(plain.skin, nil)
			local a, b = plain.build(1, 0.3, 100), worn.build(1, 0.3, 100)
			for _, what in { "state", "region", "durability", "bone", "tough", "mark" } do
				expect.equal(buffer.tostring(a[what]), buffer.tostring(b[what]), `{data.id}: {what}`)
			end
			expect.equal(a.count, b.count); expect.equal(a.hardest, b.hardest)
			local wound, own = b.look.palette[b.look.flesh], a.look.palette[a.look.flesh]
			expect.equal(wound.color, own.color); expect.equal(wound.material, own.material)
			local keys, list = buffer.create(b.cells * 4), b:occupied()
			for _, idx in list do buffer.writeu32(keys, idx * 4, Boxes.key(b, idx)) end
			local boxes = #Boxes.all(b, keys, list)
			expect.truthy(boxes <= BOXES, `{data.id}: {boxes} boxes`)
			expect.truthy(#data.dress <= ORNAMENTS, `{data.id}: {#data.dress} ornaments`)
			for i, o in worn.dress.ornaments do
				expect.truthy(o.spec.shape == "Block" or o.spec.shape == "Wedge" or o.spec.shape == "Cylinder", o.spec.name)
				expect.truthy(#o.on <= 16, `{data.id}: {o.spec.name} lies on {#o.on} cells and would go at every scratch`)
				local far = 0
				for k = 1, 3 do far += math.abs(o.spec.color[k] - WOUND[k]) end
				expect.truthy(far > 60, `{data.id}: {o.spec.name} looks like a wound`)
				-- it touches what it lies on: the nearest of its cells is within its own reach
				local near, reach = math.huge, Vector3.new(table.unpack(o.spec.size)).Magnitude / 2
				for _, idx in o.on do near = math.min(near, (b:center(idx) - o.offset.Position).Magnitude) end
				expect.truthy(near <= reach + b.voxelSize, `{data.id}: {o.spec.name} hangs in the air`)
				for _, idx in o.on do expect.truthy(table.find(worn.dress.over[idx], i), "the cell knows of it") end
			end
			table.insert(notes, `{data.id}: {boxes} boxes, {#data.dress} ornaments`)
		end
		return table.concat(notes, "; ")
	end)

	t.test("dress: a skin or look that nobody knows is none, and one that does not fit is found out", function()
		local plain = Kit.get("Player")
		expect.equal(Kit.get("Player", "Nobody"), plain); expect.equal(Kit.get("Brute", "Sample"), Kit.get("Brute"))
		expect.equal(Kit.get("Player", "Sample"), Kit.get("Player", "Sample"), "made once")
		expect.equal(Kit.dress("Nobody"), nil); expect.equal(Kit.dress("Sample"), Kit.get("Player", "Sample").dress)
		local data = require(Core.Looks.Sample)
		local function broken(change)
			local copy = table.clone(data)
			change(copy)
			return not pcall(Dress.wear, plain, copy)
		end
		expect.equal(broken(function() end), false)
		expect.truthy(broken(function(d) d.paint = { 1492, 1 } end), "too little paint")
		expect.truthy(broken(function(d) d.paint = { 1494, 1 } end), "too much")
		expect.truthy(broken(function(d) d.paint = { 1493, #d.palette + 1 } end), "the colour of wounds is not for painting")
		expect.truthy(broken(function(d) d.palette = table.clone(d.palette); d.palette[1] = { 1, 2, 3, "Metal", 200 } end), "a skin is no armour")
		for _, on in { {}, { 0, 1 }, { data.dress[1].on[1], 1 } } do
			expect.truthy(broken(function(d) local o = table.clone(data.dress[5]); o.on = on; d.dress = { o } end), "on nothing, on air, on another bone")
		end
		local function parts(look, id)
			local colors = {}
			for _, p in WeaponModel.build(id or "Longsword", nil, look):GetChildren() do table.insert(colors, `{p.Size} {p.Color}`) end
			return table.concat(colors, " "), #colors
		end
		local own = parts(nil)
		expect.truthy(parts("SampleSword") ~= own, "it looks different")
		expect.equal(parts("Nobody"), own); expect.equal(parts("SampleSword", "Katana"), parts(nil, "Katana"), "a look is for one weapon")
	end)

	t.test("dress: the same blows take the same cells, limbs and lives from both, and pieces keep the paint", function()
		local notes, all = {}, 0
		for seed = 1, 2 do
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false, hidden = Instance.new("Camera") })
			local two = {}
			for i, skin in { false, "Sample" } do
				two[i] = arena:spawn({ kitName = "Player", skin = skin or nil, frame = CFrame.new(i * 40, 0, 0), weapon = "Longsword" })
			end
			expect.equal(two[1].skin, nil); expect.equal(two[2].skin, "Sample")
			local rng, blows, fell = Random.new(seed), 0, nil
			while not fell and blows < 120 do
				blows += 1
				-- a ball of cells somewhere in the body, of any strength
				local middle, radius, power = Vector3.new(rng:NextNumber(0, 19), rng:NextNumber(0, 30), 3.5), rng:NextNumber(1, 2.6), rng:NextInteger(60, 255)
				local seen = {}
				for i, f in two do
					local s = f.character.structure
					local hits = { map = {}, at = {}, order = {}, duplicates = 0 }
					for _, idx in s.grid:occupied() do
						local x, y, z = s.grid:coords(idx)
						if (Vector3.new(x, y, z) - middle).Magnitude <= radius then hits.map[idx] = Vector3.xAxis * 20; table.insert(hits.order, idx) end
					end
					local r = arena.world:cut(s, hits, power)
					local status = s.status
					seen[i] = table.concat({ r.destroyed, r.cracked, r.snapped, r.detached, r.components, s.grid.count, tostring(status.alive), status.cause or "", status.locomotion, status.arms, status.legs,
						buffer.tostring(Protocol.packOccupancy(s.grid)), buffer.tostring(s.grid.mark), buffer.tostring(s.grid.durability) }, "|")
				end
				expect.equal(seen[1], seen[2], `blow {blows}`)
				if not two[1].character.structure.status.alive then fell = blows end
			end
			expect.truthy(fell, `seed {seed}: it dies of it in the end`)
			local pieces, shown = 0, 0
			for _, s in arena.world.structures do
				if s.source == two[2].character.structure.source and s.isFragment then
					pieces += 1
					expect.equal(s.grid.look.skin, "Sample")
					local first = s.grid:occupied()[1]
					local want = s.grid.look.palette[Boxes.look(s.grid, first) % 256]
					local x, y, z = s.grid:coords(first)
					local box = s.view.model:FindFirstChild(`V_{x + s.grid.ox}_{y + s.grid.oy}_{z + s.grid.oz}`)
					if box and buffer.readu8(s.grid.mark, first) < 2 then shown += 1; expect.equal(box.Color, want.color); expect.equal(box.Material, want.material) end
				end
			end
			table.insert(notes, `{fell} blows, {pieces} pieces`); all += shown
			arena:clear(); folder:Destroy()
		end
		expect.truthy(all > 5, `{all} pieces looked at`)
		return table.concat(notes, "; ")
	end)

	t.test("dress: a look belongs to a place of the loadout, falls with its weapon and is picked up with it", function()
		local folder = Instance.new("Folder"); folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local f = arena:spawn({ kitName = "Player", frame = CFrame.identity, weapon = "Longsword", loadout = { "Longsword", "Katana", "Hammer" }, looks = { "SampleSword" } })
		local c = f.character
		expect.equal(c.look, "SampleSword"); expect.equal(c.model:GetAttribute("Look"), "SampleSword")
		local function draw(place) for _ = 1, 40 do arena:step(1 / 60) end; expect.truthy(arena:request(f, { kind = "Equip", place = place })) end
		draw(2); expect.equal(c.now.weapon, "Katana"); expect.equal(c.look, nil)
		draw(1); expect.equal(c.look, "SampleSword")
		for _ = 1, 40 do arena:step(1 / 60) end
		local model = c:dropWeapon()
		expect.equal(model:GetAttribute("Look"), "SampleSword"); expect.equal(c.look, nil)
		expect.equal(f.loadout[1], nil); expect.equal(f.looks[1], nil); expect.equal(f.loadout[2], "Katana")
		local other = arena:spawn({ kitName = "Player", frame = CFrame.new(1, 0, 0), loadout = { "Longsword" } })
		expect.truthy(arena:request(other, { kind = "Pickup" }))
		expect.equal(other.character.look, "SampleSword"); expect.equal(other.loadout[2], "Longsword"); expect.equal(other.looks[2], "SampleSword")
		-- of two of the same kind the right one goes
		local again = other.character:dropWeapon()
		expect.equal(other.loadout[1], "Longsword"); expect.equal(other.loadout[2], nil); expect.equal(other.looks[2], nil)
		expect.equal(again:GetAttribute("Look"), "SampleSword")
		arena:clear(); folder:Destroy()
	end)
end
