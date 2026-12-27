-- What one blow does to a standing Player, by move, pitch, yaw off the middle and gap: the source of the strike tables in
-- Strikes. tools/ai/run.sh strikes out.txt 6 kit=Gladiator weapon=Gladius tempo=1.4 walk=0; python tools/ai/strikes.py out.txt
-- target=Brute: what a blow does to somebody else than the Player. walk: 0 = they stand; else the share of their speed at which they come, and the gap is the one when the blow is live.
-- only=Sweep+Strike: these moves. limit=0.9: with that much volume at most in one blow, to try it out.
-- yaws=-90,90: other angles than the usual ones. far=14: gaps up to there.
local SHARD, SHARDS = __K__, __N__
local Lab = game:GetService("ServerStorage").VoxelLab
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Arena = require(Lab.Arena)
local Legs = require(Lab.Legs)
local Weapons = require(Core.Weapons)
local function folder() local f = Instance.new("Folder"); f.Parent = workspace; return f end
local DT = 1 / 60
local kit, weapon, tempo, walk = "__kit__", "__weapon__", tonumber("__tempo__"), tonumber("__walk__") or 0
local moves = {}
for _, id in Weapons.get(weapon).openers do table.insert(moves, id) end
table.sort(moves)
if not ("__only__"):find("^__") then moves = ("__only__"):split("+") end
if tonumber("__limit__") then
	for _, id in moves do (Weapons.get(weapon).moves[id].profile.impact :: any).limit = tonumber("__limit__") end
end
local i = 0
for _, move in moves do for _, pitch in (if ("__pitch__"):find("^__") then { -0.6, -0.4, -0.2, 0 } else { tonumber("__pitch__") :: number }) do for _, yaw in (if ("__yaws__"):find("^__") then { -35, -20, 0, 20 } else (("__yaws__"):split(",") :: { any })) do
	yaw = tonumber(yaw) :: number for gap = tonumber("__near__") or 2.6, tonumber("__far__") or 8.6, tonumber("__step__") or 0.6 do
	i += 1
	if i % SHARDS ~= SHARD - 1 then continue end
	local arena = Arena.new(folder(), { hidden = folder() })
	local hand = if Weapons.get(weapon).hands == 0 then nil else weapon
	local e = arena:spawn({ kitName = kit, frame = CFrame.Angles(0, math.rad(yaw), 0), weapon = hand, tempo = tempo })
	local windup = Weapons.get(weapon).moves[move].startup * tempo
	local f = arena:spawn({ kitName = if ("__target__"):find("^__") then "Player" else "__target__", frame = CFrame.lookAt(Vector3.new(0, 0, -gap - walk * 12 * (windup + 0.55)), Vector3.zero), weapon = if ("__target__"):find("^__") then "Longsword" else nil })
	local legs = Legs.new(e.character, { others = function() return { e.character, f.character } end })
	legs:steer(Vector3.zero, math.rad(yaw))
	if walk > 0 then
		local theirs = Legs.new(f.character, { others = function() return { e.character, f.character } end })
		theirs:steer(Vector3.new(0, 0, walk), math.pi)
		for _ = 1, 30 do arena:step(DT) end -- they are in their stride
	end
	arena:step(DT)
	local before = f.character.structure.grid.count
	local ok, why = arena:request(e, { kind = "Attack", move = move, pitch = pitch })
	if not ok then print("refused " .. move .. " " .. tostring(why)) end
	for _ = 1, math.floor((Weapons.duration(Weapons.get(weapon).moves[move]) * tempo + 0.2) / DT) do arena:step(DT) end
	local s = f.status
	local lost = {}
	for name, works in s.limbs do if not works then table.insert(lost, (name:gsub("%l", ""))) end end
	table.sort(lost)
	print(string.format("S %s %.1f %d %.1f %s %d", move, pitch, yaw, gap, if not s.alive then "DEAD" elseif #lost > 0 then table.concat(lost, "+") else "-", before - f.character.structure.grid.count))
	arena:clear()
end end end end
