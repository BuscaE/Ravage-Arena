--!strict
-- Who plays what on this server: the only one that starts and ends a match, one at a time. Hall, Gather, Loading, Match,
-- Results, and from there once more or back to the hall. Who may ask for what stands in SessionModel (`can`), what a match
-- is in Course; what a session needs of the world is handed in (Io). Pure, so every way through it is tested outside Studio.
--
-- Somebody can lose the connection at any moment: whoever is not in `people` any more is out, wherever things stand.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Course = require(script.Parent.Course)
local Report = require(script.Parent.Report)
local Tally = require(script.Parent.Tally)

export type Someone = {
	id: number, name: string, -- UserId, DisplayName
	loaded: boolean, -- its game has loaded and answers
	fighter: number, alive: boolean, -- 0, false: no body
	whole: number, -- share of the body that is left
	blind: boolean?, -- the client does not show this body yet
}
export type Io = {
	now: () -> number, -- server time
	people: () -> { Someone }, -- everybody on the server, in the order in which they came
	tell: (state: SessionModel.State) -> (), -- as often as it changes, and TELL times a second
	choices: (match: SessionModel.Match) -> { SessionModel.Choice }, -- arenas to vote for; empty: no vote
	build: (match: SessionModel.Match, arena: string?) -> (), -- makes the arena ready for this match; may take its time
	built: () -> boolean,
	arena: () -> (string, string), -- titles of the arena that stands and of its layout
	course: (match: SessionModel.Match, io: Course.Io) -> Course.Course,
	clean: () -> (), -- the match is over, and what it has left goes
	-- Writes down what somebody has done, once, when the match ends for them. Returns their best wave and whether this is it.
	record: ((match: SessionModel.Match, entry: Tally.Entry, wave: number, won: boolean) -> (number, boolean))?,
	-- What has been done, as soon as a wave of a run is over, or a match against each other. See Report.
	report: ((report: Report.Report) -> ())?,
	warn: ((text: string) -> ())?,
}
type Seat = { role: SessionModel.Role, ready: boolean, vote: string, since: number, again: boolean }
type Fields = {
	io: Io, auto: SessionModel.Ask?, stage: SessionModel.Stage, ends: number, since: number,
	people: { Someone }, seats: { [number]: Seat }, joined: number, -- counts who joins, for the order
	match: SessionModel.Match?, course: Course.Course?, courseEnds: number, event: SessionModel.Event?, phase: string, tally: Tally.Tally,
	invites: { SessionModel.Invite }, met: boolean, -- the course has begun with somebody in it
	matches: number, part: Report.Part?, -- how many have begun; what the next report is about, once there is a fight
	done: { [number]: { best: number, record: boolean, wave: number } }, -- for whom the match has ended
	results: SessionModel.Results?, dirty: boolean, nextTell: number,
}

local Session = {}
Session.__index = Session
export type Session = typeof(setmetatable({} :: Fields, Session))

local TELL = 0.1 -- seconds between two looks at what small things have changed
Session.LOADING = 1.5 -- seconds that a change of place is shown at least
Session.LIMIT = 30 -- seconds after which an arena that will not stand is given up
Session.HURRIED = 10 -- seconds the results stay when others wait
Session.AUTO = 7 -- the same without a menu
local RETURN = 1.5 -- seconds a fallen body lies there when no match says otherwise

-- auto: there is no menu yet: this match is opened for whoever is there, everybody joins it, and it begins again by itself.
function Session.new(io: Io, auto: SessionModel.Ask?): Session
	return setmetatable({
		io = io, auto = auto, stage = "Hall", ends = 0, since = 0, people = {}, seats = {}, joined = 0, match = nil, course = nil, courseEnds = 0, event = nil, phase = "",
		invites = {}, met = false, tally = Tally.new(), matches = 0, part = nil, done = {}, results = nil, dirty = true, nextTell = 0,
	} :: Fields, Session)
end

-- Those with this role who are here, in the order in which they took it.
local function those(self: Session, role: SessionModel.Role): { Someone }
	local out: { Someone } = {}
	for _, p in self.people do
		if self.seats[p.id].role == role then
			table.insert(out, p)
		end
	end
	table.sort(out, function(a: Someone, b: Someone): boolean
		return self.seats[a.id].since < self.seats[b.id].since
	end)
	return out
end

local function seat(self: Session, id: number, role: SessionModel.Role)
	self.joined += 1
	self.seats[id] = { role = role, ready = false, vote = "", since = self.joined, again = false }
	self.dirty = true
end

local function modeOf(match: SessionModel.Match): SessionModel.ModeInfo
	return SessionModel.mode(match.mode) :: SessionModel.ModeInfo
end

local function stateOf(self: Session): SessionModel.State
	local people: { SessionModel.Person } = {}
	for i, p in self.people do
		local s, e = self.seats[p.id], self.tally.entries[p.id]
		people[i] = {
			id = p.id, name = p.name, role = s.role, loaded = p.loaded, ready = s.ready, vote = s.vote, fighter = p.fighter, alive = p.alive,
			kills = if e then e.kills else 0, falls = if e then e.falls else 0, rounds = if e then e.rounds else 0,
		}
	end
	local choices: { SessionModel.Choice } = {}
	if self.stage == "Gather" and self.match then
		choices = self.io.choices(self.match)
		for _, c in choices do
			c.votes = 0
			for _, s in self.seats do
				c.votes += if s.role == "In" and s.vote == c.arena then 1 else 0
			end
		end
	end
	local arena, layout = self.io.arena()
	local c = self.course and self.course.state
	return {
		stage = self.stage, ends = self.ends, since = self.since, match = self.match, arena = arena, layout = layout, choices = choices, people = people, invites = self.invites,
		course = if c then {
			phase = c.phase, ends = self.courseEnds, title = c.title, wave = c.wave, left = c.left, kinds = c.kinds, boss = c.boss, returns = c.returns,
			round = c.round, goal = c.goal, won = c.won, event = self.event,
		} else nil,
		results = self.results,
	}
end
Session.state = stateOf

local function go(self: Session, stage: SessionModel.Stage, ends: number?)
	self.stage, self.ends, self.dirty = stage, ends or 0, true
end

-- Hall ---------------------------------------------------------------------------------------------------------------
local function toHall(self: Session)
	self.io.clean()
	for _, p in self.people do
		local s = self.seats[p.id]
		if s.role == "In" then
			seat(self, p.id, "Hall")
		elseif s.role == "Next" then
			seat(self, p.id, "Queue") -- it has waited, and got nothing
		end
	end
	self.match, self.course, self.results = nil, nil, nil
	self.tally, self.done = Tally.new(), {}
	go(self, "Hall", if #those(self, "Queue") > 0 then self.io.now() + SessionModel.TURN else nil)
end

-- The host stays host as long as they are in it; after that it is whoever has been in it longest.
local function hostOf(self: Session, match: SessionModel.Match)
	local list = those(self, "In")
	for _, p in list do
		if p.id == match.host then
			return
		end
	end
	match.host = if list[1] then list[1].id else 0
	self.dirty = true
end

-- Loading ------------------------------------------------------------------------------------------------------------
local function chosen(self: Session, match: SessionModel.Match): string?
	local most, best = 0, {} :: { string }
	for _, c in stateOf(self).choices do
		if c.votes > most then
			most, best = c.votes, { c.arena }
		elseif c.votes == most and most > 0 then
			table.insert(best, c.arena)
		end
	end
	return if #best > 0 then best[Random.new(math.floor(self.io.now())):NextInteger(1, #best)] else nil
end

local function load(self: Session)
	local match = self.match :: SessionModel.Match
	local arena = if self.stage == "Gather" then chosen(self, match) else nil
	self.course, self.results, self.tally, self.done = nil, nil, Tally.new(), {}
	self.since = self.io.now()
	go(self, "Loading")
	self.io.build(match, arena)
end

local function begin(self: Session)
	local match = self.match :: SessionModel.Match
	for _, p in those(self, "In") do
		self.tally:enter(p.id, p.name)
	end
	self.since, self.courseEnds, self.event, self.phase = self.io.now(), 0, nil, ""
	self.matches += 1
	self.part, self.met = nil, false
	local course: Course.Course
	course = self.io.course(match, {
		tally = self.tally,
		players = function(): { Course.Player }
			local out: { Course.Player } = {}
			for _, p in self.people do
				if self.seats[p.id].role == "In" then
					table.insert(out, { id = p.id, alive = p.alive, fighter = p.fighter, whole = p.whole, blind = p.blind })
				end
			end
			return out
		end,
		told = function()
			local state, now = (self.course or course).state, self.io.now()
			self.courseEnds = if state.seconds then now + state.seconds else 0
			self.event = if state.event then { id = state.event.id, at = now + state.event.starts, ends = now + state.event.ends } else nil
			self.dirty = true
		end,
	})
	self.course = course
	go(self, "Match")
end

-- Gather -------------------------------------------------------------------------------------------------------------
local function gather(self: Session)
	local count = #those(self, "In")
	if count == 0 then
		toHall(self)
	elseif count < 2 then
		if self.ends ~= 0 then
			self.ends, self.dirty = 0, true
		end
	elseif self.ends == 0 then
		self.ends, self.dirty = self.io.now() + SessionModel.GATHER, true
	elseif self.io.now() >= self.ends then
		if count >= modeOf(self.match :: SessionModel.Match).least then
			load(self)
		else
			self.ends, self.dirty = 0, true
		end
	end
end

-- Match --------------------------------------------------------------------------------------------------------------
-- The match is over for this one.
local function finish(self: Session, id: number, won: boolean)
	local match, entry, course = self.match, self.tally.entries[id], self.course
	if match and entry and course and not self.done[id] then
		local best, record = 0, false
		if self.io.record then
			best, record = self.io.record(match, entry, course.state.counts or course.state.wave, won)
		end
		self.done[id] = { best = best, record = record, wave = course.state.wave }
	end
end

local function linesOf(self: Session, winner: number): { SessionModel.Line }
	local lines: { SessionModel.Line } = {}
	for _, id in self.tally.order do
		local e, d = self.tally.entries[id], self.done[id] or { best = 0, record = false, wave = 0 }
		table.insert(lines, {
			id = id, name = e.name, kills = e.kills, monsters = e.monsters, helped = e.helped, falls = e.falls, rounds = e.rounds, best = d.best, record = d.record,
			limbs = e.limbs, parries = e.parries, wave = d.wave,
		})
	end
	table.sort(lines, function(a: SessionModel.Line, b: SessionModel.Line): boolean
		if a.id == b.id or a.id == winner or b.id == winner then
			return a.id == winner and b.id ~= winner
		elseif a.rounds ~= b.rounds then
			return a.rounds > b.rounds
		elseif a.kills ~= b.kills then
			return a.kills > b.kills
		elseif a.falls ~= b.falls then
			return a.falls < b.falls
		end
		return if a.helped ~= b.helped then a.helped > b.helped else a.id < b.id
	end)
	return lines
end

-- A wave of a run is over, or the match against each other.
local function report(self: Session, won: boolean, why: string?, winner: number?)
	local part, match, course = self.part, self.match, self.course
	self.part = nil
	if not part or not match or not course or not self.io.report then
		return
	end
	part:look(those(self, "In"))
	local r, state = part:of(self.matches, match, won), course.state
	if r.kind == "Wave" then
		local lost = state.lost or 0
		r.wave, r.boss, r.counted = state.wave, state.boss, state.counts or state.wave
		r.total, r.lost, r.earned = #state.kinds, lost, lost == 0
	else
		r.why, r.winner = why, winner
	end
	self.io.report(r)
end

-- A run is told of wave by wave, with a tally of its own for each; a match against each other as a whole.
local function watch(self: Session, course: Course.Course, dt: number)
	local endless = (self.match :: SessionModel.Match).mode == "Endless"
	if Report.FIGHT[course.state.phase] then
		local part = self.part or Report.new(if endless then Tally.new() else self.tally)
		self.part = part
		part:step(dt, those(self, "In"))
	elseif endless then
		report(self, course.state.phase == "Won")
	end
end

local function toResults(self: Session, outcome: Course.Outcome)
	report(self, self.match ~= nil and self.match.mode ~= "Endless", outcome.why, outcome.winner)
	for _, id in self.tally.order do
		finish(self, id, id == outcome.winner)
	end
	self.results = {
		why = outcome.why, wave = outcome.wave, winner = outcome.winner, seconds = self.io.now() - self.since, lines = linesOf(self, outcome.winner),
	}
	for _, p in those(self, "Next") do
		seat(self, p.id, "Queue")
	end
	go(self, "Results", self.io.now() + (if self.auto then Session.AUTO elseif #those(self, "Queue") > 0 then Session.HURRIED else SessionModel.RESULTS))
end

-- Whoever is ready for the next wave says so once, from the moment the last one is won; when all have, the rest is cut short.
local function hurry(self: Session, course: Course.Course)
	local before = self.phase
	if course.state.phase ~= before then
		self.phase = course.state.phase
		for _, s in self.seats do
			s.ready = s.ready and (before == SessionModel.WON or before == "Move") -- it holds until the fight, also in another arena
		end
	end
	if not SessionModel.rests(self.phase) or not course.hurry then
		return
	end
	local list = those(self, "In")
	for _, p in list do
		if not self.seats[p.id].ready then
			return
		end
	end
	if #list > 0 then
		course:hurry()
	end
end

local function play(self: Session, dt: number)
	local course = self.course :: Course.Course
	for _, p in those(self, "Next") do
		if p.loaded and course:admits(p.id) then
			seat(self, p.id, "In")
			self.tally:enter(p.id, p.name)
			self.done[p.id] = nil
		end
	end
	if not self.met then
		-- all of them have gone in the moment in which it began: a course that has never seen anybody would wait for ever
		if #those(self, "In") == 0 then
			toHall(self)
			return
		end
		self.met = true
	end
	course:step(dt)
	watch(self, course, dt)
	hurry(self, course)
	if course.outcome then
		toResults(self, course.outcome)
	end
end

-- Results ------------------------------------------------------------------------------------------------------------
-- Those who want to go on do, with the same match.
local function again(self: Session)
	local match = self.match :: SessionModel.Match
	for _, p in those(self, "In") do
		if not self.seats[p.id].again then
			seat(self, p.id, "Hall")
		else
			self.seats[p.id].again = false
		end
	end
	hostOf(self, match)
	self.io.clean()
	if #those(self, "In") >= modeOf(match).least then
		load(self)
	else
		self.course, self.results = nil, nil
		go(self, "Gather")
	end
end

local function results(self: Session)
	local list = those(self, "In")
	local wanting, over = 0, self.io.now() >= self.ends
	for _, p in list do
		local s = self.seats[p.id]
		s.again = s.again or (over and self.auto ~= nil)
		wanting += if s.again then 1 else 0
	end
	if #list == 0 then
		toHall(self)
	elseif #those(self, "Queue") > 0 then
		self.ends = math.min(self.ends, self.io.now() + Session.HURRIED)
		if over then
			toHall(self)
		end
	elseif wanting == #list or (over and wanting > 0) then
		again(self)
	elseif over then
		toHall(self)
	end
end

-- Asks ---------------------------------------------------------------------------------------------------------------
local function leave(self: Session, id: number)
	local was = self.seats[id]
	if was and was.role == "In" and self.stage == "Match" then
		finish(self, id, false)
	end
	local course = self.course
	if self.seats[id] then
		seat(self, id, "Hall")
	end
	if was and was.role == "In" then
		if self.stage == "Match" and course then
			course:left(id)
		end
		if self.match then
			hostOf(self, self.match)
		end
	end
end

local function join(self: Session, id: number)
	seat(self, id, SessionModel.place(stateOf(self), id))
end

-- Invitations ----------------------------------------------------------------------------------------------------------
-- It is over. For a while it is still known, so that the same is not asked again at once. refused: with a No.
local function close(self: Session, invite: SessionModel.Invite, refused: boolean?)
	local now = self.io.now()
	invite.open, invite.rest, invite.ends = false, now + SessionModel.QUIET, now + (if refused then SessionModel.NO else SessionModel.AGAIN)
	self.dirty = true
end

-- One that nobody has answered, or that can come to nothing any more because one of the two has gone or plays.
local function expire(self: Session)
	if #self.invites == 0 then
		return
	end
	local now, state = self.io.now(), stateOf(self)
	for i = #self.invites, 1, -1 do
		local invite = self.invites[i]
		local to = SessionModel.person(state, invite.to)
		if not invite.open then
			if now >= invite.ends then
				table.remove(self.invites, i)
				self.dirty = true
			end
		elseif now >= invite.ends or not to or to.role == "In" or to.role == "Next" or not SessionModel.duels(state, invite.from, now) then
			close(self, invite)
		end
	end
end

-- Both want it: nothing is left to wait for.
local function duel(self: Session, invite: SessionModel.Invite)
	table.remove(self.invites, table.find(self.invites, invite))
	if self.stage == "Hall" then
		self.match = SessionModel.describe({ kind = "open", mode = "Duel", format = invite.format, hazards = invite.hazards }, nil, invite.from)
		seat(self, invite.from, "In")
	end
	seat(self, invite.to, "In")
	load(self)
	expire(self)
end

local function invite(self: Session, id: number, ask: SessionModel.Ask)
	local who = ask.who :: number
	local state = stateOf(self)
	local theirs = SessionModel.invited(state, who, id)
	local open = theirs or SessionModel.invited(state, id, who)
	if ask.kind == "answer" and ask.yes ~= true then
		close(self, open :: SessionModel.Invite, theirs ~= nil)
	elseif theirs then
		duel(self, theirs)
	else
		local match = self.match or SessionModel.describe({ kind = "open", mode = "Duel", format = ask.format, hazards = ask.hazards }, nil, id) :: SessionModel.Match
		table.insert(self.invites, { from = id, to = who, open = true, ends = self.io.now() + SessionModel.INVITE, rest = 0, format = match.format, hazards = match.hazards })
	end
end

-- Somebody asks for something. False and why, if it is not theirs to ask for now.
function Session.ask(self: Session, id: number, ask: SessionModel.Ask): (boolean, string?)
	if not self.seats[id] then
		return false, "loading"
	end
	local ok, why = SessionModel.can(stateOf(self), id, ask, self.io.now())
	if not ok then
		return false, why
	end
	local own, kind = self.seats[id], ask.kind
	self.dirty = true
	if kind == "open" then
		local match = SessionModel.describe(ask, nil, id) :: SessionModel.Match
		local queue = those(self, "Queue")
		self.match = match
		go(self, "Gather")
		seat(self, id, "In")
		for _, p in if match.open then queue else {} do
			if p.id ~= id and p.loaded then
				join(self, p.id)
			end
		end
		if not match.open then
			load(self)
		end
	elseif kind == "change" then
		self.match = SessionModel.describe(ask, self.match, id)
		for i, p in those(self, "In") do
			if i > modeOf(self.match :: SessionModel.Match).most and p.id ~= id then
				seat(self, p.id, "Queue")
			end
			self.seats[p.id].ready, self.seats[p.id].vote = false, "" -- that was for another match
		end
	elseif kind == "start" then
		load(self)
	elseif kind == "ready" then
		own.ready = ask.yes ~= false
		if self.stage == "Match" then
			return true, nil -- see hurry
		end
		local all = true
		for _, p in those(self, "In") do
			all = all and self.seats[p.id].ready
		end
		if all and #those(self, "In") >= modeOf(self.match :: SessionModel.Match).least then
			load(self)
		end
	elseif kind == "vote" then
		own.vote = ask.arena or ""
	elseif kind == "again" then
		own.again = ask.yes ~= false
	elseif kind == "join" then
		join(self, id)
	elseif kind == "leave" then
		leave(self, id)
	elseif kind == "invite" or kind == "answer" then
		invite(self, id, ask)
	end
	return true, nil
end

-- Without a menu.
local function automatic(self: Session, ask: SessionModel.Ask)
	local first: Someone? = nil
	for _, p in self.people do
		if p.loaded then
			first = first or p
			if self.seats[p.id].role == "Hall" and self.stage ~= "Hall" and self.stage ~= "Results" then
				self:ask(p.id, { kind = "join" })
			end
		end
	end
	if self.stage == "Hall" and first then
		local queue = those(self, "Queue")
		self:ask(if queue[1] and queue[1].loaded then queue[1].id else first.id, ask)
	elseif self.stage == "Gather" and #those(self, "In") >= modeOf(self.match :: SessionModel.Match).least then
		load(self)
	end
end

-- The server closes: what has been done so far counts.
function Session.close(self: Session)
	if self.stage == "Match" then
		report(self, false, "Closed", 0)
		for _, id in self.tally.order do
			finish(self, id, false)
		end
	end
end

-- Once per frame.
function Session.step(self: Session, dt: number)
	local now = self.io.now()
	local people, here = self.io.people(), {} :: { [number]: boolean }
	for _, p in people do
		here[p.id] = true
		if not self.seats[p.id] then
			seat(self, p.id, "Hall")
		end
	end
	for id in table.clone(self.seats) do
		if not here[id] then
			self.people = people
			leave(self, id)
			self.seats[id] = nil
			self.dirty = true
		end
	end
	self.people = people
	if self.match then
		hostOf(self, self.match)
	end
	if self.auto then
		automatic(self, self.auto)
	end
	expire(self)
	if self.stage == "Hall" then
		if self.ends ~= 0 and (now >= self.ends or #those(self, "Queue") == 0) then
			for _, p in those(self, "Queue") do
				seat(self, p.id, "Hall") -- they have had their turn
			end
			go(self, "Hall")
		end
	elseif self.stage == "Gather" then
		gather(self)
	elseif self.stage == "Loading" then
		if #those(self, "In") == 0 then
			toHall(self)
		elseif self.io.built() then
			if now - self.since >= Session.LOADING then
				begin(self)
			end
		elseif now - self.since > Session.LIMIT then
			if self.io.warn then
				self.io.warn("the arena did not stand in time, the match begins in the last one")
			end
			begin(self)
		end
	elseif self.stage == "Match" then
		play(self, dt)
	elseif self.stage == "Results" then
		results(self)
	end
	if self.dirty or now >= self.nextTell then
		self.dirty, self.nextTell = false, now + TELL
		self.io.tell(stateOf(self))
	end
end

-- What the world asks ------------------------------------------------------------------------------------------------
-- Whether this one has a body now.
function Session.body(self: Session, id: number): boolean
	local s = self.seats[id]
	if not s or self.stage == "Loading" then
		return false
	end
	return self.stage == "Hall" or self.stage == "Gather" or s.role == "In"
end

-- The how manieth of those who take part this one is.
function Session.seat(self: Session, id: number): number?
	for i, p in those(self, "In") do
		if p.id == id then
			return i
		end
	end
	return nil
end

-- Whether somebody stands up again who fell so many seconds ago.
function Session.returns(self: Session, id: number, fallen: number): boolean
	if self.stage == "Match" then
		return (self.course :: Course.Course):admits(id, fallen)
	end
	return (self.stage == "Hall" or self.stage == "Gather") and fallen >= RETURN
end

-- Side and safety of a body (Arena.spares), and whether it has to stay where it is (SessionModel.still). Outside a match
-- nobody can be harmed.
function Session.stance(self: Session, id: number): (string?, boolean, boolean)
	if self.stage == "Match" then
		local course = self.course :: Course.Course
		local side, safe = course:stance(id)
		return side, safe, course.state.phase == SessionModel.STILL
	end
	return nil, true, false
end

-- Where a deed is counted: for the match, and in a run for the wave as well.
local function tallies(self: Session): { Tally.Tally }
	local part = self.part
	return if self.stage ~= "Match" then {} elseif part and part.tally ~= self.tally then { self.tally, part.tally } else { self.tally }
end

-- This one has struck. Only a fight counts: before and after it there is nobody to be struck.
function Session.struck(self: Session, id: number)
	if self.stage ~= "Match" then
		return
	end
	local course = self.course :: Course.Course
	course:struck(id)
	for _, tally in if Report.FIGHT[course.state.phase] then tallies(self) else {} do
		tally:struck(id)
	end
end

-- A body was wounded by a player, and a body has fallen: see Tally. body: the same thing in both. player: whose body it is.
function Session.wounded(self: Session, body: any, by: number, player: number?)
	for _, tally in tallies(self) do
		tally:wounded(body, by, player)
	end
end
function Session.maimed(self: Session, by: number, limbs: number)
	for _, tally in tallies(self) do
		tally:maimed(by, limbs)
	end
end
function Session.parried(self: Session, by: number)
	for _, tally in tallies(self) do
		tally:parried(by)
	end
end
function Session.fell(self: Session, body: any, fall: Course.Fall)
	if self.stage == "Match" then
		for _, tally in tallies(self) do
			tally:fell(body, fall.player, fall.kind, fall.by)
		end
		self.dirty = true;
		(self.course :: Course.Course):fell(fall)
	end
end

return Session
