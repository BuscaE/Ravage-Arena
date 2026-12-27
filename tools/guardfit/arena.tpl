
-- The second pass: the middle knots of a line, tried in real duels instead of against the recorded paths. A guard on one key
-- takes the height of the blow it meets, so a blow below the level is met by a mix of knots 2 and 3, a level one by knot 3
-- alone and one above it by a mix of 3 and 4: every height in between has to be tried, or the search learns the ones it knows.
local WEAPON, LINE, SECONDS = "@W@", "@L@", @T@
local BLOWS = { { "Longsword", "Slash" }, { "Longsword", "Backslash" }, { "Longsword", "Chop" }, { "Katana", "Kesa" },
	{ "Katana", "Rise" }, { "Katana", "Crosscut" }, { "Hammer", "Swing" }, { "Hammer", "Smash" } }
local w = Weapons.get(WEAPON)
local lines = {}
for name, knots in w.guard.lines do lines[name] = knots end
lines[LINE] = { @S@ }
w.guard.lines = lines
local PLAYER = Kit.get("Player")
local allowed = clearance(WEAPON, LINE)
local cases = {}
for _, blow in BLOWS do
	if Weapons.guardAgainst(w, blow[2], 1, 1) ~= LINE then continue end
	for _, distance in { 2.5, 2.75, 3, 3.25, 3.5, 3.75, 4 } do
		for _, pitch in { -0.2, -0.15, -0.1, -0.05, 0, 0.05, 0.1 } do
			table.insert(cases, { blow = blow, distance = distance, pitch = pitch, bad = 0, hit = false })
		end
	end
end
assert(#cases > 0, "no blow is met by this line with both in the right hand")

local function arrives(case): boolean
	local folder = Instance.new("Folder"); folder.Parent = workspace
	local arena = Arena.new(folder, { looseCubes = false, resolution = 1 })
	local a = arena:spawn({ frame = CFrame.new(), weapon = case.blow[1], kit = PLAYER, kitName = "Player" })
	local v = arena:spawn({ frame = CFrame.new(0, 0, -case.distance) * CFrame.Angles(0, math.pi, 0), weapon = WEAPON, kit = PLAYER, kitName = "Player" })
	local lost = 0
	arena.listener = { damaged = function(f, list) if f == v then lost += #list end end }
	assert(arena:request(v, { kind = "GuardUp" }))
	for _ = 1, math.ceil(w.guard.raise * 60) + 4 do arena:step(1 / 60) end
	assert(arena:request(a, { kind = "Attack", move = case.blow[2], pitch = case.pitch }))
	local move = Weapons.get(case.blow[1]).moves[case.blow[2]]
	for _ = 1, math.ceil((move.startup + move.active) * 60) + 3 do
		arena:step(1 / 60)
		if lost > 0 then break end
	end
	arena:clear(); folder:Destroy()
	return lost > 0
end

local function touches(i, pitch) return i == nil or i == 3 or (i == 2 and pitch < 0) or (i == 4 and pitch > 0) end
local function count(i)
	local n = 0
	for _, case in cases do
		if case.hit and touches(i, case.pitch) then n += 1 end
	end
	return n
end
-- Tries the blows knot i has a part in, the ones that got through most often first, and gives up beyond `most`.
local function try(i, most): boolean
	table.sort(cases, function(p, q) return p.bad > q.bad end)
	local n, now = 0, {}
	for _, case in cases do
		if touches(i, case.pitch) then
			now[case] = arrives(case)
			if now[case] then
				case.bad += 1
				n += 1
				if n > most then return false end
			end
		end
	end
	for case, hit in now do case.hit = hit end
	return true
end
local function show(what)
	local list = {}
	for _, case in cases do
		if case.hit then table.insert(list, `{case.blow[2]} {case.distance}/{case.pitch}`) end
	end
	print(what, #list, "of", #cases, "get through:", table.concat(list, ", "))
end

for i = 2, 4 do print("knot", i, "too deep by", allowed(i, math.huge)) end
try(nil, math.huge)
show("before")
local best = count(nil)
local random = Random.new(17)
local function gauss() return math.sqrt(-2 * math.log(1 - random:NextNumber())) * math.cos(2 * math.pi * random:NextNumber()) end
local started, order = os.clock(), { 3, 3, 2, 4 }
while os.clock() - started < SECONDS and best > 0 do
	local i = order[random:NextInteger(1, #order)]
	local before = count(i)
	if before == 0 then continue end
	local old, size = lines[LINE][i], random:NextNumber(0.03, 0.4)
	local new = table.clone(old)
	for p = 1, 5 do
		if random:NextNumber() < 0.6 then new[p] = math.round(math.clamp(new[p] + gauss() * size, LOW[p], HIGH[p]) * 100) / 100 end
	end
	lines[LINE][i] = new
	-- one that is no worse is taken as well, so that the search does not stand still
	if allowed(i, 0) == 0 and try(i, before) then
		if count(nil) < best then
			best = count(nil)
			show(`after {math.floor(os.clock() - started)} s`)
		end
	else
		lines[LINE][i] = old
	end
end
show("after")
for i = 1, 5 do print(string.format("\t\t{ %.2f, %.2f, %.2f, %.2f, %.2f },", table.unpack(lines[LINE][i]))) end
