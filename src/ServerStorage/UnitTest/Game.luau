--!nocheck
-- One player with the real client script against the real server script, over a connection that is late, uneven and loses
-- things. For tests outside Studio (`here` = t.here of the local runner). The capsule exists twice, as in the engine: the
-- client moves its own, and the server sees where that was, handed on as Roblox does it, a moment later than a message.

local CollectionService = game:GetService("CollectionService")
local Breach = require(game:GetService("ReplicatedStorage").VoxelNet.Breach)
local Shoulder = require(game:GetService("ReplicatedStorage").VoxelNet.Shoulder)

local Game = {}

local FRAME = 1 / 60
local REPORT = 2 -- frames between two reports of where the capsule is
local BUFFER = 0.06 -- seconds for which the engine holds reports back to draw an even way through them: measured in Studio
Game.CENTRE = Vector3.new(0, 20, 120) -- of the arena, on the ground
Game.FLOOR = { CFrame = CFrame.new(0, 19.5, 120), Size = Vector3.new(80, 1, 80) }

-- link: { up, down: seconds one way; jitter: seconds a packet may take longer; loss: share of the packets that get lost;
-- waves: the game brings its opponents, an Endless run; auto: another match (CombatServer, Auto); arena: it is played in the
-- arena, else on a floor with nothing on it; layout: which one, nil: the Old Ring; false: whatever is chosen }
function Game.new(here, link)
	link = link or {}
	local up, down, jitter, loss = link.up or 0, link.down or 0, link.jitter or 0, link.loss or 0
	local random = Random.new(link.seed or 7)
	local clock = 0
	workspace.Gravity = 196.2
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom -- all tests have the same one, and the last may have ended while it was held
	workspace:SetAttribute("PlainFloor", not link.arena)
	workspace:SetAttribute("Layout", if link.layout == nil then "OldRing" else link.layout or nil)
	workspace:SetAttribute("Auto", link.auto or (if link.waves then "Endless" else "Free")) -- a test brings its own opponents
	if not link.arena then table.insert(here.walls, Game.FLOOR) end

	-- What is on its way in one direction. Whatever must arrive does so in order, and a lost packet of it is sent again.
	local function wire(delay)
		local list, last, count = {}, 0, 0
		local W = {}
		function W.send(run, sure)
			local at = clock + delay + random:NextNumber(0, 1) * jitter
			if random:NextNumber(0, 1) < loss then
				if not sure then return end
				at += up + down + 0.03
			end
			if sure then at = math.max(at, last); last = at end
			count += 1
			table.insert(list, { at = at, order = count, run = run })
		end
		function W.arrive()
			table.sort(list, function(a, b) return if a.at == b.at then a.order < b.order else a.at < b.at end)
			while list[1] and list[1].at <= clock + 1e-9 do table.remove(list, 1).run() end
		end
		return W
	end
	local out, back = wire(up), wire(down)

	local C
	local player = { Name = "me", DisplayName = "me", UserId = 1, Presence = Enum.PlayerPresence.Connected, GetNetworkPing = function() return up + down end }
	local early = {} -- what the server says before the client script runs
	local G = here.serve(function(remote, to, payload)
		if to ~= player then return end -- somebody else a test lets join, who has no screen
		back.send(function()
			if C then C.receive(remote, payload) else table.insert(early, { remote, payload }) end
		end, remote ~= "Motion")
	end)
	local P = { game = G, arena = G.arena, player = player, wish = Vector3.zero, yaw = 0, zoom = 13, puts = 0, link = link }

	-- The two capsules.
	local seen = nil -- the last capsule the client has drawn a frame with
	local mine = nil -- which of the server's capsules the client has by now: until it hears of a new one it reports the last
	local known, reports, set, frames, era = nil, {}, nil, 0, 0 -- era: reports from before a test moved the body are void
	local function part(model) return model and model:FindFirstChild("HumanoidRootPart") end
	local function follow() -- the server's capsule goes where the client's was
		local root = part(player.Character)
		if not root or #reports == 0 or player.Character ~= known then return end -- they were about the last one
		local at = clock - up - BUFFER
		while reports[2] and reports[2].at <= at do table.remove(reports, 1) end
		local a, b = reports[1], reports[2]
		local frame = if b and at > a.at then a.frame:Lerp(b.frame, math.clamp((at - a.at) / (b.at - a.at), 0, 1)) else a.frame
		root.CFrame, set = frame, frame
	end
	local function hand() -- a new body, or one that was put somewhere, on its way to the client
		local model = player.Character
		if model ~= known then
			known, set = model, nil
			table.clear(reports)
			local copy = model and model:Clone()
			if copy then copy:FindFirstChildOfClass("Humanoid").CameraOffset = Vector3.zero end -- the runner knows no default
			back.send(function()
				if C.character then C.character:Destroy() end
				C.character, mine = copy, model
				if copy then copy.Parent = workspace end
			end, true)
			return
		end
		local root = part(model)
		if root and set and (root.CFrame.Position - set.Position).Magnitude > 1e-3 then
			local frame = root.CFrame
			P.puts += 1
			if P.put then P.put(P.bound().guard) end
			set = frame
			back.send(function()
				if part(C.character) then part(C.character).CFrame = frame end
			end, true)
		end
	end

	-- The barricades on the client's screen are copies: they come and go as late as every message, and what the client does to one
	-- the server does not hear of.
	local standing, copies = {}, {} -- by barricade: the model the server has, and the solid part on the screen
	local function replicate()
		for _, b in if G.place then G.place.barricades else {} do
			if standing[b] ~= b.model then
				standing[b] = b.model
				local up_, box = b.model ~= nil, b.solid.box
				back.send(function()
					local copy = nil
					if up_ then
						copy = Instance.new("Part")
						copy.CFrame, copy.Size, copy.CanCollide = box.at, box.size, true
						copy.Parent = P.screen
					end
					if copies[b] then copies[b]:Destroy() end
					copies[b] = copy
				end, true)
			end
		end
	end
	P.screen = Instance.new("Folder")
	function P.shows(b) return copies[b] ~= nil end
	local function onScreen(run)
		local tagged, added = CollectionService.GetTagged, 0
		here.screen.lacks = function(p)
			local there, own = pcall(p.HasTag, p, Breach.TAG)
			return own or not there -- the runner may still know a part that has been destroyed since
		end
		CollectionService.GetTagged = function(self, tag)
			if tag ~= Breach.TAG then return tagged(self, tag) end
			local list = {}
			for _, copy in copies do table.insert(list, copy) end
			return list
		end
		for _, copy in copies do
			if copy.CanCollide then table.insert(here.walls, copy); added += 1 end
		end
		run()
		for _ = 1, added do table.remove(here.walls) end
		CollectionService.GetTagged, here.screen.lacks = tagged, nil
	end

	-- One frame everywhere. P.wish: where the player wants to walk (world); P.yaw: where the camera looks, 0 = -Z.
	-- seconds: of a machine that hangs, 1/60 otherwise.
	local hangs, since = 0, 0 -- how long the server still hangs, and how long it has
	-- Only the server hangs from now on, for so long: time and the screen go on, it hears and sends nothing, and then has one long frame.
	function P.hang(length) hangs, since = length, 0 end
	function P.step(seconds)
		seconds = seconds or FRAME
		frames += 1
		if hangs > seconds + 1e-6 then
			hangs -= seconds; since += seconds
			G.idle(seconds); clock += seconds
		else
			out.arrive(); follow()
			G.step(seconds, since + seconds); clock += seconds
			hangs, since = 0, 0
			hand(); replicate()
		end
		C.changed(); back.arrive()
		-- the engine's camera script: behind the point over the shoulder, or behind a part it is given to look at, without what it does at walls
		local look = CFrame.Angles(0, P.yaw, 0) * CFrame.Angles(math.rad(-Shoulder.TILT), 0, 0)
		local own = part(C.character)
		local humanoid = own and C.character:FindFirstChildOfClass("Humanoid")
		local focus = if own then own.CFrame.Position + Vector3.new(0, 1.5, 0) + own.CFrame:VectorToWorldSpace(humanoid.CameraOffset) else Game.CENTRE
		local subject = C.camera.CameraSubject
		if subject and subject:IsA("BasePart") then focus = subject.CFrame.Position end
		if C.camera.CameraType ~= Enum.CameraType.Scriptable then -- one that something else holds it leaves alone
			C.camera.CameraType, C.camera.Focus = Enum.CameraType.Custom, CFrame.new(focus)
			C.camera.CFrame = look + (focus - look.LookVector * P.zoom)
		end
		onScreen(function() C.frame(seconds, P.wish) end)
		if C.character ~= seen then -- with a new body the client turns the camera, and the camera script goes on from there
			seen = C.character
			P.yaw = math.atan2(-C.camera.CFrame.LookVector.X, -C.camera.CFrame.LookVector.Z)
		end
		if frames % REPORT == 0 and part(C.character) then
			local model, frame, at, then_ = mine, part(C.character).CFrame, clock, era
			out.send(function()
				if model ~= known or then_ ~= era then return end
				table.insert(reports, { at = at, frame = frame })
				table.sort(reports, function(a, b) return a.at < b.at end)
			end, false)
		end
		if P.each then P.each() end
	end
	function P.run(seconds, until_)
		for _ = 1, math.round(seconds / FRAME) do
			P.step()
			if until_ and until_() then return true end
		end
		return until_ == nil
	end
	-- The own fighter, on the server and on the screen.
	function P.fighter()
		for _, f in P.arena.fighters do
			if f.id == C.world.yourId then return f end
		end
		return nil
	end
	function P.bound() return G.binding.bound[player] end
	function P.own() return C.world.fighters[C.world.yourId] end
	-- The own body stands in the middle again, whole and at rest, looking along yaw.
	function P.place(at, yaw)
		P.wish, P.yaw = Vector3.zero, yaw or 0
		-- after a respawn: until the client has the new body as well
		P.run(5, function() return P.fighter() ~= nil and P.fighter() == P.bound().fighter and P.fighter().status.alive and C.character ~= nil and known == player.Character end)
		P.run(0.3)
		part(C.character).CFrame = CFrame.new(Game.CENTRE + (at or Vector3.zero) + Vector3.new(0, 3, 0)) * CFrame.Angles(0, P.yaw, 0)
		part(C.character).AssemblyLinearVelocity = Vector3.zero
		table.clear(reports)
		era += 1
		part(player.Character).CFrame = part(C.character).CFrame
		set = part(player.Character).CFrame
		P.bound().guard:reset(set.Position, clock)
		local there = Game.CENTRE + (at or Vector3.zero)
		P.run(5, function() return (P.fighter().character.now.frame.Position - there).Magnitude < 0.05 end) -- it may have to walk
		P.run(0.4)
	end
	function P.now() return clock end
	function P.stop() G.stop(); table.clear(here.walls); workspace:SetAttribute("Auto", nil) end

	if link.probe then -- as if Net.Probe had made it: the runner has no ChildAdded
		local remote = Instance.new("RemoteEvent")
		remote.Name, remote.Parent = "Probe", G.net
	end
	G.join(player)
	C = G.client(player, function(remote, payload)
		out.send(function() G.fire(remote, player, payload) end, true)
	end)
	for _, m in early do C.receive(m[1], m[2]) end
	P.client = C
	if link.auto == "Menu" then -- nobody has a body before they have chosen a fight
		P.run(1)
		return P
	end
	if not P.run(4, function() return P.own() ~= nil and P.own().view ~= nil and P.fighter() ~= nil end) then error("no body", 0) end
	P.run(0.5)
	return P
end

return Game
