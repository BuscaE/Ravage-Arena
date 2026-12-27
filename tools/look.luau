--!nocheck
-- What tools/look.sh makes pictures of: every page of the interfaces (UnitTest/Pages) on two phones and a notebook, the first
-- one on other screens as well. Prints pages.
return function(here)
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Screen, Pages = require(UnitTest.Screen), require(UnitTest.Pages)
	local ALL = { Pages.PHONE, Pages.DESK, Vector2.new(667, 375), Vector2.new(1024, 768), Vector2.new(2560, 1080) }
	local out = {}
	Pages.each(here, ALL, function(size) return size.Y < 500 end, function(name, size, gui)
		if size == Pages.PHONE or size == Pages.DESK or size.X == 667 or name == "choose" then
			table.insert(out, `=== {name}-{size.X} {size.X} {size.Y}`)
			table.insert(out, Screen.html(Screen.lay(gui)))
		end
	end)
	return table.concat(out, "\n")
end
