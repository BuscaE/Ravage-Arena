--!nocheck
-- What the shop knows of. Above all: nothing that is for sale can make anybody stronger.
return function(t)
	local expect = t.expect
	local Shared = game:GetService("ReplicatedStorage")
	local Core = Shared.VoxelCore
	local Catalogue = require(Shared.VoxelNet.Catalogue)
	local Weapons = require(Core.Weapons)
	local Styles = require(Shared.VoxelNet.Styles)

	-- An item has these fields and no other. A new one must be entered here, by somebody who has asked what it changes.
	local FIELDS = { id = "string", kind = "string", tier = "string", title = "string", about = "string", currency = "string", price = "number", weapon = "string", ready = "boolean" }

	t.test("catalogue: no item can say anything about damage, reach, speed or cells", function()
		local n = 0
		for id, item in Catalogue.ITEMS do
			n += 1
			for field, value in item do
				expect.truthy(FIELDS[field], `{id} has a field "{field}"`)
				expect.equal(type(value), FIELDS[field], `{id}.{field}`)
			end
			expect.truthy(table.isfrozen(item), `{id} can be changed`)
		end
		expect.equal(n, #Catalogue.ORDER)
		-- Nor has what they are made of.
		for folder, fields in { Looks = { id = 1, kit = 1, palette = 1, paint = 1, dress = 1 }, WeaponLooks = { id = 1, weapon = 1, parts = 1 } } do
			for _, module in Core[folder]:GetChildren() do
				for field in require(module) do expect.truthy(fields[field], `{module.Name} has a field "{field}"`) end
			end
		end
		return `{n} items`
	end)

	t.test("catalogue: prices are whole, in the currency of the tier, and what is free has neither", function()
		for id, item in Catalogue.ITEMS do
			expect.truthy(#id <= 32 and string.match(id, "^%a+$"), `{id} as an id`)
			expect.truthy(#item.title > 0 and #item.about > 0, id)
			expect.equal(item.price == nil, item.currency == nil, id)
			expect.truthy(item.tier == "Basic" or item.tier == "Epic", id)
			if item.price then
				expect.truthy(Catalogue.CURRENCIES[item.currency], id)
				expect.truthy(item.price > 0 and item.price % 1 == 0, id)
				expect.equal(item.currency, if item.tier == "Epic" then "Premium" else "Arena", id)
			end
			if item.kind == "Weapon" then expect.equal(item.tier, "Basic", `{id}: a weapon is never sold for what only Robux buys`) end
		end
		expect.equal(Catalogue.CURRENCIES.Premium.earned, false); expect.equal(Catalogue.CURRENCIES.Arena.earned, true)
	end)

	t.test("catalogue: ten bodies, three looks for each weapon, and every look has its weapon", function()
		local bodies, looks = { Basic = 0, Epic = 0 }, {}
		for id, item in Catalogue.ITEMS do
			expect.equal(item.weapon ~= nil, item.kind == "Look", id)
			if item.kind == "Body" then
				bodies[item.tier] += 1
			elseif item.kind == "Look" then
				expect.equal(Catalogue.ITEMS[item.weapon] and Catalogue.ITEMS[item.weapon].kind, "Weapon", id)
				looks[item.weapon] = looks[item.weapon] or { Basic = 0, Epic = 0 }
				looks[item.weapon][item.tier] += 1
			end
		end
		expect.equal(bodies.Basic, 5); expect.equal(bodies.Epic, 5)
		for id, item in Catalogue.ITEMS do
			if item.kind == "Weapon" then expect.equal(looks[id] and looks[id].Basic, 2, id); expect.equal(looks[id].Epic, 1, id) end
		end
	end)

	t.test("catalogue: what is ready is there, and only that can be had", function()
		local ready = {}
		for id, item in Catalogue.ITEMS do
			expect.equal(Catalogue.item(id), if item.ready then item else nil, id)
			if item.ready then
				table.insert(ready, id)
				if item.kind == "Body" then expect.truthy(Core.Looks:FindFirstChild(id), id) end
				if item.kind == "Weapon" then expect.truthy(Weapons.all[id], id) end
				if item.kind == "Look" then expect.truthy(Core.WeaponLooks:FindFirstChild(id), id) end
				if item.kind == "Body" and item.tier == "Epic" then expect.truthy(Styles.bodies[id], `{id} is Epic and has nothing but its shape`) end
				if item.kind == "Look" and item.tier == "Epic" then expect.truthy(Styles.all[id], `{id} is Epic and has no effect of its own`) end
			end
		end
		for _, odd in { "Sample", "SampleSword", "", "ironvanguard", 5, {}, true } do expect.equal(Catalogue.item(odd), nil) end
		expect.equal(Catalogue.item(nil), nil)
		for _, id in { "Longsword", "Katana", "Hammer" } do expect.equal(Catalogue.item(id).price, nil, `{id} is everybody's`) end
		table.sort(ready)
		return `ready: {table.concat(ready, ", ")}`
	end)

	t.test("catalogue: nothing costs Robux before the owner of the game has said so", function()
		local ids = {}
		for _, pack in Catalogue.PACKS do
			expect.equal(ids[pack.id], nil); ids[pack.id] = true
			expect.truthy(Catalogue.CURRENCIES[pack.currency] and pack.coins > 0 and pack.coins % 1 == 0, pack.id)
			if not Catalogue.DECIDED then expect.equal(pack.product, nil, `{pack.id} has a product, and the prices are not decided`) end
			if pack.product then expect.equal(Catalogue.pack(pack.product), pack) end
		end
		expect.equal(Catalogue.pack(nil), nil); expect.equal(Catalogue.pack(0), nil); expect.equal(Catalogue.pack(123), nil)
		return if Catalogue.DECIDED then "decided" else "not decided, nothing for sale"
	end)
end
