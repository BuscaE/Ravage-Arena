--!strict
-- Which gate opens for whom, and when. The gates of a fight are called a moment before it begins: those who come stand
-- behind the bars, whoever watches turns to them, and with the fight the bars rise. They fall again behind the last one.
-- Never the gate behind a lone player's back as long as there is another, and rather one at the side than one on the far
-- side of the arena, from which the way is long. Pure; how a gate moves is ArenaPlace's.

export type Io = {
	frames: { CFrame }, -- the thresholds, looking to the middle
	open: (gate: number) -> (), close: (gate: number) -> (),
	tell: (called: { number }) -> (), -- which gates to look at now; none: it is over
}
type Fields = {
	io: Io, called: { number }, turn: number, fighting: boolean,
	rising: { [number]: boolean }, -- told to open
	told: number,
}

local Gates = {}
Gates.__index = Gates
export type Gates = typeof(setmetatable({} :: Fields, Gates))

local FLAT = Vector3.new(1, 0, 1)
local NEAR = 24 -- studs: who comes out so close to somebody gives them no time
local FROM, TO, REST = 40, 60, 25 -- studs from the players that are best, and how many beyond that weigh as much as 90 degrees
local BEHIND = -0.5 -- cosine: farther round than 120 degrees is behind them

function Gates.new(io: Io): Gates
	return setmetatable({ io = io, called = {}, turn = 0, fighting = false, rising = {}, told = 0 } :: Fields, Gates)
end

-- The best gates for those who stand there, looking so; the first is the one they have most in view.
function Gates.pick(frames: { CFrame }, eyes: { CFrame }, many: number): { number }
	local value: { number }, order: { number } = {}, {}
	for i, frame in frames do
		local sum = 0
		for _, eye in eyes do
			local to = (frame.Position - eye.Position) * FLAT
			local look = eye.LookVector * FLAT
			local facing = if to.Magnitude > 1e-3 and look.Magnitude > 1e-3 then look.Unit:Dot(to.Unit) else 0
			local off = math.max(0, to.Magnitude - TO, FROM - to.Magnitude)
			sum += facing - off / REST + (if facing < BEHIND then -2 else 0) + (if to.Magnitude < NEAR then -2 else 0)
		end
		value[i], order[i] = sum, i
	end
	table.sort(order, function(a: number, b: number): boolean
		return if math.abs(value[a] - value[b]) > 1e-3 then value[a] > value[b] else a < b
	end)
	return table.move(order, 1, math.clamp(many, 1, #order), 1, {})
end

-- How many gates a fight uses: one in the first act, so that nobody has to look behind them who is only learning to look.
function Gates.many(act: number, round: number, opponents: number): number
	return math.clamp(if round > 0 then 3 else act, 1, math.min(3, math.max(1, opponents)))
end

function Gates.call(self: Gates, many: number, eyes: { CFrame })
	self.called, self.turn, self.fighting = Gates.pick(self.io.frames, eyes, many), 0, false
	self.io.tell(self.called)
end

-- The gate for the next one who comes. eyes: as in call, for somebody who comes in the middle of a fight.
function Gates.next(self: Gates, eyes: { CFrame }): number
	if self.fighting and next(self.rising) == nil and #eyes > 0 then
		self.called = Gates.pick(self.io.frames, eyes, #self.called) -- they have turned meanwhile
		self.turn = 0
		self.io.tell(self.called)
	end
	self.turn += 1
	return self.called[(self.turn - 1) % #self.called + 1]
end

function Gates.begin(self: Gates)
	self.fighting = true
end

-- waiting: how many stand behind each gate and still have to come out.
function Gates.step(self: Gates, waiting: { [number]: number })
	local still = false
	for i in self.io.frames do
		local wanted = self.fighting and (waiting[i] or 0) > 0
		still = still or (waiting[i] or 0) > 0
		if wanted and not self.rising[i] then
			self.rising[i] = true
			self.io.open(i)
		elseif not wanted and self.rising[i] then
			self.rising[i] = nil
			self.io.close(i)
		end
	end
	if self.fighting and not still and #self.called > 0 and self.told ~= 0 then
		self.told = 0
		self.io.tell({})
	elseif still then
		self.told = 1
	end
end

function Gates.shut(self: Gates)
	self.fighting = false
	self:step({})
	self.told = 0
	self.io.tell({})
end

return Gates
