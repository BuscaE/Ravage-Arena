--!strict
-- Studio measurement of a running multiplayer session. In the server datamodel:
--     return game.ServerStorage.CombatProbe:Invoke(10)
-- Asks every client what it received over that many seconds and compares the occupancy of each fighter it shows with
-- the server's. Does nothing until required, and refuses to run outside Studio.
--     return game.ServerStorage.CombatProbe:Invoke("cut", <fighter id>, "RightThigh")
-- cuts a fighter through the middle of a bone and answers with everybody's condition; without a bone it only answers.
--     return game.ServerStorage.CombatProbe:Invoke("fell", <fighter id>)
-- fells a fighter for certain, whatever it is: by what it cannot live without. (A Colossus survives a cut through the neck.)
--     return game.ServerStorage.CombatProbe:Invoke("weaken", <fighter id>)
-- takes its armour, and as much off the front of its trunk and head that it lives, and the next blow or two there end it. Nobody is said to
-- have done it, so it counts for nobody.
--     return game.ServerStorage.CombatProbe:Invoke("charge", <fighter id>)
-- fills the ultimate meters of a fighter, or of everybody without an id, so that ultimates can be looked at.
--     return game.ServerStorage.CombatProbe:Invoke("bring", 8, "Ravager")
-- puts an opponent of that kind so many studs in front of the first player, looking at them; it belongs to no wave.
--     return game.ServerStorage.CombatProbe:Invoke("order", <fighter id>, "Seize")
-- has a fighter begin a move now, whatever its mind would do ("calm" keeps the minds quiet).
--     return game.ServerStorage.CombatProbe:Invoke("wear", "Sample", "SampleSword")
-- puts all players into this skin, each in a new body, and gives their weapon this look; without names out of both.
--     return game.ServerStorage.CombatProbe:Invoke("model", 6, "Sample")
-- puts a player's body in this skin so many studs in front of the first player. Nobody moves it, and it can be cut.
--     return game.ServerStorage.CombatProbe:Invoke("page", 20, "run-lost")
-- shows everybody a page of results with made-up numbers and coins for so many seconds (UnitTest/Sessions.PAGES; an unknown name
-- answers with all of them). Its buttons do nothing. "news": coins of a wave and who fell in the list at the right, in a match.
--     return game.ServerStorage.CombatProbe:Invoke("still", nil, "Slash")
-- every player makes this blow, and their picture stands still at the end of it, trail and all; with a number that many seconds
-- after it has begun. With a kind of blow (Protocol.IMPACTS: "Clash", "Sever" ...) instead of a move only its effect is shown,
-- beside the player's head ("Quake": on the ground beside their feet), 0.05 seconds old or as old as the number says. An ultimate
-- needs a full meter: "charge" first. Take the picture within fifteen seconds: then the
-- trail goes. Without anything it goes on.
--     return game.ServerStorage.CombatProbe:Invoke("blows")
-- begins to write down every blow of a hand as the server reckons it, and from the second call on answers with what has been written since.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)
local Census = require(ReplicatedStorage.VoxelNet.Census)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Integrity = require(ReplicatedStorage.VoxelCore.Integrity)
local VoxelGrid = require(ReplicatedStorage.VoxelCore.VoxelGrid)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)

local Probe = {}

local TIMEOUT = 8 -- seconds beyond the measurement
local CAUGHT_UP = 1 -- seconds: a client further behind is still loading, and would measure its backlog
local CATCH_UP_LIMIT = 60

-- Waits until every client receives motion less than a second old. Returns a line for each that never did.
local function catchUp(probe: RemoteEvent, players: { Player }): { string }
	local ages: { [Player]: number } = {}
	local listening = probe.OnServerEvent:Connect(function(player: Player, report: any)
		if type(report) == "table" and report.kind == "age" and type(report.age) == "number" then
			ages[player] = report.age
		end
	end)
	local behind: { [Player]: boolean } = {}
	for _, player in players do
		behind[player] = true
	end
	local till = os.clock() + CATCH_UP_LIMIT
	while next(behind) and os.clock() < till do
		for player in behind do
			if not player.Parent then
				behind[player] = nil
				continue
			end
			local age = ages[player]
			if age and age >= 0 and age < CAUGHT_UP then
				behind[player] = nil
			else
				probe:FireClient(player, { cmd = "age" })
			end
		end
		task.wait(1)
	end
	listening:Disconnect()
	local lines = {}
	for player in behind do
		local age = ages[player]
		table.insert(lines, `FAIL probe: {player.Name} NOT CAUGHT UP after {CATCH_UP_LIMIT} s, `
			.. (if age and age >= 0 then string.format("%.0f ms behind", age * 1000) else "no motion received"))
	end
	return lines
end

function Probe.charge(arena: any, id: number?): string
	local tell: ((fighter: any) -> ())? = arena.listener.vitals
	local names = {}
	for _, f in arena.fighters do
		if id == nil or f.id == id then
			for name, weapon in Weapons.all do
				if weapon.ultimate then
					f.vitals.meters[name] = 1
				end
			end
			if tell then
				tell(f)
			end
			table.insert(names, `{f.id} {f.character.kit.name}`)
		end
	end
	return `charged: {table.concat(names, ", ")}`
end

-- The way to every client's half of this.
local function clients(): RemoteEvent
	local net = ReplicatedStorage:FindFirstChild(Protocol.FOLDER) :: Instance
	local remote = net:FindFirstChild("Probe") :: RemoteEvent?
	if remote then
		return remote
	end
	local made = Instance.new("RemoteEvent")
	made.Name = "Probe"
	made.Parent = net
	task.wait(1) -- clients connect when it arrives
	return made
end

function Probe.page(seconds: number?, name: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	local Sessions = (require :: any)(game:GetService("ServerStorage").UnitTest.Sessions)
	local page = Sessions.PAGES[name or "alone"]
	local names = { "news" }
	for one in Sessions.PAGES do
		table.insert(names, one)
	end
	table.sort(names)
	if not page and name ~= "news" then
		return `there are: {table.concat(names, ", ")}`
	end
	local probe = clients()
	if page then
		local session = SessionModel.write(Sessions.results(page.mode, page.n, page.change))
		for _, player in Players:GetPlayers() do
			probe:FireClient(player, { cmd = "page", seconds = seconds or 20, session = session, me = 1, now = Sessions.NOW, rewards = page.rewards })
		end
		return `{name or "alone"} for {seconds or 20} s`
	end
	local stage = SessionModel.read((ReplicatedStorage:FindFirstChild(Protocol.FOLDER) :: Instance):GetAttributes()).stage
	for _, player in Players:GetPlayers() do
		local news = Sessions.news(player.UserId, player.DisplayName)
		probe:FireClient(player, { cmd = "page", rewards = news.rewards, fell = news.fell })
	end
	return if stage == "Match" then "three lines at the right, for four seconds" else `nothing to be seen: the list stands only in a match, and this is {stage}`
end

-- What the clients are told for a photograph.
function Probe.photograph(at: number?, what: string?): any
	if not what then
		return { cmd = "thaw" }
	elseif table.find(Protocol.IMPACTS, what) then
		return { cmd = "freeze", at = at, blow = what }
	end
	return { cmd = "freeze", at = at, move = what, own = true }
end

function Probe.still(at: number?, what: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	local probe = clients()
	local players = Players:GetPlayers()
	if not what then
		probe:FireAllClients(Probe.photograph(at, what))
		return "it goes on"
	end
	local lines: { string }, answered = {}, {}
	local listening = probe.OnServerEvent:Connect(function(player: Player, message: any)
		if type(message) == "table" and message.kind == "frozen" and not answered[player] then
			answered[player] = true
			table.insert(lines, `{player.Name}: ` .. (if message.at then string.format("stands still %.3f s into %s", message.at, what) else tostring(message.why)))
		end
	end)
	probe:FireAllClients(Probe.photograph(at, what))
	local limit = os.clock() + 14
	while #lines < #players and os.clock() < limit do
		task.wait(0.1)
	end
	listening:Disconnect()
	return if #lines > 0 then table.concat(lines, "\n") else "no client has answered"
end

function Probe.run(arena: any, seconds: number?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	local duration = seconds or 10
	local probe = clients()

	local replies: { [Player]: any } = {}
	-- Bodies change while the reply is in flight, so a client may match any state the server had recently.
	local seen: { [string]: { [string]: boolean } } = {}
	local function record()
		for _, f in if arena then arena.fighters else {} do
			if f.character.active then
				local id = tostring(f.id)
				seen[id] = seen[id] or {}
				seen[id][buffer.tostring(Protocol.packOccupancy(f.character.structure.grid))] = true
			end
		end
	end
	local sampling = RunService.Heartbeat:Connect(record)
	local listening = probe.OnServerEvent:Connect(function(player: Player, report: unknown)
		if type(report) == "table" and (report :: any).bodies then
			replies[player] = report
		end
	end)
	local players = Players:GetPlayers()
	local send, physics, samples = 0, 0, 0
	local received, physicsIn = 0, 0
	local hitch, hitchAt, sampled = 0, 0, os.clock()
	local beats = RunService.Heartbeat:Connect(function(dt: number)
		if dt > hitch then
			hitch, hitchAt = dt, os.clock() - sampled
		end
	end)
	local late = if arena then catchUp(probe, players) else {} -- no game, no motion to be behind on
	for _, player in players do
		probe:FireClient(player, duration)
	end
	local started = os.clock()
	local function waiting(): boolean
		for _, player in players do
			if player.Parent and not replies[player] then
				return true
			end
		end
		return false
	end
	while os.clock() - started < duration + TIMEOUT and (os.clock() - started < duration or waiting()) do
		task.wait(0.5)
		if os.clock() - started <= duration then
			send += Stats.DataSendKbps
			physics += Stats.PhysicsSendKbps
			received += Stats.DataReceiveKbps
			physicsIn += Stats.PhysicsReceiveKbps
			samples += 1
		end
	end
	sampling:Disconnect()
	listening:Disconnect()
	beats:Disconnect()

	local standing = 0
	for _, f in if arena then arena.fighters else {} do
		standing += if f.character.active then 1 else 0
	end
	local lines = {
		string.format("probe %.0f s: %d clients, %d standing fighters; server send %.1f, physics %.1f (Stats KB/s)",
			duration, #players, standing, send / math.max(1, samples), physics / math.max(1, samples)),
		string.format("server receive %.1f, physics in %.1f KB/s | longest server frame %.0f ms at +%.1f s | %s",
			received / math.max(1, samples), physicsIn / math.max(1, samples), hitch * 1000, hitchAt, Census()),
	}
	for _, player in players do
		local r = replies[player]
		if not r then
			table.insert(lines, `{player.Name}: NO REPLY`)
			continue
		end
		local matched, differ, shown = 0, {}, 0
		for id, bits in r.bodies do
			shown += 1
			if seen[id] and seen[id][bits] then
				matched += 1
			else
				table.insert(differ, id)
			end
		end
		table.insert(lines, `{player.Name}: physics receive {string.format("%.1f", r.physics)} KB/s | motion age p50 {string.format("%.0f", r.age50 * 1000)}, p95 {string.format("%.0f", r.age95 * 1000)} ms, oldest at +{string.format("%.1f", r.oldestAt)} s, longest gap {string.format("%.0f", r.gap * 1000)} ms | {r.census}`)
		table.insert(lines, string.format(
			"%s: receive %.1f KB/s | world %d msgs %.2f KB/s | motion %d pkts %.2f KB/s, lost %d, age %.0f ms (max %.0f) | bodies %d shown, %d match%s | %d frames, ms p50/p95/max: frame %.1f/%.1f/%.1f, ClientWorld %.2f/%.2f/%.2f",
			player.Name, r.kbps, r.reliable, r.reliableBytes / duration / 1024, r.packets, r.motionBytes / duration / 1024,
			r.lost, r.age * 1000, r.oldest * 1000, shown, matched,
			if #differ > 0 then " | MISMATCH ids " .. table.concat(differ, ",") else "",
			r.frames, r.frameMs[1], r.frameMs[2], r.frameMs[3], r.worldMs[1], r.worldMs[2], r.worldMs[3])
			-- Studio draws a window in the background at 15 fps.
			.. (if r.frameMs[1] > 55 then " (window throttled in the background: frame times are not the game's, ClientWorld times are)" else ""))
	end
	table.move(late, 1, #late, #lines + 1, lines)
	return table.concat(lines, "\n")
end

function Probe.bring(arena: any, director: any, studs: number, kind: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	for _, f in arena.fighters do
		if f.kitName == "Player" and f.status.alive then
			local frame = f.character.now.frame
			local at = frame.Position + frame.LookVector * studs
			local o = director:add({ kind = kind or "Gladiator", frame = CFrame.lookAt(at, frame.Position) })
			return `{o.fighter.id} {o.spawn.kind}`
		end
	end
	return "no player stands"
end

function Probe.wear(binding: any, skin: string?, look: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	local names, looks = {}, {}
	if look then
		looks[(require :: any)(ReplicatedStorage.VoxelCore.WeaponLooks:FindFirstChild(look)).weapon] = look
	end
	for _, player in Players:GetPlayers() do
		binding:dress(player, { skin = skin, looks = looks })
		binding:respawn(player)
		local f = binding:fighterOf(player)
		table.insert(names, `{player.Name}: {if f then f.skin or "plain" else "no body"}`)
	end
	return table.concat(names, ", ")
end

function Probe.model(arena: any, studs: number?, skin: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	for _, f in arena.fighters do
		if f.kitName == "Player" and f.status.alive then
			local frame = f.character.now.frame
			local at = frame.Position + frame.LookVector * (studs or 6)
			local m = arena:spawn({ kitName = "Player", skin = skin, frame = CFrame.lookAt(at, frame.Position), weapon = "Longsword" })
			return `{m.id} {m.skin or "plain"}`
		end
	end
	return "no player stands"
end

function Probe.order(arena: any, id: number?, move: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	for _, f in arena.fighters do
		if f.id == id then
			local ok, why = arena:request(f, { kind = "Attack", move = move, pitch = 0 })
			return if ok then "begun" else `not now: {why}`
		end
	end
	return "nobody of that number"
end

-- Whether a bone lies along Z, as the neck of a beast does, rather than upright.
local function lies(rig: any, bone: string): boolean
	local index = rig.index[bone]
	for _, b in rig.bones do
		if b.parent == index then
			local way: Vector3 = b.pivot - rig.bones[index].pivot
			return math.abs(way.Z) > math.abs(way.Y)
		end
	end
	return false
end

-- These cells of a body are destroyed at once, as by a blow.
local function strike(arena: any, f: any, cells: { number })
	local hits: any = { map = {}, at = {}, order = cells, duplicates = 0 }
	for _, idx in cells do
		hits.map[idx] = f.character.now.frame.RightVector * 20
	end
	local report = arena.world:cut(f.character.structure, hits, 255)
	if f.character.structure.status.alive then
		f.character:flinch(0, 1)
	end
	local damaged = arena.listener.damaged :: ((any, { number }, Vector3) -> ())?
	if damaged then
		damaged(f, report.cells, report.velocity)
	end
end

function Probe.fell(arena: any, id: number): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	for _, f in arena.fighters do
		if f.id == id and f.status.alive then
			local grid, least = f.character.structure.grid, nil :: { number }?
			for _, part in f.character.structure.body.plan.parts do -- the smallest of those: head or core rather than the whole trunk
				local cells: { number } = {}
				for _, idx in if part.kind == "Vital" then grid:occupied() else {} do
					if buffer.readu8(grid.region, idx) == part.region then
						table.insert(cells, idx)
					end
				end
				if #cells > 0 and (not least or #cells < #least) then
					least = cells
				end
			end
			strike(arena, f, assert(least, `nothing of {f.kitName} is vital`))
		end
	end
	return Probe.cut(arena)
end

type Cell = { idx: number, depth: number }
-- All armour, and the cells in front of what each vital part needs, but for this share of it.
local function surplus(c: any, left: number): { number }
	local grid, lying = c.structure.grid, lies(c.rig, "Neck")
	local cells: { number } = {}
	for _, idx in grid:occupied() do
		if buffer.readu8(grid.region, idx) >= VoxelGrid.PLATE then
			table.insert(cells, idx)
		end
	end
	for _, b in c.structure.body.bound do
		if b.part.kind == "Vital" then
			local own: { Cell } = {}
			for _, idx in grid:occupied() do
				if buffer.readu8(grid.region, idx) == b.part.region then
					local _, y, z = grid:coords(idx)
					table.insert(own, { idx = idx, depth = if lying then -y else z }) -- a beast is opened from above
				end
			end
			table.sort(own, function(x: Cell, y: Cell): boolean return if x.depth ~= y.depth then x.depth < y.depth else x.idx < y.idx end)
			for i = 1, #own - math.ceil((b.part.keep + left) * b.total) do
				table.insert(cells, own[i].idx)
			end
		end
	end
	return cells
end

local LEFT = { 0.01, 0.05, 0.1, 0.2, 0.3 } -- as little as it can live with: not every trunk still holds the legs when it is that thin
function Probe.weaken(arena: any, id: number): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	for _, f in arena.fighters do
		if f.id == id and f.status.alive then
			local s = f.character.structure
			for _, left in LEFT do
				local cells, trial = surplus(f.character, left), table.clone(s.grid)
				trial.state = buffer.create(buffer.len(s.grid.state))
				buffer.copy(trial.state, 0, s.grid.state)
				for _, idx in cells do
					buffer.writeu8(trial.state, idx, 2)
				end
				local status = Integrity.evaluate(s.body, trial)
				if status.alive and status.arms == f.status.arms and status.legs == f.status.legs then
					strike(arena, f, cells)
					break
				end
			end
		end
	end
	return Probe.cut(arena)
end

function Probe.cut(arena: any, id: number?, bone: string?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	local lines = {}
	for _, f in arena.fighters do
		local c = f.character
		local grid = c.structure.grid
		if f.id == id and bone then
			local cells: { number } = {}
			local low: number, high: number = math.huge, 0
			local lying = lies(c.rig, bone)
			local function along(idx: number): number -- how far along the bone
				local _, y, z = grid:coords(idx)
				return if lying then z else y
			end
			for _, idx in grid:occupied() do
				if buffer.readu8(grid.bone, idx) == c.rig.index[bone] then
					table.insert(cells, idx)
					local at = along(idx)
					low, high = math.min(low, at), math.max(high, at)
				end
			end
			local middle = math.floor((low :: number + high :: number) / 2)
			local hit: { number } = {}
			for _, idx in cells do
				if along(idx) == middle then
					table.insert(hit, idx)
				end
			end
			strike(arena, f, hit)
		end
		local s = c.structure.status or f.status
		local action = c.now.action
		table.insert(lines, `{f.id} {f.kitName} at {c.now.frame.Position}: alive {s.alive} {s.cause or ""}, {s.locomotion}, arms {s.arms}, legs {s.legs}, `
			.. `weapon {c.now.weapon}, action {action and action.kind} {action and action.move}, {grid.count} voxels, air {math.round(c.now.air * 100) / 100}`)
	end
	return table.concat(lines, "\n")
end

local written: { string }? = nil

function Probe.blows(arena: any): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	if written then
		local lines = table.concat(written, "\n")
		table.clear(written)
		return if lines == "" then "no blow" else lines
	end
	local log: { string } = {}
	written = log
	local seen: { [any]: { line: string, dealt: { string }, by: any } } = {} -- by the attack, until it is over
	local step = arena.step
	local function degrees(x: number?): number
		return math.round(math.deg(x or 0) * 10) / 10
	end
	arena.step = function(self: any, dt: number): any
		for _, f in self.fighters do
			local attack, action = f.character.attack, f.character.now.action
			if attack and not seen[attack] and action then
				local frame: CFrame = f.character.now.frame
				local line = `{f.kitName}{f.id} {f.skin or "plain"} {f.character.now.weapon} {f.looks[1] or "as forged"}: {action.move} pitch {degrees(action.pitch)}, late {math.round(f.rtt * 1000)} ms`
				for _, o in self.fighters do
					local way: Vector3 = o.character.now.frame.Position - frame.Position
					if o ~= f and way.Magnitude < 10 then
						local act, there = o.character.now.action, frame:VectorToObjectSpace(way)
						line ..= `; {o.kitName}{o.id} {math.round(way.Magnitude * 100) / 100} studs, {degrees(math.atan2(there.X, -there.Z))} to the right, `
							.. `turned {degrees(math.acos(math.clamp(-frame.LookVector:Dot(o.character.now.frame.LookVector), -1, 1)))} from facing, {act and act.kind or "stands"} {act and act.move or ""}`
					end
				end
				seen[attack] = { line = line, dealt = {}, by = f }
			end
		end
		local reports = step(self, dt)
		for _, r in reports do
			for attack, known in seen do
				if table.find(r.attacks, attack.id) then
					local on = nil
					for _, o in self.fighters do
						on = if o.character.structure.id == r.structure then o else on
					end
					local bones: { [string]: number } = {}
					local grid = on and on.character.structure.grid
					for _, idx in if grid then r.cells else {} do
						local name = (on.character.rig.bones[buffer.readu8(grid.bone, idx)] or { name = "?" }).name
						bones[name] = (bones[name] or 0) + 1
					end
					local where = {}
					for name, n in bones do
						table.insert(where, `{name} {n}`)
					end
					local marks = {}
					for _, m in r.marks do
						table.insert(marks, m.kind)
					end
					table.insert(known.dealt, `at {math.round((attack.elapsed or 0) * 100) / 100} s on {on and on.kitName}: {r.destroyed} gone, {r.cracked} cracked, {r.detached} come off ({table.concat(where, ", ")}; {table.concat(marks, " ")})`)
				end
			end
		end
		for attack, known in seen do
			if known.by.character.attack ~= attack then
				table.insert(log, known.line .. `\n    stopped at {attack.stoppedAt and math.round(attack.stoppedAt * 1000) / 1000}; ` .. (if #known.dealt > 0 then table.concat(known.dealt, "; ") else "nothing"))
				seen[attack] = nil
			end
		end
		return reports
	end
	return "every blow is written down from now on"
end

return Probe
