--!strict
-- Gate for client intents: rate, shape, sequence and ranges. Whether the fighter may do it right now is decided by
-- the combat state machine, not here. Pure: the caller supplies the clock.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)

local RequestGuard = {}
RequestGuard.__index = RequestGuard

RequestGuard.RATE = 10 -- intents per second
RequestGuard.BURST = 10
RequestGuard.PITCH_MIN = -55 -- degrees
RequestGuard.PITCH_MAX = 35

export type Reason = "rate" | "shape" | "replay"
type Client = { tokens: number, at: number, seq: number? }
type Fields = { clients: { [any]: Client }, rejected: { [string]: number } }
export type RequestGuard = typeof(setmetatable({} :: Fields, RequestGuard))

function RequestGuard.new(): RequestGuard
	return setmetatable({ clients = {}, rejected = {} } :: Fields, RequestGuard)
end

local function reject(self: RequestGuard, reason: Reason): (Protocol.Intent?, Reason?)
	self.rejected[reason] = (self.rejected[reason] or 0) + 1
	return nil, reason
end

function RequestGuard.accept(self: RequestGuard, key: any, payload: unknown, now: number): (Protocol.Intent?, Reason?)
	local client = self.clients[key]
	if not client then
		client = { tokens = RequestGuard.BURST, at = now, seq = nil } :: Client
		self.clients[key] = client
	end
	local c = client :: Client
	c.tokens = math.min(RequestGuard.BURST, c.tokens + math.max(0, now - c.at) * RequestGuard.RATE)
	c.at = now
	-- Charged before decoding, so garbage costs the sender as much as a real intent.
	if c.tokens < 1 then
		return reject(self, "rate")
	end
	c.tokens -= 1
	local intent = Protocol.decodeIntent(payload)
	if not intent then
		return reject(self, "shape")
	end
	if c.seq and not Protocol.newer(intent.seq, c.seq) then
		return reject(self, "replay")
	end
	c.seq = intent.seq
	intent.pitch = math.clamp(intent.pitch, RequestGuard.PITCH_MIN, RequestGuard.PITCH_MAX)
	return intent, nil
end

function RequestGuard.forget(self: RequestGuard, key: any)
	self.clients[key] = nil
end

-- The request as the simulation takes it: the move by name (which weapon and limb that means is the combat state
-- machine's business). The wire carries degrees, the simulation radians. yaw: a roll's direction, as Pose.Action.yaw.
export type Request = { kind: string, move: string?, pitch: number, place: number?, yaw: number? }
function RequestGuard.toRequest(intent: Protocol.Intent): Request
	if intent.kind == "Equip" then
		return { kind = "Equip", move = nil, pitch = 0, place = intent.move, yaw = nil }
	end
	return { kind = intent.kind, move = Protocol.MOVES[intent.move], pitch = math.rad(intent.pitch), place = nil, yaw = intent.yaw }
end

return RequestGuard
