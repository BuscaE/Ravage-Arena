--!nocheck
-- The counter against strangers: whatever a client sends, it gets what is its own, pays what it costs, and nothing breaks.
return function(t)
	local expect = t.expect
	local VoxelNet = game:GetService("ReplicatedStorage").VoxelNet
	local Shop = game:GetService("ServerStorage").VoxelLab.Shop
	local Catalogue, CounterModel = require(VoxelNet.Catalogue), require(VoxelNet.CounterModel)
	local Account, Counter, Rewards = require(Shop.Account), require(Shop.Counter), require(Shop.Rewards)
	local SlowStore = require(game:GetService("ServerStorage").UnitTest.SlowStore)

	-- For these tests some of the collection can be had already.
	local READY = {}
	for _, id in { "IronVanguard", "ArenaVeteran", "BrimstoneTyrant", "ForgedSteel", "Daybreak", "Traditional", "Spear", "Salute", "Bow" } do
		local item = table.clone(Catalogue.ITEMS[id]); item.ready = true; READY[id] = item
	end
	local real = Catalogue.item
	local function test(name, fn)
		t.test(name, function()
			Catalogue.item = function(id) return if type(id) == "string" and READY[id] then READY[id] else real(id) end
			local ok, why = pcall(fn)
			Catalogue.item = real
			if not ok then error(why, 0) end
			return why
		end)
	end

	-- A server with its counter. C.mode[id]: the match it is in. got: what each client was sent; every word is looked up.
	local function shop(coins, more)
		local W = SlowStore.world()
		local C = { W = W, mode = {}, got = {}, dressed = {}, accounts = W.server(more), date = 20002 }
		for id, sum in coins or {} do local a = Account.new(); a.coins = sum; a.marks.First = true; W.data[`User_{id}`] = a end
		C.rewards = Rewards.new({ put = function(id, change) return C.accounts:put(id, change) end, of = function(id) return C.accounts:of(id) end, date = function() return C.date end, server = "s1" })
		C.counter = Counter.new({
			accounts = C.accounts, now = function() return W.clock end, spawn = W.go, date = function() return C.date end,
			plays = function(id) return C.mode[id] end,
			dress = function(id, outfit, now) table.insert(C.dressed, { id = id, outfit = outfit, now = now, at = W.clock }) end,
			send = function(id, m)
				local fields = 0; for _ in m do fields += 1 end; expect.equal(fields, 1, "one thing in a message")
				if m.account then expect.truthy(m.account.state == "open" or CounterModel.NOTICES[m.account.state], m.account.state); expect.equal(#m.account.loadout, 3); expect.equal(#m.account.tasks, 3) end
				if m.answer and m.answer.why then expect.truthy(CounterModel.REASONS[m.answer.why], `no sentence for "{m.answer.why}"`) end
				if m.till then expect.truthy(CounterModel.TILL[m.till.word], m.till.word) end
				if m.reward then for _, line in m.reward.lines do expect.truthy(CounterModel.FOR[line.what], line.what) end end
				C.got[id] = C.got[id] or {}; table.insert(C.got[id], SlowStore.copy(m))
			end,
		}, C.rewards)
		W.step = function() C.counter:step() end
		function C.join(id) C.counter:join(id); W.run(1); C.counter:asked(id, { kind = "account" }); W.run(0.1) end
		-- Asks and waits: why it was refused, nil: done. Never "no answer".
		function C.ask(id, ask, seconds)
			W.run(0.6); C.got[id] = {}; C.counter:asked(id, ask)
			for _ = 1, (seconds or 12) * 10 do
				W.run(0.1)
				for _, m in C.got[id] do if m.answer then expect.equal(m.answer.kind, ask.kind); expect.equal(m.answer.item, ask.item); expect.equal(m.answer.slot, ask.slot); return m.answer.why end end
			end
			error("no answer", 0)
		end
		function C.buy(id, item, seen) return C.ask(id, { kind = "buy", item = item, seen = seen or Catalogue.item(item).price }) end
		function C.wear(id, slot, item) return C.ask(id, { kind = "wear", slot = slot, item = item }) end
		function C.view(id) return C.counter:view(id) end
		function C.last(id, field) for i = #(C.got[id] or {}), 1, -1 do if C.got[id][i][field] then return C.got[id][i][field] end end; return nil end
		return C
	end
	local RICH = { Arena = 5000, Premium = 5000 }

	test("counter: a client hears nothing before it has asked, and then what is its own", function()
		local C = shop({ [7] = { Arena = 640 } }); C.counter:join(7); C.W.run(3); expect.equal(C.got[7], nil)
		C.counter:asked(7, { kind = "account" }); C.W.run(0.1); local view = C.last(7, "account")
		expect.equal(view.state, "open"); expect.equal(view.coins.Arena, 640); expect.equal(view.body, ""); expect.equal(next(view.owned), nil); expect.equal(table.concat(view.loadout, " "), "Longsword Katana Hammer")
		C.W.run(5); expect.equal(#C.got[7], 1, "nothing has changed, nothing is sent")
		-- somebody new: the gift waits for the page
		C.counter:join(8); C.W.run(2); C.counter:asked(8, { kind = "account" }); C.W.run(0.1)
		expect.truthy(C.got[8][1].account); expect.equal(C.got[8][1].account.coins.Arena, 150); expect.equal(C.got[8][2].reward.coins, 150); expect.equal(C.got[8][2].reward.kind, "Gift")
		-- before the store has answered there is no balance, and nothing to buy
		C = shop({ [7] = RICH }); C.W.slow = 5; C.counter:join(7); C.counter:asked(7, { kind = "account" }); C.W.run(0.1)
		expect.equal(C.last(7, "account").state, "loading"); expect.equal(C.last(7, "account").coins, nil); expect.equal(C.buy(7, "Bow"), "loading"); expect.equal(C.wear(7, "Body", ""), "loading")
	end)

	test("counter: buying takes the price once, and the account comes before the answer", function()
		local C = shop({ [7] = { Arena = 1000, Premium = 300 } }); C.join(7)
		expect.equal(C.buy(7, "IronVanguard"), nil); expect.truthy(C.got[7][1].account); expect.equal(C.got[7][1].account.coins.Arena, 100); expect.equal(C.got[7][1].account.owned.IronVanguard, true); expect.truthy(C.got[7][2].answer)
		expect.equal(C.buy(7, "IronVanguard"), "owned"); expect.equal(C.buy(7, "Bow"), "coins"); expect.equal(C.buy(7, "BrimstoneTyrant"), "coins"); expect.equal(C.buy(7, "Daybreak"), nil)
		local view = C.view(7); expect.equal(view.coins.Arena, 100); expect.equal(view.coins.Premium, 0)
	end)

	test("counter: what a client may not have it does not get, and hears why", function()
		local C = shop({ [7] = RICH }); C.join(7)
		for item, why in { Nonsense = "unknown", Sample = "unknown", SampleSword = "unknown", EclipseRegent = "not ready", Gladius = "not ready", Longsword = "owned", Salute = "owned", [""] = "unknown" } do
			expect.equal(C.buy(7, item, 5), why, item)
		end
		for _, seen in { 1, 0, -900, 899.999, 901, 0 / 0, math.huge } do expect.equal(C.buy(7, "IronVanguard", seen), "price", `{seen}`) end
		expect.equal(C.wear(7, "Body", "IronVanguard"), "not owned"); expect.equal(C.wear(7, "Body", "EclipseRegent"), "not ready"); expect.equal(C.wear(7, "Body", "Sample"), "unknown")
		expect.equal(C.wear(7, "Longsword", "Daybreak"), "not owned"); expect.equal(C.wear(7, "Nose", "Daybreak"), "unknown"); expect.equal(C.wear(7, "IronVanguard", ""), "unknown")
		C.buy(7, "Daybreak"); C.buy(7, "IronVanguard")
		expect.equal(C.wear(7, "Katana", "Daybreak"), "unknown", "a look of another weapon"); expect.equal(C.wear(7, "Body", "Daybreak"), "unknown"); expect.equal(C.wear(7, "Longsword", "IronVanguard"), "unknown"); expect.equal(C.wear(7, "Longsword", "Spear"), "unknown")
		for _, three in { {}, { "Longsword" }, { "Longsword", "Longsword", "Katana" }, { "Longsword", "Katana", "IronVanguard" }, { "Longsword", "Katana", "Hammer", "Spear" } } do expect.equal(C.ask(7, { kind = "carry", items = three }), "not three") end
		expect.equal(C.ask(7, { kind = "carry", items = { "Longsword", "Katana", "Gladius" } }), "not ready"); expect.equal(C.ask(7, { kind = "carry", items = { "Longsword", "Katana", "Club" } }), "unknown")
		expect.equal(C.ask(7, { kind = "wheel", items = { "Bow" } }), "not owned"); expect.equal(C.ask(7, { kind = "wheel", items = { "Salute", "Salute" } }), "no emotes"); expect.equal(C.ask(7, { kind = "wheel", items = { "Longsword" } }), "no emotes"); expect.equal(C.ask(7, { kind = "wheel", items = { "Salute" } }), nil)
		local view = C.view(7); expect.equal(view.coins.Arena, 4100); expect.equal(view.coins.Premium, 4700); expect.equal(view.body, ""); expect.equal(next(view.looks), nil)
	end)

	test("counter: the page can tell all of it by the same rule", function()
		local view = { state = "open", coins = { Arena = 900 }, owned = { Bow = true }, body = "", looks = {}, loadout = { "Longsword", "Katana", "Hammer" }, emotes = {}, tasks = {} }
		local function can(ask, resting) return CounterModel.can(view, ask, resting ~= false) end
		expect.equal(can({ kind = "buy", item = "IronVanguard", seen = 900 }), nil); expect.equal(can({ kind = "buy", item = "Bow", seen = 200 }), "owned"); expect.equal(can({ kind = "buy", item = "Daybreak", seen = 300 }), "coins", "a currency that is not there is 0")
		expect.equal(can({ kind = "wear", slot = "Body", item = "IronVanguard" }), "not owned"); expect.equal(can({ kind = "wear", slot = "Longsword", item = "Daybreak" }), "not owned"); expect.equal(can({ kind = "wear", slot = "Longsword", item = "" }), nil)
		expect.equal(can({ kind = "carry", items = { "Spear", "Katana", "Hammer" } }), nil); expect.equal(can({ kind = "carry", items = { "Spear", "Katana", "Hammer" } }, false), "match"); expect.equal(can({ kind = "wheel", items = { "Bow", "Salute" } }), nil)
		expect.equal(CounterModel.owns(view, Catalogue.item("Salute")), true); expect.equal(CounterModel.owns(view, Catalogue.item("Spear")), false); expect.equal(CounterModel.wears(view, Catalogue.item("Katana")), true); expect.equal(CounterModel.wears(view, Catalogue.item("Daybreak")), false)
		view.state = "silent"; expect.equal(can({ kind = "buy", item = "IronVanguard", seen = 900 }), "silent"); expect.equal(can({ kind = "wear", slot = "Longsword", item = "" }), nil, "what is worn can wait for the store")
		view.coins = nil; expect.equal(can({ kind = "wear", slot = "Longsword", item = "" }), "silent"); expect.equal(can({ kind = "account" }), nil)
	end)

	test("counter: rubbish does nothing: no error, no answer, no change", function()
		local C = shop({ [7] = RICH }); C.join(7); C.got[7] = {}
		local long, deep = string.rep("x", 1e5), {}; for _ = 1, 50 do deep = { deep } end
		local many = {}; for i = 1, 1e4 do many[i] = "Longsword" end
		for _, odd in {
			5, "buy", true, 0 / 0, long, deep, {}, { kind = 5 }, { kind = long }, { kind = {} }, { "buy", "IronVanguard", 900 }, { kind = "buy" }, { kind = "buy", item = "IronVanguard" }, { kind = "buy", item = "IronVanguard", seen = "900" },
			{ kind = "buy", item = 5, seen = 900 }, { kind = "buy", item = { "IronVanguard" }, seen = 900 }, { kind = "buy", item = long, seen = 900 }, { kind = "earn", coins = 1e6 }, { kind = "receipt", id = "R" }, { kind = "FIELDS" },
			{ kind = "wear", item = "" }, { kind = "wear", slot = 5, item = "" }, { kind = "wear", slot = long, item = "" }, { kind = "carry" }, { kind = "carry", items = "Longsword" }, { kind = "carry", items = { 1, 2, 3 } }, { kind = "carry", items = { long, long, long } }, { kind = "carry", items = { {}, {}, {} } }, { kind = "wheel", items = { true } },
		} do C.W.run(0.6); C.counter:asked(7, odd) end
		C.W.run(0.6); C.counter:asked(7, nil); C.W.run(5); expect.equal(#C.got[7], 0); expect.equal(C.view(7).coins.Arena, 5000)
		expect.equal(C.ask(7, { kind = "carry", items = many }), "not three", "a list without an end"); expect.equal(C.ask(7, { kind = "wheel", items = many }), "no emotes")
		expect.truthy(#CounterModel.ask({ kind = "carry", items = many }).items <= 9, "and no more of it is read than is needed")
		C.counter:asked(99, { kind = "buy", item = "IronVanguard", seen = 900 }); C.W.run(1); expect.equal(C.W.data.User_99, nil, "nobody of that name is here")
	end)

	test("counter: thousands of asks at random never make a coin, a debt, or something for nothing", function()
		local C = shop({ [7] = { Arena = 2000, Premium = 900 } }); C.join(7)
		local random, words = Random.new(5), { "account", "buy", "wear", "carry", "wheel", "earn", "", "Body", "IronVanguard", "ArenaVeteran", "BrimstoneTyrant", "ForgedSteel", "Daybreak", "Traditional", "Spear", "Bow", "Salute", "Longsword", "Katana", "Hammer", "EclipseRegent", "Sample" }
		local values = { 0, -1, 200, 300, 500, 600, 900, 1000, 0 / 0, true }
		local function word() return words[random:NextInteger(1, #words)] end
		local bought, n = 0, 0
		for i = 1, 3000 do
			local kind = words[random:NextInteger(2, 5)]
			local item = word()
			local known = Catalogue.item(item)
			local ask = { kind = kind, item = item, slot = word(), seen = if known and random:NextNumber(0, 1) < 0.5 then known.price else values[random:NextInteger(1, #values)], items = { word(), word(), word() } }
			C.mode[7] = ({ nil, "Endless", "Duel" })[random:NextInteger(1, 3)]
			if random:NextNumber(0, 1) < 0.02 then C.W[if i % 2 == 0 then "lies" else "fails"] = 1 end
			C.counter:asked(7, ask); C.W.run(0.1 * random:NextInteger(1, 8))
		end
		C.mode[7] = nil; C.W.run(60)
		local a = C.W.data.User_7
		local paid = { Arena = 0, Premium = 0 }
		for item in a.owned do paid[Catalogue.item(item).currency] += Catalogue.item(item).price; n += 1 end
		expect.equal(a.coins.Arena, 2000 - paid.Arena); expect.equal(a.coins.Premium, 900 - paid.Premium); expect.truthy(a.coins.Arena >= 0 and a.coins.Premium >= 0)
		if a.worn.body then expect.truthy(a.owned[a.worn.body]) end
		for weapon, look in a.worn.looks do expect.truthy(a.owned[look]); expect.equal(Catalogue.item(look).weapon, weapon) end
		expect.truthy(n >= 3, `{n} things bought`)
		return `{n} things bought for {paid.Arena} and {paid.Premium}`
	end)

	test("counter: a flood is not heard: five at once, two a second, one word about it", function()
		local C = shop({ [7] = RICH, [8] = RICH }); C.join(7); C.join(8); C.W.run(3); C.got[7] = {}
		for _ = 1, 500 do C.counter:asked(7, { kind = "wear", slot = "Body", item = "" }) end
		C.W.run(0.1); local n, slow = 0, 0; for _, m in C.got[7] do if m.answer then if m.answer.why == "slow" then slow += 1; expect.equal(m.answer.kind, "") else n += 1 end end end
		expect.equal(n, 5); expect.equal(slow, 1); expect.equal(C.buy(8, "Bow"), nil, "nobody else waits for it")
		C.got[7] = {}; for _ = 1, 100 do for _ = 1, 10 do C.counter:asked(7, 5) end; C.W.run(0.1) end
		expect.truthy(#C.got[7] <= 25, `{#C.got[7]} answers to a thousand asks in ten seconds`); expect.equal(C.wear(7, "Body", ""), nil, "and whoever stops is heard again")
		C.W.run(3); C.got[7] = {}; for _ = 1, 20 do C.counter:asked(7, 5) end; C.counter:asked(7, { kind = "wear", slot = "Body", item = "" }); C.W.run(0.1); expect.equal(#C.got[7], 1); expect.equal(C.got[7][1].answer.why, "slow", "rubbish costs as much as an ask")
	end)

	test("counter: one purchase at a time for a player, however slow the store is; others buy meanwhile", function()
		local C = shop({ [7] = RICH, [8] = RICH }); C.join(7); C.join(8); C.W.run(3); C.W.slow = 4; C.got[7] = {}
		C.counter:asked(7, { kind = "buy", item = "IronVanguard", seen = 900 }); C.counter:asked(7, { kind = "buy", item = "IronVanguard", seen = 900 }); C.counter:asked(7, { kind = "buy", item = "Bow", seen = 200 }); C.counter:asked(8, { kind = "buy", item = "Bow", seen = 200 })
		C.W.run(0.1); expect.equal(#C.got[7], 2); for _, m in C.got[7] do expect.equal(m.answer.why, "busy") end
		C.W.run(5); expect.equal(C.got[7][#C.got[7]].answer.why, nil); expect.equal(C.view(7).coins.Arena, 4100); expect.equal(C.view(8).coins.Arena, 4800)
		C.W.slow = 0.2; expect.equal(C.buy(7, "Bow"), nil, "and then the next one")
	end)

	test("counter: the store fails: nothing is taken and the client hears it; where nothing can be saved it still plays", function()
		local C = shop({ [7] = RICH }); C.join(7); C.W.fails = 4
		expect.equal(C.buy(7, "Bow"), "silent"); expect.equal(C.last(7, "account").state, "silent"); expect.equal(C.buy(7, "Bow"), "silent"); expect.equal(C.view(7).coins.Arena, 5000)
		C.W.run(60); expect.equal(C.last(7, "account").state, "open"); expect.equal(C.buy(7, "Bow"), nil); expect.equal(C.view(7).coins.Arena, 4800)
		C = shop({}, { store = "none" }); C.join(7); expect.equal(C.last(7, "account").state, "unsaved"); expect.equal(C.view(7).coins.Arena, 150)
		expect.equal(C.buy(7, "Bow"), "coins"); expect.equal(CounterModel.sells(C.view(7), { product = 5 }), "not ready")
		C = shop({}); C.W.data.User_7 = { version = 99 }; C.join(7); expect.equal(C.last(7, "account").state, "closed"); expect.equal(C.last(7, "account").coins, nil); expect.equal(C.buy(7, "Bow"), "closed"); expect.equal(C.wear(7, "Body", ""), "closed")
	end)

	test("counter: whoever leaves in the middle of a purchase finds it when they come back, and no answer of before", function()
		local C = shop({ [7] = RICH }); C.join(7); C.W.slow = 2
		C.counter:asked(7, { kind = "buy", item = "IronVanguard", seen = 900 }); C.W.run(0.5); C.counter:leave(7); C.got[7] = {}; C.counter:join(7); C.counter:asked(7, { kind = "account" }); C.W.run(8)
		for _, m in C.got[7] do expect.equal(m.answer, nil) end
		expect.equal(C.last(7, "account").state, "open"); expect.equal(C.last(7, "account").owned.IronVanguard, true); expect.equal(C.last(7, "account").coins.Arena, 4100)
	end)

	test("counter: what is worn goes to the body: at once in the hall, with the next one in a match, not twice a second", function()
		local C = shop({ [7] = RICH }); C.join(7); C.W.run(2)
		C.buy(7, "IronVanguard"); C.buy(7, "ArenaVeteran"); C.buy(7, "Daybreak"); C.W.run(8); expect.equal(#C.dressed, 0, "a plain body comes by itself, and buying changes none")
		expect.equal(C.wear(7, "Body", "IronVanguard"), nil); local d = C.dressed[1]; expect.equal(d.outfit.skin, "IronVanguard"); expect.equal(d.now, true); expect.equal(C.view(7).body, "IronVanguard")
		C.W.run(3); local n = #C.dressed; for i = 1, 5 do C.counter:asked(7, { kind = "wear", slot = "Body", item = if i % 2 == 1 then "ArenaVeteran" else "" }); C.W.run(0.1) end; expect.equal(#C.dressed, n + 1, "five times in half a second"); C.W.run(2)
		expect.truthy(#C.dressed <= n + 2); expect.equal(C.dressed[#C.dressed].outfit.skin, "ArenaVeteran", "the last word counts")
		C.mode[7] = "Endless"; C.wear(7, "Longsword", "Daybreak"); d = C.dressed[#C.dressed]; expect.equal(d.outfit.looks.Longsword, "Daybreak"); expect.equal(d.now, false)
		expect.equal(C.ask(7, { kind = "carry", items = { "Katana", "Hammer", "Longsword" } }), "match"); C.mode[7] = nil; C.wear(7, "Longsword", ""); expect.equal(C.dressed[#C.dressed].outfit.looks.Longsword, nil)
		C.counter:leave(7); C.W.run(1); C.dressed = {}; C.join(7); expect.equal(#C.dressed, 1, "whoever comes back is dressed when the account is known"); expect.equal(C.dressed[1].outfit.skin, "ArenaVeteran")
	end)

	test("counter: a skin that is not ready is worn by nobody, also if an account says so", function()
		local C = shop({ [7] = RICH, [8] = RICH }); local a, b = C.W.data.User_7, C.W.data.User_8
		a.owned.EclipseRegent = true; a.worn.body = "EclipseRegent"; a.worn.looks.Katana = "PhantomEdge"; a.owned.PhantomEdge = true; b.owned.IronVanguard = true; b.worn.body = "IronVanguard"
		C.join(7); C.join(8); C.W.run(3); local seen = 0
		for _, d in C.dressed do if d.id == 7 then expect.equal(d.outfit.skin, nil); expect.equal(d.outfit.looks.Katana, nil) else seen += 1; expect.equal(d.outfit.skin, "IronVanguard") end end
		expect.equal(seen, 1, "one that is ready is put on"); expect.equal(C.wear(7, "Body", "EclipseRegent"), "not ready"); expect.equal(C.wear(7, "Katana", "PhantomEdge"), "not ready"); expect.equal(C.view(7).coins.Arena, 5000)
	end)

	test("counter: a weapon that was not bought is carried where all are open, and a free one stands in for it in Endless", function()
		local C = shop({ [7] = RICH }); C.join(7); C.W.run(2); expect.equal(C.ask(7, { kind = "carry", items = { "Spear", "Hammer", "Katana" } }), nil); C.W.run(2)
		local function carried() return table.concat(C.dressed[#C.dressed].outfit.loadout, " ") end
		expect.equal(carried(), "Spear Hammer Katana"); C.mode[7] = "Duel"; C.W.run(0.1); expect.equal(carried(), "Spear Hammer Katana")
		C.mode[7] = "Endless"; C.W.run(0.1); expect.equal(carried(), "Hammer Katana Longsword", "before the body of the match is made"); expect.equal(C.dressed[#C.dressed].now, false); expect.equal(table.concat(C.view(7).loadout, " "), "Spear Hammer Katana", "the choice stays")
		C.mode[7] = nil; C.W.run(2); expect.equal(carried(), "Spear Hammer Katana"); C.buy(7, "Spear"); C.mode[7] = "Endless"; C.W.run(0.1); expect.equal(carried(), "Spear Hammer Katana", "bought")
	end)

	test("counter: coins of a wave and coins for Robux arrive with their words", function()
		local C = shop({ [7] = { Arena = 0 } }); C.join(7); C.got[7] = {}
		local share = { id = 7, felled = 2, monsters = 0, helped = 0, falls = 0, limbs = 1, parries = 0, rounds = 0, blows = 4, hits = 3, victims = {}, wounded = {}, present = 30, stood = 30, alive = true, left = false }
		local report = { match = 1, kind = "Wave", mode = "Endless", difficulty = "Normal", format = "", wave = 1, boss = false, counted = 1, won = true, earned = true, seconds = 30, shares = { share } }
		C.counter:over(report); C.counter:over(report); C.W.run(0.1); expect.equal(#C.got[7], 2); expect.equal(C.got[7][1].account.coins.Arena, 9); expect.equal(C.got[7][2].reward.coins, 9)
		C.counter:paid(7, "late", { id = "Premium600", currency = "Premium", coins = 600 }); C.W.run(0.1); expect.equal(C.last(7, "till").word, "late"); expect.equal(C.last(7, "till").coins, 600)
		expect.equal(CounterModel.sells(C.view(7), Catalogue.PACKS[1]), "not ready", "the prices are not decided")
	end)
end
