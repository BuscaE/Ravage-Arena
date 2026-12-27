--!nocheck
-- The shop in the real server script, outside Studio only: the till stands before anything else, and what is bought is worn.
return function(t)
	local expect, here = t.expect, t.here
	if not here or not here.serve then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Catalogue, CounterModel = require(ReplicatedStorage.VoxelNet.Catalogue), require(ReplicatedStorage.VoxelNet.CounterModel)
	local Accounts, Counter = require(Lab.Shop.Accounts), require(Lab.Shop.Counter)
	local FLOOR = { CFrame = CFrame.new(0, 19.5, 120), Size = Vector3.new(80, 1, 80) }

	-- store: what a data store does, for Accounts.open. order: gets the name of everything that is made while the script runs.
	local function play(auto, store, order)
		workspace:SetAttribute("Auto", auto); workspace:SetAttribute("PlainFloor", true); table.insert(here.walls, FLOOR)
		local market = game:GetService("MarketplaceService")
		market.ProcessReceipt = nil
		local put = {}
		local function patch(owner, name, fn) table.insert(put, { owner, name, owner[name] }); owner[name] = fn end
		local P = { got = {}, store = store }
		local open = Accounts.open
		patch(Accounts, "open", function()
			local A = open()
			if store then A.io.store, A.io.doubtful, A.sure = store, false, true end
			P.accounts = A
			return A
		end)
		if order then
			for name, owner in { Arena = Lab.Arena, Scene = Lab.Modes.Scene, Host = Lab.Modes.Host, PlayerBinding = Lab.Net.PlayerBinding, Replicator = Lab.Net.Replicator, Counter = Lab.Shop.Counter, Rewards = Lab.Shop.Rewards } do
				local module = require(owner); local new = module.new
				patch(module, "new", function(...) table.insert(order, name); return new(...) end)
			end
			setmetatable(market, { __newindex = function(self, key, value) table.insert(order, key); rawset(self, key, value) end })
		end
		local G = here.serve(function(remote, player, payload)
			if remote == CounterModel.REMOTE then P.got[player.UserId] = P.got[player.UserId] or {}; table.insert(P.got[player.UserId], payload) end
		end)
		P.game, P.market = G, market
		function P.join(id)
			local player = { Name = `p{id}`, DisplayName = `p{id}`, UserId = id, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
			G.join(player); return player
		end
		function P.run(seconds, until_) for _ = 1, math.round(seconds * 60) do G.step(1 / 60); if until_ and until_() then return true end end; return until_ == nil end
		function P.ask(player, ask) G.fire(CounterModel.REMOTE, player, ask) end
		function P.last(id, field) for i = #(P.got[id] or {}), 1, -1 do if P.got[id][i][field] then return P.got[id][i][field] end end; return nil end
		function P.stop()
			G.stop(); table.clear(here.walls); workspace:SetAttribute("Auto", nil); setmetatable(market, nil); market.ProcessReceipt = nil
			for _, x in put do x[1][x[2]] = x[3] end
		end
		return P
	end
	local function with(P, fn) local ok, why = pcall(fn, P); P.stop(); if not ok then error(why, 0) end; return why end
	-- A store that answers at once.
	local function shelf(data) return { data = data, read = function(key) return data[key] end, update = function(key, change) local new = change(data[key]); if new ~= nil then data[key] = new end end } end

	t.test("shop: the till stands before anything else of the game is made", function()
		local order = {}
		return with(play("Menu", nil, order), function(P)
			expect.equal(order[1], "ProcessReceipt", table.concat(order, " ")); expect.truthy(table.find(order, "Counter") and table.find(order, "PlayerBinding") and table.find(order, "Arena"), table.concat(order, " "))
			expect.equal(P.market.ProcessReceipt({ PurchaseId = "R", PlayerId = 1, ProductId = 5 }), Enum.ProductPurchaseDecision.NotProcessedYet)
			return table.concat(order, " ")
		end)
	end)

	t.test("shop: a player buys a skin, wears it at once in the hall, and somebody else sees none of that but the body", function()
		local item, ready = Catalogue.item, table.clone(Catalogue.ITEMS.IronVanguard); ready.ready = true
		Catalogue.item = function(id) return if id == "IronVanguard" then ready else item(id) end
		local data = { User_7 = { version = 1, coins = { Arena = 1000 }, marks = { First = true } } }
		local ok, why = pcall(with, play("Menu", shelf(data)), function(P)
			local G = P.game
			local me, other = P.join(7), P.join(8)
			P.run(1); P.ask(me, { kind = "account" }); P.ask(other, { kind = "account" }); P.run(0.2)
			expect.equal(P.last(7, "account").state, "open"); expect.equal(P.last(7, "account").coins.Arena, 1000); expect.equal(P.last(8, "account").coins.Arena, 150)
			local body = G.binding:fighterOf(me); expect.equal(body.skin, nil)
			P.ask(me, { kind = "wear", slot = "Body", item = "IronVanguard" }); P.run(0.2); expect.equal(P.last(7, "answer").why, "not owned"); expect.equal(G.binding:fighterOf(me), body)
			P.ask(me, { kind = "buy", item = "IronVanguard", seen = 900 }); P.run(1); expect.equal(P.last(7, "answer").kind, "buy"); expect.equal(P.last(7, "answer").why, nil)
			expect.equal(data.User_7.coins.Arena, 100); expect.truthy(data.User_7.owned.IronVanguard)
			local at = G.binding:fighterOf(me).character.now.frame.Position
			P.ask(me, { kind = "wear", slot = "Body", item = "IronVanguard" }); P.run(1.5)
			local dressed = G.binding:fighterOf(me); expect.equal(dressed.skin, "IronVanguard"); expect.truthy(dressed.id ~= body.id and dressed.status.alive); expect.truthy((dressed.character.now.frame.Position - at).Magnitude < 1, "on the spot")
			for _, m in P.got[8] do expect.equal(m.answer, nil) end; expect.equal(P.last(8, "account").owned.IronVanguard, nil)
			-- another order of the three weapons; the one in hand stays there
			P.ask(me, { kind = "carry", items = { "Hammer", "Longsword", "Katana" } }); P.run(1.5); dressed = G.binding:fighterOf(me); expect.equal(dressed.loadout[1], "Hammer"); expect.equal(dressed.character.now.weapon, "Longsword")
			-- the next body, and the next server
			G.probe("cut", dressed.id, "Neck"); expect.truthy(P.run(12, function() local f = G.binding:fighterOf(me); return f and f.id ~= dressed.id and f.status.alive end)); expect.equal(G.binding:fighterOf(me).skin, "IronVanguard"); expect.equal(G.binding:fighterOf(me).character.now.weapon, "Hammer")
			G.leave(me); P.run(1); expect.equal(data.User_7.worn.body, "IronVanguard"); expect.equal(P.accounts.people[7], nil)
		end)
		Catalogue.item = item
		if not ok then error(why, 0) end
	end)

	t.test("shop: the owner's commands in the chat fill both purses, the page is told at once, and nobody else's do anything", function()
		local ME = 1839731820
		local data = { [`User_{ME}`] = { version = 1, coins = { Arena = 0 }, marks = { First = true } }, User_8 = { version = 1, coins = { Arena = 3 }, marks = { First = true } } }
		return with(play("Menu", shelf(data)), function(P)
			local me, other = P.join(ME), P.join(8)
			local function say(player, text) P.game.fire("Developer_" .. string.match(text, "^/(%a+)"), { UserId = player.UserId }, text) end
			P.run(1); P.ask(me, { kind = "account" }); P.ask(other, { kind = "account" }); P.run(0.2)
			P.ask(me, { kind = "buy", item = "IronVanguard", seen = 900 }); P.run(1); expect.equal(P.last(ME, "answer").why, "coins")
			for _, text in { "/givecoins 5000", "/givepremium 5000", "/setcoins 5000", "/setpremium 5000", "/checkcurrency" } do say(other, text) end
			say(me, "/givecoins 1000"); say(me, "/setpremium 400"); P.game.step(1 / 60)
			expect.equal(P.last(ME, "account").coins.Arena, 1000, "with the next step"); expect.equal(P.last(ME, "account").coins.Premium, 400)
			P.ask(me, { kind = "buy", item = "IronVanguard", seen = 900 }); P.run(1); expect.equal(P.last(ME, "answer").why, nil)
			P.ask(me, { kind = "buy", item = "Daybreak", seen = 300 }); P.run(1); expect.equal(P.last(ME, "answer").why, nil)
			P.run(8); local mine = data[`User_{ME}`]; expect.equal(mine.coins.Arena, 100); expect.equal(mine.coins.Premium, 100); expect.truthy(mine.owned.IronVanguard and mine.owned.Daybreak)
			expect.equal(data.User_8.coins.Arena, 3); expect.equal(data.User_8.coins.Premium, nil); expect.equal(P.last(8, "account").coins.Arena, 3)
			say({ UserId = 77 }, "/givecoins 5"); expect.equal(data.User_77, nil, "somebody who is not here")
		end)
	end)

	t.test("shop: a wave that is won pays who fought in it, not who stood there, and it is saved", function()
		local data = { User_7 = { version = 1, coins = { Arena = 0 }, marks = { First = true } }, User_8 = { version = 1, coins = { Arena = 0 }, marks = { First = true } } }
		return with(play("Endless", shelf(data)), function(P)
			local G = P.game
			local me, idle = P.join(7), P.join(8)
			for _, player in { me, idle } do G.fire("Hello", player, require(ReplicatedStorage.VoxelNet.Protocol).encodeHello()); P.ask(player, { kind = "account" }) end
			local function phase() return G.net:GetAttribute("Phase") end
			expect.truthy(P.run(40, function() return phase() == "Fight" end), "the fight begins")
			-- weapons are not changed now
			P.ask(me, { kind = "carry", items = { "Hammer", "Longsword", "Katana" } }); P.run(0.3); expect.equal(P.last(7, "answer").why, "match")
			-- everybody who comes falls, and one of the two has done it
			local won = P.run(60, function()
				for _, o in G.director.opponents do
					if o.fighter and o.fighter.status.alive then G.host:damaged(o.fighter, G.binding:fighterOf(me).id); G.probe("cut", o.fighter.id, "Neck") end
				end
				return phase() ~= "Fight"
			end)
			expect.truthy(won, `{phase()}`); P.run(8)
			local reward = P.last(7, "reward"); expect.truthy(reward and reward.coins >= 9, "the one who fought"); expect.equal(P.last(8, "reward"), nil)
			expect.equal(data.User_7.coins.Arena, reward.coins); expect.equal(data.User_8.coins.Arena, 0)
			return `{reward.coins} coins`
		end)
	end)
end
