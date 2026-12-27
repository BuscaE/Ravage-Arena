--!nocheck
-- The developer's commands: who may, what they take, and that coins given by them are as safe as earned ones.
return function(t)
	local expect = t.expect
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Account, Developer = require(Lab.Shop.Account), require(Lab.Shop.Developer)
	local CounterModel = require(game:GetService("ReplicatedStorage").VoxelNet.CounterModel)
	local SlowStore = require(game:GetService("ServerStorage").UnitTest.SlowStore)
	local world = SlowStore.world
	local ME = 1839731820; local KEY = `User_{ME}`

	local function start(arena, premium) local a = Account.new(); a.coins = { Arena = arena, Premium = premium }; return a end
	local function say(A, id, text)
		local word = string.lower(string.match(text, "^%S+"))
		for _, one in Developer.COMMANDS do if one.word == word then return Developer.run(A, id, one, text) end end
		error(`no command {word}`)
	end

	t.test("developer: only the owner may, in Studio too; whoever else writes a command changes nothing and hears nothing", function()
		local ids = {}; for id in Developer.ALLOWED do table.insert(ids, id) end; expect.equal(#ids, 1); expect.equal(ids[1], ME)
		for _, id in { 8, 1, 0, -1, -ME, ME + 1 } do expect.equal(Developer.may(id), false, `{id}`) end
		local W = world(); W.data.User_8 = start(1, 2); local A = W.server(); A:load(ME); A:load(8); W.run(1)
		for _, text in { "/givecoins 500", "/givepremium 500", "/setcoins 500", "/setpremium 500", "/checkcurrency", `/givecoins 500 {ME}` } do expect.equal(say(A, 8, text), nil, text) end
		W.run(10); expect.equal(W.data.User_8.coins.Arena, 1); expect.equal(W.data.User_8.coins.Premium, 2); expect.equal(W.writes, 0)
	end)

	t.test("developer: what is bought with given coins costs its price in either currency, and is written", function()
		local W = world(); local A = W.server(); A:load(ME); W.run(1); local ITEMS = require(game:GetService("ReplicatedStorage").VoxelNet.Catalogue).ITEMS
		expect.equal((W.ask(5, A.buy, A, ME, ITEMS.IronVanguard)), "coins"); say(A, ME, "/givecoins 1000"); say(A, ME, "/givepremium 1000")
		expect.equal((W.ask(5, A.buy, A, ME, ITEMS.IronVanguard)), nil); expect.equal((W.ask(5, A.buy, A, ME, ITEMS.Daybreak)), nil); W.run(10)
		local a = W.data[`User_{ME}`]; expect.equal(a.coins.Arena, 100); expect.equal(a.coins.Premium, 700); expect.truthy(a.owned.IronVanguard and a.owned.Daybreak); expect.equal(next(a.receipts), nil, "no receipt is made up")
	end)

	t.test("developer: gives, sets and tells both currencies, writes them, and touches nobody else", function()
		local W = world(); W.data[KEY], W.data.User_8 = start(50, 0), start(1, 2); local A = W.server(); A:load(ME); A:load(8); W.run(1)
		expect.equal(say(A, ME, "/givecoins 100000"), "Arena Coins: 100,050   Premium Coins: 0"); expect.equal(say(A, ME, "/GivePremium 1,500 "), "Arena Coins: 100,050   Premium Coins: 1,500")
		expect.equal(say(A, ME, "/setcoins 0"), "Arena Coins: 0   Premium Coins: 1,500"); expect.equal(say(A, ME, "/setpremium 999"), "Arena Coins: 0   Premium Coins: 999"); expect.equal(say(A, ME, "/givecoins 5"), "Arena Coins: 5   Premium Coins: 999")
		W.run(10); expect.equal(W.data[KEY].coins.Arena, 5); expect.equal(W.data[KEY].coins.Premium, 999); expect.equal(say(A, ME, "/checkcurrency"), "Arena Coins: 5   Premium Coins: 999")
		expect.equal(W.data.User_8.coins.Arena, 1); expect.equal(W.data.User_8.coins.Premium, 2)
	end)

	t.test("developer: whatever is no whole number in range changes nothing and is told how it goes", function()
		local W = world(); W.data[KEY] = start(50, 7); local A = W.server(); A:load(ME); W.run(1)
		for _, text in { "/givecoins", "/givecoins 0", "/givecoins -5", "/givecoins 1.5", "/givecoins 1e5", "/givecoins inf", "/givecoins nan", "/givecoins 0x10", "/givecoins 5 5", "/givecoins ,", "/givecoins 1000000001", "/setpremium", "/setpremium -1", "/setpremium 99999999999999999999", "/setcoins ten" } do
			expect.truthy(string.find(say(A, ME, text), "wants one whole number", 1, true), text)
		end
		W.run(10); expect.equal(W.data[KEY].coins.Arena, 50); expect.equal(W.data[KEY].coins.Premium, 7); expect.equal(W.writes, 0)
		say(A, ME, "/setcoins 1000000000"); expect.equal(say(A, ME, "/givecoins 1000000000"), "Arena Coins: 1,000,000,000   Premium Coins: 7", "no more than an account holds")
	end)

	t.test("developer: a store that says failed although it has written gives once, and a set does not undo what was earned after it", function()
		local W = world(); W.data[KEY] = start(50, 0); local A = W.server(); A:load(ME); W.run(1); W.lies = 3
		say(A, ME, "/givepremium 100"); say(A, ME, "/setcoins 10"); A:put(ME, { kind = "earn", id = A:name(), currency = "Arena", coins = 5 }); W.run(60)
		expect.equal(W.data[KEY].coins.Premium, 100); expect.equal(W.data[KEY].coins.Arena, 15); expect.equal(say(A, ME, "/checkcurrency"), "Arena Coins: 15   Premium Coins: 100")
	end)

	t.test("developer: an account that is not known yet is told so; where nothing is saved it works and says so", function()
		local W = world(); W.slow = 3; local A = W.server(); A:load(ME); expect.equal(say(A, ME, "/givecoins 5"), CounterModel.REASONS.loading); expect.equal(say(A, ME, "/checkcurrency"), CounterModel.REASONS.loading)
		W = world(); A = W.server({ store = "none" }); A:load(ME); W.run(1); local line = say(A, ME, "/setpremium 100000")
		expect.truthy(string.find(line, "Premium Coins: 100,000", 1, true), line); expect.truthy(string.find(line, CounterModel.NOTICES.unsaved, 1, true), line)
	end)

	t.test("developer: no client can ask the shop for it", function()
		for _, kind in { "grant", "set", "earn", "receipt" } do expect.equal(CounterModel.ask({ kind = kind, currency = "Premium", coins = 5, id = "x", item = "" }), nil, kind) end
	end)
end
