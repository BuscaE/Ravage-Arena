--!nocheck
-- For the tests of Epic weapon looks: a client's fighters with everything that shows a blow, and the same client under
-- CombatProbe "still". here: t.here, so this is for the local runner only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalogue, Protocol = require(ReplicatedStorage.VoxelNet.Catalogue), require(ReplicatedStorage.VoxelNet.Protocol)
local Kit, Weapons = require(ReplicatedStorage.VoxelCore.Kit), require(ReplicatedStorage.VoxelCore.Weapons)

return function(expect, here)
	local Client = game:GetService("StarterPlayer").StarterPlayerScripts

	-- Fighter 1 has that look (Daybreak without one), 2 and 3 the same weapon as it always is; 1 is not the one who looks, or their
	-- blows would be guessed. skin: what all three wear.
	local function scene(you, look, skin)
		look = look or "Daybreak"
		local weapon = Catalogue.ITEMS[look].weapon
		local folder, feel, waves = Instance.new("Folder"), nil, nil
		local S = { folder = folder, now = 10 }
		local world = require(ReplicatedStorage.VoxelNet.ClientWorld).new({
			parent = folder, pose = require(ReplicatedStorage.VoxelCore.Pose), kit = Kit.get, weapons = Weapons, baseVoxelSize = 0.3, durability = 100,
			impact = function(e) feel:blow(e); waves:told(e, S.now) end,
		})
		world:receive({ type = "welcome", version = Protocol.VERSION, yourId = you or 3 })
		for id = 1, 3 do
			local grid = Kit.get("Player").build(1, 0.3, 100)
			world:receive({ type = "spawn", id = id, rev = 0, kit = "Player", skin = skin, look = if id == 1 then look else nil, resolution = 1, occupancy = Protocol.packOccupancy(grid), cracks = Protocol.packCracks(grid),
				supports = {}, missing = {}, alive = true, weapon = weapon, hand = "RightArm", time = 10, startTime = 10,
				motion = { id = id, pos = Vector3.new(6 * id, 0, 0), yaw = 0, phase = 0, walk = 0, time = 10, vel = Vector3.zero, turn = 0, air = 0 } })
		end
		S.world, S.effects = world, require(Client.CombatEffects).new(folder)
		feel = require(Client.CombatFeel).new(world, S.effects, require(Client.CombatSound).new(folder))
		waves = require(Client.CombatWaves).new(world, folder)
		S.feel, S.waves = feel, waves
		local swing = 0
		function S.blow(kind, by, on, more)
			swing += 1
			local e = { type = "impact", kind = kind, stamp = Protocol.stamp(S.now - 0.1), point = Vector3.new(6, 3, -2), direction = Vector3.new(1, 0, -1).Unit, power = 1, by = by, on = on, swing = swing, weapon = weapon }
			for k, v in more or {} do e[k] = v end
			world:receive(e)
		end
		function S.step(dt) S.now += dt or 1 / 60; world:render(S.now); feel:frame(dt or 1 / 60); waves:frame(S.now) end
		function S.all(class, name) local out = {}; for _, d in folder:GetDescendants() do if d.ClassName == class and (not name or d.Name == name or d.Parent.Name == name) then table.insert(out, d) end end; return out end
		S.step()
		return S
	end

	-- What was thrown since the last look, by name.
	local function thrown(S, dt) table.clear(here.emitted); S.step(dt); return table.clone(here.emitted) end

	-- For a photograph (CombatProbe "still"). frame: seconds that this computer takes for a picture; sleepy: how much of a frame
	-- passes for the engine's effects, which go by a clock of their own.
	local Probe = require(game:GetService("ServerStorage").VoxelLab.Net.Probe)
	local function studio(frame, act, look)
		local Players, Run = game:GetService("Players"), game:GetService("RunService"); local camera = workspace.CurrentCamera; local before, stood = camera.CFrame, table.clone(here.steps)
		local S = scene(1, look); local said, render, order, sent = {}, nil, nil, 0
		local signal = { Connect = function() return { Disconnect = function() end } end }
		Players.LocalPlayer = {}; Run.RenderStepped = { Connect = function(_, fn) render = fn; return { Disconnect = function() if render == fn then render = nil end end } end }
		local P = { S = S }
		local ok, why = pcall(function()
			camera.CFrame = CFrame.new(6, 6, 12)
			local silent = { OnClientEvent = signal, FireServer = function() sent += 1 end }
			require(ReplicatedStorage.VoxelNet.ProbeClient)({ Parent = Instance.new("Folder"), OnClientEvent = { Connect = function(_, fn) order = fn end }, FireServer = function(_, m) table.insert(said, m) end }, {
				world = S.world, worldRemote = silent, motionRemote = silent, intentRemote = silent, helloRemote = silent, sequence = function() return 1 end,
				actions = { attack = function(move) -- and the server agrees
					if S.world:predict(move, 0, S.now, 1) then local f = S.world.fighters[1]; S.world:receive({ type = "action", id = 1, time = f.startTime, startTime = f.startTime, action = table.clone(f.state.action) }) end
				end }, feel = S.feel, waves = S.waves, roots = { S.folder },
			})
			P.aged = {} -- by emitter: how old what it has thrown is by the engine's clock
			function P.play(seconds, till)
				for _ = 1, math.ceil(seconds / frame) do
					if till and till() then return end
					local paces = {}; for _, e in S.all("ParticleEmitter") do paces[e] = e.TimeScale end
					if render then render(frame) end
					S.step(frame)
					for e, pace in paces do P.aged[e] = (P.aged[e] or 0) + e.TimeScale * frame end
				end
			end
			function P.take(at_, what) table.clear(said); order(Probe.photograph(at_, what)); P.play(0.31); table.clear(P.aged); P.play(9, function() return #said > 0 end); expect.equal(said[1] and said[1].kind, "frozen", what); expect.truthy(said[1].at, said[1].why); return said[1].at end
			function P.said() return said end
			function P.go() order(Probe.photograph()) end
			function P.held() local out = {}; for _, d in S.folder:GetDescendants() do if d:IsA("Trail") and d.Name == "Held" then table.insert(out, d) end end; return out end
			P.play(0.2); act(P); expect.equal(sent, 0, "the server hears nothing of it")
		end)
		camera.CFrame = before; Players.LocalPlayer, Run.RenderStepped = nil, nil; for name in here.steps do if not stood[name] then here.steps[name] = nil end end
		if not ok then error(`{frame} s a frame: {why}`, 0) end
	end

	return { scene = scene, thrown = thrown, studio = studio }
end
