--!strict
-- Stamina and ultimate meters of one fighter. Pure: the caller says how much time has passed and what was done.
-- Stamina pays for what gets a body out of danger; a meter is earned with the weapon it belongs to and with nothing else.

local Weapons = require(script.Parent.Weapons)

export type Vitals = {
	stamina: number,
	rest: number, -- seconds until stamina starts to come back
	meters: { [string]: number }, -- weapon -> 0..1; 1 = its ultimate may be used, and it stays there until it is
}

local Vitals = {}

Vitals.MAX = 100
Vitals.REGEN = 22 -- per second
Vitals.DELAY = 0.7 -- seconds without use before it comes back
Vitals.ROLL = 30
-- What stops a blow costs nothing for now: standing one's ground is not to be the worse choice.
Vitals.GUARD = 0
Vitals.PARRY = 0

function Vitals.new(): Vitals
	return { stamina = Vitals.MAX, rest = 0, meters = {} }
end

-- The same result however a stretch of time is cut into steps.
function Vitals.step(v: Vitals, dt: number)
	local waited = math.min(v.rest, dt)
	v.rest -= waited
	v.stamina = math.min(Vitals.MAX, v.stamina + (dt - waited) * Vitals.REGEN)
end

function Vitals.affords(v: Vitals, cost: number): boolean
	return v.stamina >= cost
end

-- Nothing is spent when it is not enough. True if it was paid.
function Vitals.spend(v: Vitals, cost: number): boolean
	if not Vitals.affords(v, cost) then
		return false
	elseif cost > 0 then
		v.stamina -= cost
		v.rest = Vitals.DELAY
	end
	return true
end

-- `volume`: cubic studs of a living opponent's flesh that this weapon has destroyed. True if the meter moved.
function Vitals.earn(v: Vitals, weapon: string, volume: number): boolean
	local w = Weapons.all[weapon]
	local charge = w and w.ultimate and w.charge
	local before = v.meters[weapon] or 0
	if not charge or not (volume > 0) or before >= 1 then
		return false
	end
	v.meters[weapon] = math.min(1, before + charge * volume)
	return true
end

function Vitals.full(v: Vitals, weapon: string): boolean
	return (v.meters[weapon] or 0) >= 1
end

-- Uses the ultimate of a weapon: only a full meter does, and it is empty afterwards.
function Vitals.unleash(v: Vitals, weapon: string): boolean
	if not Vitals.full(v, weapon) then
		return false
	end
	v.meters[weapon] = 0
	return true
end

return Vitals
