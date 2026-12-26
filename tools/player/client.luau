-- somebody who plays: walks up, guards what comes a quarter of a second after it begins, rolls aside from what no guard stops,
-- strikes when it is over. Waits in the arena for whoever still stands in a gate, and passes a pillar instead of walking against it
local RunService, Players = game:GetService("RunService"), game:GetService("Players")
local REACTION, REACH = 0.25, 5.2
local HEAVY = { "Slam", "Smash", "Execute", "Stomp", "Crush", "Pounce", "Charge" } -- to be avoided, not to be guarded
local MIDDLE, OUT = Vector3.new(0, 0, 120), 43 -- of the arena; nobody is followed farther out than that
local NEXT = Vector3.new(400, 0, 0) -- from there to the second site: the arena changes between the two
local player = Players.LocalPlayer
local actions = player:WaitForChild("Combat")
local log = {}
_G.botLog = log
for _, name in { "FollowFoe", "BotLook", "BotWalk", "BotThink" } do pcall(function() RunService:UnbindFromRenderStep(name) end) end
local function press(name: string, down: boolean) actions[name]:Fire(down) end
local function tap(name: string) press(name, true) task.delay(0.06, press, name, false) table.insert(log, string.format("%.2f %s", os.clock() - _G.botStart, name)) end
_G.botStart = os.clock()
local began, seen, guarding, nextBlow, blow = 0, "", false, 0, 0
local rolled, side, last, stuck = 0, 1, Vector3.zero, 0
local wish = Vector3.zero
local function here(): (Vector3?, Vector3?)
	local c, foe = player.Character, workspace:GetAttribute("Foe")
	local root = c and c.PrimaryPart
	if root then MIDDLE = Vector3.new(0, 0, 120) + (if root.Position.X > 200 then NEXT else Vector3.zero) end
	return root and root.Position, foe
end
RunService:BindToRenderStep("BotLook", Enum.RenderPriority.Camera.Value + 4, function()
	local at, foe = here()
	if not at or not foe then return end
	local focus = at + Vector3.new(0, 2, 0) + CFrame.lookAlong(Vector3.zero, ((foe - at) * Vector3.new(1, 0, 1)).Unit).RightVector * -1.75
	local flat = (foe - focus) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.5 then return end
	local look = (flat.Unit + Vector3.new(0, -math.tan(math.rad(20)), 0)).Unit
	workspace.CurrentCamera.CFrame = CFrame.lookAt(focus - look * 12.5, focus)
end)
RunService:BindToRenderStep("BotWalk", Enum.RenderPriority.Input.Value + 1, function() player:Move(wish, false) end)
RunService:BindToRenderStep("BotThink", Enum.RenderPriority.Input.Value, function()
	local now, at, foe = os.clock(), here()
	if not at or not foe then wish = Vector3.zero if guarding then guarding = false press("Guard", false) end return end
	local away = (foe - at) * Vector3.new(1, 0, 1)
	local action = workspace:GetAttribute("FoeAction") or ""
	if action ~= seen then seen, began = action, now end
	local struck = action:find("Attack") ~= nil and away.Magnitude < 12
	local heavy = false
	for _, name in HEAVY do heavy = heavy or action:find(name) ~= nil end
	local across = Vector3.new(-away.Z, 0, away.X).Unit
	if struck and heavy then
		if guarding then guarding = false press("Guard", false) end
		wish = across * side
		if now - began > REACTION and rolled < began then rolled = now tap("Roll") side = -side end
		return
	end
	if struck and now - began > REACTION and not guarding then guarding = true press("Guard", true) table.insert(log, string.format("%.2f guard against %s at %.1f", now - _G.botStart, action, away.Magnitude)) end
	if not struck and guarding then guarding = false press("Guard", false) nextBlow = now + 0.1 end
	wish = if guarding or away.Magnitude < REACH - 1 or ((at - MIDDLE) * Vector3.new(1, 0, 1)).Magnitude > OUT then Vector3.zero else away.Unit
	if wish.Magnitude > 0 and now - stuck > 0.5 then
		if stuck > 0 and (at - last).Magnitude < 1 then rolled = now + 0.8 end -- something stands in the way: past it for a moment
		stuck, last = now, at
	end
	if wish.Magnitude > 0 and rolled > now then wish = (wish + across * side * 2).Unit end
	if not guarding and not struck and away.Magnitude < REACH and now > nextBlow then
		blow += 1
		tap(({ "Attack2", "Attack1", "Attack3" })[blow % 3 + 1])
		nextBlow = now + 1.3
	end
end)
return "client plays"
