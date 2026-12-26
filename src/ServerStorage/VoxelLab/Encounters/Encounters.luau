--!strict
-- The course of the game: a breath, a fight, its end, the next one. Knows nothing of parts, players or remotes; whoever runs
-- it hands in what it needs (Io) and calls step. A fight is won when nobody is left of those who came, and lost when no
-- player stands; then the same fight begins again.

local Acts = require(script.Parent.Acts)

export type Phase = "Empty" | "Breath" | "Fight" | "Won" | "Lost"
export type State = {
	phase: Phase, fight: Acts.Fight, round: number,
	left: number, -- opponents who still stand or are still to come
	kinds: { string }, -- all who come in this fight
	seconds: number?, -- until the phase ends by itself
}
export type Io = {
	exists: (kind: string) -> boolean,
	enter: (kind: string) -> any, -- puts an opponent in and returns something that stands for it
	stands: (opponent: any) -> boolean, -- it lives and is where it can be fought
	leave: (opponent: any) -> (), -- it or its body goes
	players: () -> (number, number), -- in the game, and of those alive
	mend: () -> (), -- those alive get a whole body and their weapons back
	clean: () -> (), -- what lies about goes
	tell: (state: State) -> (), -- something of it has changed
	-- With gates: `call` comes CALL seconds before a fight, those who come first enter right after it, and `begin` lets them out.
	call: ((fight: Acts.Fight, kinds: { string }, round: number) -> ())?,
	begin: (() -> ())?,
}
type Fields = {
	io: Io, fights: { Acts.Fight }, at: number, round: number, phase: Phase, clock: number, ends: number?,
	coming: { string }, opponents: { any }, kinds: { string }, nextEntry: number, left: number,
	called: boolean, -- those who come are there already
}

local Encounters = {}
Encounters.__index = Encounters
export type Encounters = typeof(setmetatable({} :: Fields, Encounters))

Encounters.BREATH = 8 -- seconds between two fights
Encounters.FIRST = 5 -- before the very first
Encounters.WON, Encounters.LOST, Encounters.ACT = 3, 4, 7 -- seconds an end is left to be seen; ACT: that of a great opponent
Encounters.TOGETHER = 5 -- opponents that stand at the same time; the others come as these fall
Encounters.ENTRY = 0.9 -- seconds between two who enter
Encounters.CALL = 3 -- seconds before a fight at which its gates are called
Encounters.RETURN = 20 -- seconds after which a player who fell comes back into a fight that others still fight
local AGAIN = 1.5 -- seconds a fallen player lies there when no fight keeps them away

function Encounters.new(io: Io, acts: { Acts.Act }?): Encounters
	return setmetatable({
		io = io, fights = Acts.fights(acts or Acts.LIST, io.exists), at = 1, round = 0, phase = "Empty", clock = 0, ends = nil,
		coming = {}, opponents = {}, kinds = {}, nextEntry = 0, left = 0, called = false,
	} :: Fields, Encounters)
end

local function tell(self: Encounters)
	self.io.tell({
		phase = self.phase, fight = self.fights[self.at], round = self.round, left = self.left, kinds = self.kinds,
		seconds = if self.ends then math.max(0, self.ends - self.clock) else nil,
	})
end

local function enter(self: Encounters, phase: Phase, seconds: number?)
	self.phase, self.ends = phase, if seconds then self.clock + seconds else nil
	tell(self)
end

local function sendAway(self: Encounters)
	for _, o in self.opponents do
		self.io.leave(o)
	end
	table.clear(self.opponents)
	table.clear(self.coming)
	self.left, self.called = 0, false
end

local function breathe(self: Encounters, seconds: number, players: number)
	sendAway(self)
	self.io.clean()
	self.io.mend()
	self.kinds = Acts.muster(self.fights[self.at], players, self.round)
	self.left = #self.kinds
	enter(self, "Breath", seconds)
end

-- Who comes, now that it is certain: somebody may have come or gone since it was announced.
local function muster(self: Encounters, players: number)
	self.kinds = Acts.muster(self.fights[self.at], players, self.round)
	self.coming, self.left, self.nextEntry = table.clone(self.kinds), #self.kinds, self.clock
end

local function admit(self: Encounters)
	table.insert(self.opponents, self.io.enter(table.remove(self.coming, 1) :: string))
	self.nextEntry = self.clock + Encounters.ENTRY
end

local function call(self: Encounters, players: number)
	muster(self, players)
	self.called = true;
	(self.io.call :: any)(self.fights[self.at], self.kinds, self.round)
	while #self.coming > 0 and #self.opponents < Encounters.TOGETHER do
		admit(self)
	end
	tell(self)
end

local function begin(self: Encounters, players: number)
	if not self.called then
		muster(self, players)
	end
	enter(self, "Fight", nil)
	if self.io.begin then
		self.io.begin()
	end
end

local function fight(self: Encounters, alive: number)
	local standing = 0
	for _, o in self.opponents do
		if self.io.stands(o) then
			standing += 1
		end
	end
	if #self.coming > 0 and standing < Encounters.TOGETHER and self.clock >= self.nextEntry then
		admit(self)
		standing += 1
	end
	local left = standing + #self.coming
	if left ~= self.left then
		self.left = left
		tell(self)
	end
	if left == 0 then -- also when both fall together: the last blow counts
		enter(self, "Won", if self.fights[self.at].boss then Encounters.ACT else Encounters.WON)
	elseif alive == 0 then
		enter(self, "Lost", Encounters.LOST)
	end
end

function Encounters.step(self: Encounters, dt: number)
	if #self.fights == 0 then
		return
	end
	self.clock += dt
	local players, alive = self.io.players()
	if players == 0 then
		if self.phase ~= "Empty" then
			sendAway(self)
			self.io.clean()
			self.at, self.round = 1, 0
			enter(self, "Empty", nil)
		end
		return
	end
	local over = self.ends ~= nil and self.clock >= self.ends
	if self.phase == "Empty" then
		breathe(self, Encounters.FIRST, players)
	elseif self.phase == "Fight" then
		fight(self, alive)
	elseif self.phase == "Breath" and self.io.call and not self.called and alive > 0 and self.clock >= (self.ends or 0) - Encounters.CALL then
		call(self, players)
	elseif over and self.phase == "Breath" then
		if alive > 0 then
			begin(self, players)
		end
	elseif over and self.phase == "Won" then
		self.at += 1
		if self.at > #self.fights then
			self.at = 1
			self.round += 1
		end
		breathe(self, Encounters.BREATH, players)
	elseif over and self.phase == "Lost" then
		breathe(self, Encounters.BREATH, players)
	end
end

-- Whether a player who fell so many seconds ago stands up again now.
function Encounters.returns(self: Encounters, fallen: number): boolean
	if self.phase == "Fight" then
		return fallen >= Encounters.RETURN
	end
	return fallen >= AGAIN and (self.phase == "Breath" or self.phase == "Empty")
end

return Encounters
