--!strict
-- Client half of Net.Probe, loaded only in Studio when the server asks for it: counts what arrives for a while, then
-- reports it together with the occupancy of every fighter this client is showing.

local Stats = game:GetService("Stats")
local Protocol = require(script.Parent.Protocol)

return function(probe: RemoteEvent, world: any, worldRemote: RemoteEvent, motionRemote: UnreliableRemoteEvent)
	probe.OnClientEvent:Connect(function(seconds: number)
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
	end)
end
