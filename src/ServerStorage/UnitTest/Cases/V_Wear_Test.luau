--!nocheck
-- A skin through the whole game: the real server script and the real client script, outside Studio only.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Kit = require(ReplicatedStorage.VoxelCore.Kit)
	local Game = require(game:GetService("ServerStorage").UnitTest.Game)

	t.test("wear: a player is put into a skin, keeps it in the next body, and an arm that comes off lies there with what was on it", function()
		local P = Game.new(here, {})
		local ok, why = pcall(function()
			P.run(2)
			local ornaments = #Kit.dress("Sample").ornaments
			local function hung() local f, n = P.own(), 0; for _ in if f and f.adorn then f.adorn.hung else {} do n += 1 end; return n end
			expect.equal(P.fighter().skin, nil); expect.equal(hung(), 0)
			local before = P.fighter().id
			expect.equal(P.game.probe("wear", "Sample", "SampleSword"), "me: Sample")
			P.run(0.5)
			expect.truthy(P.fighter().id ~= before, "a new body")
			expect.equal(P.own().kit.skin, "Sample"); expect.equal(hung(), ornaments)
			expect.equal(P.own().weapon:GetAttribute("Look"), "SampleSword")
			-- the next body wears it too
			P.game.probe("cut", P.fighter().id, "Neck")
			expect.truthy(P.run(12, function() return P.own() ~= nil and P.fighter().status.alive and hung() == ornaments end), "back in the same skin")
			-- somebody to look at, who loses an arm
			local id = tonumber(string.match(P.game.probe("model", 6, "Sample"), "^%d+"))
			P.run(0.3)
			expect.equal(P.client.world.fighters[id].kit.skin, "Sample")
			local structures = workspace.Combat.Structures
			local lying = #structures:GetChildren()
			P.game.probe("cut", id, "LeftUpperArm"); P.run(0.2)
			local arm
			for _, piece in structures:GetChildren() do if piece:GetAttribute("Of") == id then arm = piece end end
			expect.truthy(arm, `{#structures:GetChildren() - lying} more lie there`); expect.equal(arm:GetAttribute("Skin"), "Sample")
			-- the engine brings pieces by events that nobody fires here; what lies there already is dressed at the start
			local folder, dressed = Instance.new("Folder"), {}
			local Pieces = require(game:GetService("StarterPlayer").StarterPlayerScripts.Pieces)
			local Adorn = require(ReplicatedStorage.VoxelNet.Adorn)
			Pieces(structures, { wait = function() return 0 end, arrived = function() end, dress = function(piece)
				dressed[piece] = true
				local skin = piece:GetAttribute("Skin")
				if skin then Adorn.follow(piece, Kit.dress(skin), folder) end
			end })
			expect.equal(dressed[arm], true); expect.truthy(folder:FindFirstChild("Ornament"), "the arm wears its bracer")
			-- and out of it again
			expect.equal(P.game.probe("wear"), "me: plain"); P.run(0.5); expect.equal(hung(), 0)
			return `{ornaments} ornaments, {#folder:GetChildren()} on what lies about`
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)
end
