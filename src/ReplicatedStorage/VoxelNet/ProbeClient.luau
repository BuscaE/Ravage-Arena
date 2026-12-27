--!strict
-- Client half of Net.Probe and of the multiplayer test, loaded only in Studio when the server asks for it. Sent a
-- number, it counts what arrives for that many seconds and reports it with the occupancy of every fighter shown. Sent a
-- command, it plays: the bot moves the camera and the Humanoid and calls the handlers the keys call, so everything it
-- does crosses the network as a player's would. Only the cheat commands send what an honest client would not.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LogService = game:GetService("LogService")
local Stats = game:GetService("Stats")
local Protocol = require(script.Parent.Protocol)
local Census = require(script.Parent.Census)
local CounterModel = require(script.Parent.CounterModel)
local Feedback = require(script.Parent.Feedback)
local Still = require(script.Parent.Still)
local Weapons = require(script.Parent.Parent.VoxelCore.Weapons)
local SessionModel = require(script.Parent.SessionModel)

local function measure(probe: RemoteEvent, world: any, worldRemote: RemoteEvent, motionRemote: UnreliableRemoteEvent, seconds: number)
	local reliable, reliableBytes, packets, motionBytes = 0, 0, 0, 0
	local age, oldest, oldestAt, longestGap = 0, 0, 0, 0
	local ages: { number } = {}
	local begun = os.clock()
	local arrived: number? = nil
	local first: number?, latest: number? = nil, nil
	local a = worldRemote.OnClientEvent:Connect(function(payload: buffer)
		reliable += 1
		reliableBytes += buffer.len(payload)
	end)
	local b = motionRemote.OnClientEvent:Connect(function(payload: buffer)
		local packet = Protocol.decodeMotion(payload)
		if not packet then
			return
		end
		packets += 1
		motionBytes += buffer.len(payload)
		local late = workspace:GetServerTimeNow() - packet.time
		age += late
		table.insert(ages, late)
		if late > oldest then
			oldest, oldestAt = late, os.clock() - begun
		end
		if arrived then
			longestGap = math.max(longestGap, os.clock() - arrived)
		end
		arrived = os.clock()
		first = first or packet.seq
		if not latest or Protocol.newer(packet.seq, latest) then
			latest = packet.seq
		end
	end)
	-- Frame time, and the part of each frame spent inside ClientWorld (messages, own movement, posing and drawing).
	local frames: { number }, work: { number } = {}, {}
	local spent = 0
	local timed = { "receive", "motion", "moveOwn", "render" }
	for _, name in timed do
		local method = world[name]
		rawset(world, name, function(...)
			local began = os.clock()
			method(...)
			spent += os.clock() - began
		end)
	end
	local c = RunService.RenderStepped:Connect(function(dt: number)
		table.insert(frames, dt)
		table.insert(work, spent)
		spent = 0
	end)
	local function summary(list: { number }): { number }
		table.sort(list)
		local function at(q: number): number
			return 1000 * (list[math.max(1, math.ceil(#list * q))] or 0)
		end
		return { at(0.5), at(0.95), at(1) }
	end
	local kbps, physics, samples = 0, 0, 0
	local until_ = os.clock() + seconds
	while os.clock() < until_ do
		task.wait(0.5)
		kbps += Stats.DataReceiveKbps
		physics += Stats.PhysicsReceiveKbps
		samples += 1
	end
	a:Disconnect()
	b:Disconnect()
	c:Disconnect()
	for _, name in timed do
		rawset(world, name, nil) -- back to the class's methods
	end
	local bodies = {}
	for id, fighter in world.fighters do
		-- A fighter with no body on screen (dead) has nothing to compare.
		if fighter.view then
			bodies[tostring(id)] = buffer.tostring(Protocol.packOccupancy(fighter.grid))
		end
	end
	table.sort(ages)
	local expected = if first and latest then (latest - first) % 65536 + 1 else 0
	probe:FireServer({
		kbps = kbps / math.max(1, samples), reliable = reliable, reliableBytes = reliableBytes, packets = packets,
		motionBytes = motionBytes, lost = math.max(0, expected - packets), age = age / math.max(1, packets),
		oldest = oldest, bodies = bodies, physics = physics / math.max(1, samples), census = Census(),
		age50 = ages[math.ceil(#ages * 0.5)] or 0, age95 = ages[math.ceil(#ages * 0.95)] or 0, oldestAt = oldestAt, gap = longestGap, frames = #frames, frameMs = summary(frames), worldMs = summary(work),
	})
end

export type Client = {
	world: any, worldRemote: RemoteEvent, motionRemote: UnreliableRemoteEvent, intentRemote: RemoteEvent,
	helloRemote: RemoteEvent, actions: any, sequence: () -> number,
	pretend: (page: any) -> (), -- shows results or a list of who fell with made-up numbers
	feel: any, waves: any, roots: { Instance }, -- what a photograph has to stop, and where all that shines is
}

local KEEP_DISTANCE = 3.5 -- studs, within sword reach

return function(probe: RemoteEvent, client: Client)
	local player = Players.LocalPlayer
	local world = client.world
	local random = Random.new()
	local errors: { string } = {}
	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError or string.find(message, "server-only bodies replicated", 1, true) then
			table.insert(errors, message)
		end
	end)

	local function capsule(): (BasePart?, Humanoid?)
		local character = player.Character
		return (character and character:FindFirstChild("HumanoidRootPart")) :: BasePart?,
			character and character:FindFirstChildOfClass("Humanoid")
	end

	-- The camera is the bot's mouse: CombatClient turns the capsule to it and aims by it.
	local function look(direction: Vector3, aim: number)
		local camera = workspace.CurrentCamera
		local root = capsule()
		local flat = direction * Vector3.new(1, 0, 1)
		if not camera or not root or flat.Magnitude < 1e-3 then
			return
		end
		local elevation = math.rad(aim - 12) -- CombatClient adds 12 degrees
		local way = flat.Unit * math.cos(elevation) + Vector3.new(0, math.sin(elevation), 0)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAlong(root.Position - way * 12 + Vector3.new(0, 2, 0), way)
	end

	local side = 1 -- on which it goes round what is in its way
	-- Ground to step on a few studs that way, no deeper than a shelf or a crater.
	local footing = RaycastParams.new()
	footing.FilterType = Enum.RaycastFilterType.Exclude
	footing.RespectCanCollide = true
	local function ground(root: BasePart, way: Vector3): boolean
		local character = player.Character
		footing.FilterDescendantsInstances = if character then { character, world.options.parent } else {}
		return workspace:Raycast(root.Position + way * 3.5, Vector3.new(0, -9, 0), footing) ~= nil
	end
	-- That way, or the nearest one to it that does not end at an edge.
	local function sure(root: BasePart, way: Vector3): Vector3
		for _, turn in { 0, 35, 70, 105, 140 } do
			for _, hand in { side, -side } do
				local other = CFrame.Angles(0, hand * math.rad(turn), 0) * way
				if ground(root, other) then
					return other
				end
			end
		end
		return Vector3.zero
	end

	local frozen = 0 -- counts photographs, so that an old one does not go off in a new one
	local still: any = nil -- what shines in the one that is being taken (Still)
	-- What a photograph stops: the bodies, and with them the blows that are due, the trails, the waves, and every new spark.
	local stages: { { of: any, steps: { string } } } = {
		{ of = world, steps = { "render" } }, { of = client.feel, steps = { "frame" } }, { of = client.waves, steps = { "frame" } },
		{ of = client.feel.effects, steps = { "burst", "rays", "ring", "flash" } },
	}
	local function thaw()
		frozen += 1
		if still then
			still:release()
			still = nil
		end
		for _, stage in stages do
			for _, step in stage.steps do
				rawset(stage.of, step, nil)
			end
		end
	end
	local mode = "idle"
	local friends = false -- goes for those on its own side, whom no blow of it can harm, and for nobody else
	local aim, nextAttack, lowerGuard = 0, 0, math.huge
	-- Something stands between: whoever has not come nearer for a while goes round it.
	local closest, closerAt, roundTill = math.huge, 0, 0
	local walkSpeed: number? = nil
	-- A client that has its scripts and its fighter may still be starting and stalling for seconds. It is ready once
	-- Heartbeat has been coming steadily. Whether it draws is a separate question, counted and reported: a hidden window
	-- may not render at all, and then the bot is driven from Heartbeat so that the network path is still exercised.
	local steady = 0
	local renderStepped, heartbeats, renders, lastRender = 0, 0, world.renders, -math.huge

	local function rendering(): boolean
		return os.clock() - lastRender < 0.5
	end

	local function drive()
		local root, humanoid = capsule()
		if not root or not humanoid or mode == "speed" then
			return
		end
		local own = world.fighters[world.yourId]
		if mode ~= "fight" or not own or not own.alive then
			humanoid:Move(Vector3.zero, false)
			return
		end
		local target: Vector3? = nil
		local nearest = math.huge
		for id, other in world.fighters do
			-- The newest position received: the drawn one only moves when this client renders.
			local sample = other.samples[#other.samples]
			if id ~= world.yourId and other.alive and sample and (own.side ~= nil and other.side == own.side) == friends then
				local distance = (sample.pos - root.Position).Magnitude
				if distance < nearest then
					target, nearest = sample.pos, distance
				end
			end
		end
		if not target then
			humanoid:Move(Vector3.zero, false)
			return
		end
		local way = (target - root.Position) * Vector3.new(1, 0, 1)
		look(way, aim)
		if not rendering() and way.Magnitude > 1e-3 then
			root.CFrame = CFrame.lookAlong(root.Position, way.Unit) -- CombatClient's render loop would do this
		end
		local now = os.clock()
		if way.Magnitude < closest - 1 or way.Magnitude > closest + 8 or way.Magnitude < KEEP_DISTANCE + 1.5 then
			closest, closerAt = way.Magnitude, now
		elseif now - closerAt > 1.5 and now > roundTill then
			side = if random:NextNumber() < 0.5 then 1 else -1
			roundTill, closerAt = now + random:NextNumber(0.8, 1.6), now + 1
		end
		local step = if now < roundTill then CFrame.Angles(0, side * math.rad(80), 0) * way.Unit else way.Unit
		humanoid:Move(if way.Magnitude > KEEP_DISTANCE then sure(root, step) else Vector3.zero, false)
		if now > lowerGuard then
			lowerGuard = math.huge
			client.actions.guard(false)
		end
		if way.Magnitude < KEEP_DISTANCE + 1.5 and now > nextAttack then
			nextAttack = now + random:NextNumber(0.5, 0.9)
			aim = random:NextInteger(-35, 5)
			local roll = random:NextInteger(1, 10)
			if not own.state.weapon then
				client.actions.pickup()
				client.actions.attack("Kick")
			elseif roll == 1 then
				client.actions.guard(true)
				lowerGuard = now + 0.5
			elseif roll == 2 then
				client.actions.attack("Kick")
			else
				client.actions.attack(({ "Slash", "Backslash", "Chop" })[roll % 3 + 1])
				if roll == 3 then
					task.delay(0.08, client.actions.feint)
				end
			end
		end
	end

	local function race()
		local _, humanoid = capsule()
		if humanoid and mode == "speed" then
			local a = os.clock() * 3
			humanoid.WalkSpeed = 36
			humanoid:Move(Vector3.new(math.cos(a), 0, math.sin(a)), false)
		end
	end

	RunService.RenderStepped:Connect(function()
		renderStepped += 1
		lastRender = os.clock()
	end)
	-- After the control scripts, who ask for standing still in every frame because nobody is at the keyboard, and before
	-- the Mover, which takes the wish and moves the capsule.
	RunService:BindToRenderStep("CombatBot", Enum.RenderPriority.Input.Value + 1, drive)
	-- The cheat goes past the Mover and has the last word on the capsule.
	RunService:BindToRenderStep("CombatCheat", Enum.RenderPriority.Camera.Value, race)
	RunService.Heartbeat:Connect(function(dt: number)
		heartbeats += 1
		steady = if dt < 0.5 then steady + 1 else 0
		if not rendering() then
			drive()
			race()
		end
	end)

	local function intent(seq: number): buffer
		return Protocol.encodeIntent({ seq = seq, kind = "Attack", move = 1, pitch = 0 })
	end

	local cheats: { [string]: () -> number? } = {
		garbage = function()
			local remote = client.intentRemote
			remote:FireServer()
			remote:FireServer("attack")
			remote:FireServer(12)
			remote:FireServer({ kind = "Attack" })
			remote:FireServer(buffer.create(0))
			remote:FireServer(buffer.create(60000))
			for _ = 1, 20 do
				local junk = intent(client.sequence())
				buffer.writeu8(junk, 2, 200) -- no such kind
				remote:FireServer(junk, junk)
			end
			client.helloRemote:FireServer("hello")
			client.helloRemote:FireServer(buffer.create(5000))
			return nil
		end,
		flood = function()
			for _ = 1, 30 do
				for _ = 1, 10 do
					client.intentRemote:FireServer(intent(client.sequence()))
				end
				task.wait(1 / 30)
			end
			return nil
		end,
		replay = function()
			local old = client.sequence()
			local same = intent(client.sequence())
			for _ = 1, 6 do
				client.intentRemote:FireServer(same)
			end
			client.intentRemote:FireServer(intent(old))
			return nil
		end,
		teleport = function()
			local root = capsule()
			if not root then
				return 0
			end
			local before = root.Position
			root.CFrame += Vector3.new(100, 0, 0)
			local moved = (root.Position - before).Magnitude
			task.wait(1.5)
			return moved
		end,
		speed = function()
			local root, humanoid = capsule()
			if not root or not humanoid then
				return 0
			end
			walkSpeed = humanoid.WalkSpeed
			mode = "speed"
			local fastest = 0
			local last, at = root.Position, os.clock()
			for _ = 1, 12 do
				task.wait(0.25)
				local now = os.clock()
				fastest = math.max(fastest, ((root.Position - last) * Vector3.new(1, 0, 1)).Magnitude / (now - at))
				last, at = root.Position, now
			end
			mode = "idle"
			humanoid.WalkSpeed = walkSpeed :: number
			return fastest
		end,
		dead = function()
			for _ = 1, 6 do
				client.intentRemote:FireServer(intent(client.sequence()))
				task.wait(0.15)
			end
			return nil
		end,
	}

	local function snapshot(sabotage: boolean)
		local fighters = {}
		for id, f in world.fighters do
			local missing = {}
			for name, gone in f.state.missing or {} do
				if gone then
					table.insert(missing, name)
				end
			end
			table.sort(missing)
			local occupancy = buffer.tostring(Protocol.packOccupancy(f.grid))
			if sabotage then
				sabotage = false
				occupancy = string.char(bit32.bxor(string.byte(occupancy, 1), 1)) .. string.sub(occupancy, 2)
			end
			local poses = {}
			for bone, pose in f.poses do
				poses[tostring(bone)] = pose
			end
			local hung = 0
			for _ in if f.adorn then f.adorn.hung else {} do
				hung += 1
			end
			fighters[tostring(id)] = {
				alive = f.alive, occupancy = occupancy, missing = table.concat(missing, ","),
				weapon = f.state.weapon, hand = f.state.hand, corner = if f.view then f.corner else nil, poses = poses,
				clock = f.state.time, own = id == world.yourId, hung = hung, skin = f.kit.skin or "",
			}
		end
		local models, blades = {}, 0
		for _, child in world.options.parent:GetChildren() do
			local id = string.match(child.Name, "^Fighter_(%d+)$")
			if id then
				table.insert(models, id)
			elseif child.Name == "Weapon" then
				blades += 1
			end
		end
		local beside = world.options.parent.Parent -- the client keeps what hangs on pieces beside the bodies
		local onPieces = beside and beside:FindFirstChild("Ornaments")
		probe:FireServer({
			kind = "snapshot", at = world.now, fighters = fighters, models = models, blades = blades, errors = errors,
			onPieces = if onPieces then #onPieces:GetChildren() else 0,
			-- Since the last snapshot.
			renderStepped = renderStepped, heartbeats = heartbeats, renders = world.renders - renders,
			frameAge = math.min(os.clock() - lastRender, 1e6),
		})
		renderStepped, heartbeats, renders = 0, 0, world.renders
	end

	local sessionRemote = (probe.Parent :: Instance):FindFirstChild(SessionModel.REMOTE) :: RemoteEvent?
	if sessionRemote then
		sessionRemote.OnClientEvent:Connect(function(answer: any)
			if type(answer) == "table" and answer.refused then
				probe:FireServer({ kind = "refused", what = answer.refused, why = answer.why })
			end
		end)
	end

	local shopRemote, shopHeard = (probe.Parent :: Instance):FindFirstChild(CounterModel.REMOTE) :: RemoteEvent?, false

	probe.OnClientEvent:Connect(function(command: any)
		if type(command) == "number" then
			measure(probe, world, client.worldRemote, client.motionRemote, command)
		elseif command.cmd == "ready" then
			if capsule() and world.fighters[world.yourId] and steady >= 60 then
				probe:FireServer({ kind = "ready" })
			end
		elseif command.cmd == "age" then
			-- How far behind the server this client is: the oldest motion packet of the next half second.
			local oldest = -1
			local connection = client.motionRemote.OnClientEvent:Connect(function(payload: buffer)
				local packet = Protocol.decodeMotion(payload)
				if packet then
					oldest = math.max(oldest, workspace:GetServerTimeNow() - packet.time, 0)
				end
			end)
			task.wait(0.5)
			connection:Disconnect()
			probe:FireServer({ kind = "age", age = oldest })
		elseif command.cmd == "connected" then
			-- For the control run, which has no fighter to be ready with.
			if steady >= 60 then
				probe:FireServer({ kind = "connected" })
			end
		elseif command.cmd == "watch" then
			-- Stand still and look at a place, so that what happens there is drawn.
			mode = "idle"
			local camera = workspace.CurrentCamera
			if camera then
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = CFrame.lookAt(command.at + Vector3.new(0, 18, 30), command.at)
			end
		elseif command.cmd == "freeze" then
			-- The picture stands still at one moment, for a photograph, with everything that shines. When fighter `id` is `at`
			-- seconds into `move`; `own`: this client makes that move itself, and without `at` it is the end of the blow. Or
			-- `at` seconds after a blow of the kind `blow`, which is only shown here, in front of this fighter, and harms
			-- nobody. Or just after `at` seconds. The game goes on behind it. "thaw" lets it run again.
			thaw()
			local mine, began, struck = frozen, os.clock(), false
			local shines = Still.new(client.roots)
			still = shines
			local id = if command.own then world.yourId else command.id
			local connection: RBXScriptConnection
			connection = RunService.RenderStepped:Connect(function()
				if mine ~= frozen then
					connection:Disconnect()
					return
				end
				local now = os.clock()
				shines:frame(now)
				if shines.since then
					return
				elseif now > began + 12 then
					thaw()
					probe:FireServer({ kind = "frozen", why = "it did not come to it" })
					return
				end
				local f = if id then world.fighters[id] else nil
				if not struck and now > began + 0.5 then -- by then every trail is known
					struck = true
					if command.own then
						client.actions.attack(command.move)
					elseif command.blow then
						local own = world.fighters[world.yourId]
						local at = if own then own.state.frame else CFrame.identity
						began = now
						local seen = client.feel.seen
						client.feel.seen = Feedback.seen() -- or the second picture would be of a blow that it has shown already
						client.feel:blow({ type = "impact", kind = command.blow, stamp = 0, point = at * Vector3.new(0, 3, -3.5), direction = at.RightVector, power = 1,
							by = world.yourId, on = world.yourId, swing = -1, weapon = own and own.state.weapon })
						client.feel.seen = seen
					end
				end
				local action = f and f.state.action
				local due: boolean
				if command.move then
					local weapon = action and Weapons.all[action.weapon]
					due = action ~= nil and action.move == command.move and f.state.actionT >= (command.at or action.startup + (if weapon then weapon.moves[action.move].active else 0))
				elseif command.blow then
					due = struck and now - began >= (command.at or 0.05)
				else
					due = now - began >= (command.at or 0)
				end
				if due then
					shines:hold(now)
					for _, stage in stages do
						for _, step in stage.steps do
							rawset(stage.of, step, function() end)
						end
					end
					probe:FireServer({ kind = "frozen", at = if command.move then f.state.actionT else now - began })
				end
			end)
		elseif command.cmd == "thaw" then
			thaw()
		elseif command.cmd == "page" then
			client.pretend(command)
		elseif command.cmd == "ask" then
			(sessionRemote :: RemoteEvent):FireServer(command.ask)
		elseif command.cmd == "shop" then
			-- An ask of the shop; from the first one on whatever it tells this client is passed on.
			local shop = shopRemote :: RemoteEvent
			if not shopHeard then
				shopHeard = true
				shop.OnClientEvent:Connect(function(message: any)
					probe:FireServer({ kind = "shop", told = message })
				end)
			end
			shop:FireServer(command.ask)
		elseif command.cmd == "fight" then
			mode, friends = "fight", command.friends == true
		elseif command.cmd == "stop" then
			mode = "idle"
			lowerGuard = math.huge
			client.actions.guard(false)
		elseif command.cmd == "act" then
			client.actions[command.what](command.move)
		elseif command.cmd == "fall" then
			-- How it looks here when fighter `id` goes over an edge, and what is said about it.
			mode = "idle"
			local frames, deep, up, step, low, high, falls = 0, 0, 0, 0, math.huge, -math.huge, false
			local from: number?, last: number? = nil, nil
			local told: { any } = {}
			local news = if sessionRemote then sessionRemote.OnClientEvent:Connect(function(message: any)
				if type(message) == "table" and message.fell then
					table.insert(told, message.fell)
				end
			end) else nil
			local till = os.clock() + command.seconds
			while os.clock() < till do
				RunService.PreRender:Wait()
				task.wait() -- after everything of this frame has been drawn
				local f, camera = world.fighters[command.id], workspace.CurrentCamera
				if not f or not f.alive or not camera then
					continue
				end
				local y = f.state.frame.Position.Y + math.max(0, f.state.air)
				local ground = from or y
				from = ground
				if last then
					up, step = math.max(up, y - last), math.max(step, last - y)
				end
				last = y
				deep = math.min(deep, y - ground)
				falls = falls or (f.state.action ~= nil and f.state.action.move == "Falling")
				frames += if y < ground - 0.5 then 1 else 0
				low, high = math.min(low, camera.CFrame.Position.Y - ground), math.max(high, camera.CFrame.Position.Y - ground)
			end
			if news then
				news:Disconnect()
			end
			probe:FireServer({ kind = "fall", frames = frames, deep = deep, up = up, step = step, low = low, high = high, falls = falls, told = told })
		elseif command.cmd == "draw" then
			client.actions.draw(command.place)
		elseif command.cmd == "ride" then
			-- One roll or ultimate from standing, and where the capsule and the body on this screen went.
			mode = "idle"
			look(command.toward, 0)
			task.wait(0.4)
			local capsules, shown = {}, {}
			local began, slowest = os.clock(), 0
			client.actions[command.what]()
			repeat
				local root = capsule()
				local own = world.fighters[world.yourId]
				if root then
					table.insert(capsules, { t = os.clock() - began, p = root.Position })
				end
				if own then
					table.insert(shown, { t = os.clock() - began, p = own.state.frame.Position, clock = workspace:GetServerTimeNow() })
				end
				slowest = math.max(slowest, RunService.Heartbeat:Wait())
			until os.clock() - began > command.seconds
			probe:FireServer({ kind = "ride", capsules = capsules, shown = shown, slowest = slowest })
		elseif command.cmd == "film" then
			-- Where some bodies are on this screen, frame by frame, and when a piece of the arena is gone from it. dash: the player
			-- does their ultimate meanwhile; toward: where they look, nil: this screen only watches.
			mode = "idle"
			if command.toward then
				look(command.toward, 0)
			end
			local bodies: { [string]: { any } } = {}
			for _, id in command.ids do
				bodies[tostring(id)] = {}
			end
			local began, drawn = os.clock(), world.renders
			local gone: number? = nil
			local pressed = not command.dash
			repeat
				local now = workspace:GetServerTimeNow()
				if not pressed and os.clock() - began > 0.4 then
					pressed = true
					client.actions.ultimate()
				end
				for _, id in command.ids do
					local f = world.fighters[id]
					if f and f.view then
						local s = f.state
						table.insert(bodies[tostring(id)], { clock = now, t = s.time, p = s.frame.Position + Vector3.yAxis * s.air, move = s.action and s.action.move })
					end
				end
				if command.piece and not gone and not command.piece:IsDescendantOf(workspace) then
					gone = now
				end
				RunService.Heartbeat:Wait()
			until os.clock() - began > command.seconds
			probe:FireServer({ kind = "film", own = world.yourId, bodies = bodies, gone = gone, lacked = command.piece == nil, drawn = world.renders - drawn })
		elseif command.cmd == "snapshot" then
			snapshot(command.sabotage == true)
		elseif command.cmd == "cheat" then
			mode = "idle"
			local claimed = cheats[command.what]()
			probe:FireServer({ kind = `done_{command.what}`, claimed = claimed })
		elseif command.cmd == "leave" then
			mode = "idle"
			local root = capsule()
			if root then
				look(root.CFrame.LookVector, 0) -- level, so that no swing meets the floor
			end
			local test: any = game:GetService("StudioTestService")
			-- Leave in the middle of a swing. Swings are asked for without pause, so that one chains into the next and the
			-- fighter is still swinging however long the disconnect takes; go once the server has confirmed one (a
			-- predicted swing has id 0).
			local swinging = true
			task.spawn(function()
				local n = 0
				while swinging do
					n += 1
					client.actions.attack(if n % 2 == 0 then "Slash" else "Backslash")
					task.wait(0.15)
				end
			end)
			local confirmed = false
			local till = os.clock() + 6
			repeat
				RunService.Heartbeat:Wait()
				local own = world.fighters[world.yourId]
				local action = own and own.state.action
				confirmed = action ~= nil and action.kind == "Attack" and action.id ~= 0
			until confirmed or os.clock() > till
			local can: boolean = test:CanLeaveTest()
			probe:FireServer({ kind = "leaving", confirmed = confirmed, canLeave = can })
			if can then
				task.wait(0.5) -- on a bad line, leaving at once could take the message with it
				local left, why = pcall(function()
					test:LeaveTest()
				end)
				if not left then
					swinging = false
					probe:FireServer({ kind = "leaveError", why = tostring(why) })
				end
			else
				swinging = false
			end
		end
	end)
end
