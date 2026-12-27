--!strict
-- Automated multiplayer session, run from the edit datamodel:
--     game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(n, { combat = true, clients = n, seconds = 15 })
-- args.phases = any of "rides", "fight", "join", "leave", "cheat", "traffic", "leaps" (nil = all); each brings the setup it needs.
-- "leaps" takes about a minute, and goes on without the dummies and in the Old Ring (Leaps).
-- args.crowd = n adds phase "crowd" (off otherwise): n server-driven fighters fight while the clients watch. It runs
-- last and removes the dummies.
-- Returns the report. Clients act through ProbeClient's bot, which uses the same input handlers, camera, capsule and
-- remotes as a player; this side only tells them when, and watches. The one thing it does to the game itself is
-- behead the cheating client's fighter (to test attacking while dead) and hold the dummies' attacks during the quiet
-- phases. args.opponents = true brings the game's own opponents instead of the dummies. args.sabotage = "desync" makes
-- one client misreport a voxel: the run must then FAIL.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local LogService = game:GetService("LogService")
local StudioTestService: any = game:GetService("StudioTestService")

local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Colosseum = require(ServerStorage.VoxelLab.Arenas.Colosseum)
local Configure = require(ServerStorage.VoxelLab.Arenas.Configure)
local RequestGuard = require(ServerStorage.VoxelLab.Net.RequestGuard)
local MovementGuard = require(ServerStorage.VoxelLab.Net.MovementGuard)
local PlayerBinding = require(ServerStorage.VoxelLab.Net.PlayerBinding)
local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
local Checks = require(script.Parent.MultiplayerChecks)
local Leaps = require(script.Parent.Leaps)
local StepClock = require(script.Parent.StepClock)
local Support: any = require(script.Parent.Support)

local JOIN_LIMIT = 240 -- seconds a joining Studio client is given to start: 55 to 86 were needed on a busy computer
local TIME_LIMIT = 480 -- seconds; the session is ended with whatever has been found
local POSE_LIMIT = 0.25 -- studs, a voxel is 0.3
local CLOCK_LIMIT = 0.35 -- seconds that a body's own time, by which it breathes, may be off on a screen: the line and ClientWorld.DELAY
local MEETS = 6 -- seconds after which the clocks have met again, however long the server hung
local FASTEST_ATTACK = 0.4 -- seconds; a chained sword swing is 0.41 from start to the next start

local function scenario(arena: any, binding: any, args: any, scene: any, run: { [string]: boolean }, lines: { string }, failed: { number })
	local seconds: number = args.seconds or 15
	local clients: number = args.clients or 2

	local function note(text: string)
		table.insert(lines, text)
		print(`[multiplayer] {text}`)
	end
	local function check(name: string, ok: boolean, detail: string?)
		if not ok then
			failed[1] += 1
		end
		note(`{if ok then "PASS" else "FAIL"} {name}{if detail then ": " .. detail else ""}`)
	end

	local function untested(name: string, why: string)
		failed[2] += 1
		note(`NOT TESTED {name}: {why}`)
	end

	-- Observation --------------------------------------------------------------------------------------------------
	local errors: { string }, stored = {}, 0
	LogService.MessageOut:Connect(function(message, kind)
		if Checks.storeless(message) then
			stored += 1
		elseif kind == Enum.MessageType.MessageError then
			table.insert(errors, message)
		end
	end)

	local net = ReplicatedStorage:WaitForChild(Protocol.FOLDER)
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Probe"
	remote.Parent = net

	local received: { [Player]: number } = {} -- payloads on the intent remote
	local attackIntents = 0
	(net:WaitForChild("Intent") :: RemoteEvent).OnServerEvent:Connect(function(player: Player, payload: unknown)
		received[player] = (received[player] or 0) + 1
		local intent = Protocol.decodeIntent(payload)
		if intent and intent.kind == "Attack" then
			attackIntents += 1
		end
	end)

	local function playerOf(f: any): Player?
		for _, player in Players:GetPlayers() do
			if binding:fighterOf(player) == f then
				return player
			end
		end
		return nil
	end

	local quiet = false
	local requests: { [Player]: { at: number, ok: boolean, dead: boolean } } & any = {}
	local request = arena.request
	arena.request = function(self: any, f: any, intent: any, rtt: number?)
		local player = playerOf(f)
		if not player then
			if quiet then
				return false, "held by the test"
			end
			return request(self, f, intent, rtt)
		end
		local dead = not f.status.alive
		local ok, why = request(self, f, intent, rtt)
		requests[player] = requests[player] or {}
		table.insert(requests[player], { at = os.clock(), ok = ok, why = why, dead = dead, kind = intent.kind })
		return ok, why
	end

	local hits: { [number]: boolean } = {} -- attack ids of players' fighters that destroyed voxels
	local players: { [number]: boolean } = {} -- fighter ids that belonged to players
	local hitCount, destroyed = 0, 0
	local step = arena.step
	local stepTimes: { number }? = nil -- seconds per arena.step, while collecting
	arena.step = function(self: any, dt: number)
		local began = os.clock()
		local reports = step(self, dt)
		if stepTimes then
			table.insert(stepTimes, os.clock() - began)
		end
		for _, r in reports do
			destroyed += r.destroyed
			for _, id in r.attacks do
				if r.destroyed > 0 and not hits[id] and players[id // 1048576] then
					hits[id] = true
					hitCount += 1
				end
			end
		end
		return reports
	end

	local started: { [number]: { number } } = {} -- fighter id -> times its attacks started
	local lastAction: { [number]: any } = {}
	local track: { [number]: { Checks.Sample } } = {}
	local ages: { [number]: { Checks.Frame } } = {} -- the same by the body's own time
	local travelled: { [Player]: number } = {}
	-- Movement rejections, per player and per phase of the run. A respawn brings a new guard.
	local phase = "start"
	type Moves = { rejected: number, corrected: number, why: string? }
	local moves: { [string]: { [string]: Moves } } = {}
	local guards: { [any]: { rejected: number, corrected: number } } = setmetatable({}, { __mode = "k" }) :: any
	RunService.Heartbeat:Connect(function()
		for player, b in binding.bound do
			local guard = b.guard
			if not guard then
				continue
			end
			local seen = guards[guard] or { rejected = 0, corrected = 0 }
			guards[guard] = seen
			if guard.rejected > seen.rejected then
				moves[player.Name] = moves[player.Name] or {}
				local m: Moves = moves[player.Name][phase] or ({ rejected = 0, corrected = 0 } :: Moves)
				moves[player.Name][phase] = m
				m.rejected += guard.rejected - seen.rejected
				m.corrected += guard.corrected - seen.corrected
				m.why = guard.why
				seen.rejected, seen.corrected = guard.rejected, guard.corrected
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for _, f in arena.fighters do
			local action = f.character.now.action
			if action and action.kind == "Attack" and lastAction[f.id] ~= action.id then
				lastAction[f.id] = action.id
				started[f.id] = started[f.id] or {}
				table.insert(started[f.id], now)
			end
			local t = track[f.id] or {}
			track[f.id] = t
			table.insert(t, { t = now, p = f.character.now.frame.Position, clock = workspace:GetServerTimeNow() })
			local own = ages[f.id] or {}
			ages[f.id] = own
			table.insert(own, { t = f.character.now.time, p = t[#t].p, clock = t[#t].clock })
			if #t > 1200 then
				table.remove(t, 1)
				table.remove(own, 1)
			end
		end
		for _, player in Players:GetPlayers() do
			local f = binding:fighterOf(player)
			if f then
				players[f.id] = true
				local t = track[f.id]
				if t and #t > 1 then
					travelled[player] = (travelled[player] or 0) + (t[#t].p - t[#t - 1].p).Magnitude
				end
			end
		end
	end)

	-- Talking to the bots ------------------------------------------------------------------------------------------
	local inbox: { [Player]: { [string]: any } } = {}
	remote.OnServerEvent:Connect(function(player: Player, message: unknown)
		if type(message) == "table" and type((message :: any).kind) == "string" then
			inbox[player] = inbox[player] or {}
			inbox[player][(message :: any).kind] = message
		end
	end)
	local function tell(player: Player, command: any)
		if player.Parent then
			remote:FireClient(player, command)
		end
	end
	local function await(player: Player, kind: string, timeout: number): any
		local till = os.clock() + timeout
		repeat
			local message = inbox[player] and inbox[player][kind]
			if message then
				inbox[player][kind] = nil
				return message
			end
			task.wait(0.05)
		until os.clock() > till or not player.Parent
		return nil
	end
	local function waitFor(timeout: number, condition: () -> boolean): boolean
		local till = os.clock() + timeout
		while not condition() do
			if os.clock() > till then
				return false
			end
			task.wait(0.1)
		end
		return true
	end
	local function join(player: Player): boolean
		local began = os.clock()
		if not waitFor(JOIN_LIMIT, function()
			return binding:fighterOf(player) ~= nil
		end) then
			return false
		end
		local till = began + JOIN_LIMIT
		repeat
			tell(player, { cmd = "ready" })
			if await(player, "ready", 0.5) then
				return true
			end
		until os.clock() > till
		return false
	end

	-- The server's side of the comparison.
	local function state(): { [string]: Checks.Body }
		local out: { [string]: Checks.Body } = {}
		for _, f in arena.fighters do
			local now = f.character.now
			local missing = {}
			for name, gone in now.missing or {} do
				if gone then
					table.insert(missing, name)
				end
			end
			table.sort(missing)
			out[tostring(f.id)] = {
				alive = f.status.alive and f.character.active, missing = table.concat(missing, ","),
				occupancy = buffer.tostring(Protocol.packOccupancy(f.character.structure.grid)),
				weapon = now.weapon, hand = now.hand,
			}
		end
		return out
	end
	local function unchanged(a: { [string]: Checks.Body }, b: { [string]: Checks.Body }): boolean
		return #Checks.compare(a, b) == 0
	end
	local function acting(): boolean
		for _, f in arena.fighters do
			if f.character.active and f.character.now.action then
				return true
			end
		end
		return false
	end

	-- Stops everyone, waits until nothing changes, and compares every client with the server.
	local sabotaged = false
	-- With args.opponents: they walk and look about even while their blows are held.
	local function toggleOpponents()
		if args.opponents then
			(ServerStorage:FindFirstChild("CombatProbe") :: BindableFunction):Invoke("calm")
		end
	end

	local function settle(label: string, present: { Player }): { [Player]: boolean }
		local checked: { [Player]: boolean } = {}
		quiet = true
		toggleOpponents()
		for _, player in present do
			tell(player, { cmd = "stop" })
		end
		-- The bots fight well: everybody may lie dead just now, and only a standing body has a pose to compare.
		waitFor(12, function()
			local standing = 0
			for _, f in arena.fighters do
				standing += if f.status.alive then 1 else 0
			end
			return standing >= 2
		end)
		local till = os.clock() + 25
		local replies: { [Player]: any } = {}
		local before: { [string]: Checks.Body }? = nil
		while os.clock() < till do
			local last, since = state(), os.clock()
			waitFor(math.max(0, till - os.clock()), function()
				local now = state()
				if acting() or not unchanged(last, now) then
					last, since = now, os.clock()
				end
				return os.clock() - since > 1.5
			end)
			local asked = state()
			table.clear(replies)
			for _, player in present do
				local sabotage = args.sabotage == "desync" and not sabotaged and player == present[1]
				sabotaged = sabotaged or sabotage
				if inbox[player] then
					inbox[player].snapshot = nil -- a late answer to an earlier question
				end
				tell(player, { cmd = "snapshot", sabotage = sabotage })
			end
			for _, player in present do
				replies[player] = await(player, "snapshot", 8)
			end
			if unchanged(asked, state()) then
				before = asked
				break
			end
		end
		if not before then
			check(`{label}: server came to rest`, false, "bodies still changing after 25 s; nothing compared")
			quiet = false
			toggleOpponents()
			return checked
		end
		local server = before :: { [string]: Checks.Body }
		local count = 0
		for _ in server do
			count += 1
		end
		for _, player in present do
			local reply = replies[player]
			if not reply then
				check(`{label}: {player.Name} matches the server exactly`, false, "no snapshot")
				continue
			end
			checked[player] = true
			local differences = Checks.compare(server, reply.fighters)
			local armed = 0
			for _, body in reply.fighters do
				armed += if body.alive and body.weapon then 1 else 0
			end
			-- Blades and poses exist only on a client that draws. One that does not is never a pass.
			local drawing = reply.renderStepped > 0 and reply.frameAge < 1
			local evidence = string.format("since the last snapshot RenderStepped %d, Heartbeat %d, ClientWorld.render %d, last frame %.1f s ago",
				reply.renderStepped, reply.heartbeats, reply.renders, reply.frameAge)
			if drawing and reply.renders == 0 then
				table.insert(differences, "frames are rendered but CombatClient's loop never ran")
			end
			if drawing and reply.blades ~= armed then
				table.insert(differences, `{reply.blades} blade parts for {armed} armed bodies`)
			end
			for _, id in reply.models do
				if not server[id] then
					table.insert(differences, `model left over for {id}`)
				end
			end
			check(`{label}: {player.Name} matches the server exactly ({count} fighters)`, #differences == 0,
				if #differences > 0 then table.concat(differences, ", ") .. "; " .. evidence else nil)
			if not drawing then
				untested(`{label}: {player.Name} blades and pose`, `client not rendering ({evidence})`)
				for _, message in reply.errors do
					check(`{label}: no error on {player.Name}`, false, message)
				end
				continue
			end

			local worst, compared, where = 0, 0, ""
			local late, clocks, dropped = 0, {}, 0
			for _, f in arena.fighters do
				local shown = reply.fighters[tostring(f.id)]
				local t = track[f.id]
				if not shown or not shown.corner or not f.character.active or not t then
					continue
				end
				local past = t[math.max(1, #t - 60)].p
				if (t[#t].p - past).Magnitude > 0.05 then
					continue -- walking: the client shows it in the past on purpose
				end
				-- Its own time runs on both sides and is judged by itself, at the moment of the screen's frame; the pose is compared at
				-- the same one, or whoever breathes would never stand alike.
				local age = Checks.timeAt(ages[f.id], reply.at or 0)
				local off = if age then age - (shown.clock or 0) else math.huge
				late, dropped = math.max(late, math.abs(off)), math.max(dropped, (Checks.lost(ages[f.id], (reply.at or 0) - MEETS)))
				table.insert(clocks, string.format("%s %.2f s", if shown.own then "own body" else "somebody else", off))
				local then_ = table.clone(f.character.now)
				then_.time = shown.clock or then_.time
				local corner, poses = f.character:solve(then_)
				local grid = f.character.structure.grid
				for _, idx in grid:occupied() do
					local bone, p = buffer.readu8(grid.bone, idx), grid:center(idx)
					local mine = corner * (poses[bone] or CFrame.identity) * p
					local theirs = shown.corner * (shown.poses[tostring(bone)] or CFrame.identity) * p
					local apart = (mine - theirs).Magnitude
					if apart > worst then
						worst = apart
						where = `{f.character.rig.bones[bone].name} of {if shown.own then "the own body" else "somebody else"}, {f.character.now.weapon or "unarmed"}`
					end
				end
				compared += 1
			end
			check(`{label}: {player.Name} pose of standing fighters`, compared > 0 and worst <= POSE_LIMIT,
				string.format("max %.3f studs over %d fighters (limit %.2f): %s", worst, compared, POSE_LIMIT, where))
			local told = string.format("behind the server's: %s (limit %.2f); the server dropped %.2f s in the last %d s", table.concat(clocks, ", "), CLOCK_LIMIT, dropped, MEETS)
			if late > CLOCK_LIMIT and dropped > CLOCK_LIMIT / 2 then
				untested(`{label}: {player.Name} clocks of standing fighters`, `{told}, and they are still on their way together`)
			else
				check(`{label}: {player.Name} clocks of standing fighters`, compared > 0 and late <= CLOCK_LIMIT, told)
			end
			for _, message in reply.errors do
				check(`{label}: no error on {player.Name}`, false, message)
			end
		end
		quiet = false
		toggleOpponents()
		return checked
	end

	-- What the engine sends when nothing happens: no swings, nobody walking.
	local function measureQuiet(label: string, present: { Player })
		local before = phase
		phase, quiet = "quiet", true
		for _, player in present do
			tell(player, { cmd = "stop" })
		end
		local drives: { [any]: any } = {}
		for _, f in arena.fighters do
			if not playerOf(f) and f.character.drive then
				drives[f] = f.character.drive
				local frame = f.character.now.frame
				f.character.drive = function()
					return frame
				end
			end
		end
		task.wait(2)
		local measured: string = (require :: any)(ServerStorage.VoxelLab.Net.Probe).run(arena, 5)
		note(`quiet, {label}: {measured}`)
		if string.find(measured, "NOT CAUGHT UP", 1, true) then
			check(`quiet, {label}: every client caught up before the probe`, false)
		end
		for f, drive in drives do
			f.character.drive = drive
		end
		phase, quiet = before, false
	end

	-- 1. Everyone in --------------------------------------------------------------------------------------------
	local all = waitFor(60, function()
		return #Players:GetPlayers() >= clients
	end)
	local original = Players:GetPlayers()
	check(`{clients} clients connected`, all, `{#original}`)
	local ready: { Player } = {}
	for _, player in original do
		if join(player) then
			table.insert(ready, player)
		else
			check(`{player.Name} has a fighter and a bot`, false)
		end
	end
	check("every client has a fighter and a bot", #ready == clients and clients >= 2, `{#ready}/{clients}`)
	if #ready < 2 then
		return
	end
	for _, player in ready do
		local parts = 0
		for _, d in (player.Character :: Model):GetDescendants() do
			parts += if d:IsA("BasePart") then 1 else 0
		end
		check(`{player.Name} has the capsule, not a default avatar`, parts == 1, `{parts} parts`)
	end
	local leaver, cheater = ready[1], ready[2]

	-- Rolls and dashes, one at a time from standing: how far and how fast on the server, by the capsule and on the
	-- player's own screen, and whether the dash cuts who stands in its way.
	if run.rides then
		phase, quiet = "rides", true
		local floor = (workspace :: any).Combat.Floor :: BasePart
		local centre = floor.Position + Vector3.new(0, floor.Size.Y / 2, 0)
		local rider = ready[1]
		local from = CFrame.lookAlong(centre + Vector3.new(-4, 0, 14), Vector3.xAxis) -- away from the dummies
		local function ride(what: string, distance: number, count: number, before: (() -> any)?)
			for i = 1, count do
				local b = binding.bound[rider]
				local f = binding:fighterOf(rider)
				if not b or not f or not f.status.alive or not b.model.PrimaryPart then
					check(`{what} {i}: the rider stands`, false)
					return
				end
				local position = from.Position + Vector3.yAxis * MovementGuard.ROOT_HEIGHT
				b.model.PrimaryPart.CFrame = CFrame.new(position) * from.Rotation
				b.guard:reset(position, workspace:GetServerTimeNow())
				local target = before and before()
				task.wait(1)
				inbox[rider] = inbox[rider] or {}
				inbox[rider].ride = nil
				local cut, asked = destroyed, os.clock()
				tell(rider, { cmd = "ride", what = what, toward = from.LookVector, seconds = 2 })
				local reply = await(rider, "ride", 8)
				local samples: { Checks.Sample } = {}
				for _, s in track[f.id] or {} do
					-- from the last moment of standing on: by the first one in motion a dash may have gone two studs
					if s.t >= asked then
						if #samples == 1 and (s.p - samples[1].p).Magnitude < 0.05 then
							table.clear(samples)
						end
						table.insert(samples, s)
					end
				end
				if target then
					arena:remove(target)
				end
				if not reply then
					check(`{what} {i}: the client answered`, false)
					continue
				end
				local far, time, back = Checks.ride(samples)
				local capsuleFar, capsuleTime, capsuleBack = Checks.ride(reply.capsules)
				local shownFar, shownTime, shownBack = Checks.ride(reply.shown)
				local behind, rest = Checks.behind(samples, reply.shown, 1)
				note(string.format("%s %d: server %.1f studs, most of it in %.2f s, %.1f back; capsule %.1f in %.2f s, %.1f back; own screen %.1f in %.2f s, %.1f back; %d voxels cut; server within a stud of the screen %.2f s after it arrived there, %.2f apart at the end; longest frame %.0f ms",
					what, i, far, time, back, capsuleFar, capsuleTime, capsuleBack, shownFar, shownTime, shownBack, destroyed - cut, behind, rest, (reply.slowest or 0) * 1000))
				check(`{what} {i}: the server ends where the player does`, rest < 0.5, string.format("%.2f studs apart", rest))
				check(`{what} {i}: goes {distance} studs on the server`, math.abs(far - distance) < 0.6, string.format("%.1f", far))
				check(`{what} {i}: goes {distance} studs for the player`, math.abs(capsuleFar - distance) < 1, string.format("%.1f", capsuleFar))
				check(`{what} {i}: nobody is pulled back`, back < 1 and shownBack < 1, string.format("server %.1f, own screen %.1f", back, shownBack))
				if target then
					check(`{what} {i}: cuts who stands in its way`, destroyed > cut, `{destroyed - cut} voxels`)
				end
			end
		end
		ride("roll", Locomotion.ROLL.distance, 3)
		tell(rider, { cmd = "draw", place = table.find(binding.options.loadout, "Katana") })
		local armed = waitFor(5, function()
			local f = binding:fighterOf(rider)
			return f ~= nil and f.character.now.weapon == "Katana"
		end)
		check("the rider drew the Katana", armed)
		if armed then
			ride("ultimate", (Weapons.all.Katana.moves.FlashDash.ultimate :: any).distance, 3, function()
				(ServerStorage:FindFirstChild("CombatProbe") :: BindableFunction):Invoke("charge")
				return arena:spawn({ kitName = "Player", frame = from * CFrame.new(0, 0, -5) * CFrame.Angles(0, math.pi, 0) })
			end)
		end
		quiet, phase = false, "start"
		settle("after the rides", ready)
	end
	-- Joining and leaving happen in mid fight, and traffic is measured during one, so each of those phases brings its own.
	local fighting = run.fight or run.join or run.leave or run.traffic

	if run.traffic then
		measureQuiet("before the fight", ready)
	end
	local probe: string? = nil
	local probeWindow = math.max(5, seconds - 5)
	if run.traffic then
		task.spawn(function()
			probe = (require :: any)(ServerStorage.VoxelLab.Net.Probe).run(arena, probeWindow)
		end)
		task.wait(0.5)
	end
	local fightStart = os.clock()
	if fighting then
		phase = "fight"
		for _, player in ready do
			tell(player, { cmd = "fight" })
		end
	end

	local late: Player? = nil
	local leaverName = leaver.Name

	local function lateJoin()
		local known = {}
		for _, player in Players:GetPlayers() do
			known[player] = true
		end
		local began = os.clock()
		local reached: { string } = {}
		local function stamp(what: string)
			table.insert(reached, string.format("%s after %.1f s", what, os.clock() - began))
		end
		note(string.format("AddPlayers at +%.1f s of the fight", began - fightStart))
		local added, why = pcall(function()
			StudioTestService:AddPlayers(1)
		end)
		if not added then
			check("late joiner has a fighter and a bot", false, `AddPlayers: {why}`)
			return
		end
		local function within(): number
			return math.max(0, began + JOIN_LIMIT - os.clock())
		end
		local ok = waitFor(within(), function()
			for _, player in Players:GetPlayers() do
				if not known[player] then
					late = player
				end
			end
			return late ~= nil
		end)
		if ok then
			local player = late :: Player
			stamp(`player {player.Name}`)
			ok = waitFor(within(), function()
				return binding:fighterOf(player) ~= nil
			end)
			if ok then
				stamp("fighter")
				ok = waitFor(within(), function()
					local character = player.Character
					return character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil
				end)
			end
			if ok then
				stamp("capsule")
				ok = false
				repeat
					tell(player, { cmd = "ready" })
					ok = await(player, "ready", 0.5) ~= nil
				until ok or within() == 0 or not player.Parent
				if ok then
					stamp("client drawing steadily")
				end
			end
		end
		local missing = if not late then "no new player"
			elseif not binding:fighterOf(late) then "no fighter"
			elseif not ok then "client never drew steadily with a capsule"
			else nil
		check("late joiner has a fighter and a bot", ok,
			table.concat(reached, ", ") .. (if missing then string.format("; %s after %.1f s", missing, os.clock() - began) else ""))
		if ok then
			tell(late :: Player, { cmd = "fight" })
		end
	end

	-- In mid swing.
	-- Why a fighter might not be able to swing, for the report.
	local function describe(f: any): string
		if not f then
			return "no fighter"
		end
		local now, action = f.character.now, f.machine.action
		local missing = {}
		for name, gone in now.missing or {} do
			if gone then
				table.insert(missing, name)
			end
		end
		return `alive {f.status.alive}, active {f.character.active}, weapon {now.weapon} in {now.hand}, missing [{table.concat(missing, ",")}], `
			.. `machine dead {f.machine.dead}, action {if action then action.kind else "none"}{if action and action.stopAt then " (stopped)" else ""}`
	end
	local unremoved: Player? = nil -- a leaver the engine itself had not let go of

	local function leave()
		-- Nothing may meet the leaver's blade: the others stop, the dummies are held, and every swing and stagger ends first.
		quiet = true
		for _, player in Players:GetPlayers() do
			tell(player, { cmd = "stop" })
		end
		task.wait(0.5)
		-- In a run nobody but the run gives a body back: with the next wave, or with the next run when all have fallen.
		waitFor(if args.opponents then 60 else 10, function()
			local f = binding:fighterOf(leaver)
			return f ~= nil and f.status.alive and (args.opponents or not acting())
		end)
		-- The fight may have cost the leaver its sword arm. It gets a whole fighter for this, and the report says so.
		local fighter = binding:fighterOf(leaver)
		if not fighter or not fighter.status.alive or not fighter.character.active or not fighter.character.now.weapon or fighter.machine.dead then
			note(`leaver given a new fighter before the order; the old one: {describe(fighter)}`)
			binding:respawn(leaver)
			check("leaver's new fighter is ready", join(leaver))
			fighter = binding:fighterOf(leaver)
		end
		local ordered = describe(fighter)
		local sent = received[leaver] or 0
		local removedAt: number? = nil
		local removing = Players.PlayerRemoving:Connect(function(player)
			if player == leaver then
				removedAt = os.clock()
			end
		end)
		local asked = os.clock()
		tell(leaver, { cmd = "leave" })
		local leaving = await(leaver, "leaving", 15)
		local heard = os.clock()
		local confirmedAfter = heard - asked
		local gone = waitFor(30, function()
			return removedAt ~= nil
		end)
		removing:Disconnect()
		local failure = inbox[leaver] and inbox[leaver].leaveError
		local branch = if not leaving then "no 'leaving' message from the client"
			elseif failure then `LeaveTest raised: {failure.why}`
			elseif leaving.canLeave then "CanLeaveTest true, LeaveTest called 0.5 s after its message"
			else "CanLeaveTest FALSE, LeaveTest not called"
		if not gone and leaving and leaving.canLeave and not failure then
			-- The client did everything it can; the disconnect is the engine's.
			untested(`{leaverName} left, and everything that follows from it`, `the engine had not removed the player after 30 s ({branch})`)
			unremoved = leaver
			return
		end
		check(`{leaverName} left`, gone, branch .. (if not gone then "; still there after 30 s"
			elseif leaving then string.format("; PlayerRemoving %.1f s after the message arrived", (removedAt :: number) - heard)
			else string.format("; PlayerRemoving %.1f s after the order", (removedAt :: number) - asked)))
		if not gone or not fighter then
			return
		end
		local goneAfter = (removedAt :: number) - asked
		task.wait(0.5)
		local action = fighter.character.now.action
		local swings: { number } = started[fighter.id] or {}
		if not (action and action.kind == "Attack" and action.stopAt == nil) then
			local answers = {}
			for _, r in requests[leaver] or {} do
				if r.at >= asked then
					table.insert(answers, if r.ok then `{r.kind} ok` else `{r.kind} refused: {r.why}`)
				end
			end
			note(`leaver at the order: {ordered}`)
			note(`leaver at removal: {describe(fighter)}; {(received[leaver] or 0) - sent} intents received since the order, {#answers} reached the simulation; last: {table.concat(answers, "; ", math.max(1, #answers - 7))}`)
		end
		check("leaver was in mid swing", action ~= nil and action.kind == "Attack" and action.stopAt == nil, string.format(
			"%s at removal; client saw its swing confirmed: %s (%.2f s after the order), gone %.2f s after it, last swing began %.2f s before that",
			if action then action.kind else "no action", tostring(leaving ~= nil and leaving.confirmed), confirmedAfter, goneAfter,
			if #swings > 0 then asked + goneAfter - (swings[#swings] :: number) else -1))
		local left: { string } = {}
		if table.find(arena.fighters, fighter) then
			table.insert(left, "fighter still in the arena")
		end
		for attack in arena.world.contacts do
			if attack.owner == fighter.character.structure then
				table.insert(left, "contacts of its swing")
			end
		end
		if fighter.character.model then
			table.insert(left, "weapon model")
		end
		-- A corpse stays as debris by design; a standing body must not.
		if fighter.status.alive and fighter.character.structure.view.model.Parent ~= nil then
			table.insert(left, "body parts")
		end
		check("leaver left nothing on the server", #left == 0, if #left > 0 then table.concat(left, ", ") else nil)
		quiet = false
		for _, player in Players:GetPlayers() do
			tell(player, { cmd = "fight" })
		end
	end

	local function until_(at: number)
		task.wait(math.max(0, fightStart + at - os.clock()))
	end
	local function probed()
		if run.traffic then
			waitFor(80, function()
				return probe ~= nil
			end)
		end
	end
	local present: { Player } = {}
	local function presentNow()
		table.clear(present)
		for _, player in Players:GetPlayers() do
			if player.Parent and player ~= unremoved and (table.find(ready, player) or player == late) then
				table.insert(present, player)
			end
		end
	end

	if fighting then
		until_(seconds * 0.35)
		-- A session holds eight clients at most: with eight, one has to leave before another can join. The fight goes on
		-- until the joiner is in it, however long its client takes to start.
		if run.leave and run.join and clients >= 8 then
			leave()
			lateJoin()
			task.wait(3)
		else
			if run.join then
				lateJoin()
				task.wait(6)
			end
			if run.leave then
				until_(seconds - 3)
				probed()
				leave()
			end
		end
		until_(seconds)
		probed()
		task.wait(1)

		presentNow()
		-- clients no longer showing the leaver is part of "exact": a ghost fails it
		local compared = settle("after the fight", present)
		if run.join then
			check("late joiner was compared with the server", late ~= nil and compared[late :: Player] == true,
				if late then late.Name else "there is none")
		end
		if run.traffic then
			measureQuiet("after the fight", present)
		end
		if run.fight or run.join then
			for _, player in present do
				check(`{player.Name}'s bot walked`, (travelled[player] or 0) > 2, string.format("%.0f studs", travelled[player] or 0))
			end
		end
		if run.fight then
			check("the fight cut voxels", destroyed > 0, `{destroyed} voxels`)
			check("players' swings hit", hitCount > 0, `{hitCount} attacks`)
			local accepted, total = 0, 0
			for _, list in requests do
				for _, r in list do
					if r.kind == "Attack" then
						total += 1
						accepted += if r.ok then 1 else 0
					end
				end
			end
			note(`attacks: {attackIntents} intents received, {total} passed the guard, {accepted} accepted, {hitCount} destroyed voxels`)
		end
	end

	-- 2. Cheating client ----------------------------------------------------------------------------------------
	if run.cheat then
		phase, quiet = "cheat", true
		waitFor(10, function()
			local f = binding:fighterOf(cheater)
			return f ~= nil and f.status.alive and not f.character.now.action
		end)
		local function cheat(what: string): any
			tell(cheater, { cmd = "cheat", what = what })
			local reply = await(cheater, `done_{what}`, 15)
			if not reply then
				check(`cheat {what} was carried out`, false, "no answer")
			end
			task.wait(1)
			return reply
		end
		local function since(t: number): (number, number, number) -- guard passes, accepted while dead, passes while dead
			local passed, wrong, dead = 0, 0, 0
			for _, r in requests[cheater] or {} do
				if r.at >= t then
					passed += 1
					dead += if r.dead then 1 else 0
					wrong += if r.dead and r.ok then 1 else 0
				end
			end
			return passed, wrong, dead
		end

		local t0, r0 = os.clock(), received[cheater] or 0
		if cheat("garbage") then
			local passed = since(t0)
			local count = (received[cheater] or 0) - r0
			check("garbage payloads are dropped", count >= 20 and passed == 0, `{count} received, {passed} reached the simulation`)
		end

		task.wait(1)
		t0, r0 = os.clock(), received[cheater] or 0
		local f = binding:fighterOf(cheater)
		local before = if f then #(started[f.id] or {}) else 0
		if cheat("flood") then
			local passed = since(t0)
			local count = (received[cheater] or 0) - r0
			-- The window in which intents arrived, from the first to the last that passed.
			local first, last = math.huge, 0
			for _, r in requests[cheater] or {} do
				if r.at >= t0 then
					first, last = math.min(first, r.at), math.max(last, r.at)
				end
			end
			local window = math.max(1, last - first)
			local limit = Checks.allowed(window, RequestGuard.BURST, RequestGuard.RATE)
			check("flood: intents are rate limited", count >= 250 and passed >= 1 and passed <= limit,
				string.format("%d received, %d passed (limit %d over %.1f s)", count, passed, limit, window))
			local swings = (if f then #(started[f.id] or {}) else 0) - before
			local most = math.floor((window + 1) / FASTEST_ATTACK) + 1
			check("flood: no more swings than the rules allow", swings <= most, `{swings} swings, at most {most}`)
		end

		task.wait(1.5) -- the bucket refills
		t0, r0 = os.clock(), received[cheater] or 0
		if cheat("replay") then
			local passed = since(t0)
			local count = (received[cheater] or 0) - r0
			check("replayed sequence numbers are refused", count >= 7 and passed == 1, `{count} received, {passed} passed (expected 1)`)
		end

		for _, what in { "teleport", "speed" } do
			waitFor(10, function()
				local own = binding:fighterOf(cheater)
				return own ~= nil and own.status.alive
			end)
			local own = binding:fighterOf(cheater)
			if not own then
				check(`{what}: cheater has a fighter`, false)
				continue
			end
			t0 = os.clock()
			local reply = cheat(what)
			if reply then
				local samples = {}
				for _, s in track[own.id] or {} do
					if s.t >= t0 then
						table.insert(samples, s)
					end
				end
				local rate = PlayerBinding.WALK_SPEED * MovementGuard.SLACK
				local excess = Checks.excess(samples, rate, rate * MovementGuard.WINDOW + MovementGuard.MARGIN + 0.5)
				local claimed: number = reply.claimed
				local enough = if what == "teleport" then claimed > 80 else claimed > PlayerBinding.WALK_SPEED * 1.8
				check(`{what}: the cheat moved the client's capsule`, enough, string.format("claimed %.1f %s", claimed, if what == "teleport" then "studs" else "studs/s"))
				check(`{what}: fighter stayed within the legal range`, #samples > 10 and excess <= 0,
					string.format("%.1f studs beyond it, %d samples", math.max(0, excess), #samples))
			end
		end

		waitFor(10, function()
			local own = binding:fighterOf(cheater)
			return own ~= nil and own.status.alive
		end)
		local own = binding:fighterOf(cheater)
		if own then
			Support.cutCells(arena.world, own.character.structure, Support.boneCells(own.character, "Neck"))
			local dead = waitFor(3, function()
				return not own.status.alive
			end)
			check("beheading the cheater's fighter killed it", dead)
			t0 = os.clock()
			local before2 = #(started[own.id] or {})
			if dead and cheat("dead") then
				local _, wrong, whileDead = since(t0)
				check("attacks while dead are refused", whileDead > 0 and wrong == 0 and #(started[own.id] or {}) == before2,
					`{whileDead} reached the simulation while dead, {wrong} accepted`)
			end
		end
		quiet, phase = false, "after"

		presentNow()
		settle("after the cheating", present)
	end

	-- What a move carries through a barricade: at a player and by one, on the server and on every screen ---------------
	if run.leaps then
		presentNow()
		phase, quiet = "leaps", true
		for i = #arena.fighters, 1, -1 do
			if not playerOf(arena.fighters[i]) then
				arena:remove(arena.fighters[i])
			end
		end
		scene:build(Configure.of(Colosseum, "OldRing"))
		local place = scene.place
		local hero, third = present[1], present[2]
		local function put(player: Player, frame: CFrame)
			local b = binding.bound[player]
			local root = b and b.model and b.model.PrimaryPart
			if root and b.guard then
				local position = frame.Position + Vector3.yAxis * MovementGuard.ROOT_HEIGHT
				root.CFrame = CFrame.new(position) * frame.Rotation
				b.guard:reset(position, workspace:GetServerTimeNow())
			end
		end
		local function aside() -- the third looks on from where nobody comes past
			if third then
				put(third, place.center * CFrame.new(-2, 0, -20))
				tell(third, { cmd = "watch", at = (place.center * CFrame.new(-11, 0, 14)).Position })
			end
		end
		task.wait(3) -- the arena on its way to the clients
		local function armed(): boolean
			local f = binding:fighterOf(hero)
			return f ~= nil and f.character.now.weapon == "Katana"
		end
		Leaps.run({
			arena = arena, place = place, wait = task.wait, check = check, untested = untested,
			request = function(f: any, intent: any): (boolean, string?)
				return request(arena, f, intent)
			end,
			bound = function(): any
				return binding.bound[hero]
			end,
			put = function(frame: CFrame)
				put(hero, frame)
				aside()
			end,
			mend = function()
				waitFor(PlayerBinding.RESPAWN + 3, function()
					local f = binding:fighterOf(hero)
					return f ~= nil and f.status.alive
				end)
				binding:mend()
				if not armed() then -- the first time, and after a death
					tell(hero, { cmd = "draw", place = table.find(binding.options.loadout, "Katana") })
					waitFor(4, armed)
				end
				(ServerStorage:FindFirstChild("CombatProbe") :: BindableFunction):Invoke("charge")
			end,
			film = function(length: number, ids: { number }, barricade: any, toward: Vector3, dash: boolean, begin: () -> ()): Leaps.Film
				local film: Leaps.Film = { server = {}, gone = nil, screens = {}, slow = nil, heavy = nil }
				local clock = StepClock.start(arena)
				local filming = RunService.Heartbeat:Connect(function()
					local now = workspace:GetServerTimeNow()
					local frame = clock.cut()
					film.slow = if not film.slow or frame.length > film.slow.length then frame else film.slow
					film.heavy = if not film.heavy or frame.scripts > film.heavy.scripts then frame else film.heavy
					for _, f in arena.fighters do
						if table.find(ids, f.id) then
							local s = f.character.now
							film.server[f.id] = film.server[f.id] or {}
							table.insert(film.server[f.id], { clock = now, t = s.time, p = s.frame.Position + Vector3.yAxis * s.air, move = s.action and s.action.move })
						end
					end
					film.gone = film.gone or if barricade.model then nil else now
				end)
				for _, player in { hero, third } do
					inbox[player] = inbox[player] or {}
					inbox[player].film = nil
					tell(player, { cmd = "film", seconds = length, ids = ids, piece = barricade.model, toward = if player == hero then toward else nil, dash = dash and player == hero })
				end
				begin()
				task.wait(length)
				filming:Disconnect()
				clock.stop()
				for _, player in { hero, third } do
					local reply = await(player, "film", 5)
					if reply then
						local bodies = {}
						for id, frames in reply.bodies do
							bodies[tonumber(id) :: number] = frames
						end
						table.insert(film.screens, { name = player.Name, own = reply.own, bodies = bodies, gone = reply.gone, lacked = reply.lacked, drawn = reply.drawn })
					else
						check(`{player.Name} sent its film`, false)
					end
				end
				return film
			end,
		}, args.rounds or 3, args.leaps)
		quiet, phase = false, "after"
		settle("after the leaps", present)
		scene:clear()
	end

	-- Crowd: how the game holds up with more fighters than this machine can start clients for --------------------
	if run.crowd then
		local size: number = args.crowd or 0
		if size < 1 then
			check("crowd phase has a crowd", false, "args.crowd is missing or 0")
			return
		end
		presentNow()
		local Humanoid = require(ReplicatedStorage.VoxelCore.Humanoid)
		local floor = (workspace :: any).Combat.Floor :: BasePart
		local centre = floor.Position + Vector3.new(0, floor.Size.Y / 2, 0)
		-- The dummies go, so that the total is the players plus the crowd and nothing else.
		for i = #arena.fighters, 1, -1 do
			local f = arena.fighters[i]
			if not playerOf(f) then
				arena:remove(f)
			end
		end

		-- Each walks to the nearest other one and asks for attacks exactly as any caller of the arena does.
		type Member = { fighter: any, deadFor: number, next: number }
		local random = Random.new(1)
		local members: { Member } = {}
		local attacksAsked, respawns = 0, 0
		local function nearest(f: any): any
			local best, distance = nil, math.huge
			for _, other in members do
				local g = other.fighter
				if g ~= f and g.status.alive and g.character.active then
					local d = (g.character.now.frame.Position - f.character.now.frame.Position).Magnitude
					if d < distance then
						best, distance = g, d
					end
				end
			end
			return best
		end
		local function spawn(i: number): any
			local angle = i / size * 2 * math.pi
			local at = centre + Vector3.new(math.sin(angle), 0, math.cos(angle)) * (if i % 2 == 0 then 6 else 11)
			local f = arena:spawn({ kit = Humanoid, frame = CFrame.lookAt(at, centre), weapon = "Sword" })
			f.character.drive = function(dt: number): CFrame
				local frame = f.character.now.frame
				local target = if quiet then nil else nearest(f)
				if not target then
					return frame
				end
				local way = (target.character.now.frame.Position - frame.Position) * Vector3.new(1, 0, 1)
				if way.Magnitude < 0.1 then
					return frame
				end
				local position = frame.Position
				if way.Magnitude > 3.5 then
					position += way.Unit * math.min(8 * dt, way.Magnitude - 3.5)
				end
				return CFrame.lookAlong(position, way.Unit)
			end
			return f
		end
		for i = 1, size do
			members[i] = { fighter = spawn(i), deadFor = 0, next = random:NextNumber(0, 1) }
		end
		local thinking = RunService.Heartbeat:Connect(function(dt: number)
			if quiet then
				return
			end
			for i, m in members do
				local f = m.fighter
				if not f.status.alive then
					m.deadFor += dt
					if m.deadFor > 5 then
						arena:remove(f)
						m.fighter, m.deadFor = spawn(i), 0
						respawns += 1
					end
					continue
				end
				m.next -= dt
				local target = nearest(f)
				if m.next > 0 or not target then
					continue
				end
				if (target.character.now.frame.Position - f.character.now.frame.Position).Magnitude > 5 then
					continue
				end
				m.next = random:NextNumber(0.5, 0.9)
				if not f.character.now.weapon then
					arena:request(f, { kind = "Pickup" })
					arena:request(f, { kind = "Attack", move = "Kick", pitch = 0 })
				else
					arena:request(f, { kind = "Attack", move = ({ "Slash", "Backslash", "Chop" })[random:NextInteger(1, 3)], pitch = math.rad(random:NextInteger(-35, 5)) })
				end
				attacksAsked += 1
			end
		end)

		local total = #present + size
		note(`crowd: {#present} real clients, {#present} player fighters + {size} server-driven = {total} fighters (dummies removed)`)
		for _, player in present do
			tell(player, { cmd = "watch", at = centre })
		end
		task.wait(6) -- into the thick of it
		local cutBefore = destroyed
		local times: { number } = {}
		local frames: { number } = {}
		local beats = RunService.Heartbeat:Connect(function(dt: number)
			table.insert(frames, dt)
		end)
		stepTimes = times
		local measured: string = (require :: any)(ServerStorage.VoxelLab.Net.Probe).run(arena, 20)
		stepTimes = nil
		beats:Disconnect()
		local function spread(list: { number }): string
			table.sort(list)
			local function at(q: number): number
				return 1000 * (list[math.max(1, math.ceil(#list * q))] or 0)
			end
			return string.format("p50 %.1f, p95 %.1f, max %.1f ms (%d samples)", at(0.5), at(0.95), at(1), #list)
		end
		note(`crowd of {total} fighters, {#present} real clients: {measured}`)
		note(`crowd server: arena step {spread(times)}; frame {spread(frames)}`)
		note(`crowd: {attacksAsked} attacks asked, {destroyed - cutBefore} voxels cut while measuring, {respawns} respawns`)
		check("the crowd fought while measured", destroyed > cutBefore, `{destroyed - cutBefore} voxels`)
		check("every client answered the crowd probe", not string.find(measured, "NO REPLY", 1, true))
		check("every client had caught up before the crowd probe", not string.find(measured, "NOT CAUGHT UP", 1, true))
		if string.find(measured, "| 0 frames", 1, true) then
			untested("crowd frame time", "a client rendered no frame while measured")
		end
		settle("after the crowd fight", present)
		thinking:Disconnect()
		for _, m in members do
			arena:remove(m.fighter)
		end
	end

	-- 5. Numbers
	presentNow()
	for _, player in present do
		note(string.format("%s: ping %.0f ms", player.Name, binding:latency(player) * 1000))
	end
	for name, phases in moves do
		for at, m in phases do
			note(`{name} movement in phase {at}: {m.rejected} rejected, {m.corrected} put back; last: {m.why}`)
		end
	end
	for _, player in if fighting then present else {} do
		-- Nobody cheats while fighting: being put back then is the server wronging an honest player.
		local m = moves[player.Name] and moves[player.Name].fight
		check(`{player.Name} was never put back while fighting honestly`, not m or m.corrected == 0,
			if m then `{m.rejected} rejected, {m.corrected} put back` else nil)
	end
	if run.traffic then
		note(probe or "probe: NO RESULT")
		local silent = probe == nil
		for _, line in string.split(probe or "", "\n") do
			-- The one that was told to leave cannot answer.
			silent = silent or (string.find(line, "NO REPLY", 1, true) ~= nil and not (run.leave and string.find(line, leaverName .. ":", 1, true) == 1))
		end
		check("every client answered the probe", not silent)
		check("every client had caught up before the probe", probe ~= nil and not string.find(probe, "NOT CAUGHT UP", 1, true))
	end
	check("no errors on the server", #errors == 0, if #errors > 0 then `{#errors}, first: {errors[1]}` else nil)
	if stored > 0 then
		note(`the data store was asked {stored} times for nothing; nothing is saved here`)
	end
end

-- No game: connect, then five quiet seconds. What the clients receive here is Studio's own.
local function control(args: any)
	local clients: number = args.clients or 2
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Probe"
	remote.Parent = ReplicatedStorage:WaitForChild(Protocol.FOLDER)
	local connected: { [Player]: boolean } = {}
	local leaving: any, heard: number? = nil, nil
	local failure: any = nil
	remote.OnServerEvent:Connect(function(player: Player, message: any)
		if type(message) ~= "table" then
			return
		end
		if message.kind == "connected" then
			connected[player] = true
		elseif message.kind == "leaving" then
			leaving, heard = message, os.clock()
		elseif message.kind == "leaveError" then
			failure = message.why
		end
	end)
	local till = os.clock() + JOIN_LIMIT
	local ready = 0
	repeat
		task.wait(1)
		ready = 0
		for _, player in Players:GetPlayers() do
			if connected[player] then
				ready += 1
			else
				remote:FireClient(player, { cmd = "connected" })
			end
		end
	until ready >= clients or os.clock() > till
	task.wait(5)
	-- The same leave command as in the leave phase, with nothing of the game running: how long the engine itself takes.
	if args.phases and table.find(args.phases, "leave") then
		local leaver = Players:GetPlayers()[1]
		if not leaver or ready < clients then
			StudioTestService:EndTest(`FAIL: CONTROL leave, only {ready}/{clients} clients connected; nobody was told to leave`)
			return
		end
		local name = leaver.Name
		local removedAt: number? = nil
		Players.PlayerRemoving:Connect(function(player)
			if player == leaver then
				removedAt = os.clock()
			end
		end)
		local ping = leaver:GetNetworkPing()
		local asked = os.clock()
		remote:FireClient(leaver, { cmd = "leave" })
		-- The client looks for a swing for 6 s before it gives up and leaves; the 90 s start at its "leaving" message.
		while not removedAt and os.clock() - (heard or asked + 15) < 90 do
			if leaver.Parent then
				ping = leaver:GetNetworkPing()
			end
			task.wait(0.1)
		end
		local outcome = if removedAt
			then string.format("PlayerRemoving %.1f s after %s", removedAt - (heard or asked), if heard then "the client's message" else "the order")
			else "still there after 90 s"
		local branch = if not leaving then "no 'leaving' message from the client"
			elseif failure then `LeaveTest raised: {failure}`
			elseif leaving.canLeave then "CanLeaveTest true, LeaveTest called 0.5 s after the message"
			else "CanLeaveTest FALSE, LeaveTest not called"
		StudioTestService:EndTest(`{if removedAt and leaving and leaving.canLeave then "PASS" else "FAIL"}: CONTROL leave, no game running, {ready}/{clients} clients\n`
			.. `{name}: {outcome}; {branch}; last ping {string.format("%.0f", ping * 1000)} ms`)
		return
	end
	local measured: string = (require :: any)(ServerStorage.VoxelLab.Net.Probe).run(nil, 5)
	local ok = ready >= clients and not string.find(measured, "NO REPLY", 1, true)
	StudioTestService:EndTest(`{if ok then "PASS" else "FAIL"}: CONTROL, no game running, {ready}/{clients} clients\n{measured}`)
end

return function(arena: any, binding: any, args: any, scene: any)
	if args.combat == false then
		control(args)
		return
	end
	local lines: { string } = {}
	local failed = { 0, 0 } -- failed, not tested
	local began = os.clock()
	local done = false
	local run, header, unknown = Checks.phases(args.phases, args.crowd)
	for _, name in unknown do
		failed[1] += 1
		table.insert(lines, `FAIL unknown phase "{name}"`)
	end
	if not next(run) then
		failed[1] += 1
		table.insert(lines, "FAIL no phase to run")
	end
	local function finish(extra: string?)
		if done then
			return
		end
		done = true
		if extra then
			failed[1] += 1
			table.insert(lines, extra)
		end
		table.insert(lines, 1, string.format("%s: %d failed, %d not tested, %s, %d real clients%s, %.0f s", if failed[1] == 0 then "PASS" else "FAIL",
			failed[1], failed[2], header, args.clients or 2,
			if run.crowd then ` + {args.crowd or 0} server-driven fighters in the crowd phase` else "", os.clock() - began))
		StudioTestService:EndTest(table.concat(lines, "\n"))
	end
	task.delay(TIME_LIMIT, finish, `FAIL time limit of {TIME_LIMIT} s reached; checks after the last line did not run`)
	local ok, why = (xpcall :: any)(scenario, debug.traceback, arena, binding, args, scene, run, lines, failed)
	finish(if ok then nil else `FAIL the scenario itself broke; checks after the last line did not run: {why}`)
end
