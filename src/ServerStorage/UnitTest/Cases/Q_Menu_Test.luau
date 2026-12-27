--!nocheck
-- From the hall into a fight and back, with the real client and the real server: every press is one of a button that is there to
-- be seen, as a finger, a mouse or a pad would do it. Outside Studio only.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local GuiService = game:GetService("GuiService")
	local Game = require(game:GetService("ServerStorage").UnitTest.Game)
	local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
	local LINE = { up = 0.05, down = 0.05, jitter = 0.02, auto = "Menu" }

	local function open(link)
		here.input.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
		local P = Game.new(here, link or LINE)
		function P.state() return SessionModel.read(P.game.net:GetAttributes()) end
		function P.gui(name) return P.client.gui:FindFirstChild(name) end
		local function shown(g)
			while g and g:IsA("GuiObject") do if not g.Visible then return false end; g = g.Parent end
			return g ~= nil and g:IsA("ScreenGui") and g.Enabled
		end
		function P.find(gui, words) -- the button with these words on it that can be seen
			for _, d in P.gui(gui):GetDescendants() do
				if d:IsA("TextButton") and shown(d) then
					for _, l in { d, unpack(d:GetDescendants()) } do
						if (l:IsA("TextLabel") or l:IsA("TextButton")) and string.find(string.upper(l.Text), string.upper(words), 1, true) then return d end
					end
				end
			end
			return nil
		end
		function P.press(gui, words)
			local button = P.find(gui, words)
			expect.truthy(button ~= nil, `a button "{words}" on {gui}`)
			here.touch(button, "Activated")
			P.run(0.5)
		end
		function P.pick(i) here.touch(P.gui("CombatMenu"):FindFirstChild(`Gate{i}`, true).Pick, "Activated"); P.run(0.8) end
		return P
	end
	local function until_(P, seconds, what, f) expect.truthy(P.run(seconds, f), `{what} (stage {P.state().stage})`) end
	local function fighting(P) return function() return P.state().stage == "Match" and P.own() ~= nil and P.own().view ~= nil and P.fighter() ~= nil end end

	local Harm = require(game:GetService("ServerStorage").VoxelLab.Harm)
	local function kill(P)
		local own = P.fighter()
		P.run(12, function() return P.state().course.phase == "Fight" end) -- who falls before that comes back with the wave
		P.arena:harm(own, { what = "Test", profile = { id = "Bite", kind = "Cut", damage = 900, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 },
			inside = Harm.box(CFrame.new(own.character.now.frame.Position + Vector3.yAxis * 4.4), Vector3.new(4, 0.8, 4)) })
		P.run(0.2)
		expect.equal(own.status.alive, false, "dead")
	end

	t.test("menu: it is there in the hall; an Endless run alone begins at once behind the curtain, and one can leave it again", function()
		local P = open()
		expect.equal(P.state().stage, "Hall"); expect.equal(P.gui("CombatMenu").Enabled, true, "the menu is open")
		expect.truthy(P.find("CombatMenu", "Enter the arena"))
		P.press("CombatMenu", "Hard"); P.press("CombatMenu", "Alone"); P.press("CombatMenu", "Enter the arena")
		local covered = false
		until_(P, 20, "a body in the arena", function()
			covered = covered or P.gui("CombatCurtain").Enabled
			return fighting(P)()
		end)
		expect.truthy(covered, "the curtain falls meanwhile"); expect.equal(P.state().match.difficulty, "Hard"); expect.equal(P.state().match.open, false)
		until_(P, 4, "the curtain is up again", function() return not P.gui("CombatCurtain").Enabled end)
		expect.equal(P.gui("CombatMenu").Enabled, false, "the menu is out of the way"); expect.equal(P.gui("CombatHud").Enabled, true)
		-- the fight has the keys, the menu lies over it, and the feet stand meanwhile
		local before = P.fighter().character.now.frame.Position
		P.wish = Vector3.new(1, 0, 0); P.run(0.6)
		expect.truthy((P.fighter().character.now.frame.Position - before).Magnitude > 2, "walks")
		-- a click on the button of the menu is not a blow as well; beside it it is one
		P.wish = Vector3.zero; P.run(0.4)
		local function strikes()
			P.client.press("Attack1")
			local struck = P.run(0.5, function() local a = P.fighter().machine.action; return a ~= nil and a.kind == "Attack" end)
			P.run(1.5)
			return struck
		end
		local button = P.gui("CombatHud").Menu
		expect.equal(button.Selectable, false, "a pad does not wander to it")
		here.touch(button, "MouseEnter"); expect.equal(strikes(), false, "over the button")
		here.touch(button, "MouseLeave"); expect.equal(strikes(), true, "beside it")
		here.touch(button, "Activated"); P.run(0.3); P.wish = Vector3.new(1, 0, 0)
		expect.equal(P.gui("CombatMenu").Enabled, true)
		before = P.fighter().character.now.frame.Position; P.run(0.5)
		expect.truthy((P.fighter().character.now.frame.Position - before).Magnitude < 0.6, "nobody walks while they read")
		P.wish = Vector3.zero
		P.press("CombatMenu", "Leave")
		until_(P, 20, "back in the hall", function() return P.state().stage == "Hall" end)
		until_(P, 4, "the menu is open again", function() return P.gui("CombatMenu").Enabled and P.find("CombatMenu", "Enter the arena") ~= nil end)
		P.stop()
	end)

	t.test("menu: who is ready brings the next wave sooner, with a key, a click or the button for a feint, which stays one in a swing, also under a thumb", function()
		local P = open()
		P.press("CombatMenu", "Easy"); P.press("CombatMenu", "Alone"); P.press("CombatMenu", "Enter the arena")
		until_(P, 20, "a body in the arena", fighting(P))
		local function phase() return P.state().course.phase end
		local function left() return P.state().course.ends - workspace:GetServerTimeNow() end
		local flash = P.gui("CombatHud").Ready
		until_(P, 10, "the first fight", function()
			expect.equal(flash.Visible, false, "not for a moment only, in the short breath before the first")
			return phase() == "Fight"
		end)
		local told = {}
		for _, how in { "key", "click", "pad", "thumb" } do
			P.game.binding:mend(); P.run(0.2)
			until_(P, 30, "the wave is won", function()
				for _, f in P.arena.fighters do
					if f ~= P.fighter() and f.status.alive then P.game.probe("fell", f.id) end
				end
				return phase() ~= "Fight"
			end)
			P.client.device(if how == "pad" then Enum.PreferredInput.Gamepad elseif how == "thumb" then Enum.PreferredInput.Touch else Enum.PreferredInput.KeyboardAndMouse)
			local round = if how == "thumb" then P.gui("CombatTouch").Feint else nil
			P.run(0.3); expect.equal(phase(), "Won"); expect.equal(flash.Visible, round == nil, "from the end of the wave on")
			if round then expect.equal(round.Text, "READY", "from the end of the wave on") end
			until_(P, 10, "a breath", function() return phase() == "Breath" end)
			P.run(0.5)
			local before = left()
			expect.truthy(before > 8, `{before} s are left`)
			local button = P.find("CombatHud", if how == "pad" then "Ready  L1" else "Ready  N")
			if round then
				expect.equal(round.Text, "READY")
				expect.equal(flash.Visible, false, "no plate over the body on a phone")
			else
				expect.truthy(button, `offered to a {how}`)
			end
			if how == "pad" or round then
				P.client.press("Attack1"); P.run(0.15)
				expect.truthy(P.own().state.action ~= nil, "a swing for practice")
				P.client.press("Feint"); P.run(0.3)
				expect.equal(SessionModel.person(P.state(), 1).ready, false, "a feint is a feint")
				until_(P, 2, "at rest", function() return P.own().state.action == nil end)
				P.client.press("Feint")
			elseif how == "key" then
				P.client.press("Ready")
			else
				here.touch(button, "Activated")
			end
			P.run(0.3)
			local after = left()
			expect.truthy(after <= SessionModel.HURRY and after > 1, `{after} s are left after a {how}, before {before}, {phase()} of wave {P.state().course.wave}, stands {P.fighter() and P.fighter().status.alive}`)
			expect.equal(flash.Visible, false, "nothing more to press")
			if round then expect.equal(round.Text, "Feint", "again") end
			P.client.press("Ready")
			until_(P, 5, "the fight", function() return phase() == "Fight" end)
			table.insert(told, string.format("%s %.1f -> %.1f s", how, before, after))
		end
		P.stop()
		return table.concat(told, ", ")
	end)

	t.test("menu: with others: an open run, a Free For All and a duel gather; arenas are voted for, one gets ready, and one can go", function()
		local P = open()
		P.press("CombatMenu", "Together"); P.press("CombatMenu", "Gather players")
		until_(P, 3, "they gather", function() return P.state().stage == "Gather" end)
		expect.equal(P.state().match.mode, "Endless"); expect.equal(P.state().match.open, true)
		P.press("CombatMenu", "Leave")
		until_(P, 3, "the hall", function() return P.state().stage == "Hall" end)
		for i, mode in { "FreeForAll", "Duel" } do
			P.pick(i + 1); P.press("CombatMenu", "Gather players")
			until_(P, 3, `{mode} gathers`, function() return P.state().stage == "Gather" and P.state().match.mode == mode end)
			P.press("CombatMenu", "Wasteland")
			expect.equal(SessionModel.person(P.state(), 1).vote ~= "", true, "the vote is in"); expect.truthy(P.find("CombatMenu", "Ready"), "ready")
			P.press("CombatMenu", "Ready")
			P.press("CombatMenu", "Leave")
			until_(P, 3, "the hall", function() return P.state().stage == "Hall" end)
		end
		P.stop()
	end)

	-- Somebody else on the server, whose screen is not there: says(ask) is what they press.
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
	local function guest(P, id, name)
		local player = { Name = name, DisplayName = name, UserId = id, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
		P.game.join(player); P.game.fire("Hello", player, Protocol.encodeHello()); P.run(0.3)
		return { player = player, says = function(ask) P.game.fire("Session", player, ask); P.run(0.2) end }
	end
	local function line(P, i) return P.gui("CombatOffer"):FindFirstChild(`Line{i}`, true) end
	local function lines(P) -- what stands there
		local all = {}
		for i = 1, if P.gui("CombatOffer").Enabled then 3 else 0 do
			if line(P, i).Visible then table.insert(all, `{line(P, i):FindFirstChild("Name").Text} {line(P, i).Says.Text}`) end
		end
		return table.concat(all, "; ")
	end

	t.test("menu: one asks another for a duel and takes it back, or is told no in the same words as when nobody answers", function()
		local P = open()
		P.pick(3)
		expect.equal(P.find("CombatMenu", "Ask somebody"), nil, "nobody is here to ask")
		local ilva, bron = guest(P, 2, "Ilva"), guest(P, 3, "Bron")
		P.press("CombatMenu", "Best of five"); P.press("CombatMenu", "Ask somebody"); P.press("CombatMenu", "Ilva")
		local one = SessionModel.invited(P.state(), 1, 2)
		expect.truthy(one, "Ilva is asked"); expect.equal(one.format, "Five", "with what was chosen"); expect.truthy(string.find(lines(P), "^ILVA has been asked"), lines(P)); P.run(0.3)
		expect.truthy(P.find("CombatMenu", "Bron") and not P.find("CombatMenu", "Bron").Selectable, "one at a time")
		P.press("CombatOffer", "Take back")
		expect.equal(SessionModel.invited(P.state(), 1, 2), nil, "taken back"); expect.equal(lines(P), "", "and nothing more is said")
		P.press("CombatMenu", "Bron"); bron.says({ kind = "answer", who = 1 }); P.run(0.2)
		local no = lines(P)
		expect.truthy(string.find(no, "^BRON would rather not"), no); P.run(4.5); expect.equal(lines(P), "", "said, and gone")
		expect.equal(P.find("CombatMenu", "Bron").Selectable, false, "not again for a while")
		local gaius = guest(P, 4, "Gaius")
		P.press("CombatMenu", "Gaius"); P.run(SessionModel.INVITE - 0.2)
		expect.equal(lines(P), string.gsub(no, "BRON", "GAIUS"), "whoever does not answer is not told on"); P.run(4.5)
		local edda = guest(P, 5, "Edda")
		P.press("CombatMenu", "Edda"); P.game.leave(edda.player); P.run(0.5)
		expect.truthy(string.find(lines(P), "^EDDA has gone"), lines(P))
		P.press("CombatMenu", "Back"); expect.truthy(P.find("CombatMenu", "Best of three"), "the terms again")
		P.stop()
		return no
	end)

	t.test("menu: whoever is asked for a duel sees one line, has it gone with one press or none, and says yes out of the shop", function()
		local P = open()
		local ilva, bron, gaius = guest(P, 2, "Ilva"), guest(P, 3, "Bron"), guest(P, 4, "Gaius")
		P.press("CombatMenu", "Look around"); expect.equal(P.gui("CombatMenu").Enabled, false)
		ilva.says({ kind = "invite", who = 1, format = "Five", hazards = true })
		expect.truthy(string.find(lines(P), "^ILVA wants a duel: best of five"), lines(P))
		here.touch(line(P, 1).No, "Activated"); P.run(0.2)
		expect.truthy(SessionModel.invited(P.state(), 2, 1), "a press that was on its way to something else is no answer"); P.run(0.5)
		P.press("CombatOffer", "Refuse")
		expect.equal(lines(P), "", "gone without a word"); expect.equal(P.state().stage, "Hall")
		bron.says({ kind = "invite", who = 1 }); expect.equal(lines(P), "", "a rest after that")
		P.run(SessionModel.QUIET); ilva.says({ kind = "invite", who = 1 }); expect.equal(lines(P), "", "not the same again")
		bron.says({ kind = "invite", who = 1 }); expect.truthy(string.find(lines(P), "^BRON"), lines(P))
		P.run(SessionModel.INVITE); expect.equal(lines(P), "", "and it goes by itself"); P.run(SessionModel.QUIET)
		P.client.press("Menu"); P.run(0.3); P.press("CombatMenu", "Shop")
		gaius.says({ kind = "invite", who = 1, format = "Three" }); P.run(0.8)
		expect.truthy(string.find(lines(P), "^GAIUS"), lines(P)); expect.equal(P.gui("CombatShop").Enabled, true)
		P.press("CombatOffer", "Accept")
		until_(P, 25, "the duel", function()
			expect.truthy(P.state().stage == "Hall" or lines(P) == "", "nothing of it over a fight")
			return fighting(P)()
		end)
		expect.equal(P.state().match.mode, "Duel"); expect.equal(SessionModel.count(P.state(), "In"), 2)
		until_(P, 5, "nothing before the eyes", function() return not P.gui("CombatShop").Enabled and not P.gui("CombatMenu").Enabled and not P.gui("CombatCurtain").Enabled end)
		bron.says({ kind = "invite", who = 1 }); P.run(0.5); expect.equal(lines(P), "", "who fights is not asked")
		P.stop()
	end)

	t.test("menu: with a gamepad the key of the menu leads to an offer, and an answer back to where one was", function()
		local P = open()
		local ilva = guest(P, 2, "Ilva")
		here.input.PreferredInput = Enum.PreferredInput.Gamepad
		P.run(0.5)
		local before = GuiService.SelectedObject
		expect.truthy(before and before:IsDescendantOf(P.gui("CombatMenu")), "in the menu")
		ilva.says({ kind = "invite", who = 1 }); P.run(0.8)
		expect.equal(GuiService.SelectedObject, before, "it takes nothing out of anybody's hand"); expect.truthy(string.find(lines(P), "%("), `says how: {lines(P)}`)
		P.client.press("Menu"); P.run(0.2)
		expect.equal(GuiService.SelectedObject, line(P, 1).No, "on what costs nothing"); expect.equal(P.gui("CombatMenu").Enabled, true)
		here.touch(line(P, 1).No, "Activated"); P.run(0.4)
		expect.equal(SessionModel.invited(P.state(), 2, 1), nil, "refused"); expect.equal(GuiService.SelectedObject, before, "back")
		P.client.press("Menu"); P.run(1); expect.equal(P.gui("CombatMenu").Enabled, false, "the key is the menu's again")
		-- the same in the shop, where the key would lead back
		P.client.press("Menu"); P.run(0.3); P.press("CombatMenu", "Shop"); P.run(0.5)
		before = GuiService.SelectedObject; expect.truthy(before and before:IsDescendantOf(P.gui("CombatShop")), "in the shop")
		guest(P, 3, "Bron").says({ kind = "invite", who = 1 }); expect.equal(lines(P), "", "a rest after the last one")
		P.run(SessionModel.QUIET); guest(P, 4, "Gaius").says({ kind = "invite", who = 1 }); P.run(0.8)
		P.client.press("Menu"); P.run(0.3); expect.equal(GuiService.SelectedObject, line(P, 1).No, "the shop does not take it back")
		here.touch(line(P, 1).No, "Activated"); P.run(0.4); expect.equal(GuiService.SelectedObject, before); expect.equal(P.gui("CombatShop").Enabled, true)
		here.input.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
		P.stop()
	end)

	t.test("menu: with a gamepad something is always chosen, and it goes in and out of a fight without a mouse", function()
		local P = open()
		here.input.PreferredInput = Enum.PreferredInput.Gamepad
		P.client.press("Menu"); P.run(0.3); P.client.press("Menu"); P.run(0.3)
		local chosen = GuiService.SelectedObject
		expect.truthy(chosen ~= nil and chosen:IsDescendantOf(P.gui("CombatMenu")), "chosen in the hall")
		here.touch(chosen, "Activated")
		until_(P, 20, "a body in the arena", fighting(P))
		P.run(3)
		expect.equal(GuiService.SelectedObject, nil, "in the fight nothing is chosen: the pad fights")
		P.client.press("Menu"); P.run(0.3)
		expect.truthy(GuiService.SelectedObject ~= nil, "chosen in the menu over the fight")
		here.input.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
		P.stop()
	end)

	t.test("menu: a run that is lost ends with its results; once more begins the next, and the hall is one press away", function()
		local P = open()
		P.press("CombatMenu", "Enter the arena")
		until_(P, 20, "a body in the arena", fighting(P))
		P.run(2)
		kill(P)
		until_(P, 25, "the results", function() return P.state().stage == "Results" and P.gui("CombatResults").Enabled end)
		P.run(1)
		expect.equal(P.gui("CombatHud").Enabled, false)
		P.press("CombatResults", "Once more")
		until_(P, 25, "the next run", fighting(P))
		until_(P, 4, "seen", function() return not P.gui("CombatCurtain").Enabled and not P.gui("CombatResults").Enabled end)
		P.run(1)
		kill(P)
		until_(P, 25, "the results", function() return P.gui("CombatResults").Enabled end)
		P.press("CombatResults", "To the hall")
		until_(P, 10, "the hall", function() return P.state().stage == "Hall" and P.gui("CombatMenu").Enabled end)
		P.stop()
	end)
end
