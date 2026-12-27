--!strict
-- The course of a run: a breath, a fight, its end, the next one, until nobody stands. Knows nothing of parts, players or
-- remotes; whoever runs it hands in what it needs (Io) and calls step. Who comes in a fight is asked of a source, wave by
-- wave. A fight is won when nobody is left of those who came, and lost when no player stands: then the run is over.
--
-- A wave cannot hang. Whoever has had nothing to do with any player for ASTRAY seconds comes in again by another way. Is that
-- because the player keeps running, it goes on like that; does the player stay and it does not come all the same, it is taken
-- out after GONE seconds, the wave is over without it, and it is written down, because then something is wrong. Such a wave
-- has not been earned (counted): nobody gets a best wave by standing where no opponent finds them.

export type Comer = { kind: string, personality: string?, skill: number?, elite: boolean?, [string]: any }
export type Fight = {
	wave: number, title: string, theme: string?, -- title: to be shown
	comers: { Comer }, -- in the order in which they enter; never empty
	boss: boolean, -- comers[1] is a great opponent
	entrances: number, -- how many of the arena's are used
	together: number, -- opponents that stand at the same time; the others come as these fall
	attackers: number?, -- how many may go in at one player at once
	last: boolean?, -- after it the arena changes
}
-- The fight of this wave for so many players. Asked again when players have come or gone: the theme stays the same.
export type Source = (wave: number, players: number) -> Fight
export type Mood = "Busy" | "Chasing" | "Lost" -- of an opponent, see Io.mood
-- Won: the wave is over. Move: the arena changes. Lost: nobody stands. Over: nothing more happens.
export type Phase = "Empty" | "Breath" | "Fight" | "Won" | "Move" | "Lost" | "Over"
export type State = {
	phase: Phase, fight: Fight,
	left: number, -- opponents who still stand or are still to come
	seconds: number?, -- until the phase ends by itself
}
export type Io = {
	next: Source,
	enter: (comer: Comer) -> any, -- puts an opponent in and returns something that stands for it
	stands: (opponent: any) -> boolean, -- it lives and is where it can be fought
	leave: (opponent: any) -> (), -- it or its body goes
	players: () -> (number, number), -- in the run, and of those alive
	mend: () -> (), -- those alive get a whole body and their weapons back
	clean: () -> (), -- what lies about goes
	tell: (state: State) -> (), -- something of it has changed
	-- With gates: `call` comes CALL seconds before a fight, those who come first enter right after it, and `begin` lets them out.
	call: ((fight: Fight) -> ())?,
	begin: ((fight: Fight) -> ())?,
	ended: (() -> ())?, -- the fight is over, won or lost; its end is still being looked at
	-- Without these nobody is ever taken for lost.
	mood: ((opponent: any) -> Mood)?, -- Busy: in the fight. Chasing: after somebody who keeps running. Lost: neither
	bring: ((opponent: any) -> any)?, -- it comes in again by another way
	report: ((opponent: any, what: string) -> ())?,
	-- The arena changes: `move` begins it, `moved` goes over to it as soon as it stands and says whether everybody is in it.
	move: ((wave: number) -> ())?, moved: (() -> boolean)?,
}
type Entered = { it: any, idle: number, brought: number }
type Fields = {
	io: Io, rest: number, wave: number, fight: Fight, phase: Phase, clock: number, since: number, ends: number?, -- since: when the phase began
	coming: { Comer }, opponents: { Entered }, nextEntry: number, left: number,
	called: boolean, -- those who come are there already
	through: boolean, -- in Move: everybody is in the next arena
	given: boolean, unearned: number, -- somebody of this wave was taken out; how many of the waves before were won like that
	why: string?, -- once it is over: Fallen (all of them), or Left (nobody stayed)
}

local Encounters = {}
Encounters.__index = Encounters
export type Encounters = typeof(setmetatable({} :: Fields, Encounters))

Encounters.BREATH = 8 -- seconds between two fights, unless the difficulty says otherwise
Encounters.FIRST = 5 -- before the very first
Encounters.WON, Encounters.LOST, Encounters.GREAT = 3, 4, 7 -- seconds an end is left to be seen; GREAT: that of a great opponent
Encounters.ENTRY = 0.9 -- seconds between two who enter
Encounters.CALL = 3 -- seconds before a fight at which its gates are called
Encounters.MOVE = 2.5 -- seconds that a change of the arena is shown at least: its name can be read
Encounters.COVER = 0.8 -- seconds of that before it goes through: by then the curtain is down on every screen
Encounters.STUCK = 30 -- seconds after that at which it goes on in the old one
Encounters.ASTRAY, Encounters.GONE = 25, 60 -- seconds, see above
Encounters.RETURN = 1.5 -- seconds a fallen player lies there at least, when a breath lets them back

-- breath: seconds of rest between two fights.
function Encounters.new(io: Io, breath: number?): Encounters
	return setmetatable({
		io = io, rest = breath or Encounters.BREATH, wave = 1, fight = nil :: any, phase = "Empty", clock = 0, since = 0, ends = nil,
		coming = {}, opponents = {}, nextEntry = 0, left = 0, called = false, through = false, given = false, unearned = 0, why = nil,
	} :: Fields, Encounters)
end

local function tell(self: Encounters)
	self.io.tell({ phase = self.phase, fight = self.fight, left = self.left, seconds = if self.ends then math.max(0, self.ends - self.clock) else nil })
end

local function enter(self: Encounters, phase: Phase, seconds: number?)
	self.phase, self.since, self.ends = phase, self.clock, if seconds then self.clock + seconds else nil
	tell(self)
end

local function sendAway(self: Encounters)
	for _, o in self.opponents do
		self.io.leave(o.it)
	end
	table.clear(self.opponents)
	table.clear(self.coming)
	self.left, self.called = 0, false
end

local function breathe(self: Encounters, seconds: number, players: number)
	sendAway(self)
	self.io.clean()
	self.io.mend()
	self.fight = self.io.next(self.wave, players)
	self.left = #self.fight.comers
	enter(self, "Breath", seconds)
end

-- Who comes, now that it is certain: somebody may have come or gone since it was announced.
local function muster(self: Encounters, players: number)
	self.fight = self.io.next(self.wave, players)
	self.coming, self.left, self.nextEntry = table.clone(self.fight.comers), #self.fight.comers, self.clock
end

local function admit(self: Encounters)
	table.insert(self.opponents, { it = self.io.enter(table.remove(self.coming, 1) :: Comer), idle = 0, brought = 0 })
	self.nextEntry = self.clock + Encounters.ENTRY
end

local function call(self: Encounters, players: number)
	muster(self, players)
	self.called = true;
	(self.io.call :: any)(self.fight)
	while #self.coming > 0 and #self.opponents < self.fight.together do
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
		self.io.begin(self.fight)
	end
end

-- Whether this one is still part of the fight; one that has lost its way is helped, and at last given up.
local function minded(self: Encounters, o: Entered, dt: number): boolean
	local io = self.io
	local mood = if io.mood then io.mood(o.it) else "Busy"
	if mood == "Busy" then
		o.idle, o.brought = 0, 0
		return true
	end
	o.idle += dt
	if mood == "Lost" and o.idle >= Encounters.GONE then
		if io.report then
			io.report(o.it, "has not come near anybody and is taken out")
		end
		self.given = true
		io.leave(o.it)
		return false
	elseif o.idle >= Encounters.ASTRAY * (o.brought + 1) and io.bring then
		o.brought += 1
		if io.report then
			io.report(o.it, "has lost its way and comes in again")
		end
		o.it = io.bring(o.it)
	end
	return true
end

local function fight(self: Encounters, alive: number, dt: number)
	local standing = 0
	for i = #self.opponents, 1, -1 do
		local o = self.opponents[i]
		if self.io.stands(o.it) then
			if minded(self, o, dt) then
				standing += 1
			else
				table.remove(self.opponents, i)
			end
		end
	end
	if #self.coming > 0 and standing < self.fight.together and self.clock >= self.nextEntry then
		admit(self)
		standing += 1
	end
	local left = standing + #self.coming
	if left ~= self.left then
		self.left = left
		tell(self)
	end
	if left > 0 and alive > 0 then
		return
	end
	if self.io.ended then
		self.io.ended()
	end
	if left == 0 then -- also when both fall together: the last blow counts
		enter(self, "Won", if self.fight.boss then Encounters.GREAT else Encounters.WON)
	else
		enter(self, "Lost", Encounters.LOST)
	end
end

local function finish(self: Encounters, why: string)
	self.why = why
	enter(self, "Over", nil)
end

local function onward(self: Encounters, players: number)
	local io = self.io
	local changes = self.fight.last and io.move and self.phase == "Won"
	if self.phase == "Won" then
		self.wave += 1
		self.unearned += if self.given then 1 else 0
		self.given = false
	end
	if changes then
		sendAway(self)
		io.clean();
		(io.move :: any)(self.wave)
		self.through = false
		enter(self, "Move", Encounters.MOVE)
	else
		breathe(self, self.rest, players)
	end
end

-- It goes through as early as it can: the clients then have the rest of the time to show it.
local function moved(self: Encounters): boolean
	local late = self.clock - (self.ends or 0)
	if not self.through and late >= Encounters.COVER - Encounters.MOVE then
		self.through = not self.io.moved or self.io.moved()
	end
	return late >= 0 and (self.through or late >= Encounters.STUCK)
end

function Encounters.step(self: Encounters, dt: number)
	if self.phase == "Over" then
		return
	end
	self.clock += dt
	local players, alive = self.io.players()
	if players == 0 then
		if self.phase ~= "Empty" then
			sendAway(self)
			self.io.clean()
			finish(self, if self.phase == "Lost" then "Fallen" else "Left")
		end
		return
	end
	local over = self.ends ~= nil and self.clock >= self.ends
	if self.phase == "Empty" then
		breathe(self, Encounters.FIRST, players)
	elseif self.phase == "Fight" then
		fight(self, alive, dt)
	elseif self.phase == "Breath" and self.io.call and not self.called and alive > 0 and self.clock >= (self.ends or 0) - Encounters.CALL then
		call(self, players)
	elseif over and self.phase == "Breath" then
		if alive > 0 then
			begin(self, players)
		end
	elseif (over and self.phase == "Won") or (self.phase == "Move" and moved(self)) then
		onward(self, players)
	elseif over and self.phase == "Lost" then
		finish(self, "Fallen")
	end
end

-- Nobody needs the rest: a breath ends in so many seconds, if that is not nearer already, and the end of a great opponent is
-- looked at no longer than any other.
function Encounters.hurry(self: Encounters, seconds: number)
	local soon = math.huge
	if self.phase == "Breath" then
		soon = self.clock + (if self.called then seconds else math.max(seconds, Encounters.CALL))
	elseif self.phase == "Won" then
		soon = math.max(self.clock, self.since + Encounters.WON)
	end
	if self.ends and self.ends > soon then
		self.ends = soon
		tell(self)
	end
end

-- The wave this run has earned: the one it is in, without those that ended because somebody was taken out.
function Encounters.counted(self: Encounters): number
	return self.wave - self.unearned
end

-- Whether a player who is not in the fight, or fell so many seconds ago, may have a whole body now.
function Encounters.admits(self: Encounters, fallen: number?): boolean
	return self.phase == "Breath" and (fallen or math.huge) >= Encounters.RETURN
end

return Encounters
