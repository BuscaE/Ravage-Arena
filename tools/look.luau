--!nocheck
-- What tools/look.sh makes pictures of: every page of the interfaces, on a phone, a notebook and a monitor. Prints pages.
return function(here)
	local Client = game:GetService("StarterPlayer").StarterPlayerScripts
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Screen, S = require(UnitTest.Screen), require(UnitTest.Sessions)
	local CombatMenu = require(Client.CombatMenu)
	local PHONE, DESK = Vector2.new(844, 390), Vector2.new(1280, 720)
	local out = {}
	local function page(name, screen, gui)
		table.insert(out, `=== {name} {screen.X} {screen.Y}`)
		table.insert(out, Screen.html(Screen.lay(gui, screen)))
	end
	local function menu(name, state, screens, set)
		for _, screen in screens or { PHONE, DESK } do
			workspace.CurrentCamera.ViewportSize = screen
			local m = CombatMenu.new(Instance.new("Folder"), { ask = function() end, key = function() return if screen == PHONE then nil else "M" end })
			m:set(true)
			if set then set(m) end
			for _ = 1, 120 do m:frame(state, 1, S.NOW, 1 / 60) end
			page(`{name}-{screen.X}`, screen, m.gui)
		end
	end
	menu("choose", S.hall(3), { PHONE, DESK, Vector2.new(667, 375), Vector2.new(1024, 768), Vector2.new(2560, 1080) })
	menu("choose-ffa", S.hall(3), { DESK }, function(m) m.pick.mode = "FreeForAll" end)
	menu("choose-duel", S.hall(1), { DESK }, function(m) m.pick.mode = "Duel" end)
	menu("gather", S.gather("FreeForAll", 5))
	menu("gather-endless", S.gather("Endless", 3, { me = { role = "In", vote = "Nexus" } }), { DESK })
	menu("gather-outside", S.gather("Duel", 2, { me = { role = "Hall" } }), { DESK })
	menu("side", S.endless(3))
	return table.concat(out, "\n")
end
