--!nocheck
-- The session that real clients play in Studio (UnitTest/MatchSession), tried out here with the real server script and two
-- clients of straw: they answer as ProbeClient does, but their blows are only told to the server. So this says that the
-- session itself works and what it finds out about coins, not how anything looks.
return function(t)
	local expect, here = t.expect, t.here
	if not here or not here.serve then
		return
	end
	local ReplicatedStorage, ServerStorage = game:GetService("ReplicatedStorage"), game:GetService("ServerStorage")
	local Protocol, CounterModel, SessionModel = require(ReplicatedStorage.VoxelNet.Protocol), require(ReplicatedStorage.VoxelNet.CounterModel), require(ReplicatedStorage.VoxelNet.SessionModel)
	local Kit, Rewards = require(ReplicatedStorage.VoxelCore.Kit), require(ServerStorage.VoxelLab.Shop.Rewards)
	local Studio = game:GetService("StudioTestService")
	local DT = 1 / 15

	-- lie: what becomes of what the shop tells a client; nil: nothing of it arrives. poor: they fell only whom the test has weakened.
	local function play(parts, seconds, lie, poor)
		local G, report, mail, clients, now = nil, nil, {}, {}, 0
		local args = Studio.GetTestArgs
		Studio.GetTestArgs = function() return { combat = true, match = true, clients = 2, parts = parts, layout = "OldRing" } end
		Studio.EndTest = function(_, text) report = text end
		rawset(ReplicatedStorage, "WaitForChild", function() return Studio.net end)
		local function say(player, message) table.insert(mail, { player = player, remote = "Probe", message = message }) end
		local function snapshot()
			local fighters = {}
			for _, f in G.arena.fighters do
				if f.status.alive then
					local dress = if f.skin then Kit.get(f.kitName, f.skin).dress else nil
					fighters[tostring(f.id)] = { alive = true, occupancy = buffer.tostring(Protocol.packOccupancy(f.character.structure.grid)), hung = if dress then #dress.ornaments else 0, skin = f.skin or "" }
				end
			end
			return { kind = "snapshot", fighters = fighters, errors = {}, onPieces = 0 }
		end
		local function told(remote, player, m)
			local c = clients[player]
			if remote == "Probe" then
				if m.cmd == "ready" then if G.binding:fighterOf(player) then say(player, { kind = "ready" }) end
				elseif m.cmd == "ask" then table.insert(mail, { player = player, remote = SessionModel.REMOTE, message = m.ask })
				elseif m.cmd == "shop" then c.listens = true; table.insert(mail, { player = player, remote = CounterModel.REMOTE, message = m.ask })
				elseif m.cmd == "fight" then c.fights, c.friends = true, m.friends == true elseif m.cmd == "stop" then c.fights = false
				elseif m.cmd == "snapshot" then say(player, "snapshot") end
			elseif remote == SessionModel.REMOTE then
				if type(m) == "table" and m.refused then say(player, { kind = "refused", what = m.refused, why = m.why }) end
			elseif remote == CounterModel.REMOTE and c.listens then
				for _, message in if lie then lie(m) else { m } do say(player, { kind = "shop", told = message }) end
			end
		end
		local ok, why = pcall(function()
			G = here.serve(told)
			for id = 1, 2 do
				local player = { Name = `Player{id}`, DisplayName = `Player{id}`, UserId = -id, Parent = true, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
				clients[player] = { fights = false, friends = false, listens = false, seen = nil }
				G.join(player); G.fire("Hello", player, Protocol.encodeHello())
			end
			local struck, hurried = 0, ""
			local function strike(by, f) -- a blow that only the count knows of, and then they fall
				local sound = f.character.structure.status.integrity.Torso > 0.7
				G.host:damaged(f, G.binding:fighterOf(by).id); if math.random() < 0.5 and not (poor and sound) then G.probe("fell", f.id) end
			end
			while not report and now < seconds do
				for player in clients do -- in the engine these two are one
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if root then root.Position = root.CFrame.Position end
				end
				G.step(DT); now += DT
				local letters = mail; mail = {}
				for _, letter in letters do G.fire(letter.remote, letter.player, if letter.message == "snapshot" then snapshot() else letter.message) end
				for player, c in clients do
					local f = G.binding:fighterOf(player)
					if f and f ~= c.seen then c.seen = f; G.fire("Hello", player, Protocol.encodeSeen(f.id)) end
				end
				local phase = `{G.net:GetAttribute("Phase")} {G.net:GetAttribute("Wave")}`
				if phase ~= hurried then -- they need no rest
					hurried = phase
					struck = now + (if G.net:GetAttribute("Mode") == "Endless" then 0 else 5) -- a match pays by the minute
					if string.find(phase, "Breath") then for player in clients do G.fire(SessionModel.REMOTE, player, { kind = "ready", yes = true }) end end
				end
				if now - struck > 0.5 and G.net:GetAttribute("Phase") == "Fight" then
					struck = now
					for player, c in clients do
						local own = G.binding:fighterOf(player)
						if not c.fights or not own or not own.status.alive then continue end
						if c.friends then -- as the bot does: for the other one, whom no blow of it harms, and for nobody else
							continue
						elseif G.net:GetAttribute("Mode") == "Endless" then
							for _, o in G.scene.director.opponents do if o.fighter and o.fighter.status.alive then strike(player, o.fighter); break end end
						else
							for other in clients do local f = G.binding:fighterOf(other); if other ~= player and f and f.status.alive then strike(player, f) end end
						end
					end
				end
			end
		end)
		if G then G.stop() end
		Studio.GetTestArgs, Studio.EndTest = args, nil; rawset(ReplicatedStorage, "WaitForChild", nil)
		if not ok then error(why, 0) end
		expect.truthy(report, `no report after {seconds} s`)
		return string.split(report, "\n")
	end
	local function find(lines, text) local out = {}; for _, line in lines do if string.find(line, text, 1, true) then table.insert(out, line) end end; return out end

	-- Everything went well but what clients of straw cannot do. more: other lines that may fail.
	local function clean(lines, more)
		for _, line in find(lines, "FAIL ") do
			expect.truthy(string.find(line, "do not harm each other", 1, true) or (more and string.find(line, more, 1, true)), line)
		end
	end

	t.test("match session: a wave that two win themselves pays both, and one buys a skin, wears it and takes it off", function()
		local lines = play({ "run", "shop" }, 200); clean(lines)
		expect.equal(#find(lines, "PASS a wave that was fought pays"), 1); expect.equal(#find(lines, "PASS Player1 buys IronVanguard: done"), 1); expect.equal(#find(lines, "PASS nobody pays twice"), 1)
		expect.equal(#find(lines, "PASS it is worn in the hall"), 1); expect.equal(#find(lines, "PASS worn in the hall: Player2 sees every ornament that still holds: 28"), 1); expect.equal(#find(lines, "PASS it is taken off again"), 1)
		expect.equal(#find(lines, "is paid what is due, once"), 8)
		return find(lines, "paid for waves")[1]
	end)

	t.test("match session: who fights poorly wins that wave as well, because the opponents are weakened, and is paid for whom they felled", function()
		local lines = play({ "run" }, 200, nil, true); clean(lines)
		local won = find(lines, "PASS they win a wave by themselves")[1]; expect.truthy(won and not string.find(won, " 0 opponents", 1, true), won); expect.equal(#find(lines, "PASS a wave that was fought pays"), 1)
		return won
	end)

	t.test("probe: whatever it has weakened lives, stands and keeps its limbs, and to a small one a blow or two are the end", function()
		local Arena, Probe = require(ServerStorage.VoxelLab.Arena), require(ServerStorage.VoxelLab.Net.Probe)
		local notes, SMALL = {}, { Gladiator = true, Raider = true, Assassin = true } -- these are what the first waves bring
		for _, kit in { "Gladiator", "Raider", "Assassin", "Champion", "Ravager" } do
			local folder = Instance.new("Folder"); folder.Parent = workspace
			local arena = Arena.new(folder, { looseCubes = false })
			local ok, why = pcall(function()
				local him = arena:spawn({ kitName = kit, frame = CFrame.identity, side = 2 }); local me = arena:spawn({ kitName = "Player", weapon = "Longsword", loadout = { "Longsword" }, side = 1, frame = CFrame.lookAt(Vector3.new(0, 0, -4), Vector3.zero) })
				him.character.drive = function() return CFrame.identity, 0 end; me.character.drive = function() return CFrame.lookAt(Vector3.new(0, 0, -4), Vector3.zero), 0 end
				local function run(seconds) for _ = 1, math.round(seconds * 60) do arena:step(1 / 60) end end
				run(0.2); local arms, legs = him.status.arms, him.status.legs; Probe.weaken(arena, him.id); run(0.2)
				expect.truthy(him.status.alive, `{kit}: {him.status.cause}`); expect.equal(him.status.arms, arms, kit); expect.equal(him.status.legs, legs, kit)
				if not SMALL[kit] then return end
				local blows = 0; while him.status.alive and blows < 4 do local begun = arena:request(me, { kind = "Attack", move = if blows % 2 == 0 then "Slash" else "Backslash", pitch = 0 }); blows += if begun then 1 else 0; run(1.2) end
				expect.truthy(not him.status.alive and blows <= 2, `{kit}: {blows} blows`); table.insert(notes, `{kit} {blows}`)
			end)
			arena:clear(); folder:Destroy(); if not ok then error(`{kit}: {why}`, 0) end
		end
		return table.concat(notes, ", ")
	end)

	t.test("match session: a duel pays both what is due, and a payment that a client hears of twice is found out", function()
		local lines = play({ "duel" }, 200, function(m) return if m.reward and m.reward.kind == "Match" then { m, m } else { m } end); clean(lines, "duel: Player")
		expect.equal(#find(lines, "FAIL duel: Player"), 2, "twice"); expect.equal(#find(lines, "PASS the duel ends with a winner"), 1)
		return find(lines, "paid for waves")[1]
	end)
end
