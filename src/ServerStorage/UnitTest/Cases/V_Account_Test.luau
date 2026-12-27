--!nocheck
-- An account and its changes, without any store: each counts once, none makes a debt, and what cannot be is refused whole.
return function(t)
	local expect = t.expect
	local Account = require(game:GetService("ServerStorage").VoxelLab.Shop.Account)

	local BODY = { id = "Coat", kind = "Body", tier = "Basic", currency = "Arena", price = 100, ready = true }
	local LOOK = { id = "Edge", kind = "Look", tier = "Epic", currency = "Premium", price = 300, weapon = "Longsword", ready = true }
	local SPEAR = { id = "Spear", kind = "Weapon", tier = "Basic", currency = "Arena", price = 1000, ready = true }
	local HELLO = { id = "Salute", kind = "Emote", tier = "Basic", ready = true }
	local BOW = { id = "Bow", kind = "Emote", tier = "Basic", currency = "Arena", price = 200, ready = true }
	local function free(id) return { id = id, kind = "Weapon", tier = "Basic", ready = true } end
	local SWORD, KATANA, HAMMER = free("Longsword"), free("Katana"), free("Hammer")
	local NOW = 20000 * 86400 + 5
	local function earn(id, coins, more) local c = { kind = "earn", id = id, currency = "Arena", coins = coins }; for k, v in more or {} do c[k] = v end; return c end
	local function same(a, b)
		if type(a) ~= "table" or type(b) ~= "table" then return a == b end
		for k, v in a do if not same(v, b[k]) then return false end end
		for k in b do if a[k] == nil then return false end end
		return true
	end
	local function after(account, changes)
		for _, c in changes do local why; account, why = Account.apply(account, c, NOW); expect.equal(why, nil, c.id) end
		return account
	end

	t.test("account: every change counts once, however often it comes", function()
		local a = after(Account.new(), { earn("1", 500), { kind = "receipt", id = "R1", pack = "P", currency = "Premium", coins = 600 }, { kind = "buy", id = "2", item = BODY }, { kind = "wear", id = "3", item = BODY } })
		expect.equal(Account.coins(a, "Arena"), 400); expect.equal(Account.coins(a, "Premium"), 600); expect.equal(a.owned.Coat, NOW); expect.equal(a.worn.body, "Coat")
		local b, why, paid = Account.apply(a, earn("1", 500), NOW); expect.equal(b, a); expect.equal(why, nil); expect.equal(paid, 0)
		expect.equal((Account.apply(a, { kind = "receipt", id = "R1", pack = "P", currency = "Premium", coins = 600 }, NOW)), a)
		b, why = Account.apply(a, { kind = "buy", id = "2", item = BODY }, NOW); expect.equal(b, a); expect.equal(why, nil, "it has been bought by this very change")
		-- A receipt is known when a hundred other changes have come since.
		for i = 1, 100 do a = after(a, { earn(`x{i}`, 1) }) end
		expect.equal(#a.done, Account.DONE); expect.equal(Account.knows(a, { kind = "receipt", id = "R1" }), true)
		expect.equal(Account.coins(after(a, { { kind = "receipt", id = "R1", pack = "P", currency = "Premium", coins = 600 } }), "Premium"), 600)
	end)

	t.test("account: buying takes the price of the item, never makes a debt, and never sells twice", function()
		local a = after(Account.new(), { earn("1", 150) })
		local b, why = Account.apply(a, { kind = "buy", id = "2", item = SPEAR }, NOW); expect.equal(why, "coins"); expect.equal(b, a, "nothing has changed, and the id is free")
		expect.equal(select(2, Account.apply(a, { kind = "buy", id = "2", item = LOOK }, NOW)), "coins", "the other currency does not help")
		a = after(a, { { kind = "buy", id = "2", item = BODY } }); expect.equal(Account.coins(a, "Arena"), 50)
		expect.equal(select(2, Account.apply(a, { kind = "buy", id = "3", item = BODY }, NOW)), "owned")
		expect.equal(select(2, Account.apply(a, { kind = "buy", id = "4", item = HELLO }, NOW)), "owned", "what is free is everybody's")
	end)

	t.test("account: what is paid once is paid once, and a day pays only so much", function()
		local a, why, paid = Account.new(), nil, nil
		local limit, tomorrow = { daily = { source = "versus", most = 600, date = 20000 } }, { daily = { source = "versus", most = 600, date = 20001 } }
		for i, want in { 250, 250, 100, 0 } do a, why, paid = Account.apply(a, earn(`{i}`, 250, limit), NOW); expect.equal(paid, want) end
		expect.equal(Account.coins(a, "Arena"), 600)
		a, why, paid = Account.apply(a, earn("5", 40, { daily = { source = "tasks", most = 200, date = 20000 } }), NOW); expect.equal(paid, 40, "another source has its own")
		a, why, paid = Account.apply(a, earn("5b", 250, limit), NOW + 86400); expect.equal(paid, 0, "written the next day, and still of this one")
		a, why, paid = Account.apply(a, earn("6", 250, tomorrow), NOW); expect.equal(paid, 250, "the next day")
		a, why, paid = Account.apply(a, earn("7", 250, limit), NOW); expect.equal(paid, 250); expect.equal(a.day.date, 20001, "a server whose clock is behind does not bring the day back")
		local c = Account.coins(a, "Arena")
		a, why, paid = Account.apply(a, earn("8", 50, { once = "Normal:5" }), NOW); expect.equal(paid, 50)
		a, why, paid = Account.apply(a, earn("9", 50, { once = "Normal:5" }), NOW); expect.equal(paid, 0); expect.equal(Account.coins(a, "Arena"), c + 50)
	end)

	t.test("account: nobody earns premium coins, and coins are whole", function()
		for _, bad in { earn("1", 5, { currency = "Premium" }), earn("1", -5), earn("1", 1.5), earn("1", 0 / 0), earn("1", math.huge), earn("1", 5, { currency = "Gems" }) } do
			expect.equal((pcall(Account.apply, Account.new(), bad, NOW)), false)
		end
	end)

	t.test("account: only one's own is worn; three different weapons, eight different emotes", function()
		local a = after(Account.new(), { earn("1", 1000), { kind = "receipt", id = "R", pack = "P", currency = "Premium", coins = 300 } })
		for _, item in { BODY, LOOK } do expect.equal(select(2, Account.apply(a, { kind = "wear", id = "2", item = item }, NOW)), "not owned") end
		expect.equal(select(2, Account.apply(a, { kind = "wear", id = "2", item = HELLO }, NOW)), "not worn")
		a = after(a, { { kind = "buy", id = "3", item = LOOK }, { kind = "wear", id = "4", item = LOOK }, { kind = "buy", id = "5", item = BODY }, { kind = "wear", id = "6", item = BODY } })
		expect.equal(a.worn.looks.Longsword, "Edge")
		local b = after(a, { { kind = "bare", id = "7", what = "Longsword" }, { kind = "bare", id = "8", what = "Body" } })
		expect.equal(next(b.worn.looks), nil); expect.equal(b.worn.body, nil); expect.equal(a.worn.body, "Coat", "the account from before is as it was")
		for _, bad in { {}, { SWORD, KATANA }, { SWORD, SWORD, KATANA }, { SWORD, KATANA, BODY }, { SWORD, KATANA, HAMMER, SPEAR } } do
			expect.equal(select(2, Account.apply(a, { kind = "carry", id = "9", items = bad }, NOW)), "not three")
		end
		expect.equal(table.concat(after(a, { { kind = "carry", id = "9", items = { HAMMER, SPEAR, SWORD } } }).worn.loadout, " "), "Hammer Spear Longsword")
		expect.equal(select(2, Account.apply(a, { kind = "wheel", id = "9", items = { HELLO, BOW } }, NOW)), "not owned")
		expect.equal(select(2, Account.apply(a, { kind = "wheel", id = "9", items = { HELLO, HELLO } }, NOW)), "no emotes")
		expect.equal(table.concat(after(a, { { kind = "wheel", id = "9", items = { HELLO } } }).worn.emotes), "Salute")
	end)

	t.test("account: a body gets what there is and what is its own, and always three weapons", function()
		local items = { Coat = BODY, Edge = LOOK, Spear = SPEAR, Longsword = SWORD, Katana = KATANA, Hammer = HAMMER }
		local function item(id) return items[id] end
		local FREE = { "Longsword", "Katana", "Hammer" }
		local a = Account.new()
		local o = Account.outfit(a, item, FREE, false); expect.equal(o.skin, nil); expect.equal(next(o.looks), nil); expect.equal(table.concat(o.loadout, " "), "Longsword Katana Hammer")
		a.worn = { body = "Coat", looks = { Longsword = "Edge", Hammer = "Edge", Katana = "Gone" }, loadout = { "Spear", "Hammer", "Longsword" }, emotes = {} }
		o = Account.outfit(a, item, FREE, false); expect.equal(o.skin, nil, "not owned"); expect.equal(next(o.looks), nil); expect.equal(table.concat(o.loadout, " "), "Hammer Longsword Katana")
		o = Account.outfit(a, item, FREE, true); expect.equal(table.concat(o.loadout, " "), "Spear Hammer Longsword", "open to everybody"); expect.equal(o.skin, nil, "but not the skins")
		a.owned = { Coat = 1, Edge = 1, Spear = 1 }
		o = Account.outfit(a, item, FREE, false); expect.equal(o.skin, "Coat"); expect.equal(o.looks.Longsword, "Edge"); expect.equal(o.looks.Hammer, nil, "a look is of one weapon"); expect.equal(table.concat(o.loadout, " "), "Spear Hammer Longsword")
		items.Coat, items.Spear = nil, nil -- taken out of the shop
		o = Account.outfit(a, item, FREE, true); expect.equal(o.skin, nil); expect.equal(table.concat(o.loadout, " "), "Hammer Longsword Katana")
	end)

	t.test("account: what stands in the store is read, kept whole, or left alone", function()
		local a = Account.read(nil); expect.truthy(same(a, Account.new()))
		local full = after(a, { earn("1", 500, { once = "m" }), { kind = "buy", id = "2", item = BODY } })
		expect.truthy(same(Account.read(full), full), "as it was written")
		expect.truthy(Account.read(full) ~= full and Account.read(full).coins ~= full.coins, "a copy")
		local more = Account.read({ version = 1, coins = { Gems = 5 }, later = { x = 1 }, worn = { body = "Coat", hat = "Tall" } })
		expect.equal(more.later.x, 1); expect.equal(more.worn.hat, "Tall"); expect.equal(Account.coins(after(more, { earn("1", 5) }), "Gems"), 5, "a currency of which this server knows nothing")
		expect.equal(more.worn.body, "Coat"); expect.equal(#more.done, 0); expect.equal(Account.new().later, nil)
		local b, why = Account.read({ version = 2, coins = { Arena = 9 } }); expect.equal(b, nil); expect.equal(why, "newer")
		for _, odd in { 5, "x", {}, false, { version = "1" }, { version = 0 }, { version = 0.5 }, { version = 0 / 0 }, { version = 1, coins = 3 }, { version = 1, worn = { looks = "a" } } } do
			b, why = Account.read(odd); expect.equal(b, nil); expect.equal(why, "unreadable")
		end
	end)
end
