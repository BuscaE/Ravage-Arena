--!strict
-- Matches between real clients, run from the edit datamodel (tools/multiplayer.py match [parts]):
--     game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, { combat = true, match = true, clients = 2 })
-- args.parts = any of "run", "shop", "duel", "left", "bare", "dressed", "edge", "free", "gone" (nil = all, in this order). args.layout pins an arena.
--   run: a shared Endless run: one falls and is back with the next wave, which both win by fighting; then both fall and it is over.
--   shop: one of them buys a skin and wears it in the hall, and the other one sees it.
--   duel: one opens a duel, the other joins, both are ready; it is fought to its end.
--   left: the same two go again, and in the first round one leaves the match, not the server.
--   dressed: the same two in outfits; one loses an arm, then they fight. Both screens must show what still holds, no more.
--   edge: a Free For All in the Nexus: one kicks the other over an edge. Both screens must show the fall, the kill is the kicker's and
--     costs nobody a limb, everybody is told, and whoever fell is back in time.
--   free: the other one opens a Free For All; it is watched until FALLS have fallen and come back, or for FREE seconds.
--   gone: in the middle of it one leaves the server.
-- After every wave and match each client must have been paid what is due to it, once, and have it in the account (Purse).
-- The clients ask for all of it as a menu would, over the session's remote, and fight with ProbeClient's bot. This side only
-- tells them when, and watches. What it does to the game: in "run" it beheads, so that who falls when is no accident, and heals
-- who is badly hurt in the wave they win themselves, and weakens the opponents there if it takes long; in "edge" it puts the two of them where one can kick the other over; in
-- "shop" it lends the coins for one skin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local LogService = game:GetService("LogService")
local StudioTestService: any = game:GetService("StudioTestService")

local Catalogue = require(ReplicatedStorage.VoxelNet.Catalogue)
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Dress = require(ReplicatedStorage.VoxelCore.Dress)
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Duel = require(game:GetService("ServerStorage").VoxelLab.Modes.Duel)
local FreeForAll = require(game:GetService("ServerStorage").VoxelLab.Modes.FreeForAll)
local Obstacles = require(game:GetService("ServerStorage").VoxelLab.Obstacles)
local PlayerBinding = require(game:GetService("ServerStorage").VoxelLab.Net.PlayerBinding)
local Probe = require(game:GetService("ServerStorage").VoxelLab.Net.Probe)
local Checks = require(script.Parent.MultiplayerChecks)
local Purse = require(script.Parent.Purse)

local PARTS = { "run", "shop", "duel", "left", "bare", "dressed", "edge", "free", "gone" }
local KICKS, BRINK = 5, 0.7 -- tries to get somebody over an edge, and studs they stand before it: a kick moves them about one
local OUTFIT, LOOK = "IronVanguard", "Daybreak"
local BARE = 60 -- seconds in which two without arms should have settled it
local JOIN_LIMIT, TIME_LIMIT = 240, 750
-- Seconds in which two should win a wave by themselves; after which it is made easier for them; between two times that they are healed.
local HONEST, ALONE, HEAL = 120, 25, 3
local ROUND = 135 -- seconds a round may take with everything round it
local FREE, FALLS = 150, 3
local APART = 6 -- studs between capsule and body that are more than the line explains
local APART_FOR = 1 -- seconds they may be so far apart
local STAYS, FARTHER = 2.5, 18 -- studs a body may move before the fight begins, and that lie at least between any two when it does

type Fall = { who: string, at: number, back: number?, hurt: boolean, distance: number? }

local function scenario(arena: any, binding: any, args: any, shop: any, lines: { string }, failed: { number })
	local began = os.clock()
	local function note(text: string)
		table.insert(lines, text)
		print(`[match] {text}`)
	end
	local function check(name: string, ok: boolean, detail: string?): boolean
		failed[1] += if ok then 0 else 1
		note(`{if ok then "PASS" else "FAIL"} {name}{if detail then ": " .. detail else ""}`)
		return ok
	end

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

	local ready: { [Player]: boolean } = {}
	local refused: { [Player]: string } = {}
	local shots: { [Player]: any } = {}
	local seen: { [Player]: any } = {} -- how a fall looked there
	local purse = Purse.new()
	local over = shop.over
	shop.over = function(self: any, report: any)
		purse:report(report)
		over(self, report)
	end
	remote.OnServerEvent:Connect(function(player: Player, message: any)
		if type(message) ~= "table" then
			return
		elseif message.kind == "ready" then
			ready[player] = true
		elseif message.kind == "refused" then
			refused[player] = message.why
		elseif message.kind == "snapshot" then
			shots[player] = message
		elseif message.kind == "fall" then
			seen[player] = message
		elseif message.kind == "shop" then
			purse:told(player.UserId, message.told)
		end
	end)

	local function state(): SessionModel.State
		return SessionModel.read(net:GetAttributes())
	end
	local function phase(): string
		local s = state()
		return if s.stage == "Match" and s.course then s.course.phase else s.stage
	end
	local function wait(seconds: number, till: () -> boolean): boolean
		local limit = os.clock() + seconds
		while not till() do
			if os.clock() > limit then
				return false
			end
			task.wait()
		end
		return true
	end
	local function ask(player: Player, what: any)
		remote:FireClient(player, { cmd = "ask", ask = what })
	end
	local function all(command: any)
		for _, player in Players:GetPlayers() do
			remote:FireClient(player, command)
		end
	end

	-- What is watched all the time -------------------------------------------------------------------------------------
	local last, since = "", os.clock()
	local wholeAt: { [Player]: number } = {} -- when the phase began in which nobody can be hurt
	local hurtWhileSafe: { string } = {}
	local falls: { Fall } = {}
	local alive: { [Player]: boolean } = {}
	local apart: { [Player]: number } = {} -- since when
	local worst: { [string]: number } = {} -- by phase: the longest a capsule was away from its body
	local farthest = 0
	local path: { string } = {}
	local places: { [Player]: Vector3 } = {} -- where each stood soon after Ready had begun
	local strayed, nearest = 0, math.huge
	local function starting(at: string, seconds: number)
		if at ~= "Ready" or seconds < 0.7 then
			return
		end
		local list: { Vector3 } = {}
		for _, player in Players:GetPlayers() do
			local fighter = binding:fighterOf(player)
			if fighter and fighter.status.alive then
				local here = fighter.character.now.frame.Position * Vector3.new(1, 0, 1)
				places[player] = places[player] or here
				strayed = math.max(strayed, (here - places[player]).Magnitude)
				for _, other in list do
					nearest = math.min(nearest, (here - other).Magnitude)
				end
				table.insert(list, here)
			end
		end
	end
	local frames: { number } = {} -- while a match runs
	RunService.Heartbeat:Connect(function(dt: number)
		local now, at = os.clock(), phase()
		if at == "Fight" then
			table.insert(frames, dt * 1000)
		end
		if at ~= last then
			table.insert(path, string.format("%s %.1f", at, now - began))
			last, since = at, now
			table.clear(wholeAt)
			table.clear(places)
		end
		starting(at, now - since)
		local safe = at == "Ready" or at == "Round" or at == "Over" or at == "Results" or at == "Gather" or at == "Hall"
		for _, player in Players:GetPlayers() do
			local fighter = binding:fighterOf(player)
			local stands = fighter ~= nil and fighter.status.alive
			if alive[player] and not stands then
				-- The server's own time of it: this here sees it a frame later, and the frame after a kill may be a long one.
				local bound = binding.bound[player]
				table.insert(falls, { who = player.Name, at = (bound and bound.fellAt) or now, back = nil, hurt = false, distance = nil })
			elseif stands and alive[player] == false then
				for _, fall in falls do
					if fall.who == player.Name and not fall.back then
						fall.back = binding.bound[player].bornAt
						for _, other in Players:GetPlayers() do
							local o = binding:fighterOf(other)
							if other ~= player and o and o.status.alive then
								fall.distance = (o.character.now.frame.Position - fighter.character.now.frame.Position).Magnitude
							end
						end
					end
				end
			end
			alive[player] = stands
			if not stands then
				apart[player], wholeAt[player] = nil, nil
				continue
			end
			local whole = binding:whole(player)
			for _, fall in falls do
				if fall.who == player.Name and fall.back and now - fall.back < FreeForAll.SHIELD - 0.2 and whole < 1 then
					fall.hurt = true
				end
			end
			if safe then
				-- A body that stood up or was mended in the meantime has more of itself than before: that is the new measure.
				local before = wholeAt[player]
				if before and whole < before - 1e-6 and now - since > 0.2 then
					table.insert(hurtWhileSafe, string.format("%s in %s: %.3f to %.3f", player.Name, at, before, whole))
				end
				wholeAt[player] = whole
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local gap = ((root.Position - fighter.character.now.frame.Position) * Vector3.new(1, 0, 1)).Magnitude
				if gap > APART then
					apart[player] = apart[player] or now
					worst[at] = math.max(worst[at] or 0, now - (apart[player] :: number))
					farthest = math.max(farthest, gap)
				else
					apart[player] = nil
				end
			end
		end
	end)

	-- The clients -------------------------------------------------------------------------------------------------------
	local clients: number = args.clients or 2
	local joined = wait(JOIN_LIMIT, function(): boolean
		local n = 0
		for _, player in Players:GetPlayers() do
			if ready[player] then
				n += 1
			else
				remote:FireClient(player, { cmd = "ready" })
			end
		end
		task.wait(0.5)
		return n >= clients
	end)
	if not check("every client has a body in the hall", joined, `{#Players:GetPlayers()} here, stage {state().stage}, after {math.round(os.clock() - began)} s`) then
		return
	end
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	local a, b = list[1], list[2]

	-- The shop --------------------------------------------------------------------------------------------------------
	for _, player in list do
		remote:FireClient(player, { cmd = "shop", ask = { kind = "account" } })
	end
	local function known(player: Player): boolean
		local view = purse:person(player.UserId).view
		return view ~= nil and view.state ~= "loading" and view.coins ~= nil
	end
	local open = wait(20, function() return known(a) and known(b) end)
	task.wait(1) -- the gift for somebody new
	for _, player in { a, b } do
		local view = purse:person(player.UserId).view
		check(`{player.Name} has an account`, open and known(player), if view then `{view.state}, {view.coins and view.coins.Arena} Arena Coins` else "nothing came")
		purse:begin(player.UserId)
	end
	local paid = { Wave = 0, Match = 0 } :: { [string]: number }
	-- Each of the two has been paid what is due since the last time. kind: what of the two it was. The coins of both.
	local function settle(at: string, kind: string): number
		task.wait(1.5)
		local sum = 0
		local settled = purse:settle({ a.UserId, b.UserId })
		for _, player in { a, b } do
			local s = settled[player.UserId]
			if player.Parent then -- else nobody was there to be told
				check(`{at}: {player.Name} is paid what is due, once`, s.ok, s.text)
				sum += s.got
			end
		end
		paid[kind] += sum
		return sum
	end

	-- Two clients into one match: `first` opens it, `second` is refused what only the host may do, both are ready.
	-- arena: which one they vote for.
	local function meet(first: Player, second: Player, match: any, arena_: string?): boolean
		ask(first, match)
		if not check(`{first.Name} opens {match.mode}`, wait(8, function() return state().stage == "Gather" end), `stage {state().stage}, refused: {refused[first]}`) then
			return false
		end
		ask(second, { kind = "join" })
		local function role(player: Player): string?
			local p = SessionModel.person(state(), player.UserId)
			return if p then p.role else nil
		end
		if not check(`{second.Name} joins it`, wait(8, function() return role(second) == "In" end), `role {role(second)}, refused: {refused[second]}`) then
			return false
		end
		refused[second] = nil :: any
		ask(second, { kind = "start" })
		check("only the host can start it", wait(5, function() return refused[second] ~= nil end) and refused[second] == "host" and state().stage == "Gather", `refused: {refused[second]}`)
		if arena_ then
			ask(first, { kind = "vote", arena = arena_ })
			ask(second, { kind = "vote", arena = arena_ })
			wait(5, function()
				for _, c in state().choices do
					if c.arena == arena_ and c.votes == 2 then
						return true
					end
				end
				return false
			end)
		end
		ask(first, { kind = "ready", yes = true })
		ask(second, { kind = "ready", yes = true })
		local s0 = os.clock()
		local loaded = wait(30, function() return state().stage == "Match" end)
		local s = state()
		return check("it begins when both are ready", loaded, string.format("after %.1f s, in %s, %s", os.clock() - s0, s.arena, s.layout))
	end

	-- From the present phase to Over; both fight all the time, also when nobody can be hurt.
	local function starts(): (number, boolean)
		local p, q = binding:fighterOf(a), binding:fighterOf(b)
		if not p or not q then
			return 0, false
		end
		local x, y = p.character.now.frame, q.character.now.frame
		return (x.Position - y.Position).Magnitude, x.LookVector:Dot((y.Position - x.Position).Unit) > 0.7 and y.LookVector:Dot((x.Position - y.Position).Unit) > 0.7
	end

	local want: { [string]: boolean } = {}
	for _, name in args.parts or PARTS do
		want[name] = true
	end

	-- What players do to each other: blows within reach of the other, and cells that one took off the other.
	local near, taken = 0, 0
	local blows: { [string]: number } = {} -- what the blows within reach were, and with how much of a body
	local request, damaged = arena.request, arena.listener.damaged
	arena.request = function(self: any, f: any, intent: any, rtt: number?)
		local ok, why = request(self, f, intent, rtt)
		if ok and intent.kind == "Attack" and binding.byId[f.id] then
			for _, player in Players:GetPlayers() do
				local o = binding:fighterOf(player)
				if o and o ~= f and o.status.alive and (o.character.now.frame.Position - f.character.now.frame.Position).Magnitude < 5 then
					near += 1
					local from, to = f.character.now.frame.Position + Vector3.yAxis * 3, o.character.now.frame.Position + Vector3.yAxis * 3
					local what = `{intent.move} with {f.status.arms} arms, {f.character.now.weapon or "no weapon"}`
						.. (if Obstacles.visible(from, to, arena.walls, arena.group) then "" else ", a wall between")
						.. (if math.abs(from.Y - to.Y) > 1 then ", one stands higher" else "")
					blows[what] = (blows[what] or 0) + 1
				end
			end
		end
		return ok, why
	end
	arena.listener.damaged = function(f: any, cells: { number }, velocity: Vector3, by: number?, what: string?)
		if by and by ~= f.id and binding.byId[by] and binding.byId[f.id] then
			taken += #cells
		end
		return damaged(f, cells, velocity, by, what)
	end

	local function hall(): boolean
		if state().stage == "Hall" then
			return true
		end
		ask(a, { kind = "leave" })
		ask(b, { kind = "leave" })
		local there = check("the results are left behind", wait(SessionModel.RESULTS + 5, function() return state().stage == "Hall" end), `stage {state().stage}`)
		task.wait(1)
		return there
	end

	local function run(): boolean
		if not hall() or not meet(a, b, { kind = "open", mode = "Endless", difficulty = "Easy", open = true }) then
			return false
		end
		local function person(player: Player): SessionModel.Person?
			return SessionModel.person(state(), player.UserId)
		end
		local function wave(): number
			local c = state().course
			return if c then c.wave else 0
		end
		local function behead(player: Player)
			local f = binding:fighterOf(player)
			if f then
				Probe.fell(arena, f.id)
			end
		end
		near, taken = 0, 0
		all({ cmd = "fight", friends = true }) -- before anybody else is there they go for each other
		if not check("wave 1 comes", wait(40, function() return phase() == "Fight" end), `phase {phase()}, {wave()}`) then
			return false
		end
		all({ cmd = "stop" }) -- two of them can win the first wave in five seconds
		task.wait(1)
		check("two who play together do not harm each other", near > 0 and taken == 0, `{near} blows within reach of the other, {taken} cells lost by them`)
		behead(b)
		task.wait(4)
		local p = person(b)
		check("one falls: the run goes on, and the fallen one watches", state().stage == "Match" and p ~= nil and p.role == "In" and not p.alive,
			`stage {state().stage}, {phase()}, {b.Name} {p and p.role}, {if p and p.alive then "stands" else "down"}`)
		-- The opponents fall, however many are still to come.
		local first = wave()
		local won = wait(60, function()
			for _, f in arena.fighters do
				if f.status.alive and not binding.byId[f.id] then
					Probe.fell(arena, f.id)
				end
			end
			task.wait(0.5)
			return phase() ~= "Fight"
		end)
		check("the wave is won", won and phase() ~= "Results" and phase() ~= "Lost", `wave {first}, now {phase()}`)
		settle(`wave {first}, which the test ended`, "Wave")
		local again = wait(40, function() return phase() == "Fight" and wave() > first end)
		p = person(b)
		check("with the next wave the fallen one is back, whole", again and p ~= nil and p.alive and binding:whole(b) == 1,
			string.format("wave %d, %s, %.2f of the body", wave(), if p and p.alive then "stands" else "down", binding:whole(b)))
		-- This one is for coins: nothing falls that they do not fell. If it takes them long, every opponent is brought down to
		-- where a blow or two are the end of it; that wound is nobody's, so what is paid for is still their own.
		local second, healed, start = wave(), os.clock(), os.clock()
		local weak: { [number]: boolean }, weakened = {}, 0
		all({ cmd = "fight" })
		local beaten = wait(HONEST, function()
			local now = os.clock()
			if now - healed > HEAL and math.min(binding:whole(a), binding:whole(b)) < 0.7 then
				healed = now
				binding:mend()
			end
			if now - start > ALONE then
				for _, f in arena.fighters do
					if f.status.alive and not binding.byId[f.id] and not weak[f.id] then
						weak[f.id] = true
						weakened += 1
						Probe.weaken(arena, f.id)
					end
				end
			end
			return phase() ~= "Fight"
		end)
		all({ cmd = "stop" })
		if check("they win a wave by themselves", beaten and phase() == "Won", string.format("wave %d, now %s, after %.0f s; %d opponents were weakened", second, phase(), os.clock() - start, weakened)) then
			local coins = settle(`wave {second}`, "Wave")
			check("a wave that was fought pays", coins > 0, `{coins} coins`)
			wait(60, function() return phase() == "Fight" and wave() > second end)
		end
		behead(a)
		task.wait(1)
		check("the other goes on alone", state().stage == "Match" and phase() == "Fight", phase())
		local last = wave()
		behead(b)
		local ended = wait(15, function() return state().stage == "Results" end)
		local r = state().results
		check("nobody stands: the run is over", ended and r ~= nil and r.why == "Fallen" and r.wave == last and #r.lines == 2,
			if r then `{r.why}, wave {r.wave}, {#r.lines} lines, {r.lines[1] and r.lines[1].falls} and {r.lines[2] and r.lines[2].falls} falls` else phase())
		all({ cmd = "stop" })
		return ended
	end

	local function duel(): boolean
		local mode = SessionModel.mode("Duel") :: SessionModel.ModeInfo
		if not hall() or not meet(a, b, { kind = "open", mode = "Duel", format = "Three", open = true }) then
			return false
		end
		local goal = mode.formats[1].goal
		local rounds = 0
		while rounds < 2 * goal - 1 + Duel.REPEATS do
			if not wait(12, function() return phase() == "Ready" or phase() == "Over" or phase() == "Results" end) or phase() ~= "Ready" then
				break
			end
			rounds += 1
			task.wait(1)
			local distance, facing = starts()
			local w1, w2 = binding:whole(a), binding:whole(b)
			check(`round {rounds}: whole bodies, apart, face to face`, w1 == 1 and w2 == 1 and distance > 15 and facing,
				string.format("%.2f and %.2f of the body, %.0f studs apart, %s", w1, w2, distance, if facing then "facing each other" else "NOT facing each other"))
			all({ cmd = "fight" })
			local s0 = os.clock()
			local decided = wait(ROUND, function() return phase() == "Round" or phase() == "Over" or phase() == "Results" end)
			local c = state().course
			check(`round {rounds} is decided`, decided, string.format("after %.0f s, won by %s", os.clock() - s0 - Duel.READY + 1, tostring(c and c.won)))
			if not decided then
				return false
			end
		end
		all({ cmd = "stop" })
		local ended = wait(10, function() return state().stage == "Results" end)
		local r = state().results
		local line = r and r.lines[1]
		check("the duel ends with a winner who has the rounds", ended and r ~= nil and r.why == "Goal" and line ~= nil and line.id == r.winner and line.rounds >= goal,
			if r and line then `{r.why}, {line.name} {line.rounds} rounds, {line.kills} kills; {#r.lines} lines` else `stage {state().stage}`)
		return ended
	end

	local function left(): boolean
		if state().stage == "Results" then
			table.clear(refused)
			ask(a, { kind = "again" })
			ask(b, { kind = "again" })
			if not check("both go again", wait(30, function() return state().stage == "Match" end), `stage {state().stage}, refused: {refused[a]} {refused[b]}`) then
				return false
			end
		elseif not meet(a, b, { kind = "open", mode = "Duel", format = "Three", open = true }) then
			return false
		end
		wait(15, function() return phase() == "Fight" end)
		all({ cmd = "fight" })
		task.wait(3)
		all({ cmd = "stop" })
		ask(b, { kind = "leave" })
		local ended = wait(10, function() return state().stage == "Results" end)
		local r = state().results
		check("who leaves the match loses it, the other has it", ended and r ~= nil and r.why == "Left" and r.winner == a.UserId,
			if r then `{r.why}, winner {r.winner}, {a.Name} is {a.UserId}` else `stage {state().stage}`)
		task.wait(2)
		local p = SessionModel.person(state(), b.UserId)
		check("who has left is in the hall", p ~= nil and p.role == "Hall", `role {p and p.role}`)
		return ended
	end

	local function free(): boolean
		if not hall() or not meet(b, a, { kind = "open", mode = "FreeForAll", format = "Kills", open = true }) then
			return false
		end
		table.clear(falls)
		near, taken = 0, 0
		table.clear(blows)
		wait(15, function() return phase() == "Fight" end)
		all({ cmd = "fight" })
		local function returned(): number
			local n = 0
			for _, fall in falls do
				n += if fall.back and os.clock() - fall.back > FreeForAll.SHIELD then 1 else 0
			end
			return n
		end
		wait(FREE, function() return returned() >= FALLS or phase() ~= "Fight" end)
		check("against each other blows count", taken > 0, `{near} blows within reach, {taken} cells lost`)
		local sorts = {}
		for what, n in blows do
			table.insert(sorts, { what = what, n = n })
		end
		table.sort(sorts, function(x, y) return x.n > y.n end)
		for i = 1, math.min(#sorts, 8) do
			note(`  {sorts[i].n} x {sorts[i].what}`)
		end
		check("they fell and came back", returned() > 0, `{#falls} falls, {returned()} returns in at most {FREE} s`)
		for i, fall in falls do
			if fall.back then
				local seconds = fall.back - fall.at
				check(`return {i}`, seconds > FreeForAll.RETURN - 0.5 and seconds < FreeForAll.RETURN + 2 and (fall.distance or 99) > 15,
					string.format("%s after %.1f s, %.0f studs from the other%s", fall.who, seconds, fall.distance or -1, if fall.hurt then ", hurt at once (allowed if they struck first)" else ""))
			end
		end
		local kills, deaths = 0, 0
		for _, p in state().people do
			kills += p.kills
			deaths += p.falls
		end
		check("the count of falls is right", deaths == #falls and kills <= deaths, `{kills} kills, {deaths} falls counted, {#falls} seen`)
		all({ cmd = "stop" })
		if want.gone then
			return phase() == "Fight" -- it goes on in the next part
		end
		ask(b, { kind = "leave" })
		return wait(10, function() return state().stage == "Results" end)
	end

	local function gone(): boolean
		if phase() ~= "Fight" and not meet(b, a, { kind = "open", mode = "FreeForAll", format = "Kills", open = true }) then
			return false
		end
		wait(15, function() return phase() == "Fight" end)
		all({ cmd = "fight" })
		task.wait(3)
		local name, asked = b.Name, os.clock()
		remote:FireClient(b, { cmd = "leave" })
		local out = wait(100, function() return b.Parent == nil end)
		note(string.format("%s %s after %.1f s (Studio takes its time)", name, if out then "was gone" else "is STILL THERE", os.clock() - asked))
		if not out then
			failed[2] += 1
			note("NOT TESTED a player who leaves the server")
			return false
		end
		remote:FireClient(a, { cmd = "stop" })
		local ended = wait(10, function() return state().stage == "Results" end)
		local r = state().results
		check("the server goes on, and the one who stayed has won", ended and r ~= nil and r.why == "Left" and r.winner == a.UserId, if r then `{r.why}, winner {r.winner}` else `stage {state().stage}`)
		return ended
	end

	-- How many ornaments must be seen on a body: those that lie on sound cells only.
	local function holding(f: any): number
		local dress = if f.skin then Kit.get(f.kitName, f.skin).dress else nil
		local grid, count = f.character.structure.grid, 0
		for _, ornament in if dress then dress.ornaments else {} do
			count += if Dress.holds(ornament, function(idx: number): boolean
				return grid:isOccupied(idx) and buffer.readu8(grid.mark, idx) == 0
			end) then 1 else 0
		end
		return count
	end

	-- What the clients show against what the server has, while nobody can be hurt.
	-- onPieces: ornaments that must lie about on severed limbs and corpses, at least.
	local function compare(at: string, onPieces: number?)
		table.clear(shots)
		task.wait(1.5)
		all({ cmd = "snapshot" })
		local present = Players:GetPlayers()
		wait(8, function()
			for _, player in present do
				if not shots[player] then
					return false
				end
			end
			return true
		end)
		for _, player in present do
			local shot, wrong, seen = shots[player], {}, 0
			local ornaments, amiss = 0, {}
			if not shot then
				check(`{at}: {player.Name} answers`, false)
				continue
			end
			for _, f in arena.fighters do
				if f.status.alive and f.character.active then
					local theirs = shot.fighters[tostring(f.id)]
					seen += 1
					if not theirs or not theirs.alive or theirs.occupancy ~= buffer.tostring(Protocol.packOccupancy(f.character.structure.grid)) then
						table.insert(wrong, tostring(f.id))
					end
					if theirs and theirs.skin ~= (f.skin or "") then
						table.insert(amiss, `{f.id} wears "{theirs.skin}" and not "{f.skin or ""}"`)
					end
					local holds = holding(f)
					ornaments += holds
					if theirs and theirs.hung ~= holds then
						table.insert(amiss, `{f.id} shows {theirs.hung} of {holds}`)
					end
				end
			end
			check(`{at}: {player.Name} sees every body as it is`, #wrong == 0, `{seen} bodies{if #wrong > 0 then ", not " .. table.concat(wrong, ",") else ""}`)
			if ornaments > 0 or #amiss > 0 then
				check(`{at}: {player.Name} sees every ornament that still holds`, #amiss == 0,
					`{ornaments} on bodies, {shot.onPieces} on pieces{if #amiss > 0 then "; " .. table.concat(amiss, ", ") else ""}`)
			end
			if onPieces then
				local first = shots[present[1]]
				check(`{at}: {player.Name} sees ornaments on what came off`, shot.onPieces >= onPieces and first ~= nil and shot.onPieces == first.onPieces,
					`{shot.onPieces}, at least {onPieces}, the first client {first and first.onPieces}`)
			end
			check(`{at}: no errors at {player.Name}`, #shot.errors == 0, if #shot.errors > 0 then `{#shot.errors}, first: {shot.errors[1]}` else nil)
		end
	end

	-- Two who have nothing left but their feet: does one of them win, or does only the clock end it?
	local function bare(): boolean
		if not hall() or not meet(a, b, { kind = "open", mode = "Duel", format = "Three", open = true }) then
			return false
		end
		wait(15, function() return phase() == "Fight" end)
		for _, player in { a, b } do
			local f = binding:fighterOf(player)
			if f then
				Probe.cut(arena, f.id, "RightUpperArm")
				Probe.cut(arena, f.id, "LeftUpperArm")
			end
		end
		task.wait(1)
		near, taken = 0, 0
		all({ cmd = "fight" })
		local s0 = os.clock()
		local decided = wait(BARE, function() return phase() ~= "Fight" end)
		check("without arms a fight can still be won", decided, string.format("%s after %.0f s, %d kicks within reach, %d cells lost; %.2f and %.2f of the body left",
			if decided then "won" else "not won", os.clock() - s0, near, taken, binding:whole(a), binding:whole(b)))
		all({ cmd = "stop" })
		ask(b, { kind = "leave" })
		return wait(10, function() return state().stage == "Results" end)
	end

	-- In outfits: are they the same on both screens, whole, with an arm off and after a fight?
	local function dressed(): boolean
		if not hall() then
			return false
		end
		Probe.wear(binding, OUTFIT, LOOK)
		task.wait(1)
		if not meet(a, b, { kind = "open", mode = "Duel", format = "Three", open = true }) then
			return false
		end
		wait(15, function() return phase() == "Fight" end)
		local fa, fb = binding:fighterOf(a), binding:fighterOf(b)
		check("they fight in what they wear", fa ~= nil and fb ~= nil and fa.skin == OUTFIT and fb.skin == OUTFIT, `{fa and fa.skin}, {fb and fb.skin}`)
		compare("dressed, whole")
		if fb then
			Probe.cut(arena, fb.id, "LeftUpperArm")
		end
		compare("dressed, an arm off", 1) -- the bracer
		all({ cmd = "fight" })
		wait(12, function() return phase() ~= "Fight" end)
		all({ cmd = "stop" })
		if phase() == "Fight" and fb then
			Probe.cut(arena, fb.id, "Neck")
		end
		compare("dressed, one of them dead", 8)
		ask(b, { kind = "leave" })
		local over = wait(10, function() return state().stage == "Results" end)
		Probe.wear(binding)
		return over
	end

	-- One buys what can be bought: too dear, then with enough coins, then no second time; it is worn at once, and off again.
	local function buy(): boolean
		if not hall() then
			return false
		end
		local price = Catalogue.ITEMS[OUTFIT].price :: number
		local id, mine = a.UserId, purse:person(a.UserId)
		local function coins(): number
			return if mine.view and mine.view.coins then mine.view.coins.Arena or 0 else 0
		end
		-- What came of it: "done", or why not.
		local function told(what: any): string
			local n = #mine.answers
			task.wait(0.6) -- no faster than the counter listens
			remote:FireClient(a, { cmd = "shop", ask = what })
			wait(8, function() return #mine.answers > n end)
			local answer = mine.answers[n + 1]
			return if not answer then "no answer" elseif answer.kind ~= what.kind or answer.item ~= what.item then `an answer to {answer.kind} {answer.item}` else answer.why or "done"
		end
		if mine.view and mine.view.owned[OUTFIT] then
			failed[2] += 1
			note(`NOT TESTED a purchase: {a.Name} has {OUTFIT} from another time`)
		else
			local why = told({ kind = "buy", item = OUTFIT, seen = 1 })
			check("a price that nobody asks for is refused", why == "price", why)
			if coins() < price then
				why = told({ kind = "buy", item = OUTFIT, seen = price })
				check("too few coins are refused", why == "coins", `{why}, with {coins()} coins`)
				shop.accounts:put(id, { kind = "earn", id = "MatchSession:loan", currency = "Arena", coins = price })
				purse:moved(id, price)
				task.wait(1)
			end
			local before = coins()
			why = told({ kind = "buy", item = OUTFIT, seen = price })
			check(`{a.Name} buys {OUTFIT}`, why == "done" and coins() == before - price and mine.view ~= nil and mine.view.owned[OUTFIT] == true, `{why}; {before} coins before, {coins()} after, it costs {price}`)
			purse:moved(id, coins() - before)
			why = told({ kind = "buy", item = OUTFIT, seen = price })
			check("nobody pays twice", why == "owned" and coins() == before - price, `{why}, {coins()} coins`)
		end
		local why = told({ kind = "wear", slot = "Body", item = OUTFIT })
		wait(5, function()
			local f = binding:fighterOf(a)
			return f ~= nil and f.skin == OUTFIT
		end)
		local f = binding:fighterOf(a)
		check("it is worn in the hall", why == "done" and f ~= nil and f.status.alive and f.skin == OUTFIT, `{why}, {f and f.skin}`)
		compare("worn in the hall")
		why = told({ kind = "wear", slot = "Body", item = "" })
		check("it is taken off again", why == "done" and wait(5, function()
			local plain = binding:fighterOf(a)
			return plain ~= nil and plain.status.alive and plain.skin == nil
		end), why)
		return true
	end

	-- A place on the ground right before an edge with nothing beyond, looking over it; nil: this arena has none.
	local function brink(): CFrame?
		local on, solid = RaycastParams.new(), RaycastParams.new()
		on.FilterType, on.FilterDescendantsInstances, on.RespectCanCollide = Enum.RaycastFilterType.Include, arena.ground or {}, true
		solid.FilterType, solid.FilterDescendantsInstances, solid.RespectCanCollide = Enum.RaycastFilterType.Exclude, arena.walls, true
		solid.CollisionGroup = PlayerBinding.RIDE_GROUP
		local function floor(at: Vector3, deep: number): number?
			local hit = workspace:Raycast(at + Vector3.yAxis * 2, Vector3.yAxis * -(2 + deep), on)
			return if hit then hit.Position.Y else nil
		end
		for _, part in arena.ground or {} do
			if not part:IsA("BasePart") or part.CFrame.UpVector.Y < 0.999 then
				continue
			end
			for quarter = 0, 3 do
				local wide, long = part.Size.X, part.Size.Z
				if quarter % 2 == 1 then
					wide, long = long, wide
				end
				for share = -0.3, 0.31, 0.15 do
					local at = part.CFrame * CFrame.Angles(0, quarter * math.pi / 2, 0) * CFrame.new(share * wide, part.Size.Y / 2, BRINK - long / 2)
					local good = true
					for back = -8, 0 do
						local y = floor((at * CFrame.new(0, 0, -back)).Position, 1)
						good = good and y ~= nil and math.abs(y - at.Position.Y) < 0.1
					end
					for far = 2, 14 do
						good = good and floor((at * CFrame.new(0, 0, -far)).Position, 80) == nil
					end
					for _, x in { -1.5, 0, 1.5 } do
						for _, y in { 2, 4 } do
							good = good and workspace:Raycast((at * CFrame.new(x, y, 8)).Position, at.LookVector * 22, solid) == nil
						end
					end
					if good then
						return at
					end
				end
			end
		end
		return nil
	end

	local function edge(): boolean
		if not hall() or not meet(a, b, { kind = "open", mode = "FreeForAll", format = "Kills", open = true, hazards = false }, "Nexus") then
			return false
		end
		wait(15, function() return phase() == "Fight" end)
		local at = brink()
		if not at then
			failed[2] += 1
			note(`NOT TESTED a kick over an edge: {state().layout} has none`)
			return false
		end
		table.clear(falls)
		-- They stand up anew, one with the back to the edge, the other before them.
		local places_ = { [a] = at * CFrame.new(0, 0, 3), [b] = at * CFrame.Angles(0, math.pi, 0) } :: { [Player]: CFrame }
		local starts_ = binding.options.spawnFrame
		binding.options.spawnFrame = function(player: Player): CFrame
			return places_[player] or starts_(player)
		end
		for _, player in { a, b } do
			binding:respawn(player)
		end
		binding.options.spawnFrame = starts_
		task.wait(FreeForAll.SHIELD + 1.5)
		local fa, fb = binding:fighterOf(a), binding:fighterOf(b)
		local over = false
		if fa and fb then
			table.clear(seen)
			for _, player in { a, b } do
				remote:FireClient(player, { cmd = "fall", id = fb.id, seconds = 6 + 1.5 * KICKS })
			end
			for _ = 1, KICKS do
				remote:FireClient(a, { cmd = "act", what = "attack", move = "Kick" })
				over = wait(1.5, function()
					local action = fb.character.now.action
					return action ~= nil and action.move == "Falling"
				end)
				if over then
					break
				end
			end
		end
		if not check("a kick takes them over the edge", over, `in {state().layout}`) then
			return false
		end
		local fell = os.clock()
		local dead = wait(4, function() return not fb.status.alive end)
		check("the abyss has them, and it is the kicker's", dead and fb.fell ~= nil and fb.fell.what == "Abyss" and arena:culprit(fb) == fa,
			string.format("after %.2f s, by %s", os.clock() - fell, tostring(fb.fell and fb.fell.what)))
		wait(8, function() return falls[1] ~= nil and falls[1].back ~= nil end)
		local fall = falls[1]
		check("they are back in time", #falls == 1 and fall.who == b.Name and fall.back ~= nil and math.abs((fall.back or 0) - fall.at - FreeForAll.RETURN) < 1,
			if fall and fall.back then string.format("%s after %.1f s", fall.who, fall.back - fall.at) else `{#falls} falls`)
		local p, q = SessionModel.person(state(), a.UserId), SessionModel.person(state(), b.UserId)
		check("one kill and one fall are counted", p ~= nil and q ~= nil and p.kills == 1 and p.falls == 0 and q.kills == 0 and q.falls == 1,
			`{p and p.kills} and {q and q.falls}`)
		wait(6 + 1.5 * KICKS, function() return seen[a] ~= nil and seen[b] ~= nil end)
		for _, player in { a, b } do
			local s = seen[player]
			if not check(`{player.Name} answers`, s ~= nil) then
				continue
			end
			-- a window in the background may draw 15 frames a second
			check(`{player.Name} sees the fall`, s.falls and s.deep < -30 and s.up < 0.5,
				string.format("down to %.0f, %d frames, longest step %.1f, upwards %.2f, the camera between %.1f and %.1f over where they stood", s.deep, s.frames, s.step, s.up, s.low, s.high))
			check(`{player.Name}'s camera stays up`, s.low > -1.5, nil)
			local told = s.told[1]
			check(`{player.Name} is told of it once`, #s.told == 1 and told.edge == true and told.byId == a.UserId and told.id == b.UserId,
				if told then `{told.by} over the edge {told.name}` else "nothing")
		end
		ask(b, { kind = "leave" })
		local ended = wait(10, function() return state().stage == "Results" end)
		local r = state().results
		local mine: any = nil
		for _, line in if r then r.lines else {} do
			mine = if line.id == a.UserId then line else mine
		end
		check("no limb is counted", mine ~= nil and mine.limbs == 0 and mine.kills == 1, `{mine and mine.limbs} limbs, {mine and mine.kills} kills`)
		return ended
	end

	local parts = { run = run, shop = buy, duel = duel, left = left, bare = bare, dressed = dressed, edge = edge, free = free, gone = gone } :: { [string]: () -> boolean }
	for _, name in PARTS do
		if want[name] then
			local s0 = os.clock()
			parts[name]() -- whatever it leaves behind, the next one begins in the hall
			all({ cmd = "stop" })
			settle(name, if name == "run" then "Wave" else "Match")
			compare(name)
			note(string.format("-- %s: %.0f s", name, os.clock() - s0))
		end
	end

	if (want.duel or want.free or want.gone) and paid.Match == 0 then
		failed[2] += 1
		note("NOT TESTED a match that pays: in none of them both have wounded each other")
	end
	note(`paid for waves {paid.Wave}, for matches {paid.Match}`)
	check("nobody was hurt while nobody can be", #hurtWhileSafe == 0, if #hurtWhileSafe > 0 then `{#hurtWhileSafe} times, first {hurtWhileSafe[1]}` else nil)
	local late = {}
	local longest = 0
	for at, seconds in worst do
		longest = math.max(longest, seconds)
		table.insert(late, string.format("%s %.1f s", at, seconds))
	end
	if nearest < math.huge then
		check("before a fight everybody stays where they are, far from the others", strayed <= STAYS and nearest >= FARTHER,
			string.format("moved %.1f studs at most, never nearer than %.0f", strayed, nearest))
	end
	check("capsule and body stay together", longest < APART_FOR, string.format("longest apart: %s; farthest %.0f studs", if #late > 0 then table.concat(late, ", ") else "never", farthest))
	check("no errors on the server", #errors == 0, if #errors > 0 then `{#errors}, first: {errors[1]}` else nil)
	if stored > 0 then
		note(`the data store was asked {stored} times for nothing; nothing is saved here`)
	end
	table.sort(frames)
	if #frames > 0 then
		note(string.format("server frames in Fight, ms: p50 %.0f, p95 %.0f, p99 %.0f, longest %.0f (this computer may be busy with other things)",
			frames[math.ceil(#frames * 0.5)], frames[math.ceil(#frames * 0.95)], frames[math.ceil(#frames * 0.99)], frames[#frames]))
	end
	note("way: " .. table.concat(path, " > "))
end

return function(arena: any, binding: any, args: any, _: any, shop: any)
	local lines: { string } = {}
	local failed = { 0, 0 } -- failed, not tested
	local began, done = os.clock(), false
	local function finish(extra: string?)
		if done then
			return
		end
		done = true
		if extra then
			failed[1] += 1
			table.insert(lines, extra)
		end
		table.insert(lines, 1, string.format("%s: %d failed, %d not tested, matches between %d real clients, %.0f s",
			if failed[1] == 0 then "PASS" else "FAIL", failed[1], failed[2], args.clients or 2, os.clock() - began))
		StudioTestService:EndTest(table.concat(lines, "\n"))
	end
	task.delay(TIME_LIMIT, finish, `FAIL time limit of {TIME_LIMIT} s reached; checks after the last line did not run`)
	local ok, why = (xpcall :: any)(scenario, debug.traceback, arena, binding, args, shop, lines, failed)
	finish(if ok then nil else `FAIL the scenario itself broke; checks after the last line did not run: {why}`)
end
