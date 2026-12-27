--!strict
-- What everybody may know about the session, and what a client may ask of it: the contract between the server (Modes/Session)
-- and whatever draws it (menu, HUD, results, watching). Pure: no services, no Instances.
--
-- SERVER -> EVERYBODY: attributes of the folder CombatNet, so that whoever comes late sees the same. `read` makes one table
-- of them; read it again whole on AttributeChanged. Never a part of it is told by a message.
-- CLIENT -> SERVER: the RemoteEvent `Session` in the same folder, FireServer(ask) with one of the tables of `Ask`.
-- SERVER -> THAT CLIENT: the same RemoteEvent, when an ask is refused: { refused = ask.kind, why = one of REASONS }.
-- SERVER -> EVERYBODY: the same RemoteEvent, once for every death: { fell = Fell }. It is news and no state: whoever comes later has missed it.
-- `can` is the rule the server goes by. The client uses the same function to know which buttons to show as possible.
--
-- WHO MAY DO WHAT in a server with strangers (one server, one match):
--   Whoever opens a match is its host. Only the host sets its difficulty and format, and only until it begins.
--   Nobody can end a match for others, or change one that runs: `leave` takes out whoever asks and nobody else.
--   A host cannot keep others waiting: GATHER seconds after the second one has joined the match begins by itself. When the
--   host goes, the one who has been in it longest is host.
--   Nobody can keep the arena for good: as long as others are queued, those who have just played cannot play again at once;
--   the first TURN seconds in the hall belong to the queue.
--   Whoever may open a match may ask one other for a duel. It is an offer: it runs out by itself, a No costs nothing, and the duel
--   begins with the Yes. Nobody is pestered: see invite in `can`.

export type Mode = "Endless" | "FreeForAll" | "Duel"
-- Hall: no match; everybody has a body, walks about, and nobody can be hurt. Gather: one is open, who takes part? Loading: the
-- arena is built and those who play are put in it. Match: the course (below) runs. Results: what became of it.
export type Stage = "Hall" | "Gather" | "Loading" | "Match" | "Results"
-- Hall: takes no part; watches while a match runs. In: plays; not alive: has fallen and watches until the course lets it back.
-- Next: comes in with the next wave, or at once in Free For All. Queue: wants the next match, and watches this one.
export type Role = "Hall" | "In" | "Next" | "Queue"
export type Person = {
	id: number, name: string, -- UserId, DisplayName
	role: Role,
	loaded: boolean, -- its game shows something; before that it counts for nothing
	ready: boolean, -- in Gather, and between two waves of a run
	vote: string, -- id of an arena, "" for none
	fighter: number, -- id in ClientWorld.fighters, for what is left of the body and for watching; 0: it has none
	alive: boolean,
	kills: number, -- opponents felled; in Free For All and Duel players
	falls: number,
	rounds: number, -- won, in a duel
}
export type Match = {
	mode: Mode,
	difficulty: string, -- of DIFFICULTIES; "" where it does not matter
	format: string, -- of the mode's formats; "" for Endless
	open: boolean, -- others may join
	hazards: boolean,
	host: number, -- UserId
}
-- A duel that one has asked another for. open: it waits for an answer until `ends`. Else it is over, by a No, by itself or because one
-- of them is not free any more: until `rest` nobody can ask that other, and until `ends` not this one.
export type Invite = { from: number, to: number, open: boolean, ends: number, rest: number, format: string, hazards: boolean } -- from, to: UserIds
export type Choice = { arena: string, title: string, votes: number }
-- One of those who took part, best first. best: the best wave of this player at this difficulty with this run counted, 0 where
-- there is none. record: this run set it. monsters: how many of the kills were monsters. helped: wounded what another felled.
-- limbs: of opponents, made useless. wave: reached by this one, who may have gone before the others.
export type Line = {
	id: number, name: string, kills: number, monsters: number, helped: number, falls: number, rounds: number, best: number, record: boolean,
	limbs: number, parries: number, wave: number,
}
-- why: Fallen (all of them), Left (nobody stayed), Goal (kills or rounds reached), Time, Last (one still stands), Draw.
export type Results = { why: string, wave: number, seconds: number, winner: number, lines: { Line } } -- winner: UserId, 0: nobody
-- The course of the match. Its phases, by mode:
--   Endless: Breath (who comes and when), Fight, Won, Move (the arena changes: `arena`, `layout` are the new ones), Lost.
--   Free For All: Ready (countdown, nobody can be hurt or leaves their place: `still`), Fight, Overtime (even at the end: the next kill decides), Over.
--   Duel: Ready, Fight, Round (somebody has won it, or `won` = 0: drawn), Over.
export type Course = {
	phase: string,
	ends: number, -- server time at which the phase ends by itself, 0: when it is decided
	title: string, -- of the wave
	wave: number, left: number, -- opponents who stand or are still to come
	kinds: { string }, -- who comes; "Raider*" is an elite one
	boss: boolean, -- the first of them is a great opponent
	returns: number, -- seconds after which the fallen come back; 0: with the next wave or round, or, in "Last", not at all
	round: number, goal: number, -- goal: kills or rounds that win, 0: none
	won: number, -- UserId of who won the last round
	event: Event?, -- in the Fight of an Endless wave, from the moment on in which it is told
}
-- Something the arena itself does. id: in EVENTS. at, ends: server times of its beginning, which is told some seconds before, and of its end.
export type Event = { id: string, at: number, ends: number }
export type State = {
	stage: Stage,
	ends: number, -- server time at which the stage ends by itself, 0: when somebody decides
	match: Match?, -- nil in the hall
	since: number, -- server time at which the match began
	arena: string, layout: string, -- titles to show; while it changes, those of the coming one, "" until it is chosen
	choices: { Choice }, -- arenas to vote for, in Gather; empty: there is no vote
	people: { Person }, -- everybody on the server, in the order in which they came
	invites: { Invite },
	course: Course?, -- in Match and Results
	results: Results?, -- in Results
}
-- name, by: who fell, and who gets it, as it is written on the screen; id, byId: their UserIds, if they are players. edge: over an edge.
export type Fell = { name: string, id: number?, by: string?, byId: number?, edge: boolean? }
export type Ask = {
	kind: "open" | "change" | "start" | "ready" | "vote" | "join" | "leave" | "again" | "invite" | "answer",
	-- invite: whom to a duel, with format and hazards. If they have asked for one themselves it is a Yes.
	-- answer: whose invitation, and yes; without a yes also one's own, which is taken back by that.
	who: number?,
	-- open, change (what is left out stays): the match. Endless alone and closed begins at once.
	mode: string?, difficulty: string?, format: string?, open: boolean?, hazards: boolean?,
	yes: boolean?, -- ready: in Gather for the match, between two waves of a run for the next one, see hurries
	arena: string?, -- vote
}

local SessionModel = {}

SessionModel.REMOTE = "Session"
SessionModel.GATHER = 30 -- seconds after the second one has joined at which a match begins by itself
SessionModel.TURN = 10 -- seconds in the hall that belong to those who were queued
SessionModel.STILL = "Ready" -- the phase in which nobody leaves their place, see still
SessionModel.REST, SessionModel.WON = "Breath", "Won" -- the phases of a run that are cut short when everybody in it is ready
SessionModel.HURRY = 3 -- seconds that are left of the breath then
SessionModel.INVITE = 20 -- seconds an invitation waits for an answer
SessionModel.AGAIN, SessionModel.NO = 60, 300 -- seconds after its end in which the same one cannot ask the same other again; the second after a No
SessionModel.QUIET = 20 -- seconds after its end in which nobody can ask that other
SessionModel.RESULTS = 25 -- seconds the results stay; those who asked for another go then have it

-- What the arena does of its own, for the line that tells it. about: what to do about it.
SessionModel.EVENTS = {
	Engine = { title = "The old engine fires", about = "Leave the mark before the stone is there." },
} :: { [string]: { title: string, about: string } }

export type Format = { id: string, title: string, goal: number, seconds: number } -- seconds: of a match, or of a duel's round
export type ModeInfo = { id: string, title: string, about: string, least: number, most: number, formats: { Format } }
-- The numbers here are the rules: the server plays by them.
SessionModel.MODES = {
	{
		id = "Endless", title = "Endless Arena", about = "Wave after wave, each harder than the last. Alone or up to four together.",
		least = 1, most = 4, formats = {},
	},
	{
		id = "FreeForAll", title = "Free For All", about = "Everybody against everybody, and the arena against all.", least = 2, most = 8,
		formats = {
			{ id = "Kills", title = "First to ten", goal = 10, seconds = 600 },
			{ id = "Time", title = "Five minutes", goal = 0, seconds = 300 },
			{ id = "Last", title = "Last one standing", goal = 0, seconds = 300 },
		},
	},
	{
		id = "Duel", title = "Duel", about = "Two enter. Nothing but steel between them.", least = 2, most = 2,
		formats = {
			{ id = "Three", title = "Best of three", goal = 2, seconds = 120 },
			{ id = "Five", title = "Best of five", goal = 3, seconds = 120 },
		},
	},
} :: { ModeInfo }
SessionModel.DIFFICULTIES = {
	{ id = "Easy", title = "Easy", about = "Few at a time, long breaths, and a monster every fifth wave. It still gets hard." },
	{ id = "Normal", title = "Normal", about = "The arena as it is meant to be." },
	{ id = "Hard", title = "Hard", about = "Better opponents sooner, more of them at once, hardly a breath." },
} :: { { id: string, title: string, about: string } }

-- Why an ask was refused, as a sentence to show.
SessionModel.REASONS = {
	loading = "Still loading.",
	running = "A match is open already: join it.",
	turn = "Others have waited: the arena is theirs first.",
	host = "Only the host can do that.",
	begun = "It has begun.",
	few = "Not enough players.",
	nothing = "There is nothing to join.",
	already = "You are in it already.",
	outside = "You take no part in it.",
	unknown = "There is no such thing.",
	asked = "You have asked somebody already.",
	busy = "They cannot be asked now.",
	again = "You have just asked them.",
	late = "That offer is over.",
} :: { [string]: string }

function SessionModel.mode(id: string?): ModeInfo?
	for _, m in SessionModel.MODES do
		if m.id == id then
			return m
		end
	end
	return nil
end

local function named(list: { any }, id: any): any?
	for _, one in list do
		if one.id == id then
			return one
		end
	end
	return nil
end

-- The numbers of a match's format; Endless has none.
function SessionModel.format(match: Match): Format?
	local mode = SessionModel.mode(match.mode)
	return if mode then named(mode.formats, match.format) else nil
end

function SessionModel.person(state: State, id: number): Person?
	return named(state.people, id)
end

function SessionModel.count(state: State, ...: Role): number
	local n = 0
	for _, p in state.people do
		n += if table.find({ ... }, p.role) then 1 else 0
	end
	return n
end

-- Whether this one has to stay where they are: before a fight against others everybody turns, guards and changes the weapon,
-- but does not walk, roll or strike (a lunge is a step). Else the fight is decided before it has begun.
function SessionModel.still(state: State, id: number): boolean
	local me = SessionModel.person(state, id)
	return state.stage == "Match" and state.course ~= nil and state.course.phase == SessionModel.STILL and me ~= nil and me.role == "In"
end

-- From the end of a wave to the next one everybody can say once to be ready for it.
function SessionModel.rests(phase: string): boolean
	return phase == SessionModel.REST or phase == SessionModel.WON
end

-- Whether it is of use that this one says { kind = "ready" } now, for the next wave to come sooner: whether to show the key.
function SessionModel.hurries(state: State, id: number, now: number): boolean
	local me, course = SessionModel.person(state, id), state.course
	if state.stage ~= "Match" or not course or not me or me.role ~= "In" or me.ready then
		return false
	end
	-- the end of a wave is short, but the breath is still to come; and whoever has fallen in it is back by then
	return course.phase == SessionModel.WON or (course.phase == SessionModel.REST and me.alive and course.ends - now > SessionModel.HURRY)
end

-- What somebody would become who joins now.
function SessionModel.place(state: State, id: number): Role
	local match = state.match
	local mode = match and SessionModel.mode(match.mode)
	if not match or not mode or state.stage == "Hall" or state.stage == "Results" then
		return "Queue"
	end
	local taken = SessionModel.count(state, "In", "Next")
	if not match.open or taken >= mode.most then
		return "Queue"
	elseif state.stage == "Gather" then
		return "In"
	end
	return if match.mode == "Endless" or (match.mode == "FreeForAll" and match.format ~= "Last") then "Next" else "Queue"
end

-- The match an ask describes, on top of `from`; nil: there is no such match.
function SessionModel.describe(ask: Ask, from: Match?, host: number): Match?
	local mode = SessionModel.mode(ask.mode or (if from then from.mode else nil))
	if not mode then
		return nil
	end
	local same = from ~= nil and from.mode == mode.id
	local difficulty, format = "", ""
	if mode.id == "Endless" then
		difficulty = ask.difficulty or (if same then (from :: Match).difficulty else "Normal")
		if not named(SessionModel.DIFFICULTIES, difficulty) then
			return nil
		end
	else
		format = ask.format or (if same then (from :: Match).format else mode.formats[1].id)
		if not named(mode.formats, format) then
			return nil
		end
	end
	local open, hazards = ask.open, ask.hazards
	if open == nil then
		open = if same then (from :: Match).open else true
	end
	if hazards == nil then
		hazards = if same then (from :: Match).hazards else mode.id ~= "Duel"
	end
	return {
		mode = mode.id :: any, difficulty = difficulty, format = format, open = open == true or mode.least > 1,
		hazards = hazards == true or mode.id ~= "Duel", host = host,
	}
end

-- The invitation from one to another that still waits for an answer.
function SessionModel.invited(state: State, from: number, to: number): Invite?
	for _, i in state.invites do
		if i.open and i.from == from and i.to == to then
			return i
		end
	end
	return nil
end

-- Whether a duel of this one could begin now if another said yes: with a match of its own, or in the one it has opened and waits in alone.
function SessionModel.duels(state: State, id: number, now: number): (boolean, string?)
	local me, match = SessionModel.person(state, id), state.match
	if not me then
		return false, "late"
	elseif state.stage == "Hall" then
		return now >= state.ends or me.role == "Queue", "turn"
	end
	return state.stage == "Gather" and match ~= nil and match.mode == "Duel" and match.host == id and SessionModel.count(state, "In") == 1, "running"
end

local function invites(state: State, me: Person, ask: Ask, now: number): (boolean, string?)
	local other = if ask.who then SessionModel.person(state, ask.who) else nil
	if not other or other.id == me.id then
		return false, "unknown"
	elseif ask.kind == "answer" and ask.yes ~= true then
		return (SessionModel.invited(state, other.id, me.id) or SessionModel.invited(state, me.id, other.id)) ~= nil, "late"
	elseif ask.kind == "answer" or SessionModel.invited(state, other.id, me.id) then
		if not SessionModel.invited(state, other.id, me.id) then
			return false, "late"
		end
		return SessionModel.duels(state, other.id, now)
	end
	local can, why = SessionModel.duels(state, me.id, now)
	if not can then
		return false, why
	elseif not other.loaded or other.role == "In" or other.role == "Next" then
		return false, "busy"
	end
	for _, i in state.invites do
		if i.open and i.from == me.id then
			return false, "asked"
		elseif i.to == other.id and i.from == me.id then
			return false, "again"
		elseif i.to == other.id and (i.open or now < i.rest) then
			return false, "busy"
		end
	end
	return SessionModel.describe({ kind = "open", mode = "Duel", format = ask.format, hazards = ask.hazards }, nil, me.id) ~= nil, "unknown"
end

-- Whether this one may do that now, and if not, why not (a key of REASONS). now: server time.
function SessionModel.can(state: State, id: number, ask: Ask, now: number): (boolean, string?)
	local me, match, stage, kind = SessionModel.person(state, id), state.match, state.stage, ask.kind
	if not me or not me.loaded then
		return false, "loading"
	elseif kind == "open" then
		if stage ~= "Hall" then
			return false, "running"
		elseif now < state.ends and me.role ~= "Queue" then
			return false, "turn"
		end
		return SessionModel.describe(ask, nil, id) ~= nil, "unknown"
	elseif kind == "join" then
		if stage == "Hall" or not match then
			return false, "nothing"
		end
		return me.role == "Hall", "already"
	elseif kind == "invite" or kind == "answer" then
		return invites(state, me, ask, now)
	elseif me.role == "Hall" then
		return false, "outside"
	elseif kind == "leave" then
		return true, nil
	elseif kind == "again" then
		if stage ~= "Results" then
			return false, "running"
		elseif me.role ~= "In" then
			return false, "outside"
		end
		return SessionModel.count(state, "Queue") == 0, "turn"
	elseif kind == "ready" and stage == "Match" and state.course and SessionModel.rests(state.course.phase) then
		return me.role == "In" and (me.alive or state.course.phase == SessionModel.WON), "outside"
	elseif stage ~= "Gather" or not match then
		return false, if stage == "Hall" then "nothing" else "begun"
	elseif me.role ~= "In" then
		return false, "outside"
	elseif kind == "ready" then
		return true, nil
	elseif kind == "vote" then
		for _, c in state.choices do
			if c.arena == ask.arena then
				return true, nil
			end
		end
		return false, "unknown"
	elseif match.host ~= id then
		return false, "host"
	elseif kind == "change" then
		return SessionModel.describe(ask, match, id) ~= nil, "unknown"
	elseif kind == "start" then
		return SessionModel.count(state, "In") >= (SessionModel.mode(match.mode) :: ModeInfo).least, "few"
	end
	return false, "unknown"
end

-- What came over the remote as an ask, or nil. Only the shape is looked at here; `can` says whether it may be done.
function SessionModel.ask(value: unknown): Ask?
	if type(value) ~= "table" then
		return nil
	end
	local v = value :: any
	if not table.find({ "open", "change", "start", "ready", "vote", "join", "leave", "again", "invite", "answer" }, v.kind) then
		return nil
	end
	local out: any = { kind = v.kind }
	for _, name in { "mode", "difficulty", "format", "arena" } do
		local word = v[name]
		if word ~= nil then
			if type(word) ~= "string" or #word > 32 then
				return nil
			end
			out[name] = word
		end
	end
	for _, name in { "open", "hazards", "yes" } do
		local flag = v[name]
		if flag ~= nil then
			if type(flag) ~= "boolean" then
				return nil
			end
			out[name] = flag
		end
	end
	if v.who ~= nil then
		if type(v.who) ~= "number" or v.who ~= v.who or math.abs(v.who) > 2 ^ 53 then
			return nil
		end
		out.who = v.who
	end
	return out
end

-- The wire ----------------------------------------------------------------------------------------------------------
-- One attribute for every single value and one line of text for every list: rows by line break, fields by tab. A name cannot
-- contain either.
local function word(v: any): string
	return if type(v) == "boolean" then (if v then "1" else "0") else (string.gsub(tostring(v), "[\t\n]", " "))
end
local function rows(list: { any }, fields: { string }): string
	local out: { string } = {}
	for i, one in list do
		local row: { string } = {}
		for n, field in fields do
			row[n] = word(one[field])
		end
		out[i] = table.concat(row, "\t")
	end
	return table.concat(out, "\n")
end
-- Fields are read as what `like` has there.
local function unrows(text: unknown, fields: { string }, like: any): { any }
	local out: { any } = {}
	if type(text) ~= "string" or text == "" then
		return out
	end
	for _, line in string.split(text, "\n") do
		local parts, one = string.split(line, "\t"), {}
		for n, field in fields do
			local kind, part = type(like[field]), parts[n] or ""
			one[field] = if kind == "number" then tonumber(part) or 0 elseif kind == "boolean" then part == "1" else part
		end
		table.insert(out, one)
	end
	return out
end

local PERSON = { "id", "name", "role", "loaded", "ready", "vote", "fighter", "alive", "kills", "falls", "rounds" }
local PERSON_LIKE = { id = 0, name = "", role = "", loaded = true, ready = true, vote = "", fighter = 0, alive = true, kills = 0, falls = 0, rounds = 0 }
local LINE = { "id", "name", "kills", "monsters", "helped", "falls", "rounds", "best", "record", "limbs", "parries", "wave" }
local LINE_LIKE = { id = 0, name = "", kills = 0, monsters = 0, helped = 0, falls = 0, rounds = 0, best = 0, record = true, limbs = 0, parries = 0, wave = 0 }
local INVITE = { "from", "to", "open", "ends", "rest", "format", "hazards" }
local INVITE_LIKE = { from = 0, to = 0, open = true, ends = 0, rest = 0, format = "", hazards = true }
local CHOICE = { "arena", "title", "votes" }
local CHOICE_LIKE = { arena = "", title = "", votes = 0 }

-- Every attribute of the folder that is the session's. Those of the course keep the names they have had: Phase, Title, Wave,
-- Left, Kinds, Boss, Until, Return.
function SessionModel.write(s: State): { [string]: any }
	local m, c, r = s.match, s.course, s.results
	return {
		Stage = s.stage, Ends = s.ends, Since = s.since, Arena = s.arena, Layout = s.layout,
		Mode = if m then m.mode else "", Difficulty = if m then m.difficulty else "", Format = if m then m.format else "",
		Open = m ~= nil and m.open, Hazards = m ~= nil and m.hazards, Host = if m then m.host else 0,
		Choices = rows(s.choices, CHOICE), People = rows(s.people, PERSON), Invites = rows(s.invites, INVITE),
		Phase = if c then c.phase else "Empty", Until = if c then c.ends else 0, Title = if c then c.title else "", Wave = if c then c.wave else 0,
		Waves = 0, -- there is no last one
		Left = if c then c.left else 0, Kinds = if c then table.concat(c.kinds, ",") else "", Boss = c ~= nil and c.boss,
		Return = if c then c.returns else 0, Round = if c then c.round else 0, Goal = if c then c.goal else 0, Winner = if c then c.won else 0,
		Event = if c and c.event then c.event.id else "", EventAt = if c and c.event then c.event.at else 0, EventEnds = if c and c.event then c.event.ends else 0,
		Why = if r then r.why else "", ResultWave = if r then r.wave else 0, Seconds = if r then r.seconds else 0, Best = if r then r.winner else 0,
		Lines = if r then rows(r.lines, LINE) else "",
	}
end

-- The state as a client has it, whatever of it has arrived.
function SessionModel.read(a: { [string]: any }): State
	local kinds: string, phase: string = a.Kinds or "", a.Phase or "Empty"
	local state: State = {
		stage = a.Stage or "Hall", ends = a.Ends or 0, since = a.Since or 0, arena = a.Arena or "", layout = a.Layout or "",
		match = if (a.Mode or "") ~= "" then {
			mode = a.Mode, difficulty = a.Difficulty or "", format = a.Format or "", open = a.Open == true, hazards = a.Hazards == true, host = a.Host or 0,
		} else nil,
		choices = unrows(a.Choices, CHOICE, CHOICE_LIKE), people = unrows(a.People, PERSON, PERSON_LIKE),
		invites = unrows(a.Invites, INVITE, INVITE_LIKE),
		course = if phase ~= "Empty" then {
			phase = phase, ends = a.Until or 0, title = a.Title or "", wave = a.Wave or 0, left = a.Left or 0,
			kinds = if kinds ~= "" then string.split(kinds, ",") else {}, boss = a.Boss == true, returns = a.Return or 0,
			round = a.Round or 0, goal = a.Goal or 0, won = a.Winner or 0,
			event = if (a.Event or "") ~= "" then { id = a.Event, at = a.EventAt or 0, ends = a.EventEnds or 0 } else nil,
		} else nil,
		results = if (a.Why or "") ~= "" then {
			why = a.Why, wave = a.ResultWave or 0, seconds = a.Seconds or 0, winner = a.Best or 0, lines = unrows(a.Lines, LINE, LINE_LIKE),
		} else nil,
	}
	return state
end

return SessionModel
