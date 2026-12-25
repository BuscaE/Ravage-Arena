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

local function measure(probe: RemoteEvent, world: any, worldRemote: RemoteEvent, motionRemote: UnreliableRemoteEvent, seconds: number)
	local reliable, reliableBytes, packets, motionBytes = 0, 0, 0, 0
	local age, oldest = 0, 0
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
		oldest = math.max(oldest, late)
		first = first or packet.seq
		if not latest or Protocol.newer(packet.seq, latest) then
			latest = packet.seq
		end
	end)
	local kbps, samples = 0, 0
	local until_ = os.clock() + seconds
	while os.clock() < until_ do
		task.wait(0.5)
		kbps += Stats.DataReceiveKbps
		samples += 1
	end
	a:Disconnect()
	b:Disconnect()
	local bodies = {}
	for id, fighter in world.fighters do
		-- A fighter with no body on screen (dead) has nothing to compare.
		if fighter.view then
			bodies[tostring(id)] = buffer.tostring(Protocol.packOccupancy(fighter.grid))
		end
	end
	local expected = if first and latest then (latest - first) % 65536 + 1 else 0
	probe:FireServer({
		kbps = kbps / math.max(1, samples), reliable = reliable, reliableBytes = reliableBytes, packets = packets,
		motionBytes = motionBytes, lost = math.max(0, expected - packets), age = age / math.max(1, packets),
		oldest = oldest, bodies = bodies,
	})
end

export type Client = {
	world: any, worldRemote: RemoteEvent, motionRemote: UnreliableRemoteEvent, intentRemote: RemoteEvent,
	helloRemote: RemoteEvent, actions: any, sequence: () -> number,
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

	local mode = "idle"
	local aim, nextAttack, lowerGuard = 0, 0, math.huge
	local walkSpeed: number? = nil

	RunService:BindToRenderStep("CombatBot", Enum.RenderPriority.Camera.Value, function()
		local root, humanoid = capsule()
		if not root or not humanoid then
			return
		end
		if mode == "speed" then
			local a = os.clock() * 3
			humanoid.WalkSpeed = 36
			humanoid:Move(Vector3.new(math.cos(a), 0, math.sin(a)), false)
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
			if id ~= world.yourId and other.alive then
				local distance = (other.state.frame.Position - root.Position).Magnitude
				if distance < nearest then
					target, nearest = other.state.frame.Position, distance
				end
			end
		end
		if not target then
			humanoid:Move(Vector3.zero, false)
			return
		end
		local way = (target - root.Position) * Vector3.new(1, 0, 1)
		look(way, aim)
		humanoid:Move(if way.Magnitude > KEEP_DISTANCE then way.Unit else Vector3.zero, false)
		local now = os.clock()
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
			fighters[tostring(id)] = {
				alive = f.alive, occupancy = occupancy, missing = table.concat(missing, ","),
				weapon = f.state.weapon, hand = f.state.hand, corner = if f.view then f.corner else nil, poses = poses,
			}
		end
		local models, blades = {}, 0
		for _, child in world.options.parent:GetChildren() do
			local id = string.match(child.Name, "^Fighter_(%d+)$")
			if id then
				table.insert(models, id)
			elseif child.Name == "Blade" then
				blades += 1
			end
		end
		probe:FireServer({ kind = "snapshot", fighters = fighters, models = models, blades = blades, errors = errors })
	end

	probe.OnClientEvent:Connect(function(command: any)
		if type(command) == "number" then
			measure(probe, world, client.worldRemote, client.motionRemote, command)
		elseif command.cmd == "ready" then
			if capsule() and world.fighters[world.yourId] then
				probe:FireServer({ kind = "ready" })
			end
		elseif command.cmd == "fight" then
			mode = "fight"
		elseif command.cmd == "stop" then
			mode = "idle"
			lowerGuard = math.huge
			client.actions.guard(false)
		elseif command.cmd == "snapshot" then
			snapshot(command.sabotage == true)
		elseif command.cmd == "cheat" then
			mode = "idle"
			local claimed = cheats[command.what]()
			probe:FireServer({ kind = `done_{command.what}`, claimed = claimed })
		elseif command.cmd == "leave" then
			mode = "idle"
			local test: any = game:GetService("StudioTestService")
			-- Leave in the middle of a swing: ask for one until it shows, then go.
			for _ = 1, 20 do
				client.actions.attack("Slash")
				local own = world.fighters[world.yourId]
				if own and own.state.action and own.state.action.kind == "Attack" then
					break
				end
				task.wait(0.2)
			end
			task.wait(0.25)
			if test:CanLeaveTest() then
				test:LeaveTest()
			end
		end
	end)
end
