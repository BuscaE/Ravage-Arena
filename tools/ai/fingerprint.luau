-- hash of everything the opponents do in seeded bouts; SHARD is replaced by the shell
local SHARD, SHARDS = __K__, __N__
local Lab = game:GetService("ServerStorage").VoxelLab
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Arena = require(Lab.Arena)
local Director = require(Lab.AI.Director)
local Legs = require(Lab.Legs)
local function folder() local f = Instance.new("Folder"); f.Parent = workspace; return f end
local h = 0
local function mix(s: string) for i = 1, #s do h = bit32.bxor(bit32.lrotate(h, 5), string.byte(s, i) * 2654435 % 4294967296) end end
local function bout(kinds, bot, seed, seconds)
	h = 5381
	local arena = Arena.new(folder(), { hidden = folder() })
	local clock, n = 0, 0
	local director = Director.new(arena, { seed = seed, visible = function() return true end,
		onRequest = function(f, i, ok, why) n += 1; mix(string.format("%d %.4f %s %s %.4f %s %s", f.id, clock, i.kind, tostring(i.move), i.pitch or 0, tostring(ok), tostring(why))) end })
	local foes = {}
	for i, k in kinds do table.insert(foes, director:add({ kind = k, frame = CFrame.new((i - 1) * 6, 0, 0) })) end
	local p = arena:spawn({ kitName = "Player", frame = CFrame.lookAt(Vector3.new(0, 0, -14), Vector3.zero), weapon = "Longsword", loadout = { "Longsword", "Katana" } })
	local legs = Legs.new(p.character)
	local rng, next_ = Random.new(seed + 100), 0
	while clock < seconds and p.status.alive do
		local e = nil
		for _, f in foes do if f.fighter and f.fighter.status.alive then e = f.fighter; break end end
		if not e then break end
		local to = (e.character.now.frame.Position - p.character.now.frame.Position) * Vector3.new(1, 0, 1)
		local d = to.Magnitude
		local keep = if bot == "mash" then 3.8 elseif bot == "far" then 7 + 2 * math.sin(clock) else 5
		legs:steer(if d > keep then to.Unit else (if bot == "far" then -to.Unit * 0.8 else Vector3.zero), math.atan2(-to.X, -to.Z))
		if bot == "mash" and d < 5 and not p.machine.action and clock >= next_ then
			next_ = clock + 0.6 + rng:NextNumber(0, 0.4)
			arena:request(p, { kind = "Attack", move = ({ "Slash", "Backslash", "Chop" })[rng:NextInteger(1, 3)], pitch = rng:NextNumber(-0.5, 0.1) })
		elseif bot == "guard" then
			local a = e.character.now.action
			if a and a.kind == "Attack" and d < 7 then
				if not p.machine.action then arena:request(p, { kind = "GuardUp" }) end
			elseif p.machine.action and p.machine.action.kind == "Guard" and not p.machine.action.releasedAt then
				arena:request(p, { kind = "GuardDown" })
			end
		end
		director:step(1 / 60); arena:step(1 / 60); clock += 1 / 60
		for _, f in foes do
			if f.fighter then
				local at = f.fighter.character.now.frame.Position
				mix(string.format("%.3f %.3f %s %d", at.X, at.Z, f.brain.state, f.fighter.character.structure.grid.count))
			end
		end
	end
	local line = string.format("%s %s %d: %08x requests %d time %.2f", table.concat(kinds, "+"), bot, seed, h, n, clock)
	director:clear(); arena:clear()
	return line
end
local jobs = {}
for _, kinds in { { "Raider" }, { "Brute" } } do
	for _, bot in { "stand", "mash", "guard", "far" } do for seed = 1, 4 do table.insert(jobs, { kinds, bot, seed, 14 }) end end
end
for seed = 1, 3 do table.insert(jobs, { { "Raider", "Raider", "Brute" }, "guard", seed, 14 }) end
for i, j in jobs do if i % SHARDS == SHARD - 1 then print("FP " .. bout(j[1], j[2], j[3], j[4])) end end
