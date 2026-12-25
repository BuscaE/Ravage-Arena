local Core = game:GetService("ReplicatedStorage").VoxelCore
local ClashSweep = require(Core.ClashSweep)
local WEAPON, LINE = "@W@", "@L@"
local BY_LINE = {
	Left = { { "Longsword", "Slash" }, { "Katana", "Crosscut" }, { "Hammer", "Swing" } },
	Diagonal = { { "Katana", "Kesa" } },
	Right = { { "Longsword", "Backslash" }, { "Katana", "Rise" } },
	High = { { "Longsword", "Chop" }, { "Hammer", "Smash" } },
}
local KNOTS = { -0.6, -0.3, 0, 0.25, 0.5 }
local PITCHES = { -0.5, -0.35, -0.22, -0.08, 0.04, 0.18, 0.3 }
local started = os.clock()
local w = Weapons.get(WEAPON)
local guard = w.guard
local lines = {}
for name, knots in guard.lines do
	lines[name] = {}
	for i, k in knots do lines[name][i] = table.clone(k) end
end
guard.lines = lines
local knots = lines[LINE]

local real = ClashSweep.resolve
local defenders = {}
local function record(kitName, attack, distance, pitch)
	ClashSweep.resolve = function() return {}, {} end
	local arena, a, v = scene(kitName, if kitName == "Brute" then "Raider" else kitName, WEAPON, attack[1], distance)
	local segments, body = {}, math.huge
	local original = arena.world.sweep
	arena.world.sweep = function(self, swing, segs)
		original(self, swing, segs)
		for _, s in segs do table.insert(segments, s) end
		local contacts = self.contacts[swing]
		local hits = contacts and contacts[v.character.structure]
		if hits then
			for _, t in hits.at do body = math.min(body, t) end
		end
	end
	assert(arena:request(v, { kind = "GuardUp" }))
	for _ = 1, 20 do arena:step(1 / 60) end
	local held = v.character.now
	assert(held.action and held.action.kind == "Guard")
	assert(arena:request(a, { kind = "Attack", move = attack[2], pitch = pitch }))
	for _ = 1, 75 do arena:step(1 / 60) end
	ClashSweep.resolve = real
	local c = v.character
	if not defenders[kitName] then
		defenders[kitName] = { c = c, state = held, distance = distance }
	else
		arena:clear()
	end
	return { attack = attack[1] .. "." .. attack[2], kit = kitName, pitch = pitch, distance = distance, body = body, segments = segments, boxes = a.character.attack and a.character.attack.boxes or Weapons.get(attack[1]).boxes }
end
local scenes = {}
for _, kitName in { "Player", "Raider" } do
	for _, attack in BY_LINE[LINE] do
		for _, distance in { 2.5, 3.5, 4.5 } do
			for _, pitch in PITCHES do
				local s = record(kitName, attack, distance, pitch)
				if s.body < math.huge then table.insert(scenes, s) end
			end
		end
	end
end
print("recorded", #scenes, os.clock() - started)

local function gripFor(kitName, pitch)
	local d = defenders[kitName]
	local state = table.clone(d.state)
	local action = table.clone(state.action)
	action.pitch, action.move = pitch, LINE
	state.action = action
	d.c.prev, d.c.now, d.c.solvedNow = state, state, false
	return d.c:gripAt(1, action.limb)
end
local function score(list)
	local grips, n = {}, 0
	for _, s in list do
		local key = s.kit .. s.pitch
		grips[key] = grips[key] or gripFor(s.kit, s.pitch)
		-- the recorded grip belongs to a defender standing at another distance
		local o = s.offset
		if not o then o = Vector3.new(0, 0, defenders[s.kit].distance - s.distance); s.offset = o end
		if stoppedBy(w.boxes, s, grips[key], o.X, o.Y, o.Z) then n += if s.kit == "Brute" then 0.5 else 1 end
	end
	return n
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
		local n = score(list) * (if kitName == "Brute" then 2 else 1)
		table.insert(parts, `{kitName} {n}/{#list}`)
	end
	return table.concat(parts, " ")
end
print("before", byKit())
local affected = {}
for i = 1, 5 do
	affected[i] = {}
	for _, s in scenes do
		if s.pitch > (KNOTS[i - 1] or -9) and s.pitch < (KNOTS[i + 1] or 9) then table.insert(affected[i], s) end
	end
end
optimize(knots, affected, score, rough, clearance(WEAPON, LINE), tonumber("@T@"))
local out = {}
for i = 1, 5 do
	table.insert(out, string.format("\t\t{ %.2f, %.2f, %.2f, %.2f, %.2f },", table.unpack(knots[i])))
end
print("after", byKit(), "rounds", round, os.clock() - started)
local by, order = {}, {}
for _, s in scenes do
	if not by[s.attack] then by[s.attack] = {}; table.insert(order, s.attack) end
	table.insert(by[s.attack], s)
end
for _, name in order do
	local n = 0
	for _, s in by[name] do n += score({ s }) * (if s.kit == "Brute" then 2 else 1) end
	print("ATTACK", name, n, #by[name])
end
print("KNOTS " .. WEAPON .. " " .. LINE)
print(table.concat(out, "\n"))
