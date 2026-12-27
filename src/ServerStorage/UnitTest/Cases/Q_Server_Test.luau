-- Plays the game with the server script itself, outside Studio only (t.here.serve starts it): players join, their clients
-- show what arrives, opponents come, fall, and the next ones come. No physics and no connection but a few frames.
return function(t)
	local expect, here = t.expect, t.here
	if not here or not here.serve then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Core, VoxelNet = ReplicatedStorage.VoxelCore, ReplicatedStorage.VoxelNet
	local Protocol, HudModel, SessionModel = require(VoxelNet.Protocol), require(VoxelNet.HudModel), require(VoxelNet.SessionModel)
	local Kit, Pose, Weapons, Config = require(Core.Kit), require(Core.Pose), require(Core.Weapons), require(Core.Config)
	local FLOOR = { CFrame = CFrame.new(0, 19.5, 120), Size = Vector3.new(80, 1, 80) }
	local LATE = 3 -- frames everything takes

	-- auto: the match that begins by itself, see CombatServer; nil: an Endless run.
	local function play(auto)
		local ClientWorld = require(VoxelNet.ClientWorld)
		workspace:SetAttribute("Auto", auto or "Endless")
		workspace:SetAttribute("PlainFloor", true)
		table.insert(here.walls, FLOOR)
		local P = { clients = {} }
		local G = here.serve(function(remote, player, payload)
			local c = P.clients[player]
			if c then table.insert(c.queue, { frame = P.frame + LATE, remote = remote, payload = payload }) end
		end)
		P.game, P.frame = G, 0
		function P.join(name)
			P.ids = (P.ids or 0) + 1
			local player = { Name = name, DisplayName = name, UserId = P.ids, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
			local view = Instance.new("Folder")
			local c = { player = player, queue = {}, view = view, seq = 0, seen = nil, news = {} }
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
					elseif m.remote == "Session" then
						if m.payload.fell then table.insert(c.news, m.payload.fell) else c.refused = m.payload end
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
		function P.course() return SessionModel.read(G.net:GetAttributes()).course end
		function P.state() return SessionModel.read(G.net:GetAttributes()) end
		function P.role(c) local p = SessionModel.person(P.state(), c.player.UserId); return p and p.role end
		function P.phase() return G.net:GetAttribute("Phase") end
		-- everybody on this screen who is no player
		function P.opponents(c)
			local list = {}
			for id, f in c.world.fighters do
				if f.alive and f.kit.name ~= "Player" then table.insert(list, id) end
			end
			return list
		end
		function P.stop() G.stop(); table.clear(here.walls); workspace:SetAttribute("Auto", nil) end
		return P
	end

	t.test("server: the client script itself plays against it: sees the words, walks, strikes, rolls, falls and watches", function()
		local P = play()
		local ok, why = pcall(function()
			workspace.Gravity = 196.2
			local G = P.game
			local queue, C = {}, nil
			local player = { Name = "me", DisplayName = "me", UserId = 1, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return 0.05 end }
			P.clients[player] = { queue = queue, player = player, script = true }
			G.join(player)
			C = G.client(player)
			C.camera.CFrame = CFrame.lookAt(Vector3.new(0, 26, 162), Vector3.new(0, 20, 120))
			local gui = C.gui:FindFirstChild("CombatHud")
			local wish = Vector3.zero
			local function run(seconds, until_)
				for _ = 1, math.round(seconds * 60) do
					P.frame += 1
					G.step(1 / 60)
					C.changed()
					while queue[1] and queue[1].frame <= P.frame do
						local m = table.remove(queue, 1)
						C.receive(m.remote, m.payload)
					end
					C.frame(1 / 60, wish)
					if until_ and until_() then return true end
				end
				return until_ == nil
			end
			local function text(name) return gui:FindFirstChild(name, true) end
			local function root() return player.Character:FindFirstChild("HumanoidRootPart") end
			local function bodies() return workspace:FindFirstChild("CombatView"):FindFirstChild("Bodies") end
			expect.truthy(run(8, function() return P.phase() == "Breath" and gui.Enabled end), "the server knows that this client shows its body, and the curtain rises")
			run(0.5); expect.equal(C.gui.CombatMenu.Enabled, false, "a match that begins by itself needs no menu")
			expect.equal(text("Word").Visible, true)
			local began = root().CFrame.Position
			wish = Vector3.new(0, 0, -1); run(1); wish = Vector3.zero
			local walked = (root().CFrame.Position - began).Magnitude
			expect.truthy(walked > 5 and walked < 16, `walked {walked}`)
			run(0.5); began = root().CFrame.Position
			C.press("Roll"); run(1.5)
			expect.near((root().CFrame.Position - began).Magnitude, 7, 0.5, "a roll")
			local function action() return string.match(G.probe("cut", 0), "action (%w+) ") end
			C.press("Attack1"); expect.truthy(run(0.5, function() return action() == "Attack" end), "the server lets it strike")
			run(1.5); C.press("Guard"); expect.truthy(run(0.5, function() return action() == "Guard" end), "and guard")
			C.release("Guard"); expect.truthy(run(0.5, function() return action() ~= "Guard" end), "and let go")
			C.press("Draw2"); run(0.5); expect.truthy(string.find(G.probe("cut", 0), "weapon Katana", 1, true), "and draw another weapon")
			G.probe("charge"); run(0.3); began = root().CFrame.Position
			C.press("Ultimate"); run(2)
			expect.near((root().CFrame.Position - began).Magnitude, 9, 0.6, "a dash")
			expect.truthy(run(12, function() return P.phase() == "Fight" end), "the fight"); run(0.6)
			expect.equal(#bodies():GetChildren() >= 2, true, "the opponent is on the screen")
			-- fallen: the camera leaves the own body for whoever is left
			G.probe("cut", tonumber(string.match(G.probe("cut", 0), "(%d+) Player")), "Neck")
			expect.truthy(run(8, function() return C.camera.CameraSubject ~= nil and C.camera.CameraSubject.Name == "Eye" end), "watches the others")
			expect.truthy(run(25, function() return C.camera.CameraSubject.Name ~= "Eye" and string.find(G.probe("cut", 0), "Player at .-alive true") ~= nil end), "and is back")
			return string.format("walked %.1f studs in a second", walked)
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	t.test("server: the script itself runs the waves for players who come, fall and go", function()
		local P = play()
		local ok, why = pcall(function()
			P.run(1); expect.equal(P.state().stage, "Hall", "nobody here"); expect.equal(P.phase(), "Empty")
			local reports = 0; P.game.host.options.report = function() reports += 1; if reports == 1 then error("broken on purpose", 0) end end -- whoever listens may fail
			local a = P.join("a")
			local function shown(c) local f = c.world.fighters[c.world.yourId]; return f ~= nil and f.view ~= nil and f.alive end
			expect.truthy(P.run(3, function() return P.phase() == "Breath" end), "the first breath")
			expect.truthy(P.run(1, function() return shown(a) end), "a body on the screen")
			local match = P.state().match
			expect.equal(match.mode, "Endless"); expect.equal(match.difficulty, "Normal"); expect.equal(match.host, a.player.UserId)
			local course = P.course()
			expect.equal(course.wave, 1); expect.truthy(#course.kinds >= 1)
			expect.equal(#P.opponents(a), 0)
			expect.truthy(P.run(15, function() return P.phase() == "Fight" end), "the first fight")
			expect.truthy(P.run(5, function() return #P.opponents(a) > 0 end), "somebody comes")
			local own = a.world.fighters[a.world.yourId]
			for _, id in P.opponents(a) do
				expect.truthy((a.world.fighters[id].state.frame.Position - own.state.frame.Position).Magnitude > 20, "far away")
			end
			-- a second player joins in the fight: watches it, and is in with the next wave
			local b = P.join("b")
			P.run(1); expect.equal(P.role(b), "Next"); expect.equal(shown(b), false); expect.truthy(#P.opponents(b) > 0, "sees the fight")
			local waves = {}
			local function fight() return `{P.course().title} {P.course().wave}` end
			for i = 1, 3 do
				local began = fight()
				expect.truthy(P.run(60, function()
					for _, id in P.opponents(a) do P.game.probe("fell", id) end
					return P.phase() == "Won"
				end), `wave {began} is won`)
				expect.truthy(P.run(3, function() return #P.opponents(a) == 0 end), "they lie on this screen too")
				expect.truthy(P.run(30, function() return P.phase() == "Fight" end), "and another begins")
				expect.truthy(fight() ~= began, `after {began} comes {fight()}`)
				expect.equal(P.course().wave, i + 1)
				expect.equal(P.role(b), "In"); expect.truthy(shown(a) and shown(b), "both have a body")
				table.insert(waves, fight())
			end
			-- one falls: watches, and is back, whole, with the next wave
			P.game.probe("calm"); P.game.probe("fell", b.world.yourId); P.run(8); P.game.probe("calm")
			expect.equal(P.phase(), "Fight"); expect.equal(shown(b), false, "not in the middle of it")
			P.run(60, function() for _, id in P.opponents(a) do P.game.probe("fell", id) end; return P.phase() == "Breath" end)
			expect.truthy(P.run(4, function() return shown(b) end), "back")
			-- one is ready for the next wave: that changes nothing; both are: it comes
			local ready = { kind = "ready", yes = true }
			local function left() return P.course().ends - workspace:GetServerTimeNow() end
			P.game.fire("Session", a.player, ready); P.run(0.3); expect.equal(P.phase(), "Breath"); expect.truthy(left() > SessionModel.HURRY + 2, `{left()} s left`)
			expect.equal(SessionModel.person(P.state(), a.player.UserId).ready, true); expect.equal(a.refused, nil)
			P.game.fire("Session", b.player, ready); P.run(0.2); expect.truthy(left() <= SessionModel.HURRY and left() > SessionModel.HURRY - 0.4, `{left()} s left`)
			expect.truthy(P.run(SessionModel.HURRY + 0.2, function() return P.phase() == "Fight" end), "sooner")
			-- both fall: the run is over, and there is a result
			local reached = P.course().wave
			P.game.probe("fell", a.world.yourId); P.game.probe("fell", b.world.yourId)
			expect.truthy(P.run(5, function() return P.phase() == "Lost" end), "lost")
			expect.truthy(P.run(10, function() return P.state().stage == "Results" end), "a result")
			expect.equal(reports, reached, "told of every wave, the lost one too")
			local r = P.state().results
			expect.equal(r.why, "Fallen"); expect.equal(r.wave, reached); expect.equal(#r.lines, 2); expect.truthy(r.seconds > 30)
			for _, line in r.lines do expect.equal(line.falls, if line.name == "b" then 2 else 1, line.name) end
			-- and the next one begins from the start, on a clean floor, with whole bodies
			expect.truthy(P.run(15, function() return P.phase() == "Breath" and P.state().stage == "Match" end), "another run")
			expect.truthy(P.run(2, function() return shown(a) and shown(b) end), "whole again")
			expect.equal(P.course().wave, 1); expect.equal(#P.opponents(a), 0)
			expect.equal(P.state().people[1].kills, 0)
			P.leave(b); P.run(1)
			local bodies = 0
			for _, f in a.world.fighters do bodies += if f.kit.name == "Player" then 1 else 0 end
			expect.equal(bodies, 1, "the one who left is gone")
			P.leave(a); expect.truthy(P.run(10, function() return P.state().stage == "Hall" and P.phase() == "Empty" end), "nobody here")
			return table.concat(waves, ", ")
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	-- Somebody's own id and body in this world, or nil.
	local function body(c) local f = c.world.fighters[c.world.yourId]; return if f and f.view and f.alive then f else nil end
	local function at(f) return f.state.frame.Position end

	t.test("server: a duel: whole bodies at both ends for every round, nobody can be hurt before it, and the best of three wins", function()
		local P = play("Duel")
		local ok, why = pcall(function()
			local a, b = P.join("a"), P.join("b")
			local c -- a third one, later
			local reports = {}; P.game.host.options.report = function(report) table.insert(reports, report) end
			expect.truthy(P.run(5, function() return P.phase() == "Ready" and body(a) ~= nil and body(b) ~= nil end), "both stand there")
			local state = P.state(); expect.equal(state.match.mode, "Duel"); expect.equal(state.match.hazards, false); expect.equal(state.course.goal, 2)
			expect.truthy((at(body(a)) - at(body(b))).Magnitude > 20, "far apart"); expect.equal(P.game.binding:fighterOf(a.player).safe, true)
			expect.truthy(P.run(6, function() return P.phase() == "Fight" end)); P.run(0.1); expect.equal(P.game.binding:fighterOf(a.player).safe, false)
			-- before the next one b runs, rolls and strikes, and gets nowhere; guard and weapon are free
			c = P.join("c"); P.run(1); expect.equal(P.role(c), "Queue"); expect.equal(body(c), nil)
			expect.equal(P.game.host:plays(a.player), "Duel"); expect.equal(P.game.host:plays(c.player), nil)
			P.game.probe("fell", b.world.yourId); expect.truthy(P.run(1, function() return P.phase() == "Round" end)); expect.equal(P.state().course.won, a.player.UserId)
			local first = a.world.yourId
			expect.truthy(P.run(6, function() return P.phase() == "Ready" end)); P.run(1); expect.truthy(body(a) and body(b) and a.world.yourId ~= first, "both anew")
			local own = P.game.binding:fighterOf(b.player); local root = b.player.Character.HumanoidRootPart; local from, way = own.character.now.frame.Position, root.CFrame.LookVector
			local function intend(kind, move, more)
				b.seq += 1
				local intent = { seq = b.seq, kind = kind, move = move, pitch = 0 }
				for k, v in more or {} do intent[k] = v end
				P.game.fire("Intent", b.player, Protocol.encodeIntent(intent)); P.run(0.1); return own.character.now.action
			end
			expect.equal(intend("Roll", 0, { yaw = 0, facing = 0 }), nil); expect.equal(intend("Attack", table.find(Protocol.MOVES, "Slash")), nil)
			local action = intend("GuardUp", 0); expect.equal(action and action.kind, "Guard"); intend("GuardDown", 0)
			for _ = 1, 60 do root.CFrame += way * 0.2; P.run(1 / 60) end
			expect.equal(P.phase(), "Ready"); expect.truthy(((own.character.now.frame.Position - from) * Vector3.new(1, 0, 1)).Magnitude <= 2.1, "nobody leaves their place")
			expect.truthy(P.run(6, function() return P.phase() == "Fight" end)); P.run(0.5)
			from = own.character.now.frame.Position; for _ = 1, 60 do root.CFrame += way * 0.2; P.run(1 / 60) end
			expect.truthy(((own.character.now.frame.Position - from) * Vector3.new(1, 0, 1)).Magnitude > 8, "now they do")
			action = intend("Attack", table.find(Protocol.MOVES, "Slash")); expect.equal(action and action.kind, "Attack", "now it does")
			P.game.probe("fell", b.world.yourId)
			expect.truthy(P.run(8, function() return P.state().stage == "Results" end), "it is over")
			local r = P.state().results; expect.equal(r.why, "Goal"); expect.equal(r.winner, a.player.UserId); expect.equal(r.lines[1].rounds, 2); expect.equal(#r.lines, 2)
			local told = reports[1]; expect.equal(#reports, 1); expect.equal(told.winner, a.player.UserId); expect.equal(told.won, true); expect.equal(#told.shares, 2)
			expect.equal(told.shares[1].blows, 0); expect.equal(told.shares[2].blows, 1, "what is refused before the fight is no blow"); expect.equal(told.shares[2].falls, 2); expect.equal(P.game.host:plays(a.player), nil)
			-- somebody has waited: the next one is theirs
			expect.truthy(P.run(20, function() return P.role(c) == "In" end), "the third one's turn")
			return `{#P.game.arena.fighters} bodies at the end`
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	t.test("server: what a player's own blows and guard do is counted: limbs once each, parries, and nothing for a limb lost otherwise", function()
		local P = play("Duel")
		local ok, why = pcall(function()
			local a, b = P.join("a"), P.join("b")
			expect.truthy(P.run(12, function() return P.phase() == "Fight" end)); P.run(0.2)
			local G, arena = P.game, P.game.arena
			local me, tally = G.binding:fighterOf(a.player), G.host.session.tally.entries
			local function before(weapon)
				return arena:spawn({ kit = me.character.kit, kitName = "Player", frame = me.character.now.frame * CFrame.new(0, 0, -3.5) * CFrame.Angles(0, math.pi, 0), weapon = weapon })
			end
			-- blows that take arms and legs
			local taken, dead = 0, 0
			for _, move in { "Backslash", "Slash", "Chop" } do
				local other = before("Longsword"); P.run(0.2)
				for _ = 1, 3 do
					if other.status.alive then arena:request(me, { kind = "Attack", move = move, pitch = 0.3 }, 0.001); P.run(1.6) end
				end
				for name in other.character.kit.limbs do taken += if other.status.limbs[name] then 0 else 1 end -- arms and legs
				dead += if other.status.alive then 0 else 1
				arena:remove(other); P.run(0.2)
			end
			expect.truthy(taken > 0, "a limb was taken"); expect.equal(tally[a.player.UserId].limbs, taken); expect.equal(tally[a.player.UserId].kills, dead)
			expect.truthy(tally[a.player.UserId].hits > 0); expect.equal(tally[b.player.UserId].hits, 0); expect.equal(next(tally[a.player.UserId].wounded), nil, "that was no player")
			-- a guard raised as the blow comes
			local met, impact = 0, arena.listener.impact
			arena.listener.impact = function(e) met += if e.kind == "Parried" and e.on == me.id then 1 else 0; impact(e) end
			for i = 1, 12 do
				local other = before("Longsword"); P.run(0.3)
				arena:request(other, { kind = "Attack", move = "Slash", pitch = 0 }); P.run(0.1 + i * 0.04)
				arena:request(me, { kind = "GuardUp", move = "Left", pitch = 0 }, 0.001); P.run(0.8)
				arena:request(me, { kind = "GuardDown" }, 0.001); arena:remove(other); P.run(0.6)
				if met > 1 then break end
			end
			expect.truthy(met > 0, "one was parried"); expect.equal(tally[a.player.UserId].parries, met); expect.equal(tally[b.player.UserId].parries, 0)
			G.probe("cut", G.binding:fighterOf(b.player).id, "LeftForearm"); P.run(0.2); expect.equal(tally[a.player.UserId].limbs, taken, "nobody's")
			return `{taken} limbs, {dead} felled, {met} parried`
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	t.test("server: free for all: far from the others, back after four seconds and safe then, and it goes on when somebody leaves", function()
		local P = play("FreeForAll")
		local ok, why = pcall(function()
			local all = { P.join("a"), P.join("b"), P.join("c") }
			expect.truthy(P.run(12, function() return P.phase() == "Fight" end)); P.run(2)
			local near = math.huge
			for i, x in all do for j = i + 1, #all do near = math.min(near, (at(body(x)) - at(body(all[j]))).Magnitude) end end
			expect.truthy(near > 25, `{near} studs apart`)
			local b = all[2]
			P.game.probe("fell", b.world.yourId); P.run(3.5); expect.equal(body(b), nil)
			expect.truthy(P.run(1.5, function() return body(b) ~= nil end), "back"); expect.equal(P.game.binding:fighterOf(b.player).safe, true)
			P.run(2); expect.equal(P.game.binding:fighterOf(b.player).safe, false)
			P.leave(all[1]); P.run(1); expect.equal(P.phase(), "Fight"); P.leave(all[3])
			expect.truthy(P.run(6, function() return P.state().stage == "Results" end)); expect.equal(P.state().results.winner, b.player.UserId); expect.equal(P.state().results.why, "Left")
			return string.format("%.0f studs apart", near)
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	t.test("server: with a menu nothing begins by itself; what clients ask over the remote is done or refused, and nonsense is neither", function()
		local P = play("Menu")
		local ok, why = pcall(function()
			local G, a, b = P.game, P.join("a"), P.join("b")
			local function ask(c, payload) c.refused = nil; G.fire("Session", c.player, payload); P.run(0.2) end
			P.run(5); expect.equal(P.state().stage, "Hall"); expect.truthy(body(a) and body(b), "they walk about in the hall"); expect.equal(G.binding:fighterOf(a.player).safe, true)
			for _, odd in { false, 5, "open", {}, { kind = 7 }, { kind = "open", mode = {} }, { kind = "stop" }, { kind = "open", mode = string.rep("x", 99) } } do ask(a, odd); expect.equal(a.refused, nil) end
			P.run(3); ask(a, { kind = "open", mode = "Nothing" }); expect.equal(a.refused.why, "unknown"); expect.equal(a.refused.refused, "open")
			ask(a, { kind = "open", mode = "Endless", difficulty = "Hard", open = true }); expect.equal(a.refused, nil); expect.equal(P.state().stage, "Gather"); expect.truthy(body(a), "still in the hall")
			ask(b, { kind = "open", mode = "Duel" }); expect.equal(b.refused.why, "running"); ask(b, { kind = "join" }); expect.equal(P.role(b), "In")
			ask(b, { kind = "start" }); expect.equal(b.refused.why, "host"); ask(b, { kind = "change", difficulty = "Easy" }); expect.equal(P.state().match.difficulty, "Hard")
			-- one who asks a thousand times is heard no more often than anybody, and harms nobody
			for _ = 1, 1000 do G.fire("Session", b.player, { kind = "ready", yes = true }) end
			b.refused = nil; G.fire("Session", b.player, { kind = "start" }); P.run(0.2); expect.equal(b.refused, nil, "not heard"); P.run(3)
			ask(a, { kind = "start" }); expect.equal(P.state().stage, "Loading"); P.run(0.3); expect.equal(body(a), nil)
			expect.truthy(P.run(5, function() return P.phase() == "Breath" and body(a) ~= nil and body(b) ~= nil end)); local fighter = G.binding:fighterOf(a.player)
			expect.equal(fighter.side, "Players"); expect.equal(fighter.safe, false)
			-- a client throws its capsule out of the world: the same body gets another one
			G.probe("cut", fighter.id, "LeftForearm"); P.run(0.5); local left = fighter.character.structure.grid.count
			a.player.Character:FindFirstChild("HumanoidRootPart"):Destroy(); P.run(6)
			expect.equal(G.binding:fighterOf(a.player), fighter); expect.equal(fighter.character.structure.grid.count, left); expect.truthy(a.player.Character:FindFirstChild("HumanoidRootPart"), "a new capsule")
			ask(a, { kind = "leave" }); expect.equal(P.role(a), "Hall"); expect.equal(body(a), nil, "watches"); expect.equal(P.state().stage, "Match")
			ask(b, { kind = "leave" }); expect.truthy(P.run(8, function() return P.state().stage == "Hall" and body(a) ~= nil and body(b) ~= nil end), "back in the hall")
			return nil
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)
end
