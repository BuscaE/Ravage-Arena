--!nocheck
-- Every page of the interfaces with something on it, for the test that looks whether it all fits (Q_Screens) and for
-- pictures of it (tools/look.sh). Outside Studio only: `here` is t.here of the local runner.

local Client = game:GetService("StarterPlayer").StarterPlayerScripts
local VoxelNet = game:GetService("ReplicatedStorage").VoxelNet
local Earned = require(VoxelNet.Earned)
local MenuModel = require(VoxelNet.MenuModel)
local S = require(script.Parent.Sessions)

local Pages = {}

Pages.PHONE, Pages.DESK = Vector2.new(844, 390), Vector2.new(1280, 720)
local KEYS = { Ready = "N", Menu = "M", WatchNext = "E", WatchBefore = "Q", Ultimate = "T", Draw1 = "1", Draw2 = "2", Draw3 = "3" }
local PADS = { Ready = "L1", Menu = "Select", WatchNext = "R1", WatchBefore = "L1", Ultimate = "L3 + R3", Draw1 = "DPadLeft", Draw2 = "DPadRight", Draw3 = "DPadDown" }

-- screens: { [name] = list of sizes } or a list for all. touched(size): whether fingers use it. each(name, size, gui, view).
function Pages.each(here, screens, touched, each, pad)
	local Menu, Hud, Results, Curtain = require(Client.CombatMenu), require(Client.CombatHud), require(Client.CombatResults), require(Client.CombatCurtain)
	local function on(name, build)
		if here.only and not string.find(name, here.only, 1, true) then return end
		for _, size in screens do
			workspace.CurrentCamera.ViewportSize = size
			here.input.PreferredInput = if touched(size) then Enum.PreferredInput.Touch elseif pad then Enum.PreferredInput.Gamepad else Enum.PreferredInput.KeyboardAndMouse
			local view = build(function(what) return if touched(size) then nil elseif pad then PADS[what] else KEYS[what] end, size)
			each(name, size, view.gui, view)
		end
		here.input.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
	end

	local function menu(name, state, set)
		on(name, function(key)
			local m = Menu.new(Instance.new("Folder"), { ask = function() end, shop = function() end, key = function() return key("Menu") end })
			m:set(true)
			if set then set(m) end
			for _ = 1, 120 do m:frame(state, 1, S.NOW, 1 / 60) end
			return m
		end)
	end
	menu("choose", S.hall(3))
	menu("choose-together", S.hall(3), function(m) m.pick.open, m.pick.difficulty = true, "Hard" end)
	menu("choose-ffa", S.hall(3), function(m) m.pick.mode = "FreeForAll" end)
	menu("choose-duel", S.hall(1), function(m) m.pick.mode, m.pick.hazards = "Duel", true end)
	-- everybody a server holds, one of them asked, one who asks, one who said no a moment ago
	local ASKED = { S.invite(1, 3), S.invite(5, 1, { format = "Five", hazards = true, ends = S.NOW + 9 }), S.invite(1, 4, { open = false, ends = S.NOW + 200 }) }
	local function duel(m) m.pick.mode = "Duel" end
	local function whom(m) m.pick.mode, m.pick.asking = "Duel", true end
	menu("choose-duel-others", S.hall(3), duel)
	menu("choose-ask", S.hall(8), whom)
	menu("choose-asked", S.hall(8, { invites = ASKED }), whom)
	menu("choose-refused", S.hall(1), function(m) m:refused("running"); m.gift = 150 end)
	menu("gather", S.gather("FreeForAll", 8))
	menu("gather-endless", S.gather("Endless", 3, { me = { role = "In", vote = "Nexus" } }))
	menu("gather-alone", S.gather("Duel", 1))
	menu("gather-ask", S.gather("Duel", 8, { others = { role = "Hall" } }))
	menu("gather-outside", S.gather("Duel", 2, { me = { role = "Hall" } }))
	menu("side", S.endless(3))
	menu("side-next", S.endless(3, { me = { role = "Next", fighter = 0 } }))
	menu("side-join", S.free(6, { me = { role = "Hall", fighter = 0 } }))

	local Offer = require(Client.CombatOffer)
	-- after: shown before that, for what becomes of an offer
	local function offer(name, state, after, inShop)
		on(`offer-{name}`, function(key)
			local o = Offer.new(Instance.new("Folder"), { ask = function() end, key = function() return key("Menu") end })
			for _ = 1, 60 do o:frame(state, 1, S.NOW, 1 / 60, inShop) end
			for _ = 1, if after then 30 else 0 do o:frame(after, 1, S.NOW, 1 / 60) end
			return o
		end)
	end
	offer("asked", S.hall(8, { invites = { S.invite(5, 1, { format = "Five", hazards = true }) } }))
	offer("both", S.hall(8, { invites = ASKED }))
	offer("shop", S.hall(8, { invites = ASKED }), nil, true)
	offer("no", S.hall(8, { invites = { S.invite(1, 5) } }), S.hall(8, { invites = { S.invite(1, 5, { open = false, ends = S.NOW + 300, rest = S.NOW + 20 }) } }))

	-- Three have fallen a moment ago, with the longest names there can be, and the wave has brought coins for more than one thing.
	local FELL = {
		{ name = "Elite Executioner", by = "Edda", byId = 1, edge = true }, { name = "xX_WWWWWWWWWWWW_Xx", id = 5, by = "xX_WWWWWWWWWWWW_Xx", byId = 6, edge = true },
		{ name = "Gladiator", edge = true },
	}
	-- seconds: how long the phase has lasted
	local function hud(name, state, change, seconds)
		on(`hud-{name}`, function(key)
			local h = Hud.new(Instance.new("Folder"), { key = key, glow = function() end, menu = function() end, watch = function() end, ready = function() end })
			local input = S.input(state, change)
			for _, one in FELL do h:fell(one, input.now + (seconds or 0.6) - 0.5) end
			for i = 1, 120 do
				if i == 100 then h:paid(assert(Earned.new():take(S.GREAT)), input.now) end -- they stand from when they are told
				input.now += (seconds or 0.6) / 120; h:frame(input, 1 / 60)
			end
			return h
		end)
	end
	local HURT = { [4] = { alive = false }, [5] = { role = "Hall", fighter = 0 } }
	hud("breath", S.endless(4, { course = { phase = "Breath", ends = S.NOW + 6 }, each = HURT }))
	hud("breath-ready", S.endless(4, { course = { phase = "Breath", ends = S.NOW + 6 }, me = { role = "In", ready = true }, each = { [2] = { role = "In", ready = true }, [4] = { alive = false } } }))
	hud("breath-others", S.endless(4, { course = { phase = "Breath", ends = S.NOW + 12 }, each = { [2] = { role = "In", ready = true }, [4] = { alive = false } } }))
	hud("breath-new", S.endless(1, { course = { phase = "Breath", ends = S.NOW + 12, title = "The Brute", kinds = { "Brute" }, wave = 1 } }))
	hud("breath-foe", S.endless(1, { course = { phase = "Breath", ends = S.NOW + 6, boss = true, kinds = { "Colossus", "Gladiator", "Gladiator" } } }), { foe = "Colossus" })
	local AHEAD = { gates = { Vector3.new(0, 0, -40), Vector3.new(9, 0, -40), Vector3.new(-6, 0, -30) } }
	-- as the lead saw it: a gate far off, straight ahead, its lintel near the top or where the words stand
	local FAR = { gates = { Vector3.new(0, 0, -90), Vector3.new(12, -6, -70), Vector3.new(-5, 4, -60) } }
	hud("breath-far", S.endless(1, { course = { phase = "Breath", ends = S.NOW + 6 } }), { input = FAR })
	hud("fight-far", S.endless(1), { input = FAR }, 4)
	hud("breath-gates", S.endless(4, { course = { phase = "Breath", ends = S.NOW + 6 }, each = HURT }), { input = AHEAD })
	hud("fight", S.endless(4, { each = HURT }), { input = AHEAD }, 4)
	hud("foe", S.endless(2, { course = { boss = true, kinds = { "Colossus" } } }), { foe = "Colossus", input = { gates = { Vector3.new(20, 0, -40), Vector3.new(0, 0, -40), Vector3.new(-4, 0, -30) } } }, 4)
	hud("foe-comes", S.endless(2, { course = { phase = "Breath", ends = S.NOW + 6, boss = true, kinds = { "Colossus" } } }), { foe = "Ravager", input = AHEAD })
	hud("lost", S.endless(1, { course = { phase = "Lost", ends = S.NOW + 3 } }))
	hud("watch", S.endless(3, { me = { role = "In", alive = false, fighter = 0 } }), { without = true, input = { watched = 2, several = true, fell = 8 } }, 4)
	hud("won-fallen", S.endless(3, { course = { phase = "Won", ends = S.NOW + 3 }, me = { role = "In", alive = false, fighter = 0 }, each = { [2] = { role = "In", ready = true } } }), { without = true, input = { watched = 3, several = true, fell = 5 } })
	hud("outside", S.endless(3, { me = { role = "Hall", fighter = 0 } }), { without = true, input = { watched = 3, several = true, strip = "Join the fight" } }, 4)
	hud("next", S.endless(3, { me = { role = "Next", fighter = 0 } }), { without = true, foe = "Ravager", input = { watched = 3, several = false, strip = "You come in with the next wave" } }, 4)
	hud("free", S.free(6), nil, 4)
	hud("free-fallen", S.free(6, { me = { role = "In", alive = false, fighter = 0, kills = 3 } }), { without = true, input = { watched = 2, several = true, fell = 1.4 } }, 4)
	hud("overtime", S.free(8, { phase = "Overtime" }))
	hud("duel", S.duel(), nil, 4)
	hud("duel-round", S.duel({ phase = "Round", won = 2 }))
	hud("hall", S.hall(2), { without = true, input = { strip = "Choose your fight" } })

	-- The shop. everything: as it will be when all of the catalogue is ready.
	local Shop, ShopModel, Catalogue = require(Client.CombatShop), require(VoxelNet.ShopModel), require(VoxelNet.Catalogue)
	local function shop(name, tab, set, change, everything)
		on(`shop-{name}`, function(key)
			local item = Catalogue.item
			if everything then Catalogue.item = function(id) return if type(id) == "string" then Catalogue.ITEMS[id] else nil end end
			local s = Shop.new(Instance.new("Folder"), { ask = function() end, pay = function() end, closed = function() end, turn = function() end, strike = function() end, key = function() return key("Menu") end })
			s:set(true)
			local account = { state = "open", coins = { Arena = 12850, Premium = 1300 }, owned = { ArenaVeteran = true, ForgedSteel = true, Spear = true }, body = "ArenaVeteran", looks = { Longsword = "ForgedSteel" },
				loadout = { "Longsword", "Katana", "Hammer" }, emotes = { "Salute" }, tasks = {
					{ title = "Strike off ten limbs", count = 4, goal = 10, coins = 50 }, { title = "Parry eight blows", count = 8, goal = 8, coins = 50 }, { title = "Fell a great opponent", count = 0, goal = 1, coins = 50 } } }
			for k, v in change or {} do account[k] = v end
			if account.state == "loading" then account.coins = nil end
			s:receive({ account = account })
			s.model:open(tab)
			local ok, why = pcall(function()
				if set then set(s) end
				for _ = 1, 30 do s:frame(true, 1 / 60) end
			end)
			Catalogue.item = item
			if not ok then error(why, 0) end
			return s
		end)
	end
	shop("bodies", "Body", nil, nil, true)
	shop("body-dear", "Body", function(s) s.model:choose("BrimstoneTyrant") end, { coins = { Arena = 120, Premium = 40 } }, true)
	shop("body-sure", "Body", function(s) s.model:choose("EclipseRegent"); s.model:press(s.model:view(true, os.clock()).actions[1].press, os.clock()) end, nil, true)
	shop("body-next", "Body", function(s) s.model:choose("ArenaVeteran") end, { coins = { Arena = 350, Premium = 0 }, owned = {}, body = "" })
	shop("body-now", "Body", function(s) s.model:choose("IronVanguard") end)
	shop("looks", "Look", function(s) s.model:choose("Daybreak") end, nil, true)
	shop("looks-held", "Look", function(s) s.held = true end, { state = "unsaved" }, true)
	shop("weapons", "Weapon", function(s) s.model:choose("Cleaver") end, { coins = { Arena = 0, Premium = 0 } }, true)
	shop("weapons-now", "Weapon")
	shop("emotes", "Emote", function(s) s.model:choose("ComeOn") end, nil, true)
	shop("emotes-now", "Emote")
	shop("coins", "Coins")
	shop("loading", "Body", nil, { state = "loading" })
	shop("refused", "Look", function(s)
		s.model:choose("WornWarrior")
		local ask = s.model:press(s.model:press({ kind = "sure", ask = { kind = "buy", item = "WornWarrior", seen = 300 } }, 0) or { kind = "ask", ask = { kind = "buy", item = "WornWarrior", seen = 300 } }, 0)
		s:receive({ answer = { kind = ask.kind, item = ask.item, why = "price" } })
	end, nil, true)

	for name, page in S.PAGES do
		on(`results-{name}`, function()
			local r, earned = Results.new(Instance.new("Folder"), { ask = function() end }), Earned.new()
			for _, reward in page.rewards do earned:take(reward) end
			local state, coins, parts, why = S.results(page.mode, page.n, page.change), earned:lines()
			for _ = 1, 150 do r:frame(MenuModel.results(state, 1, S.NOW), coins, parts, why, 1 / 60) end
			return r
		end)
	end

	local function curtain(name, frames, after)
		on(`curtain-{name}`, function()
			local c = Curtain.new(Instance.new("Folder"))
			for i = 1, frames do c:frame(if i < 30 then S.endless(2, { course = { phase = "Move", wave = 6 } }) else after, false, 1 / 60) end
			return c
		end)
	end
	curtain("falls", 16)
	curtain("move", 100, S.endless(2, { course = { phase = "Move", wave = 6 }, arena = "Nexus", layout = "The Crossing" }))
	curtain("loading", 100, S.loading())
end

return Pages
