-- Plays the game with the server script itself, outside Studio only (t.here.serve starts it): players join, their clients
-- show what arrives, opponents come, fall, and the next ones come. No physics and no connection but a few frames.
return function(t)
	local expect, here = t.expect, t.here
	if not here or not here.serve then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Core, VoxelNet = ReplicatedStorage.VoxelCore, ReplicatedStorage.VoxelNet
	local Protocol, HudModel = require(VoxelNet.Protocol), require(VoxelNet.HudModel)
	local Kit, Pose, Weapons, Config = require(Core.Kit), require(Core.Pose), require(Core.Weapons), require(Core.Config)
	local FLOOR = { CFrame = CFrame.new(0, 19.5, 120), Size = Vector3.new(80, 1, 80) }
	local LATE = 3 -- frames everything takes

	local function play()
		local ClientWorld = require(VoxelNet.ClientWorld)
		table.insert(here.walls, FLOOR)
		local P = { clients = {} }
		local G = here.serve(function(remote, player, payload)
			local c = P.clients[player]
			if c then table.insert(c.queue, { frame = P.frame + LATE, remote = remote, payload = payload }) end
		end)
		P.game, P.frame = G, 0
		function P.join(name)
			local player = { Name = name, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
			local view = Instance.new("Folder")
			local c = { player = player, queue = {}, view = view, seq = 0, seen = nil }
			c.world = ClientWorld.new({ parent = view, pose = Pose, weapons = Weapons, kit = Kit.get, baseVoxelSize = Config.BaseVoxelSize, durability = Config.VoxelDurability, impact = function() end })
			P.clients[player] = c
			G.join(player)
			G.fire("Hello", player, Protocol.encodeHello())
			return c
		end
		function P.leave(c) G.leave(c.player); P.clients[c.player] = nil end
		function P.step()
			P.frame += 1
			G.step(1 / 60)
			for _, c in P.clients do
				while c.queue[1] and c.queue[1].frame <= P.frame do
					local m = table.remove(c.queue, 1)
					if m.remote == "Motion" then
						c.world:motion(assert(Protocol.decodeMotion(m.payload), "motion decodes"), G.now())
					else
						local message = assert(Protocol.decode(m.payload), "message decodes")
						if message.type ~= "vitals" and message.type ~= "refused" and message.type ~= "shove" then c.world:receive(message) end
					end
				end
				c.world:render(G.now())
				local id = c.world.yourId
				if not c.blind and c.seen ~= id and c.world.fighters[id] and c.world.fighters[id].view then
					c.seen = id
					G.fire("Hello", c.player, Protocol.encodeSeen(id))
				end
			end
		end
		function P.run(seconds, until_)
			for _ = 1, math.round(seconds * 60) do
				P.step()
				if until_ and until_() then return true end
			end
			return until_ == nil
		end
		function P.course() return HudModel.course(G.net:GetAttributes()) end
		function P.phase() return G.net:GetAttribute("Phase") end
		-- everybody on this screen who is no player
		function P.opponents(c)
			local list = {}
			for id, f in c.world.fighters do
				if f.alive and f.kit.name ~= "Player" then table.insert(list, id) end
			end
			return list
		end
		function P.stop() G.stop(); table.clear(here.walls) end
		return P
	end

	t.test("server: the script itself runs the waves for players who come, fall and go", function()
		local P = play()
		local ok, why = pcall(function()
			expect.truthy(P.run(1)); expect.truthy(P.phase() == nil or P.phase() == "Empty", `nobody here: {P.phase()}`)
			local a = P.join("a")
			expect.truthy(P.run(3, function() return P.phase() == "Breath" end), "the first breath")
			expect.truthy(a.world.fighters[a.world.yourId].view, "a body on the screen")
			local course = P.course()
			expect.equal(course.wave, 1); expect.truthy(#course.kinds >= 1)
			expect.equal(#P.opponents(a), 0)
			expect.truthy(P.run(15, function() return P.phase() == "Fight" end), "the first fight")
			expect.truthy(P.run(5, function() return #P.opponents(a) > 0 end), "somebody comes")
			local own = a.world.fighters[a.world.yourId]
			for _, id in P.opponents(a) do
				expect.truthy((a.world.fighters[id].state.frame.Position - own.state.frame.Position).Magnitude > 20, "far away")
			end
			-- a second player joins in the fight; the opponents fall, and the next wave comes
			local b = P.join("b")
			P.run(1); expect.truthy(b.world.fighters[b.world.yourId], "a body for the second")
			local waves = {}
			local function fight() return `{P.course().title} {P.course().wave}` end
			for _ = 1, 3 do
				local began = fight()
				expect.truthy(P.run(60, function()
					for _, id in P.opponents(a) do P.game.probe("cut", id, "Neck") end
					return P.phase() == "Won"
				end), `wave {began} is won`)
				expect.truthy(P.run(3, function() return #P.opponents(a) == 0 end), "they lie on this screen too")
				expect.truthy(P.run(30, function() return P.phase() == "Fight" end), "and another begins")
				expect.truthy(fight() ~= began, `after {began} comes {fight()}`)
				table.insert(waves, fight())
			end
			-- both fall: lost, and the act begins again with whole bodies
			P.game.probe("cut", a.world.yourId, "Neck"); P.game.probe("cut", b.world.yourId, "Neck")
			local fallen = a.world.yourId
			expect.truthy(P.run(5, function() return P.phase() == "Lost" end), "lost")
			expect.truthy(P.run(15, function() return P.phase() == "Breath" end), "another try")
			expect.truthy(P.run(10, function() return a.world.yourId ~= fallen and a.world.fighters[a.world.yourId] ~= nil and a.world.fighters[a.world.yourId].alive end), "whole again")
			expect.equal(P.course().wave, 1, "the act from its beginning")
			P.leave(b); P.run(1)
			local bodies = 0
			for _, f in a.world.fighters do bodies += if f.kit.name == "Player" then 1 else 0 end
			expect.equal(bodies, 1, "the one who left is gone")
			P.leave(a); expect.truthy(P.run(3, function() return P.phase() == "Empty" end), "nobody here")
			return table.concat(waves, ", ")
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)
end
