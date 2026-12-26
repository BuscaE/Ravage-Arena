-- Does a guard on the right line stop a player's blow? By gap, speed of approach, pitch, and when it was raised.
local SHARD, SHARDS = __K__, __N__
local Lab = game:GetService("ServerStorage").VoxelLab
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Arena = require(Lab.Arena)
local Legs = require(Lab.Legs)
local Weapons = require(Core.Weapons)
local function folder() local f = Instance.new("Folder"); f.Parent = workspace; return f end
local DT = 1 / 60
local i = 0
local kit, weapon = "__kind__", "__weapon__"
for _, speed in { 0, 1 } do for _, raised in { -0.5, 0.1, 0.18, 0.24 } do for _, move in { "Slash", "Backslash", "Chop" } do
	i += 1
	if i % SHARDS ~= SHARD - 1 then continue end
	local line = {}
	for _, gap in { 3, 4, 5, 6 } do
		local stop, cut, miss = 0, 0, 0
		for _, pitch in { -0.45, -0.3, -0.15, 0, 0.1 } do
			local arena = Arena.new(folder(), { hidden = folder() })
			local e = arena:spawn({ kitName = kit, frame = CFrame.identity, weapon = weapon })
			local start = gap + speed * 12 * 0.3
			local f = arena:spawn({ kitName = "Player", frame = CFrame.lookAt(Vector3.new(0, 0, -start), Vector3.zero), weapon = "Longsword" })
			local others = function() return { e.character, f.character } end
			local legs, theirs = Legs.new(f.character, { others = others }), Legs.new(e.character, { others = others })
			legs:steer(Vector3.new(0, 0, speed), math.pi); theirs:steer(Vector3.zero, 0)
			local before, clashed, clock = e.character.structure.grid.count, false, -0.6
			local guarded, struck = false, false
			arena.listener.clash = function(_, a, b) clashed = clashed or b == e end
			while clock < 0.6 do
				if not guarded and clock >= raised then
					guarded = true
					arena:request(e, { kind = "GuardUp", move = Weapons.guardAgainst(Weapons.get(weapon), move, 1, 1), pitch = pitch })
				end
				if clock < -0.3 then legs:steer(Vector3.zero, math.pi) else legs:steer(Vector3.new(0, 0, speed), math.pi) end
				if not struck and clock >= 0 then struck = true; arena:request(f, { kind = "Attack", move = move, pitch = pitch }) end
				arena:step(DT); clock += DT
			end
			local lost = before - e.character.structure.grid.count
			if lost > 0 then cut += 1 elseif clashed then stop += 1 else miss += 1 end
			arena:clear()
		end
		table.insert(line, string.format("gap %d: stop %d cut %d miss %d", gap, stop, cut, miss))
	end
	print(string.format("G speed %d raised %.2f %-9s | %s", speed * 12, raised, move, table.concat(line, " | ")))
end end end
