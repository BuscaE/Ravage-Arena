local Core = game:GetService("ReplicatedStorage").VoxelCore
local ClashSweep = require(Core.ClashSweep)
local WEAPON, LINE = "@W@", "@L@"
local BY_LINE = {
	Left = { { "Longsword", "Slash" }, { "Katana", "Crosscut" }, { "Hammer", "Swing" } },
	Diagonal = { { "Katana", "Kesa" } },
	Right = { { "Longsword", "Backslash" }, { "Katana", "Rise" } },
	High = { { "Longsword", "Chop" }, { "Hammer", "Smash" } },
}
local BASE = string.gsub(LINE, "Off$", "")
local STRIKES = {
	LeftOff = { both = { { "Longsword", "Backslash" }, { "Katana", "Rise" } }, lefty = {} },
	RightOff = { both = { { "Longsword", "Slash" }, { "Katana", "Crosscut" } }, lefty = { { "Hammer", "Swing" } } },
	HighOff = { both = { { "Longsword", "Chop" } }, lefty = { { "Hammer", "Smash" } } },
}
-- what a left-handed guard is asked for so that guardPose reads lines[BASE], mirrored
local MIRRORED = { Left = "Right", Right = "Left", High = "High" }
local KNOTS = { -0.6, -0.3, 0, 0.25, 0.5 }
local PITCHES = { -0.5, -0.25, -0.03, 0.3 }
local started = os.clock()
local w = Weapons.get(WEAPON)
local guard = w.guard
local lines = {}
for name, knots in guard.lines do
	lines[name] = {}
	for i, k in knots do lines[name][i] = table.clone(k) end
end
guard.lines = lines
local knots = {}
for i, k in lines[LINE] or lines[(string.gsub(LINE, "Off$", ""))] do knots[i] = table.clone(k) end
lines[LINE] = knots

local real = ClashSweep.resolve
local defenders = {}
local VoxelGrid = require(Core.VoxelGrid)
local function loseRightArm(arena, f)
	local name = f.character.now.weapon
	local st = f.character.structure
	local cut = { map = {}, at = {}, order = {}, duplicates = 0 }
	for _, idx in st.grid:occupied() do
		if buffer.readu8(st.grid.region, idx) == VoxelGrid.Region.RightArm then cut.map[idx] = Vector3.zero; table.insert(cut.order, idx) end
	end
	arena.world:cut(st, cut, 255)
	for _ = 1, 150 do arena:step(1 / 60) end
	if not arena:request(f, { kind = "Pickup" }) then assert(f.character:equip(name)) end -- it may have flown too far
	for _ = 1, 60 do arena:step(1 / 60) end
end
-- leftSide "defender": the guard is in the left hand; "attacker": the blow is left-handed. Both use DiagonalOff.
local function record(kitName, leftSide, distance, pitch, strike)
	ClashSweep.resolve = function() return {}, {} end
	local arena, a, v = scene(kitName, if kitName == "Brute" then "Raider" else kitName, WEAPON, strike[1], distance)
	loseRightArm(arena, if leftSide == "attacker" then a else v)
	local segments, body = {}, math.huge
	local original = arena.world.sweep
	arena.world.sweep = function(self, swing, segs)
		original(self, swing, segs)
		for _, x in segs do table.insert(segments, x) end
		local contacts = self.contacts[swing]
		local hits = contacts and contacts[v.character.structure]
		if hits then
			for idx, t in hits.at do
				if not isArm(v.character.structure, idx) then body = math.min(body, t) end
			end
		end
	end
	assert(arena:request(v, { kind = "GuardUp" }))
	for _ = 1, 20 do arena:step(1 / 60) end
	local held = v.character.now
	assert(held.action and held.action.kind == "Guard")
	assert(arena:request(a, { kind = "Attack", move = strike[2], pitch = pitch }))
	for _ = 1, 75 do arena:step(1 / 60) end
	ClashSweep.resolve = real
	local key = kitName .. leftSide
	local at = held.frame.Position
	if not defenders[key] then
		defenders[key] = { c = v.character, state = held, at = at }
	end
	return { attack = leftSide, key = key, kit = kitName, pitch = pitch, distance = distance, at = at, body = body, segments = segments, boxes = Weapons.get(strike[1]).boxes }
end
local scenes = {}
for _, kitName in { "Player", "Raider", "Brute" } do
	for _, leftSide in { "defender", "attacker" } do
		local strikes = table.clone(STRIKES[LINE].both)
		if leftSide == "defender" then
			for _, x in STRIKES[LINE].lefty do table.insert(strikes, x) end
		end
		for _, strike in strikes do
			for _, distance in { 2.5, 3.5, 4.5 } do
				for _, pitch in PITCHES do
					local x = record(kitName, leftSide, distance, pitch, strike)
					if x.body < math.huge then table.insert(scenes, x) end
				end
			end
		end
	end
end
print("recorded", #scenes, os.clock() - started)

local function gripFor(key, pitch)
	local d = defenders[key]
	local state = table.clone(d.state)
	local action = table.clone(state.action)
	local lefty = string.find(key, "defender") ~= nil
	local kept = lines[BASE]
	lines[BASE] = knots
	action.pitch, action.move = pitch, if lefty then MIRRORED[BASE] else BASE
	state.action = action
	d.c.prev, d.c.now, d.c.solvedNow = state, state, false
	local at = d.c:gripAt(1, action.limb)
	flesh[at] = arms(d.c)
	lines[BASE] = kept
	return at
end
local function judge(list)
	local grips, worth, n, late, missed = {}, 0, 0, 0, 0
	for _, s in list do
		-- the recorded grip belongs to a defender standing at another distance
		local o = s.offset
		if not o then o = s.at - defenders[s.key].at; s.offset = o end
		-- nobody aims a guard exactly: from the usual distance it is also tried held too low and too high
		for _, aside in if s.distance == 3.5 then ASIDE else { 0 } do
			local pitch = math.clamp(s.pitch + aside, -0.6, 0.5)
			local key = s.key .. pitch
			grips[key] = grips[key] or gripFor(s.key, pitch)
			local good, lead = stoppedBy(guard.boxes or w.boxes, s, grips[key], o.X, o.Y, o.Z)
			if good and aside == 0 then
				worth += value(s, lead)
				n += 1
				late += lead
			elseif good then
				worth += 0.4 * value(s, lead)
			elseif aside ~= 0 then
				missed += 1
			end
		end
	end
	return worth, n, late, missed
end
local function score(list)
	return (judge(list))
end
local function rough(i)
	local sum = 0
	for _, j in { i - 1, i + 1 } do
		if knots[j] then
			for p = 1, 5 do sum += (knots[i][p] - knots[j][p]) ^ 2 end
		end
	end
	return sum
end
local function byKit()
	local parts = {}
	for _, kitName in { "Player", "Raider", "Brute" } do
		local list = {}
		for _, s in scenes do if s.kit == kitName then table.insert(list, s) end end
		local _, n, late = judge(list)
		table.insert(parts, string.format("%s %d/%d %.0fms", kitName, n, #list, 1000 * late / math.max(n, 1)))
	end
	return table.concat(parts, " ")
end
print("before", byKit())
local affected = {}
for i = 1, 5 do
	affected[i] = {}
	for _, s in scenes do
		if s.pitch > (KNOTS[i - 1] or -9) - (if s.distance == 3.5 then 0.2 else 0) and s.pitch < (KNOTS[i + 1] or 9) + (if s.distance == 3.5 then 0.2 else 0) then table.insert(affected[i], s) end
	end
end
optimize(knots, affected, score, rough, clearance(WEAPON, LINE), tonumber("@T@"), { @S@ })
local out = {}
for i = 1, 5 do
	table.insert(out, string.format("\t\t{ %.2f, %.2f, %.2f, %.2f, %.2f },", table.unpack(knots[i])))
end
print("after", byKit(), os.clock() - started)
local by, order = {}, {}
for _, s in scenes do
	if not by[s.attack] then by[s.attack] = {}; table.insert(order, s.attack) end
	table.insert(by[s.attack], s)
end
for _, name in order do
	local n = 0
	local late, usual, all = 0, 0, 0
	local wrong, tried = 0, 0
	for _, s in by[name] do
		local _, one, lead, missed = judge({ s })
		wrong += missed
		tried += if s.distance == 3.5 then 2 else 0
		n += one
		late += lead
		if s.distance == 3.5 and math.abs(s.pitch + 0.08) < 0.2 then
			usual += one
			all += 1
		end
	end
	print("ATTACK", name, n, #by[name], "ordinary", usual, all, string.format("aimed 0.2 off %d %d, %.0f ms before the body", tried - wrong, tried, 1000 * late / math.max(n, 1)))
end
print("KNOTS " .. WEAPON .. " " .. LINE)
print(table.concat(out, "\n"))
