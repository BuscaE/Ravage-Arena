--!nocheck
-- Somebody who wants coins for nothing: on two servers at once, gone in the middle of it, with one receipt for two, with a store
-- that is late, lies or never answers, with an account that is full or broken. What the shop's other tests already show is not
-- repeated here; docs/ravage-shop-plan.md, part 3, has the list of all of it.
return function(t)
	local expect, here = t.expect, t.here
	local ServerStorage, ReplicatedStorage = game:GetService("ServerStorage"), game:GetService("ReplicatedStorage")
	local Shop = ServerStorage.VoxelLab.Shop
	local Account, Accounts, Counter, Rewards, Till = require(Shop.Account), require(Shop.Accounts), require(Shop.Counter), require(Shop.Rewards), require(Shop.Till)
	local Catalogue = require(ReplicatedStorage.VoxelNet.Catalogue)
	local SlowStore = require(ServerStorage.UnitTest.SlowStore)
	local world = SlowStore.world

	local function item(id, price, currency) return { id = id, kind = "Body", tier = "Basic", currency = currency or "Arena", price = price, ready = true } end
	local COAT, HOOD, CROWN = item("Coat", 100), item("Hood", 100), item("Crown", 300, "Premium")
	local PACK = { id = "P600", currency = "Premium", coins = 600, product = 77, proposal = 1 }
	local function rich(W, arena) local a = Account.new(); a.coins = { Arena = arena }; W.data.User_7 = a; return a end
	local function coins(W, currency) return Account.coins(W.data.User_7, currency or "Arena") end
	local function earn(A, n, id) return A:put(7, { kind = "earn", id = id or A:name(), currency = "Arena", coins = n }) end
	local function receive(A, purchase) return Till.receive({ accounts = A, pack = function() return PACK end, tell = function() end, warn = function() end }, { PurchaseId = purchase, PlayerId = 7, ProductId = 77 }) end

	t.test("thief: on two servers at once coins for one item buy one, the same item is paid once, and a gift is given once", function()
		for _, twice in { false, true } do
			local W = world(); rich(W, 150); W.twice = twice; local A, B = W.server(), W.server(); A:load(7); B:load(7); W.run(1)
			expect.equal(Account.coins(A:of(7), "Arena"), 150); expect.equal(Account.coins(B:of(7), "Arena"), 150, "both believe that there is enough")
			local one, two = "?", "?"; W.go(function() one = A:buy(7, COAT) end); W.go(function() two = B:buy(7, HOOD) end); W.run(3)
			expect.equal(one, nil); expect.equal(two, "coins"); expect.equal(coins(W), 50); expect.equal(W.data.User_7.owned.Hood, nil)
			W = world(); rich(W, 500); A, B = W.server(), W.server(); A:load(7); B:load(7); W.run(1)
			W.go(function() one = A:buy(7, COAT) end); W.go(function() two = B:buy(7, COAT) end); W.run(3); expect.equal(one, nil); expect.equal(two, "owned"); expect.equal(coins(W), 400)
			for _, S in { A, B } do S:put(7, { kind = "earn", id = S:name(), currency = "Arena", coins = 150, once = "First" }) end
			W.run(10); expect.equal(coins(W), 550)
		end
	end)

	t.test("thief: gone in the middle of a purchase, and back on another server: price and item together, or neither", function()
		local ways = {}
		for _, how in { "well", "fails", "lies" } do
			for _, away in { 0.1, 0.4, 1, 3, 7, 9 } do
				local W = world(); rich(W, 150); local A, B = W.server(), W.server(); A:load(7); W.run(1); W.slow = 0.3
				if how ~= "well" then W[how] = 3 end
				local why = "?"; W.go(function() why = A:buy(7, COAT) end); W.run(away); A:leave(7); B:load(7); W.run(0.5)
				local two = W.ask(60, B.buy, B, 7, HOOD); W.run(120)
				local own = W.data.User_7.owned; local n = (if own.Coat then 1 else 0) + (if own.Hood then 1 else 0)
				expect.equal(coins(W), 150 - 100 * n, `{how} {away}: {why}, {two}`); expect.truthy(n <= 1); expect.truthy(why == "silent" or (why == nil) == (own.Coat ~= nil), `{how} {away}: {why}`) -- silent: nobody knows yet
				expect.equal(next(A.people), nil, `{how} {away}: something is left`)
				ways[`{how}: {n}`] = true
			end
		end
		expect.truthy(ways["well: 1"] and ways["lies: 1"])
	end)

	t.test("thief: a server that dies between writing the coins and telling Roblox: the next one is asked, and pays nothing more", function()
		local W = world(); rich(W, 0); local A, B = W.server(), W.server(); A:load(7); W.run(1); W.lies = 1
		local told = "?"; W.go(function() told = receive(A, "R1") end); W.run(0.5); expect.equal(coins(W, "Premium"), 600); expect.equal(told, "?"); W.threads = {} -- and is no more
		B:load(7); W.run(1); expect.equal((W.ask(5, receive, B, "R1")), true); expect.equal(coins(W, "Premium"), 600)
		-- two servers, the first of which only gets through later
		W.fails = 1; W.go(function() told = receive(B, "R2") end); local C = W.server(); W.run(0.4); expect.equal((W.ask(5, receive, C, "R2")), true); W.run(20); expect.equal(told, true); expect.equal(coins(W, "Premium"), 1200)
	end)

	t.test("thief: a write that came through and said it had not is not paid again, however often clothes are changed meanwhile", function()
		local W = world(); rich(W, 0); local A = W.server(); A:load(7); W.run(1)
		W.lies = 1; earn(A, 100, "E1"); A:leave(7); W.run(0.5); expect.equal(coins(W), 100); expect.equal(A.people[7].failures, 1)
		local a = W.data.User_7; a.owned.Coat = 1 -- on another server, before the first one tries again
		for i = 1, 200 do
			for _, change in { { kind = "wear", item = COAT }, { kind = "bare", what = "Body" }, { kind = "carry", items = { Catalogue.ITEMS.Longsword, Catalogue.ITEMS.Katana, Catalogue.ITEMS.Hammer } }, { kind = "wheel", items = {} } } do
				change.id = `c{i}`; local why; a, why = Account.apply(a, change, 1); expect.equal(why, nil)
			end
		end
		W.data.User_7 = a; W.run(60); expect.equal(coins(W), 100); expect.equal(next(A.people), nil)
	end)

	t.test("thief: a store that never answers gives nothing, says so after a minute, and holds up neither Roblox nor the end of the server", function()
		local W = world(); rich(W, 500); local A = W.server(); A:load(7); W.run(1); W.slow = 1e6
		local why, _, took = W.ask(90, A.buy, A, 7, COAT); expect.equal(why, "silent"); expect.truthy(took > 30 and took < 70, `{took} s`); expect.equal(A:state(7), "silent", "and nothing more is sold, for Robux neither")
		expect.equal((W.ask(5, A.buy, A, 7, HOOD)), "silent"); expect.equal(A:of(7).owned.Coat, nil); expect.equal(Account.coins(A:of(7), "Arena"), 500)
		local ok, _, long = W.ask(130, receive, A, "R1"); expect.equal(ok, false); expect.truthy(long < 125); expect.equal(Account.coins(A:of(7), "Premium"), 0)
		ok, _, long = W.ask(30, A.finish, A, 24); expect.equal(ok, false); expect.truthy(long < 24.5); expect.equal(coins(W), 500); expect.equal(W.writes, 0)
		W.slow = 0.2; local B = W.server(); B:load(7); W.run(1); expect.equal((W.ask(5, B.buy, B, 7, COAT)), nil); expect.equal((W.ask(5, receive, B, "R1")), true); expect.equal(coins(W), 400); expect.equal(coins(W, "Premium"), 600)
		-- one that answers after all, long after: once
		W = world(); rich(W, 500); A = W.server(); A:load(7); W.run(1); W.slow = 200; expect.equal((W.ask(90, A.buy, A, 7, COAT)), "silent"); W.slow = 0.2; W.run(200)
		expect.equal(A:state(7), "open"); expect.truthy(A:of(7).owned.Coat); expect.equal(coins(W), 400); expect.equal((W.ask(5, A.buy, A, 7, COAT)), "owned")
	end)

	t.test("thief: an account with everything in it is small, and one that the store will not take grants nothing", function()
		local a = Account.new(); a.coins = { Arena = 123456789, Premium = 123456789 }
		for id in Catalogue.ITEMS do a.owned[id] = 1728000000 end
		for i = 1, 1000 do a = Account.apply(a, { kind = "receipt", id = string.format("%032d", i), pack = "Premium2800", currency = "Premium", coins = 2800 }, 1728000000) end
		for i = 1, 200 do a = Account.apply(a, { kind = "earn", id = `ABCDEF12:100.{i}:wave`, currency = "Arena", coins = 1 }, 1728000000) end
		local function size(v) -- as JSON
			if type(v) ~= "table" then return #tostring(v) + 2 end
			local n = 2; for k, x in v do n += size(x) + 1 + (if type(k) == "string" then #k + 3 else 0) end; return n
		end
		local whole, receipts = size(a), size(a.receipts); expect.truthy(whole < 4194304 / 10, `{whole} bytes`)
		-- beyond what a key holds every write fails: no coins, no receipt, and Roblox keeps the purchase open
		local W = world(); rich(W, 0); local A = W.server(); A:load(7); W.run(1); W.fails = math.huge; expect.equal((W.ask(130, receive, A, "R1")), false); expect.equal(coins(W, "Premium"), 0)
		return `{whole} bytes with 1000 receipts, room for about {(4194304 - whole + receipts) // (receipts // 1000)}`
	end)

	-- What is counted and is no number closes the account; whatever else is odd is only not worn and not owned.
	local SPOILT = {
		["coins that are a word"] = function(a) a.coins.Arena = "many" end, ["half a coin"] = function(a) a.coins.Arena = 10.5 end, ["a debt"] = function(a) a.coins.Arena = -50 end,
		["coins without end"] = function(a) a.coins.Premium = math.huge end, ["coins that are no number"] = function(a) a.coins.Arena = 0 / 0 end,
		["deeds that are words"] = function(a) for _, what in { "felled", "limbs", "parries", "waves", "wave", "great", "monsters" } do a.day.did[what] = "x" end end, ["a payment that is a word"] = function(a) a.day.paid.versus = "x" end, ["a payment without end"] = function(a) a.day.paid.versus = math.huge end,
	}
	local ODD = {
		["a list of numbers for weapons"] = function(a) a.worn.loadout = { 1, {}, true } end, ["a look that is a number"] = function(a) a.worn.looks = { Longsword = 5 } end, ["a body that is a list"] = function(a) a.worn.body = {} end,
		["emotes that are lists"] = function(a) a.worn.emotes = { {} } end, ["things without a name"] = function(a) a.owned = { "Coat" } end, ["receipts that are numbers"] = function(a) a.receipts = { R = 5 } end, ["ids that are lists"] = function(a) a.done = { {} } end,
	}
	-- Two players join, look, buy and win a wave; the account of the first is spoilt.
	local function both(name, spoil)
		local W = world(); rich(W, 5000).day.date = 20000; spoil(W.data.User_7); local A, C = W.server(), { W = W, got = { [7] = {}, [8] = {} }, before = SlowStore.copy(W.data.User_7) }; C.A = A
		local counter = Counter.new({ accounts = A, send = function(id, m) table.insert(C.got[id], m) end, now = A.io.now, spawn = A.io.spawn, date = function() return 20000 end, plays = function() return nil end, dress = function() end },
			Rewards.new({ put = function(id, change) return A:put(id, change) end, of = function(id) return A:of(id) end, date = function() return 20000 end, server = "s" }))
		local function share(id) return { id = id, felled = 1, helped = 0, limbs = 1, parries = 0, monsters = 0, victims = {}, wounded = {}, present = 9 } end
		local ok, why = pcall(function()
			counter:join(7); counter:join(8); W.step = function() counter:step() end
			for id = 7, 8 do counter:asked(id, { kind = "account" }) end; W.run(2)
			for id = 7, 8 do counter:asked(id, { kind = "buy", item = "ArenaVeteran", seen = 500 }) end; W.run(2)
			counter:over({ match = 1, kind = "Wave", mode = "Endless", difficulty = "Normal", format = "", wave = 1, boss = false, counted = 1, won = true, earned = true, lost = 0, total = 2, seconds = 9, shares = { share(7), share(8) } }); W.run(10)
		end)
		expect.truthy(ok, `{name}: {why}`); expect.equal(coins({ data = { User_7 = W.data.User_8 } }), 159, `{name}: the other one has the gift and the wave`)
		function C.answer() for _, m in C.got[7] do if m.answer then return m.answer.why or "bought" end end; return nil end
		return C
	end
	local function same(a, b) if type(a) ~= "table" or type(b) ~= "table" then return a == b or (a ~= a and b ~= b) end; for k, v in a do if not same(v, b[k]) then return false end end; for k in b do if a[k] == nil then return false end end; return true end

	t.test("thief: a broken account is left as it is, buys and gets nothing, and no other player notices", function()
		for name, spoil in SPOILT do
			local C = both(name, spoil); expect.equal(C.A:state(7), "closed", name); expect.equal(C.answer(), "closed", name); expect.equal((C.W.ask(5, receive, C.A, "R1")), false, name)
			expect.truthy(same(C.W.data.User_7, C.before), `{name}: it has been written to`); expect.truthy(#C.W.warnings >= 1, `{name}: nobody is told`)
		end
		for name, spoil in ODD do
			local C = both(name, spoil); expect.equal(C.A:state(7), "open", name); expect.equal(C.answer(), "bought", name); expect.equal((C.W.ask(5, receive, C.A, "R1")), true, name)
			expect.equal(coins(C.W), 5000 + 150 - 500 + 9, name); expect.equal(coins(C.W, "Premium"), 600)
		end
	end)

	t.test("thief: whatever two servers, a bad store and one player do, each coin was earned or paid for, and each item paid", function()
		local GOODS, sold, bad = { COAT, HOOD, item("Boots", 40), CROWN }, 0, 0
		for seed = 1, 120 do
			local rng, W = Random.new(seed), world(); rich(W, 200); local S = { W.server(), W.server(), W.server() }
			local earned, asked, granted, bought = 200, {}, {}, {}
			local often = if seed % 2 == 0 then 0.04 else 0.15
			for _ = 1, 60 do
				local A, what = S[rng:NextInteger(1, 3)], rng:NextNumber()
				W.slow, W.twice = rng:NextNumber(0.1, 3), rng:NextNumber() < 0.2
				if rng:NextNumber() < often then W.fails = rng:NextInteger(1, 4); bad += 1 end
				if rng:NextNumber() < often then W.lies = rng:NextInteger(1, 4); bad += 1 end
				if what < 0.2 then A:load(7) elseif what < 0.35 then A:leave(7)
				elseif what < 0.55 then local n = rng:NextInteger(1, 30); if not earn(A, n) then earned += n end
				elseif what < 0.65 then for i = 1, 20 do A:put(7, if i % 2 == 0 then { kind = "bare", id = A:name(), what = "Body" } else { kind = "wear", id = A:name(), item = COAT }) end
				elseif what < 0.85 then local good = GOODS[rng:NextInteger(1, 4)]; W.go(function() if not A:buy(7, good) then bought[good.id] = true end end)
				else local id = `R{rng:NextInteger(1, 6)}`; asked[id] = true; W.go(function() if receive(A, id) then granted[id] = true; assert(W.data.User_7.receipts[id], "granted before it stands there") end end) end
				W.run(rng:NextNumber(0, 4))
				local a = W.data.User_7; for _, n in a.coins do expect.truthy(n >= 0, `seed {seed}: a debt`) end
				for id in granted do expect.truthy(a.receipts[id], `seed {seed}: {id}`) end
			end
			W.fails, W.lies, W.twice, W.slow = 0, 0, false, 0.1; for _, A in S do A:leave(7) end; W.run(300)
			local a, premium = W.data.User_7, 0
			for _, A in S do expect.equal(next(A.people), nil, `seed {seed}: something is left`) end
			for id in asked do expect.truthy(a.receipts[id], `seed {seed}: paid for and never given`) end
			for _, r in a.receipts do premium += r.coins end
			for _, good in GOODS do if a.owned[good.id] then sold += 1; if good.currency == "Arena" then earned -= good.price else premium -= good.price end else expect.equal(bought[good.id], nil, `seed {seed}: bought and not there`) end end
			expect.equal(a.coins.Arena, earned, `seed {seed}: Arena`); expect.equal(a.coins.Premium or 0, premium, `seed {seed}: Premium`)
		end
		return `{sold} items sold, the store was bad {bad} times`
	end)

	-- The real store as far as it can be seen from here: which one, under which key, and whose it is said to be.
	t.test("thief: a player of a test, whose id is below zero, and a real one have nothing in common; what happens in Studio stays there", function()
		if not here then return "only with the stand-in: the real store is not touched" end
		local service, run = game:GetService("DataStoreService"), game:GetService("RunService"); local get, studio = service.GetDataStore, run.IsStudio
		local stores = {}
		service.GetDataStore = function(_, name)
			local s = stores[name] or { data = {}, users = {}, cached = 0 }; stores[name] = s
			return {
				GetAsync = function(_, key, options) if options == nil or options.UseCache ~= false then s.cached += 1 end; return SlowStore.copy(s.data[key]) end,
				UpdateAsync = function(_, key, change) local new, users = change(SlowStore.copy(s.data[key])); if new ~= nil then s.data[key], s.users[key] = SlowStore.copy(new), users or {} end end,
			}
		end
		local ok, why = pcall(function()
			for _, inside in { true, false } do
				run.IsStudio = function() return inside end
				local W = world(); local A = W.server({ store = Accounts.open().io.store }); local name = if inside then "AccountsStudio" else "Accounts"
				for i, id in { -1, 1, -2, 2, 12 } do A:load(id); A:put(id, { kind = "earn", id = A:name(), currency = "Arena", coins = i }) end; W.run(8)
				local s, n = stores[name], 0; for _ in s.data do n += 1 end; expect.equal(n, 5); expect.equal(s.cached, 0)
				for i, id in { -1, 1, -2, 2, 12 } do expect.equal(s.data[`User_{id}`].coins.Arena, i, `{id}`); expect.equal(table.concat(s.users[`User_{id}`], " "), if id > 0 then `{id}` else "", `whose User_{id} is`) end
				expect.equal((W.ask(5, A.buy, A, 1, item("Coat", 2))), nil); expect.equal(s.data["User_-1"].owned.Coat, nil); expect.equal(s.data["User_-1"].coins.Arena, 1); expect.equal(s.data.User_1.coins.Arena, 0)
				if inside then expect.equal(stores.Accounts, nil, "Studio does not even ask for the real store") end
			end
			local count = 0; for _ in stores do count += 1 end; expect.equal(count, 2)
		end)
		service.GetDataStore, run.IsStudio = get, studio
		if not ok then error(why, 0) end
	end)
end
