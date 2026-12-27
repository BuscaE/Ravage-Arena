--!nocheck
-- Accounts against a store that is slow, fails, answers "failed" although it has written, runs a change twice, is written to
-- by another server, or is not there at all. In short: coins are neither lost nor doubled, whatever it does.
return function(t)
	local expect = t.expect
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Accounts = require(Lab.Shop.Accounts)
	local Account = require(Lab.Shop.Account)
	local Till = require(Lab.Shop.Till)
	local SlowStore = require(game:GetService("ServerStorage").UnitTest.SlowStore)
	local world, copy = SlowStore.world, SlowStore.copy

	local COAT = { id = "Coat", kind = "Body", tier = "Basic", currency = "Arena", price = 100, ready = true }
	local EDGE = { id = "Edge", kind = "Look", tier = "Epic", currency = "Premium", price = 300, weapon = "Longsword", ready = true }
	local PACK = { id = "P600", currency = "Premium", coins = 600, product = 77, proposal = 1 }

	local function start(arena, premium) local a = Account.new(); a.coins = { Arena = arena, Premium = premium }; return a end
	local function earn(A, id, coins) return A:put(id, { kind = "earn", id = A:name(), currency = "Arena", coins = coins }) end
	local function coins(W, currency) return Account.coins(W.data.User_7, currency or "Arena") end

	t.test("accounts: read once, earned at once, written together, there on the next server", function()
		local W = world(); W.data.User_7 = start(50); local A = W.server(); A:load(7)
		expect.equal(A:state(7), "loading"); expect.equal(A:of(7), nil); W.run(1); expect.equal(A:state(7), "open"); expect.equal(Account.coins(A:of(7), "Arena"), 50)
		for _ = 1, 5 do local why, paid = earn(A, 7, 10); expect.equal(why, nil); expect.equal(paid, 10) end
		expect.equal(Account.coins(A:of(7), "Arena"), 100, "shown at once"); expect.equal(coins(W), 50)
		W.run(8); expect.equal(coins(W), 100); expect.equal(W.writes, 1, "five changes in one write")
		A:leave(7); W.run(1); expect.equal(next(A.people), nil, "nothing is kept of whoever has gone")
		local B = W.server(); B:load(7); W.run(1); expect.equal(Account.coins(B:of(7), "Arena"), 100)
	end)

	t.test("accounts: whoever goes is written at once, and coins from before the first answer count", function()
		local W = world(); W.data.User_7 = start(50); W.slow = 4; local A = W.server(); A:load(7)
		local why, paid = earn(A, 7, 10); expect.equal(why, nil); expect.equal(paid, nil, "nobody knows yet"); A:leave(7); W.run(9)
		expect.equal(coins(W), 60); expect.equal(next(A.people), nil)
		-- the wave is won after they have left: their part of it still counts
		earn(A, 7, 5); A:put(7, { kind = "did", id = A:name(), currency = "Arena", date = 20000, add = { limbs = 3 }, most = {}, tasks = {}, all = 0 }); W.run(9)
		expect.equal(coins(W), 65); expect.equal(W.data.User_7.day.did.limbs, 3); expect.equal(next(A.people), nil)
	end)

	t.test("accounts: a purchase shows when it is written; a late answer is waited for and takes the price once", function()
		local W = world(); W.data.User_7 = start(250); local A = W.server(); A:load(7); W.run(1); W.slow = 25
		local seen; W.go(function() A:buy(7, COAT) end); seen = A:of(7); expect.equal(seen.owned.Coat, nil); expect.equal(Account.coins(seen, "Arena"), 250)
		W.run(26); expect.truthy(A:of(7).owned.Coat); expect.equal(coins(W), 150)
		W.slow = 0.2; expect.equal((W.ask(5, A.buy, A, 7, COAT)), "owned"); expect.equal((W.ask(5, A.buy, A, 7, EDGE)), "coins"); expect.equal(coins(W), 150)
	end)

	t.test("accounts: two purchases at the same moment, and coins for one", function()
		local W = world(); W.data.User_7 = start(150); local A = W.server(); A:load(7); W.run(1)
		local first, second = "?", "?"; W.go(function() first = A:buy(7, COAT) end); W.go(function() second = A:buy(7, { id = "Hood", kind = "Body", currency = "Arena", price = 100, ready = true }) end)
		W.run(3); expect.equal(first, nil); expect.equal(second, "coins"); expect.equal(coins(W), 50)
	end)

	t.test("accounts: a store that says failed although it has written: nothing counts twice", function()
		local W = world(); W.data.User_7 = start(100); local A = W.server(); A:load(7); W.run(1)
		W.lies = 3; earn(A, 7, 10); earn(A, 7, 10); W.run(40); expect.equal(coins(W), 120); expect.equal(W.writes, 1); expect.equal(Account.coins(A:of(7), "Arena"), 120)
		W.lies = 1; local why = W.ask(8, A.buy, A, 7, COAT); expect.equal(why, nil, "bought, and told so"); expect.equal(coins(W), 20); expect.equal(W.writes, 2)
	end)

	t.test("accounts: a purchase that nobody could confirm is not sold again; the truth shows with the next answer", function()
		local W = world(); W.data.User_7 = start(250); local A = W.server(); A:load(7); W.run(1)
		W.lies, W.slow = 1, 0.2; W.go(function() W.run(0) end)
		local why; W.go(function() why = A:buy(7, COAT) end); W.run(0.3); W.fails = 4; W.run(12)
		expect.equal(why, "silent"); expect.equal(A:state(7), "silent"); expect.equal((W.ask(1, A.buy, A, 7, COAT)), "silent", "nothing is sold meanwhile"); expect.equal(A:of(7).owned.Coat, nil)
		W.run(60); expect.equal(A:state(7), "open"); expect.truthy(A:of(7).owned.Coat); expect.equal(Account.coins(A:of(7), "Arena"), 150); expect.equal(coins(W), 150)
	end)

	t.test("accounts: the store fails when somebody buys: nothing is taken, nothing given, and not later either", function()
		local W = world(); W.data.User_7 = start(250); local A = W.server(); A:load(7); W.run(1); W.fails = 5
		local why, _, took = W.ask(20, A.buy, A, 7, COAT); expect.equal(why, "silent"); expect.truthy(took < 10, `{took} s`)
		W.run(120); expect.equal(A:state(7), "open"); expect.equal(coins(W), 250); expect.equal(W.data.User_7.owned.Coat, nil)
	end)

	t.test("accounts: the store runs a change twice and another server writes in between: both count", function()
		local W = world(); W.data.User_7 = start(250); local A, B = W.server(), W.server(); A:load(7); B:load(7); W.run(1)
		W.twice = true; W.between = function() W.between = nil; local a = copy(W.data.User_7); a.coins.Arena += 1000; W.data.User_7 = a end
		expect.equal((W.ask(5, A.buy, A, 7, COAT)), nil); expect.equal(coins(W), 1150)
		W.twice = false; earn(A, 7, 5); earn(B, 7, 7); expect.equal((W.ask(5, B.buy, B, 7, COAT)), "owned", "B had not seen it"); W.run(10); expect.equal(coins(W), 1162)
	end)

	t.test("accounts: a store that is silent for ten minutes loses no coins, and complains once", function()
		local W = world(); W.data.User_7 = start(5); W.fails = math.huge; local A = W.server(); A:load(7); W.run(3); expect.equal(A:state(7), "silent"); expect.equal(A:of(7), nil)
		expect.equal((A:put(7, { kind = "wear", id = "w", item = COAT })), "silent")
		for _ = 1, 100 do earn(A, 7, 10); W.run(6) end
		expect.truthy(W.calls < 40, `{W.calls} calls in ten minutes`); expect.equal(#W.warnings, 1)
		W.fails, W.lies = 0, 2; W.run(120); expect.equal(coins(W), 1005); expect.equal(A:state(7), "open"); expect.equal(Account.coins(A:of(7), "Arena"), 1005)
		return `{W.calls} calls`
	end)

	t.test("accounts: whoever cannot decide what to wear while the store is silent fills no queue; the last word counts", function()
		local W = world(); W.data.User_7 = start(500); local A = W.server(); A:load(7); W.run(1); W.ask(5, A.buy, A, 7, COAT); W.fails = 6; earn(A, 7, 5); W.run(8)
		for i = 1, 1001 do A:put(7, if i % 2 == 1 then { kind = "wear", id = A:name(), item = COAT } else { kind = "bare", id = A:name(), what = "Body" }) end
		earn(A, 7, 5); expect.truthy(#A.people[7].queue <= 4, `{#A.people[7].queue} in the queue`); expect.equal(A:of(7).worn.body, "Coat")
		W.run(120); expect.equal(W.data.User_7.worn.body, "Coat"); expect.equal(coins(W), 410)
	end)

	t.test("accounts: whoever changes again while the first change is being written loses no coins by it", function()
		local W = world(); W.data.User_7 = start(500); local A = W.server(); A:load(7); W.run(1); W.ask(5, A.buy, A, 7, COAT); W.run(8); W.slow = 3
		A:put(7, { kind = "wear", id = A:name(), item = COAT }); local queue = A.people[7].queue
		for _ = 1, 200 do if queue[1].flying then break end; W.run(0.1) end; expect.equal(queue[1].flying, true)
		earn(A, 7, 10); A:put(7, { kind = "bare", id = A:name(), what = "Body" }); W.run(60)
		expect.equal(coins(W), 410); expect.equal(A:of(7).coins.Arena, 410); expect.equal(W.data.User_7.worn.body, nil, "the last word counts")
	end)

	t.test("accounts: where nothing can be saved, one call finds out; the account lasts as long as the server", function()
		for _, more in { { doubtful = true }, { store = "none" } } do
			local W = world(); W.fails = math.huge; local A = W.server(more); for id = 7, 9 do A:load(id) end; earn(A, 7, 150); W.run(5)
			expect.equal(A:state(7), "unsaved"); expect.truthy(W.calls <= 1); expect.truthy(#W.warnings <= 1)
			expect.equal(select(2, earn(A, 7, 50)), 50); expect.equal((W.ask(1, A.buy, A, 7, COAT)), nil); expect.equal(A:put(7, { kind = "wear", id = A:name(), item = COAT }), nil)
			expect.equal(Account.coins(A:of(7), "Arena"), 100); expect.equal(A:of(7).worn.body, "Coat"); expect.equal(Account.coins(A:of(8), "Arena"), 0)
			A:leave(7); W.run(1); A:load(7); W.run(1); expect.equal(A:of(7).worn.body, "Coat", "also for whoever comes back")
			expect.equal((W.ask(1, A.receipt, A, 7, "R", PACK, 5)), false); expect.equal(Account.coins(A:of(7), "Premium"), 0); expect.truthy(W.calls <= 1); expect.equal(A:finish(5), true)
		end
		local W = world(); local A = W.server({ doubtful = true }); A:load(7); A:load(8); W.run(2); expect.equal(A:state(7), "open"); expect.equal(A:state(8), "open")
		W.fails = 1; expect.equal((W.ask(9, A.receipt, A, 7, "R", PACK, 8)), true, "once it has worked, a failure is only a failure")
	end)

	t.test("accounts: an account of a later version of the game is left alone", function()
		local W = world(); W.data.User_7 = { version = 2, purse = 5 }; local A = W.server(); A:load(7); W.run(1); expect.equal(A:state(7), "closed"); expect.equal(A:of(7), nil)
		expect.equal((earn(A, 7, 5)), "closed"); expect.equal((W.ask(1, A.buy, A, 7, COAT)), "closed"); expect.equal((W.ask(3, A.receipt, A, 7, "R", PACK, 5)), false)
		W.run(10); expect.equal(W.writes, 0); expect.equal(W.data.User_7.purse, 5)
	end)

	t.test("accounts: the server closes: all is written, or it says how much is lost", function()
		local W = world(); local A = W.server(); for id = 1, 8 do A:load(id) end; W.run(1); W.fails, W.lies = 3, 3; for id = 1, 8 do earn(A, id, id); earn(A, id, 1) end
		expect.equal((W.ask(25, A.finish, A, 25)), true); for id = 1, 8 do expect.equal(Account.coins(W.data[`User_{id}`], "Arena"), id + 1) end
		W = world(); A = W.server(); A:load(7); W.run(1); W.fails = math.huge; earn(A, 7, 5); W.run(20)
		local ok, _, took = W.ask(12, A.finish, A, 10); expect.equal(ok, false); expect.truthy(took < 10.5); expect.truthy(string.find(W.warnings[#W.warnings], "1 change"))
	end)

	t.test("accounts: a change that is a mistake fails where it is made, and the queue goes on", function()
		local W = world(); local A = W.server(); A:load(7); W.run(1)
		expect.equal((pcall(function() A:put(7, { kind = "earn", id = "a", currency = "Premium", coins = 5 }) end)), false); expect.equal((pcall(function() A:put(7, { kind = "buy", id = "a", item = COAT }) end)), false)
		earn(A, 7, 5); W.run(8); expect.equal(coins(W), 5)
	end)

	-- The till -----------------------------------------------------------------------------------------------------------
	local function till(W, A)
		local T = { words = {}, warnings = {} }
		T.io = { accounts = A, pack = function(product) return if product == 77 then PACK else nil end, tell = function(id, word) table.insert(T.words, word) end, warn = function(text) table.insert(T.warnings, text) end }
		function T.receive(purchase, product) return Till.receive(T.io, { PurchaseId = purchase, PlayerId = 7, ProductId = product or 77 }) end
		return T
	end

	t.test("till: granted when coins and receipt stand in the store, and counted once: again, twice at once, on two servers", function()
		local W = world(); local A, B = W.server(), W.server(); local T, U = till(W, A), till(W, B); A:load(7); W.run(1)
		local granted; W.go(function() granted = T.receive("R1") end); expect.equal(granted, nil); expect.equal(W.data.User_7, nil); W.run(1)
		expect.equal(granted, true); expect.equal(coins(W, "Premium"), 600); expect.equal(W.data.User_7.receipts.R1.coins, 600); expect.equal(Account.coins(A:of(7), "Premium"), 600)
		expect.equal((W.ask(5, T.receive, "R1")), true); expect.equal(coins(W, "Premium"), 600); expect.equal(W.writes, 1)
		local n = 0; for _, X in { T, T, U, U } do W.go(function() if X.receive("R2") then n += 1 end end) end
		W.run(5); expect.equal(n, 4, "each is told that it is done"); expect.equal(coins(W, "Premium"), 1200); expect.equal(B.people[7], nil, "nobody of that name is on the other server")
	end)

	t.test("till: a store that fails, and one that has written and says it has not: never granted before it stands there", function()
		for _, how in { "fails", "lies" } do
			local W = world(); local A = W.server(); local T = till(W, A); A:load(7); W.run(1); W[how] = 3
			local granted; W.go(function() granted = T.receive("R1") end); W.run(6)
			expect.equal(granted, nil, how); expect.equal(table.concat(T.words, " "), "late"); expect.equal(Account.coins(A:of(7), "Premium"), 0, "and none are shown")
			W.run(30); expect.equal(granted, true); expect.equal(coins(W, "Premium"), 600, how); expect.equal(table.concat(T.words, " "), "late granted")
		end
	end)

	t.test("till: after two minutes Roblox hears not yet; the coins come all the same, and the next call grants without paying again", function()
		local W = world(); local A = W.server(); local T = till(W, A); A:load(7); W.run(1); W.fails = math.huge
		local ok, _, took = W.ask(130, T.receive, "R1"); expect.equal(ok, false); expect.truthy(took > 115 and took < 125, `{took} s`); expect.equal(W.data.User_7, nil)
		W.fails = 0; W.run(60); expect.equal(coins(W, "Premium"), 600); expect.equal((W.ask(5, T.receive, "R1")), true); expect.equal(coins(W, "Premium"), 600)
	end)

	t.test("till: whoever leaves in the middle still gets it, and nothing is kept of them afterwards", function()
		local W = world(); local A = W.server(); local T = till(W, A); A:load(7); W.run(1); W.fails = 2
		local granted; W.go(function() granted = T.receive("R1") end); W.run(1); A:leave(7); W.run(20)
		expect.equal(granted, true); expect.equal(coins(W, "Premium"), 600); expect.equal(next(A.people), nil)
		-- Roblox may hand over a receipt before the player has been loaded.
		W.go(function() granted = T.receive("R2") end); A:load(7); W.run(3); expect.equal(coins(W, "Premium"), 1200); expect.equal(A:state(7), "open"); expect.equal(Account.coins(A:of(7), "Premium"), 1200)
		-- Or while it is being read: what is shown then is what stands in the store.
		W.slow = 2; A:load(7); W.run(1); W.go(function() granted = T.receive("R3") end); W.run(1.5)
		expect.equal(coins(W, "Premium"), 1200); expect.equal(Account.coins(A:of(7), "Premium"), 1200, "not shown before it is written"); W.run(3); expect.equal(Account.coins(A:of(7), "Premium"), 1800)
	end)

	t.test("till: Roblox hears one of its two answers", function()
		if not t.here then return "only with the stand-in: the real callback is not touched" end
		local market = game:GetService("MarketplaceService")
		local Catalogue = require(game:GetService("ReplicatedStorage").VoxelNet.Catalogue)
		local W = world(); local A = W.server(); local real = Catalogue.pack
		Catalogue.pack = function(product) return if product == 77 then PACK else nil end
		Till.open(A, function() end)
		Catalogue.pack = real
		local function receipt(product) return { PurchaseId = "R1", PlayerId = 7, ProductId = product, CurrencySpent = 5 } end
		expect.equal((W.ask(5, market.ProcessReceipt, receipt(77))), Enum.ProductPurchaseDecision.PurchaseGranted); expect.equal(coins(W, "Premium"), 600)
		expect.equal((W.ask(5, market.ProcessReceipt, receipt(5))), Enum.ProductPurchaseDecision.NotProcessedYet)
		market.ProcessReceipt = nil
	end)

	t.test("till: where nothing can be saved nothing is granted, and a product that nobody knows is not either", function()
		local W = world(); local A = W.server({ store = "none" }); local T = till(W, A); A:load(7)
		expect.equal((W.ask(1, T.receive, "R1")), false); expect.equal(table.concat(T.words, " "), "refused"); expect.equal(Account.coins(A:of(7), "Premium"), 0)
		W = world(); A = W.server(); T = till(W, A); expect.equal((W.ask(1, T.receive, "R1", 5)), false); expect.equal(#T.warnings, 1); expect.equal(#T.words, 0); expect.equal(W.calls, 0)
	end)
end
