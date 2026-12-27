--!nocheck
-- What the shop page says and offers (ShopModel), against the rule the server goes by.
return function(t)
	local expect = t.expect
	local VoxelNet = game:GetService("ReplicatedStorage").VoxelNet
	local Catalogue, CounterModel, ShopModel = require(VoxelNet.Catalogue), require(VoxelNet.CounterModel), require(VoxelNet.ShopModel)

	-- Hardly anything in the catalogue is ready: here all of it is.
	local function test(name, run)
		t.test(name, function()
			local item = Catalogue.item
			Catalogue.item = function(id) return if type(id) == "string" then Catalogue.ITEMS[id] else nil end
			local ok, why = pcall(run)
			Catalogue.item = item
			if not ok then error(why, 0) end
			return why
		end)
	end
	local function account(change)
		local a = { state = "open", coins = { Arena = 950, Premium = 300 }, owned = { ArenaVeteran = true, ForgedSteel = true }, body = "", looks = { Longsword = "ForgedSteel" }, loadout = { "Longsword", "Katana", "Hammer" }, emotes = { "Salute" }, tasks = { { title = "Take ten limbs", count = 4, goal = 10, coins = 50 }, { title = "Parry eight blows", count = 9, goal = 8, coins = 50 } } }
		for k, v in change or {} do a[k] = v end
		return a
	end
	local function page(change)
		local S = ShopModel.new(); S:receive({ account = account(change) }, 0)
		return S
	end
	local function card(view, id) for _, c in view.cards do if c.id == id then return c end end; return nil end
	local function action(view, text) for _, a in view.actions do if string.find(a.text, text, 1, true) == 1 then return a end end; return nil end

	test("page: at a glance: what is worn, what one has, what one can buy, and what costs too much", function()
		local S = page()
		local view = S:view(true, 0)
		expect.equal(#view.cards, 11); expect.equal(card(view, "").state, "Worn"); expect.equal(card(view, "ArenaVeteran").state, "Yours"); expect.equal(card(view, "ArenaVeteran").note, "Yours")
		expect.equal(card(view, "IronVanguard").state, "Within"); expect.equal(card(view, "IronVanguard").note, "900 Arena")
		expect.equal(card(view, "NexusWarden").state, "Beyond"); expect.equal(card(view, "NexusWarden").note, "50 more to go"); expect.equal(card(view, "Stormforged").epic, true); expect.equal(card(view, "Stormforged").state, "Beyond")
		expect.equal(view.purses[1].amount, "950"); expect.equal(view.title, "Recruit", "what is worn comes first"); expect.equal(#view.weapons, 0)
		S:open("Look"); view = S:view(true, 0)
		expect.equal(#view.cards, 4); expect.equal(view.title, "Forged Steel"); expect.equal(#view.weapons, 7); expect.equal(card(view, "Daybreak").state, "Within")
		S:of("Hammer"); view = S:view(true, 0); expect.equal(view.title, "As forged"); expect.truthy(card(view, "Worldbreaker"))
		S:open("Weapon"); view = S:view(true, 0); expect.equal(card(view, "Katana").note, "Carried"); expect.equal(card(view, "Spear").state, "Beyond")
		S:open("Emote"); view = S:view(true, 0); expect.equal(card(view, "Salute").note, "On the wheel"); expect.equal(card(view, "Bow").state, "Within")
		expect.equal(ShopModel.number(1234567), "1,234,567"); expect.equal(ShopModel.number(0), "0")
	end)

	test("page: what comes next says how far it is: one card, the nearest, and only of coins that one earns", function()
		local S = page({ coins = { Arena = 350, Premium = 0 }, owned = {} })
		local function notes(view) local list = {}; for _, c in view.cards do if string.find(c.note, "to go", 1, true) then table.insert(list, `{c.id}: {c.note}`) end end; return table.concat(list, ", ") end
		local view = S:view(true, 0); expect.equal(notes(view), "ArenaVeteran: 150 more to go")
		expect.equal(card(view, "DuneStrider").note, "800 Arena"); expect.equal(card(view, "Stormforged").note, "600 Premium", "those are not earned")
		S:choose("ArenaVeteran"); view = S:view(true, 0); expect.truthy(action(view, "Buy for 500"), "its price is on the panel"); expect.equal(view.said, "150 more Arena Coins to go.")
		S:choose("Stormforged"); expect.equal(S:view(true, 0).said, "600 Premium Coins short.")
		S = page({ coins = { Arena = 500, Premium = 0 }, owned = {} }); expect.equal(notes(S:view(true, 0)), "DuneStrider: 300 more to go", "that one can be had now")
		S = page({ coins = { Arena = 5000, Premium = 0 }, owned = {} }); expect.equal(notes(S:view(true, 0)), "")
	end)

	test("page: a purchase is confirmed first, asked once, and nothing changes before the server has answered", function()
		local S = page()
		S:choose("IronVanguard")
		local view = S:view(true, 0)
		local buy = action(view, "Buy for 900")
		expect.truthy(buy.can and buy.loud); expect.equal(S:press(buy.press, 0), nil, "nothing is sent yet")
		view = S:view(true, 0)
		expect.equal(view.sure.title, "Buy Iron Vanguard?"); expect.equal(view.sure.below, "900 Arena Coins. You keep 50.")
		expect.equal(view.actions[1].text, "Not now", "where the finger is")
		S:press(view.actions[1].press, 0); expect.equal(S:view(true, 0).sure, nil)
		S:press(buy.press, 0); S:choose("DuneStrider"); expect.equal(S:view(true, 0).sure, nil, "another card is no answer")
		S:choose("IronVanguard"); S:press(buy.press, 0)
		local yes = S:view(true, 0).actions[2]
		local ask = S:press(yes.press, 1)
		expect.equal(ask.kind, "buy"); expect.equal(ask.item, "IronVanguard"); expect.equal(ask.seen, 900); expect.equal(S:press(yes.press, 1), nil, "once")
		view = S:view(true, 1); expect.equal(view.waits, true); expect.equal(card(view, "IronVanguard").state, "Within"); expect.equal(action(view, "Buy for").can, false)
		-- the account comes before the answer
		S:receive({ account = account({ coins = { Arena = 50, Premium = 300 }, owned = { IronVanguard = true } }) }, 1.5)
		S:receive({ answer = { kind = "buy", item = "IronVanguard" } }, 1.5)
		view = S:view(true, 1.6)
		expect.equal(view.said, "Iron Vanguard is yours."); expect.equal(view.grave, false); expect.equal(card(view, "IronVanguard").state, "Yours")
		local wear = action(view, "Wear"); expect.truthy(wear.can and wear.loud)
		ask = S:press(wear.press, 2); expect.equal(ask.kind, "wear"); expect.equal(ask.slot, "Body"); expect.equal(ask.item, "IronVanguard")
		S:receive({ answer = { kind = "wear", item = "IronVanguard", slot = "Longsword" } }, 2); expect.equal(S:view(true, 2).waits, true, "an answer to something else")
		S:receive({ account = account({ body = "IronVanguard", owned = { IronVanguard = true } }) }, 2.1); S:receive({ answer = { kind = "wear", item = "IronVanguard", slot = "Body" } }, 2.1)
		view = S:view(true, 2.2); expect.equal(view.said, "You wear Iron Vanguard."); expect.equal(card(view, "IronVanguard").state, "Worn"); expect.truthy(action(view, "Take off").can)
		expect.equal(S:view(true, 9).said, "", "it does not stay for ever")
	end)

	test("page: a refusal is said in a sentence, too many asks let go, and a button does not wait for ever", function()
		local S = page({ coins = { Arena = 260, Premium = 0 } })
		S:choose("DuneStrider")
		local view = S:view(true, 0)
		expect.equal(action(view, "Buy").can, false); expect.equal(view.said, "540 more Arena Coins to go.")
		S:choose("ArenaVeteran"); local ask = S:press(action(S:view(true, 0), "Wear").press, 0); expect.truthy(ask)
		S:receive({ answer = { kind = "", why = "slow" } }, 0.5); view = S:view(true, 0.6)
		expect.equal(view.said, CounterModel.REASONS.slow); expect.equal(view.grave, true); expect.equal(view.waits, false)
		S:press(action(view, "Wear").press, 1); expect.equal(S:step(12.9), nil); expect.equal(S:view(true, 12.9).waits, true)
		expect.equal(S:step(13).kind, "account", "it looks what became of it"); expect.equal(S:view(true, 13).waits, false)
		S:receive({ answer = { kind = "wear", item = "ArenaVeteran", slot = "Body" } }, 14); expect.equal(S:view(true, 14).said, "No answer. Look again in a moment.", "too late to be news")
	end)

	test("page: without a known account it shows no balance and sells nothing; coins are not sold before the prices are decided", function()
		local S = ShopModel.new()
		local view = S:view(true, 0)
		expect.equal(view.purses, nil); expect.equal(view.notice, CounterModel.NOTICES.loading); expect.equal(#view.actions, 0)
		for _, state in { "loading", "silent", "closed" } do
			S = page({ state = state, coins = if state == "silent" then { Arena = 950, Premium = 0 } else nil })
			if state ~= "silent" then S.account.coins = nil end
			view = S:view(true, 0); expect.equal(view.purses == nil, state ~= "silent"); expect.equal(view.notice, CounterModel.NOTICES[state])
			S:choose("IronVanguard"); for _, a in S:view(true, 0).actions do expect.equal(a.can, false, `{state}: {a.text}`) end
		end
		S = page({ state = "unsaved" }); S:choose("IronVanguard"); expect.equal(action(S:view(true, 0), "Buy").can, true, "in Studio it works"); expect.equal(S:view(true, 0).notice, CounterModel.NOTICES.unsaved)
		expect.equal(Catalogue.DECIDED, false)
		S:open("Coins"); view = S:view(true, 0)
		expect.equal(#view.cards, #Catalogue.PACKS); expect.equal(#view.actions, 0); expect.equal(view.banner, "Coins cannot be bought yet")
		for _, c in view.cards do
			expect.equal(c.state, "Closed"); expect.equal(c.note, "Not for sale yet")
			for _, pack in Catalogue.PACKS do expect.truthy(not string.find(`{c.title} {c.note} {view.about} {view.title}`, tostring(pack.proposal), 1, true), "a proposal is nobody's price") end
		end
		expect.equal(view.tasks[1].note, "4 of 10"); expect.near(view.tasks[1].share, 0.4, 1e-9); expect.equal(view.tasks[2].done, true)
	end)

	test("page: weapons change places, also one that is only lent; not during a match", function()
		local S = page()
		S:open("Weapon"); S:choose("Hammer")
		local view = S:view(true, 0)
		expect.equal(action(view, "Place 3").on, true); expect.equal(action(view, "Place 3").can, false)
		local ask = S:press(action(view, "In hand").press, 0)
		expect.equal(table.concat(ask.items, " "), "Hammer Katana Longsword", "they change places"); expect.equal(CounterModel.can(account(), ask, true), nil)
		S = page(); S:open("Weapon"); S:choose("Spear"); view = S:view(true, 0)
		expect.equal(action(view, "Buy for 1,000").can, false); expect.equal(action(view, "Place 2").can, true); expect.equal(view.said, "50 more Arena Coins to go.")
		expect.equal(table.concat(action(view, "Place 2").press.ask.items, " "), "Longsword Spear Hammer")
		view = S:view(false, 0); expect.equal(action(view, "Place 2").can, false)
		S:choose("Katana"); expect.equal(S:view(false, 0).said, CounterModel.REASONS.match)
	end)

	test("page: whatever can be pressed the server would grant, and what it would refuse cannot be", function()
		local n = 0
		for _, change in { {}, { coins = { Arena = 0, Premium = 0 } }, { coins = { Arena = 9999, Premium = 9999 } }, { state = "silent" }, { state = "unsaved" }, { body = "ArenaVeteran", looks = {}, emotes = {} } } do
			for _, resting in { true, false } do
				local S, own = page(change), account(change)
				for _, tab in ShopModel.TABS do
					S:open(tab.id)
					for _, weapon in if tab.id == "Look" then { "Longsword", "Katana", "Spear" } else { "Longsword" } do
						S:of(weapon)
						for _, c in S:view(resting, 0).cards do
							S:choose(c.id)
							for _, a in S:view(resting, 0).actions do
								if a.press.ask then
									n += 1
									expect.equal(a.can, CounterModel.can(own, a.press.ask, resting) == nil and not a.on, `{tab.id} {c.id}: {a.text}`)
									expect.truthy(CounterModel.ask(a.press.ask), "of the right shape")
								end
							end
						end
					end
				end
			end
		end
		return `{n} buttons`
	end)

	test("page: the stage shows what is chosen, on what one wears", function()
		local S = page({ body = "ArenaVeteran" })
		S:choose("BloodSovereign"); local shown = S:shown(false)
		expect.equal(shown.skin, "BloodSovereign"); expect.equal(shown.weapon, "Longsword"); expect.equal(shown.look, "ForgedSteel"); expect.equal(shown.epic, true); expect.equal(shown.near, false)
		S:choose(""); expect.equal(S:shown(false).skin, nil)
		S:open("Look"); S:of("Katana"); S:choose("PhantomEdge"); shown = S:shown(false)
		expect.equal(shown.skin, "ArenaVeteran"); expect.equal(shown.weapon, "Katana"); expect.equal(shown.look, "PhantomEdge"); expect.equal(shown.near, true); expect.equal(S:shown(true).near, false)
		S:open("Weapon"); S:choose("Hammer"); expect.equal(S:shown(false).weapon, "Hammer"); expect.equal(S:shown(false).look, nil)
		S:open("Coins"); shown = S:shown(false); expect.equal(shown.skin, "ArenaVeteran"); expect.equal(shown.epic, false)
	end)

	t.test("page: what a match has brought is added up, for the fight and for the results", function()
		local Earned = require(VoxelNet.Earned)
		local E = Earned.new()
		local function says() local a, b, c = E:lines(); return `{a}|{b}|{c}` end
		expect.equal(says(), "||"); expect.equal(E:take({ kind = "Gift", coins = 150, lines = { { what = "first", coins = 150 } } }), nil); expect.equal(says(), "||", "a gift is not for the match")
		expect.equal(E:take({ kind = "Wave", coins = 9, lines = { { what = "wave", coins = 9 } } }), "+9  Wave cleared")
		expect.equal(E:take({ kind = "Wave", coins = 40, lines = { { what = "wave", coins = 10 }, { what = "great", coins = 30 } } }), "+40  Wave cleared 10, Great opponent 30")
		expect.equal(says(), "+49 Arena Coins|Wave cleared 19, Great opponent 30|")
		expect.equal(E:take({ kind = "Match", coins = 100, lines = { { what = "mark", coins = 100 } } }), nil, "that is on the results"); expect.equal(says(), "+149 Arena Coins|Wave cleared 19, Great opponent 30, Further than ever 100|")
		E:begin(); expect.equal(says(), "||"); E:take({ kind = "Match", coins = 0, lines = {}, why = "left" }); expect.equal(says(), `||{CounterModel.NOTHING.left}`)
		E:begin(); E:take({ kind = "Match", coins = 1200, lines = { { what = "match", coins = 1200 } }, why = "again" }); expect.equal(says(), `+1,200 Arena Coins|The match|{CounterModel.NOTHING.again}`)
		-- a wave out of which somebody was taken as lost: the waves after it must not wipe out why
		E:begin(); expect.equal(E:take({ kind = "Wave", coins = 5, lines = { { what = "wave", coins = 5 } }, why = "lost" }), "+5  Wave cleared")
		E:take({ kind = "Wave", coins = 10, lines = { { what = "wave", coins = 10 } } }); expect.equal(says(), "+15 Arena Coins|Wave cleared|Not every opponent arrived. Paid for those who fell.")
		E:begin(); expect.equal(E:take({ kind = "Wave", coins = 0, lines = {}, why = "lost" }), nil); expect.equal(says(), `||{CounterModel.NOTHING.lost}`); E:begin(); expect.equal(says(), "||", "not into the next run")
	end)

	t.test("page: every skin and every weapon has its own small picture, of few pieces that do not lie over each other", function()
		local Core = game:GetService("ReplicatedStorage").VoxelCore
		local Kit, Portrait = require(Core.Kit), require(VoxelNet.Portrait)
		local seen, most, n = {}, 0, 0
		local function check(name, picture)
			expect.truthy(picture and #picture.rects > 8, name)
			local cells, said = {}, {}
			for _, r in picture.rects do
				expect.truthy(r.x >= 0 and r.y >= 0 and r.x + r.w <= picture.wide and r.y + r.h <= picture.high, `{name}: inside`)
				for y = r.y, r.y + r.h - 1 do for x = r.x, r.x + r.w - 1 do
					expect.equal(cells[y * 1000 + x], nil, `{name}: two pieces at {x}, {y}`); cells[y * 1000 + x] = true
				end end
				table.insert(said, `{r.x} {r.y} {r.w} {r.h} {r.color:ToHex()}`)
			end
			local word = table.concat(said, "|"); expect.equal(seen[word], nil, `{name} looks like`); seen[word] = name
			most, n = math.max(most, #picture.rects), n + 1
		end
		check("Recruit", Portrait.body((Kit.get("Player").build(1, 1, 1)), nil))
		for _, look in Core.Looks:GetChildren() do local d = Kit.dress(look.Name); check(look.Name, Portrait.body(d.whole, d.ornaments)) end
		for _, item in Catalogue.ORDER do if item.kind == "Weapon" then check(item.id, Portrait.weapon(item.id)) end end
		for _, look in Core.WeaponLooks:GetChildren() do check(look.Name, Portrait.weapon(require(look).weapon, look.Name)) end
		expect.truthy(most <= 110, `{most} pieces`)
		return `{n} pictures, at most {most} pieces`
	end)

	t.test("page: with the catalogue as it is only what is ready is shown", function()
		local S = page()
		local view = S:view(true, 0)
		for _, c in view.cards do expect.truthy(c.id == "" or Catalogue.ITEMS[c.id].ready, c.id) end
		S:open("Emote"); view = S:view(true, 0)
		if #view.cards == 0 then expect.truthy(view.empty ~= "", "and says so when that is nothing"); expect.equal(view.title, "") end
		S:open("Body"); view = S:view(true, 0); expect.equal(view.empty ~= "", #view.cards == 1)
		S:open("Weapon"); expect.truthy(#S:view(true, 0).cards >= 3)
	end)
end
