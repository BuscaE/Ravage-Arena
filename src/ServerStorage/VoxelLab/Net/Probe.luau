--!strict
-- Studio measurement of a running multiplayer session. In the server datamodel:
--     return game.ServerStorage.CombatProbe:Invoke(10)
-- Asks every client what it received over that many seconds and compares the occupancy of each fighter it shows with
-- the server's. Does nothing until required, and refuses to run outside Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)

local Probe = {}

local TIMEOUT = 8 -- seconds beyond the measurement

function Probe.run(arena: any, seconds: number?): string
	assert(RunService:IsStudio(), "the probe is a Studio tool")
	local duration = seconds or 10
	local net = ReplicatedStorage:FindFirstChild(Protocol.FOLDER) :: Instance
	local remote = net:FindFirstChild("Probe") :: RemoteEvent?
	if not remote then
		local made = Instance.new("RemoteEvent")
		made.Name = "Probe"
		made.Parent = net
		remote = made
		task.wait(1) -- clients connect when it arrives
	end
	local probe = remote :: RemoteEvent

	local replies: { [Player]: any } = {}
	-- Bodies change while the reply is in flight, so a client may match any state the server had recently.
	local seen: { [string]: { [string]: boolean } } = {}
	local function record()
		for _, f in arena.fighters do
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
			samples += 1
		end
	end
	sampling:Disconnect()
	listening:Disconnect()

	local standing = 0
	for _, f in arena.fighters do
		standing += if f.character.active then 1 else 0
	end
	local lines = {
		string.format("probe %.0f s: %d clients, %d standing fighters; server send %.1f, physics %.1f (Stats KB/s)",
			duration, #players, standing, send / math.max(1, samples), physics / math.max(1, samples)),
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
		table.insert(lines, string.format(
			"%s: receive %.1f KB/s | world %d msgs %.2f KB/s | motion %d pkts %.2f KB/s, lost %d, age %.0f ms (max %.0f) | bodies %d shown, %d match%s",
			player.Name, r.kbps, r.reliable, r.reliableBytes / duration / 1024, r.packets, r.motionBytes / duration / 1024,
			r.lost, r.age * 1000, r.oldest * 1000, shown, matched,
			if #differ > 0 then " | MISMATCH ids " .. table.concat(differ, ",") else ""))
	end
	return table.concat(lines, "\n")
end

return Probe
