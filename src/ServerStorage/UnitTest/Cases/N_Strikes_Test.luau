--!native
-- The strikes of the real characters, in their animated poses, against a real character: they must land wherever an
-- opponent can stand, not only at the tip of the blade.
return function(t)
	local Core = game:GetService("ReplicatedStorage").VoxelCore
	local Lab = game:GetService("ServerStorage").VoxelLab
	local Kit = require(Core.Kit)
	local Weapons = require(Core.Weapons)
	local Arena = require(Lab.Arena)
	local Legs = require(Lab.Legs)
	local expect = t.expect

	local PITCH = -0.1 -- the camera looks slightly down
	local WANTED = { { 2.5, 40 }, { 3.3, 80 }, { 4.2, 80 } } -- studs between the bodies, voxels a blade must take out

	local function strike(attacker: string, weapon: string, move: string, distance: number)
		local folder = Instance.new("Folder")
		folder.Parent = workspace
		local arena = Arena.new(folder, { looseCubes = false })
		local a = arena:spawn({ kit = Kit.get(attacker), frame = CFrame.new(), weapon = weapon })
		local v = arena:spawn({ kit = Kit.get("Raider"), frame = CFrame.new(0, 0, -distance) * CFrame.Angles(0, math.pi, 0), weapon = "Longsword" })
		Legs.new(a.character, { others = function() return { v.character } end })
		for _ = 1, 10 do arena:step(1 / 60) end
		local cells = 0
		arena.listener = { damaged = function(f, list) if f == v then cells += #list end end }
		expect.truthy(arena:request(a, { kind = "Attack", move = move, pitch = PITCH }))
		for _ = 1, 55 do arena:step(1 / 60) end -- the slowest blow ends at 0.84 s
		local status = v.status
		arena:clear()
		folder:Destroy()
		return cells, status
	end

	for _, case in { { "Player", "Longsword" }, { "Player", "Katana" }, { "Player", "Hammer" }, { "Brute", "Hammer" } } do
		local attacker, id = case[1], case[2]
		t.test(`strikes: {attacker} with the {id} hits from close up to a long step away`, function()
			local w = Weapons.get(id)
			local rows, short = {}, {}
			for name, move in w.moves do
				if move.ultimate then continue end -- needs a full meter, see P_Ultimate_Test
				for i, want in WANTED do
					local cells, status = strike(attacker, id, name, want[1])
					local crippled = not status.alive or status.arms < 2 or status.legs < 2
					local ok = if move.profile.kind == "Cut" then cells >= want[2] and (i < 3 or crippled) else cells >= 5
					local row = `{name} at {want[1]}: {cells}{if crippled then "+" else ""}`
					table.insert(rows, row)
					if not ok then table.insert(short, row) end
				end
			end
			expect.truthy(#short == 0, `too weak: {table.concat(short, ", ")}`)
			return table.concat(rows, ", ")
		end)
	end
end
