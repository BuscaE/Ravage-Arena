-- Somebody who plays, for a playtest in Studio (nothing of the game loads this). Start play, then
--   tools/studio.py run tools/player/server.luau Server   and   tools/studio.py run tools/player/client.luau Client
-- This half tells the client where the nearest opponent is and what it does; _G.fight on the server is the log.
local p = game.ServerStorage:WaitForChild("CombatProbe", 30)
local RunService = game:GetService("RunService")
_G.following = (if type(_G.following) == "number" then _G.following else 0) + 1
local mine = _G.following
_G.fight = {}
local function pos(line) local x, z = line:match("at ([%-%d%.e]+), [%-%d%.e]+, ([%-%d%.e]+)") return x and Vector3.new(tonumber(x), 0, tonumber(z)) end
task.spawn(function()
	local t0, last = os.clock(), ""
	while _G.following == mine do
		local me, best, near, act, own, note, list = nil, nil, math.huge, "", "", {}, {}
		for line in p:Invoke("cut"):gmatch("[^\n]+") do
			local alive, at, action = line:find("alive true") ~= nil, pos(line), line:match("action (.-),") or ""
			if line:find("Player") then me, own = at, if alive then action else "DEAD" else table.insert(list, { at = at, alive = alive, action = action }) end
			table.insert(note, `{line:match("^%d+ (%a+)")} {if alive then "" else "DEAD "}{if action == "nil nil" then "-" else action} {line:match("(%d+) voxels")}`)
		end
		if me then for _, o in list do local d = (o.at - me).Magnitude if o.alive and d < near then near, best, act = d, o.at, o.action end end end
		workspace:SetAttribute("Foe", best)
		workspace:SetAttribute("FoeAction", act)
		workspace:SetAttribute("OwnAction", own)
		local s = table.concat(note, " | ")
		if s ~= last then table.insert(_G.fight, string.format("%.2f [%.1f] %s", os.clock() - t0, near, s)) last = s end
		RunService.Heartbeat:Wait()
	end
end)
return "server follows"
