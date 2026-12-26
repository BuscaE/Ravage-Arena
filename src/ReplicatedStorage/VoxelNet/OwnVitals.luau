--!strict
-- What this client believes about its own stamina and meters: the last message of the server, the regeneration since, and
-- what it has asked for but not heard about yet. For showing and for not asking in vain; the server decides. Pure.

export type Rules = { MAX: number, REGEN: number, DELAY: number, ROLL: number } -- VoxelCore.Vitals
type Pending = { seq: number, amount: number, expires: number }
type Fields = {
	rules: Rules, stamina: number, rest: number, at: number, -- stamina and seconds of rest left, at that moment
	meters: { [string]: number }, pending: { Pending }, known: boolean,
}

local OwnVitals = {}
OwnVitals.__index = OwnVitals
export type OwnVitals = typeof(setmetatable({} :: Fields, OwnVitals))

local PENDING_TIME = 0.8 -- seconds after which something the server never answered is forgotten
local GRACE = 1.5 -- the server's value is a little ahead of what arrives here; so close a call is left to it

function OwnVitals.new(rules: Rules): OwnVitals
	return setmetatable({
		rules = rules, stamina = rules.MAX, rest = 0, at = 0, meters = {}, pending = {}, known = false,
	} :: Fields, OwnVitals)
end

local function regenerated(self: OwnVitals, now: number): number
	local since = math.max(0, now - self.at - self.rest)
	return math.min(self.rules.MAX, self.stamina + since * self.rules.REGEN)
end

-- A vitals message, and the moment at which it was true.
function OwnVitals.receive(self: OwnVitals, message: { stamina: number, rest: number, meters: { [string]: number } }, now: number)
	local first = self.pending[1]
	if first and message.stamina < regenerated(self, now) - first.amount / 2 then
		table.remove(self.pending, 1) -- the server has taken what this client had already taken off
	end
	self.stamina, self.rest, self.at, self.meters, self.known = message.stamina, message.rest, now, message.meters, true
end

-- Something was asked for that costs stamina.
function OwnVitals.spend(self: OwnVitals, seq: number, amount: number, now: number)
	table.insert(self.pending, { seq = seq, amount = amount, expires = now + PENDING_TIME })
end

-- The server said no.
function OwnVitals.refused(self: OwnVitals, seq: number)
	for i, p in self.pending do
		if p.seq == seq then
			table.remove(self.pending, i)
			return
		end
	end
end

function OwnVitals.current(self: OwnVitals, now: number): number
	local value = regenerated(self, now)
	for i = #self.pending, 1, -1 do
		local p = self.pending[i]
		if now > p.expires then
			table.remove(self.pending, i)
		else
			value -= p.amount
		end
	end
	return math.max(0, value)
end

function OwnVitals.affords(self: OwnVitals, amount: number, now: number): boolean
	return self:current(now) >= amount - GRACE
end

-- 0..1, exactly 1 when the ultimate of this weapon is ready.
function OwnVitals.meter(self: OwnVitals, weapon: string?): number
	return if weapon then self.meters[weapon] or 0 else 0
end

return OwnVitals
