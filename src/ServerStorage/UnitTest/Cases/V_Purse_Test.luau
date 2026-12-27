--!nocheck
-- The check that sessions with real clients use for coins (UnitTest/Purse): it agrees with the real counter, and it notices.
return function(t)
	local expect = t.expect
	local Shop = game:GetService("ServerStorage").VoxelLab.Shop
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Counter, Rewards = require(Shop.Counter), require(Shop.Rewards)
	local Purse, SlowStore = require(UnitTest.Purse), require(UnitTest.SlowStore)

	-- lie: what becomes of a message on its way to the client; it returns those that arrive.
	local function shop(lie)
		local W, purse = SlowStore.world(), Purse.new()
		local C = { purse = purse, W = W, matches = 0 }
		local accounts = W.server()
		C.rewards = Rewards.new({ put = function(id, change) return accounts:put(id, change) end, of = function(id) return accounts:of(id) end, date = function() return 20002 end, server = "s1" })
		C.counter = Counter.new({
			accounts = accounts, now = function() return W.clock end, spawn = W.go, date = function() return 20002 end, plays = function() return nil end, dress = function() end,
			send = function(id, m) for _, arrives in if lie then lie(SlowStore.copy(m)) else { m } do purse:told(id, SlowStore.copy(arrives)) end end,
		}, C.rewards)
		W.step = function() C.counter:step() end
		for _, id in { 1, 2 } do C.counter:join(id); C.counter:asked(id, { kind = "account" }) end
		W.run(2); for _, id in { 1, 2 } do purse:begin(id) end
		local function share(id, more)
			local s = { id = id, felled = 0, monsters = 0, helped = 0, falls = 0, limbs = 0, parries = 0, rounds = 0, blows = 4, hits = 3, victims = {}, wounded = {}, present = 120, stood = 100, alive = true, left = false }
			for k, v in more or {} do s[k] = v end; return s
		end
		function C.over(report, x, y)
			C.matches += 1
			local r = { match = C.matches, kind = "Match", mode = "Duel", difficulty = "", format = "Three", won = true, seconds = 120, why = "Goal", winner = 1, shares = { share(1, x), share(2, y) } }
			for k, v in report do r[k] = v end
			purse:report(r); C.counter:over(r); W.run(0.5)
		end
		function C.wave(n, x, y, more) local r = { match = 99, kind = "Wave", mode = "Endless", difficulty = "Easy", wave = n, boss = n % 5 == 0, counted = n, earned = true }; for k, v in more or {} do r[k] = v end; C.over(r, x, y) end
		return C
	end
	local FELLED, BLOOD = { felled = 2 }, { { wounded = { [2] = true }, victims = { [2] = 3 }, felled = 3 }, { wounded = { [1] = true } } }

	t.test("purse: it agrees with the shop on waves, duels, free for all, tasks and the fourth match in a row", function()
		local C, notes = shop(), {}
		local function both(what, one, two)
			local s = C.purse:settle({ 1, 2 })
			for id, due in { one, two } do expect.truthy(s[id].ok, `{what}, {id}: {s[id].text}`); expect.equal(s[id].due, due, `{what}, {id}`) end
			table.insert(notes, `{what} {s[1].got}/{s[2].got}`)
		end
		C.wave(1, FELLED, {}); both("wave 1", 7, 0); C.wave(2, FELLED, { helped = 1 }); both("wave 2", 8, 8); C.wave(3, FELLED, FELLED, { won = false }); both("lost", 0, 0); C.wave(4, FELLED, FELLED, { earned = false, lost = 1, total = 5 }); both("one of five lost", 8, 8); C.wave(5, FELLED, {}, { earned = false, lost = 9, total = 11 }); both("nine lost", 1, 0)
		C.wave(7, FELLED, {}); C.wave(8, FELLED, {}); both("two at once", 12 + 13, 0)
		C.over({}, BLOOD[1], BLOOD[2]); both("duel", 20, 12); C.over({ why = "Left" }, BLOOD[1], { left = true }); both("somebody left", 0, 0)
		C.over({ mode = "FreeForAll" }, BLOOD[1], BLOOD[2]); both("free for all", 28, 6); C.over({}, BLOOD[1], BLOOD[2]); both("the fourth", 6, 4)
		C.wave(6, { felled = 12, limbs = 30, parries = 20 }, {}); both("with tasks", 11, 0)
		return table.concat(notes, ", ")
	end)

	t.test("purse: it sees a payment that comes twice, one that is missing, one that is only said, and one for nothing", function()
		local function sees(what, lie)
			local C = shop(lie); C.wave(2, FELLED, {})
			local s = C.purse:settle({ 1, 2 }); expect.equal(s[1].ok, lie == nil, `{what}: {s[1].text}`); expect.equal(s[2].ok, true)
		end
		local function paid(m) return m.reward and m.reward.kind == "Wave" end
		sees("honest")
		sees("twice", function(m) return if paid(m) then { m, m } else { m } end)
		sees("missing", function(m) return if paid(m) then {} else { m } end)
		sees("too much", function(m) if paid(m) then m.reward.coins += 1; m.reward.lines[1].coins += 1 end; return { m } end)
		sees("lines that are not the sum", function(m) if paid(m) then m.reward.coins += 1 end; return { m } end)
		sees("the account does not change", function(m) if m.account and m.account.coins then m.account.coins.Arena = math.min(150, m.account.coins.Arena) end; return { m } end)
		local C = shop(); C.wave(2, {}, {}); C.purse:told(1, { reward = { kind = "Wave", coins = 8, lines = { { what = "wave", coins = 8 } } } }); expect.equal(C.purse:settle({ 1 })[1].ok, false, "for nothing")
		C = shop(); C.purse:moved(1, -100); expect.equal(C.purse:settle({ 1 })[1].ok, false, "something was bought and not taken")
	end)
end
