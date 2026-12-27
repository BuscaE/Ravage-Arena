--!strict
-- What the menu and the results say and offer, worked out from the session (SessionModel): no instances here, CombatMenu and
-- CombatResults draw it. Whatever can be pressed carries the ask it sends, and whether the server would grant it.

local SessionModel = require(script.Parent.SessionModel)

type State = SessionModel.State
type Ask = SessionModel.Ask
export type Option = { value: string | boolean, title: string, on: boolean }
export type Row = { field: string, title: string, options: { Option }, about: string, can: boolean }
export type Action = { id: string, text: string, ask: Ask, can: boolean, why: string, loud: boolean }
export type Card = { id: string, title: string, about: string, who: string, rows: { Row }, action: Action }
export type Seat = { name: string, note: string, ready: boolean, own: boolean }
export type Place = { arena: string, title: string, votes: number, own: boolean, leads: boolean, ask: Ask, can: boolean }
-- Choose: nothing is open, three modes to open. Gather: one is open and waits. Side: one runs; what somebody who is not in it
-- can do, and how to get out for somebody who is. None: nothing is known yet.
export type Page = "None" | "Choose" | "Gather" | "Side"
export type View = {
	page: Page, title: string, below: string,
	clock: number?, -- whole seconds until it goes on by itself
	cards: { Card }, picked: number, -- Choose
	rows: { Row }, seats: { Seat }, places: { Place }, empty: number, -- Gather; empty: seats that are free
	asks: { AskRow }, -- the others who are here, to ask one of them for a duel; none where that makes no sense
	asking: boolean, -- Choose: they stand where the terms of the duel stood
	actions: { Action },
	shop: boolean, -- whether there is a way into the shop from here
}
-- Somebody who may be asked for a duel. on: they have been, and it waits.
export type AskRow = { name: string, note: string, ask: Ask, can: boolean, on: boolean }
-- A duel that is offered. mine: by this player. yes: what a press on that asks, for whoever has been asked; no: the same of a No, or of
-- taking it back.
export type Offer = { who: number, mine: boolean, name: string, says: string, seconds: number, yes: Ask?, can: boolean, no: Ask }
-- What a player has set for the next match, kept as long as they are here. asking: looks at whom to ask for a duel.
export type Pick = { mode: string, difficulty: string, open: boolean, hazards: boolean, formats: { [string]: string }, asking: boolean }
-- Of a ground plan, in shares of a square. round: 0..0.5 of the shorter side. line: only its outline.
export type Shape = { x: number, y: number, w: number, h: number, turn: number?, round: number?, line: boolean? }
export type Figure = { title: string, value: string }
export type Result = {
	title: string, below: string, grave: boolean, record: string?, -- record: said in ember, when there is one
	figures: { Figure }, columns: { string }, rows: { { name: string, note: string, cells: { string }, own: boolean, first: boolean } },
	clock: number?, actions: { Action },
}

local MenuModel = {}

MenuModel.SEATS, MenuModel.PLACES = 8, 4 -- most of them there is room for

function MenuModel.pick(): Pick
	return { mode = "Endless", difficulty = "Normal", open = false, hazards = false, formats = { FreeForAll = "Kills", Duel = "Three" }, asking = false }
end

-- Size of the menu's canvas (CANVAS points) on a screen: a phone is filled, a monitor keeps some of the arena around it.
MenuModel.CANVAS = Vector2.new(800, 372)
function MenuModel.scale(screen: Vector2): number
	local room = if math.min(screen.X, screen.Y) < 500 then Vector2.new(820, 384) else Vector2.new(920, 520)
	return math.min(screen.X / room.X, screen.Y / room.Y, 2.4)
end

-- How high, in points of the canvas, that is and what can be pressed on it. A phone is wide for its height, so the width says how
-- large everything is and some height is left: that goes to the buttons until a finger hits them.
MenuModel.PRESS, MenuModel.FINGER = 40, 44
local ROWS, EDGE = 4, 8 -- so many times on a page what can be pressed stands over other such things; and what stays free
function MenuModel.measure(screen: Vector2, touch: boolean): (number, number)
	local press, high, scale = MenuModel.PRESS, MenuModel.CANVAS.Y, MenuModel.scale(screen)
	if touch then
		local free = screen.Y / scale - EDGE - high
		press += math.clamp(MenuModel.FINGER / scale - press, 0, math.max(0, free / ROWS))
	end
	return press, high + ROWS * (press - MenuModel.PRESS)
end

-- "3:07".
function MenuModel.time(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local function clockOf(ends: number, now: number): number?
	return if ends > now then math.ceil(ends - now) else nil
end

local function action(state: State, me: number, now: number, id: string, text: string, ask: Ask, loud: boolean): Action
	local can, why = SessionModel.can(state, me, ask, now)
	return { id = id, text = text, ask = ask, can = can, why = if can or not why then "" else SessionModel.REASONS[why] or "", loud = loud }
end

-- "1 player", "2 to 8 players".
local function who(mode: SessionModel.ModeInfo): string
	if mode.least == mode.most then
		return `{mode.most} players`
	end
	return `{mode.least} to {mode.most} players`
end

local function formatAbout(mode: string, format: SessionModel.Format): string
	local minutes = format.seconds // 60
	if mode == "Duel" then
		return `{format.goal} rounds win. A round lasts {minutes} minutes at most.`
	elseif format.id == "Last" then
		return "One life. The last one standing wins."
	elseif format.goal > 0 then
		return `{format.goal} kills win. {minutes} minutes at most.`
	end
	return `Most kills after {minutes} minutes win.`
end

-- What can be set about a match, and what is set.
local function rowsOf(mode: SessionModel.ModeInfo, difficulty: string, format: string, open: boolean, hazards: boolean, can: boolean): { Row }
	local rows: { Row } = {}
	local function row(field: string, title: string, about: string, options: { Option })
		table.insert(rows, { field = field, title = title, options = options, about = about, can = can })
	end
	if mode.id == "Endless" then
		local options, about = {}, ""
		for _, d in SessionModel.DIFFICULTIES do
			table.insert(options, { value = d.id, title = d.title, on = d.id == difficulty })
			about = if d.id == difficulty then d.about else about
		end
		row("difficulty", "Difficulty", about, options)
		row("open", "Company", if open then "Whoever is here may join, later too." else "Nobody can join. It begins at once.", {
			{ value = false, title = "Alone", on = not open }, { value = true, title = "Together", on = open },
		})
		return rows
	end
	local options, about = {}, ""
	for _, f in mode.formats do
		table.insert(options, { value = f.id, title = f.title, on = f.id == format })
		about = if f.id == format then formatAbout(mode.id, f) else about
	end
	row("format", "Match", about, options)
	if mode.id == "Duel" then
		row("hazards", "Traps", if hazards then "The arena fights too." else "Nothing but the two of you.", {
			{ value = false, title = "Off", on = not hazards }, { value = true, title = "On", on = hazards },
		})
	end
	return rows
end

-- What the pick would open.
function MenuModel.open(pick: Pick, mode: string): Ask
	local ask: Ask = { kind = "open", mode = mode }
	if mode == "Endless" then
		ask.difficulty, ask.open = pick.difficulty, pick.open
	else
		ask.format = pick.formats[mode]
		if mode == "Duel" then
			ask.hazards = pick.hazards
		end
	end
	return ask
end

function MenuModel.set(pick: Pick, field: string, value: string | boolean)
	if field == "format" then
		pick.formats[pick.mode] = value :: string
	else
		(pick :: any)[field] = value
	end
end

local function named(list: { any }, id: string): string
	for _, one in list do
		if one.id == id then
			return one.title
		end
	end
	return ""
end

-- "Hard", "Best of three, traps": the match in a few words, without its mode.
function MenuModel.terms(match: SessionModel.Match): string
	if match.mode == "Endless" then
		return named(SessionModel.DIFFICULTIES, match.difficulty)
	end
	local mode, format = SessionModel.mode(match.mode), SessionModel.format(match)
	local title = if format then format.title else ""
	return if mode and mode.id == "Duel" and match.hazards then `{title}, with traps` else title
end

-- Everybody else who is here and has no fight to go to, in the order in which they came, so that nobody changes places under a thumb.
-- Why somebody cannot be asked now is their affair: it says the same for a No as for one whom another has asked.
local function asks(state: State, me: number, now: number, format: string, hazards: boolean): { AskRow }
	local rows: { AskRow } = {}
	for _, p in state.people do
		if p.id ~= me and p.role ~= "In" and p.role ~= "Next" and #rows < MenuModel.SEATS - 1 then
			local ask: Ask = { kind = "invite", who = p.id, format = format, hazards = hazards }
			local can = SessionModel.can(state, me, ask, now)
			local on = SessionModel.invited(state, me, p.id) ~= nil
			local note = if on then "Waiting" elseif not can then "Not now" elseif SessionModel.invited(state, p.id, me) then "Accept" else "Duel"
			table.insert(rows, { name = p.name, note = note, ask = ask, can = can, on = on })
		end
	end
	return rows
end

-- The duels that wait for an answer and have to do with this player: the one to answer first.
function MenuModel.offers(state: State, me: number, now: number): { Offer }
	local list: { Offer } = {}
	for _, mine in { false, true } do
		for _, i in state.invites do
			local who = if mine then i.to else i.from
			local other = SessionModel.person(state, who)
			if i.open and other and (if mine then i.from else i.to) == me and now < i.ends then
				local yes: Ask, no: Ask = { kind = "answer", who = who, yes = true }, { kind = "answer", who = who }
				local terms = MenuModel.terms({ mode = "Duel", format = i.format, hazards = i.hazards, difficulty = "", open = false, host = i.from })
				table.insert(list, {
					who = who, mine = mine, name = other.name, says = if mine then "has been asked for a duel" else `wants a duel: {string.lower(terms)}`,
					seconds = math.ceil(i.ends - now), yes = if mine then nil else yes, can = (SessionModel.can(state, me, yes, now)), no = no,
				})
			end
		end
	end
	return list
end

-- An arena by its title, and with its layout: "The Colosseum: The Old Ring". The server names an arena by its id.
function MenuModel.titled(arena: string): string
	local plan = MenuModel.PLANS[arena]
	return if plan then plan.title else arena
end
-- The lines of its ground plan; arena: its id or its title.
function MenuModel.plan(arena: string): { Shape }
	for id, plan in MenuModel.PLANS do
		if id == arena or plan.title == arena then
			return plan.shapes
		end
	end
	return {}
end
function MenuModel.placed(arena: string, layout: string): string
	local title = MenuModel.titled(arena)
	return if layout == "" then title elseif title == "" then layout else `{title}: {layout}`
end

-- What stands on the curtain while the arena changes; nil: it does not.
function MenuModel.change(state: State): string?
	local match, course = state.match, state.course
	if not match then
		return nil
	elseif state.stage == "Loading" then
		local mode = SessionModel.mode(match.mode)
		return `{if mode then mode.title else match.mode}, {MenuModel.terms(match)}`
	elseif state.stage == "Match" and course and course.phase == "Move" then
		return `Wave {course.wave}`
	end
	return nil
end

-- When somebody comes in whose role is Next.
function MenuModel.enters(state: State): string
	return if state.match and state.match.mode == "Endless" then "You come in with the next wave" else "You come in at once"
end

-- In no match that has begun, as the server sees it (Host.plays): what one carries can be changed.
function MenuModel.resting(state: State, me: number): boolean
	local own = SessionModel.person(state, me)
	return own == nil or own.role ~= "In" or not (state.stage == "Loading" or state.stage == "Match")
end
-- Nobody can come and strike this player: time to look at other things.
function MenuModel.idle(state: State, me: number): boolean
	local own = SessionModel.person(state, me)
	return own ~= nil and (MenuModel.resting(state, me) or (state.stage == "Match" and not own.alive))
end

function MenuModel.view(state: State, me: number, now: number, pick: Pick): View
	local view: View = {
		page = "None", title = "", below = "", clock = nil, cards = {}, picked = 1, rows = {}, seats = {}, places = {}, empty = 0, asks = {}, asking = false, actions = {}, shop = MenuModel.idle(state, me),
	}
	local own, match = SessionModel.person(state, me), state.match
	if not own then
		return view
	end
	if state.stage == "Hall" or not match then
		view.page, view.title = "Choose", "Choose your fight"
		view.clock = clockOf(state.ends, now)
		view.below = if #state.people == 1 then "You are alone here" else `{#state.people} players are here`
		for i, mode in SessionModel.MODES do
			local card = {
				id = mode.id, title = mode.title, about = mode.about, who = who(mode),
				rows = rowsOf(mode, pick.difficulty, pick.formats[mode.id] or "", pick.open, pick.hazards, true),
				action = action(state, me, now, "open", if mode.id == "Endless" and not pick.open then "Enter the arena" else "Gather players", MenuModel.open(pick, mode.id), true),
			}
			view.cards[i] = card
			if mode.id == pick.mode then
				view.picked = i
			end
		end
		if pick.mode == "Duel" then
			view.asks = asks(state, me, now, pick.formats.Duel, pick.hazards)
			view.asking = pick.asking and #view.asks > 0
		end
		return view
	end

	local mode = SessionModel.mode(match.mode) :: SessionModel.ModeInfo
	view.title, view.below = mode.title, MenuModel.terms(match)
	local inside = own.role ~= "Hall"
	if state.stage ~= "Gather" then
		view.page = "Side"
		local course = state.course
		if course and match.mode == "Endless" and course.wave > 0 then
			view.below = `{view.below}, wave {course.wave}`
		end
		if own.role == "In" then
			table.insert(view.actions, action(state, me, now, "leave", "Leave the fight", { kind = "leave" }, false))
		elseif inside then
			view.below = if own.role == "Next" then `{view.below}. {MenuModel.enters(state)}.` else `{view.below}. You are in the next match.`
			table.insert(view.actions, action(state, me, now, "leave", "Rather not", { kind = "leave" }, false))
		else
			local place = SessionModel.place(state, me)
			table.insert(view.actions, action(state, me, now, "join", if place == "Queue" then "Play the next match" else "Join the fight", { kind = "join" }, true))
		end
		return view
	end

	view.page = "Gather"
	view.clock = clockOf(state.ends, now)
	view.rows = rowsOf(mode, match.difficulty, match.format, match.open, match.hazards, match.host == me)
	if mode.id == "Endless" then
		table.remove(view.rows) -- whoever gathers others does not want to be alone
	end
	local most = 0
	for _, c in state.choices do
		most = math.max(most, c.votes)
	end
	for i, c in state.choices do
		if i <= MenuModel.PLACES then
			local ask: Ask = { kind = "vote", arena = c.arena }
			view.places[i] = { arena = c.arena, title = c.title, votes = c.votes, own = own.vote == c.arena, leads = most > 0 and c.votes == most, ask = ask, can = (SessionModel.can(state, me, ask, now)) }
		end
	end
	for _, p in state.people do
		if p.role == "In" and #view.seats < MenuModel.SEATS then
			local note = if not p.loaded then "Loading" elseif p.ready then "Ready" elseif p.id == match.host then "Host" else ""
			table.insert(view.seats, { name = p.name, note = note, ready = p.ready, own = p.id == me })
		end
	end
	view.empty = math.max(0, math.min(mode.most, MenuModel.SEATS) - #view.seats)
	if mode.id == "Duel" and match.host == me and #view.seats == 1 then -- nobody has come yet
		view.asks = asks(state, me, now, match.format, match.hazards)
	end
	if not inside then
		view.actions[1] = action(state, me, now, "join", if SessionModel.place(state, me) == "Queue" then "Play the next match" else "Join", { kind = "join" }, true)
		return view
	end
	if own.role == "In" then
		if match.host == me then
			table.insert(view.actions, action(state, me, now, "start", "Begin", { kind = "start" }, true))
		end
		table.insert(view.actions, action(state, me, now, "ready", if own.ready then "Not ready" else "Ready", { kind = "ready", yes = not own.ready }, match.host ~= me and not own.ready))
	end
	table.insert(view.actions, action(state, me, now, "leave", "Leave", { kind = "leave" }, false))
	return view
end

-- Whether the menu opens or shuts by itself when this happens; nil: it stays as it is. before: the stage until now.
function MenuModel.turn(before: string?, state: State, me: number): boolean?
	if before == state.stage then
		return nil
	end
	local own = SessionModel.person(state, me)
	if state.stage == "Hall" then
		return true
	elseif state.stage == "Gather" then
		return if own and own.role == "In" then true else nil
	end
	return false
end

-- One line for somebody whose menu is shut and who does not fight: what goes on, and that there is something to do about it.
function MenuModel.strip(state: State, me: number): string?
	local own, match = SessionModel.person(state, me), state.match
	if not own then
		return nil
	elseif state.stage == "Hall" or not match then
		return "Choose your fight"
	elseif state.stage == "Gather" then
		return if own.role == "In" then "Your match gathers" else "A match is open: join"
	elseif state.stage ~= "Match" or own.role == "In" then
		return nil
	elseif own.role == "Next" then
		return MenuModel.enters(state)
	elseif own.role == "Queue" then
		return "You are in the next match"
	end
	return if SessionModel.place(state, me) == "Queue" then "Play the next match" else "Join the fight"
end

-- Results -----------------------------------------------------------------------------------------------------------
local ENDS: { [string]: string } = {
	Fallen = "The arena keeps what it took", Left = "Nobody stayed", Goal = "", Time = "The time is up", Last = "Nobody else stands", Draw = "Nobody has won",
}

function MenuModel.results(state: State, me: number, now: number): Result?
	local r, match = state.results, state.match
	if state.stage ~= "Results" or not r or not match then
		return nil
	end
	local endless, duel = match.mode == "Endless", match.mode == "Duel"
	local mine: SessionModel.Line? = nil
	local kills, monsters = 0, 0
	for _, line in r.lines do
		mine = if line.id == me then line else mine
		kills += line.kills
		monsters += line.monsters
	end
	local out: Result = {
		title = "", below = ENDS[r.why] or "", grave = false, record = nil, figures = {}, columns = {}, rows = {}, clock = clockOf(state.ends, now), actions = {},
	}
	if endless then
		out.title, out.grave = `Wave {r.wave}`, true
		out.figures = {
			{ title = "Felled", value = tostring(kills) }, { title = "Monsters", value = tostring(monsters) }, { title = "Time", value = MenuModel.time(r.seconds) },
		}
		if mine and mine.best > 0 then
			table.insert(out.figures, { title = `Best, {MenuModel.terms(match)}`, value = tostring(mine.best) })
			out.record = if mine.record then "Your farthest yet" else nil
		end
		if mine and #r.lines == 1 then -- nobody to compare with: it stands large by itself
			table.insert(out.figures, 3, { title = "Limbs", value = tostring(mine.limbs) })
			table.insert(out.figures, 4, { title = "Parries", value = tostring(mine.parries) })
		end
		out.columns = { "Felled", "Limbs", "Parries", "Helped", "Falls" }
	else
		local winner = nil
		for _, line in r.lines do
			winner = if line.id == r.winner then line.name else winner
		end
		if r.why == "Left" and winner then -- somebody did stay, and may have won fewer rounds than who went
			local gone = if duel and #r.lines == 2 then r.lines[if r.lines[1].id == r.winner then 2 else 1].name else "Everybody else"
			out.below = `{gone} has left`
		end
		out.title = if r.winner == 0 then "Draw" elseif r.winner == me then "Victory" else `{winner or "Somebody"} wins`
		out.grave = r.winner ~= 0 and r.winner ~= me and mine ~= nil
		out.columns = if duel then { "Rounds", "Limbs", "Parries", "Falls" } else { "Kills", "Limbs", "Parries", "Falls" }
		out.figures = { { title = "Time", value = MenuModel.time(r.seconds) } }
	end
	if #r.lines > 1 then
		for i, line in r.lines do
			if i > MenuModel.SEATS then
				break
			end
			local cells = if endless then { line.kills, line.limbs, line.parries, line.helped, line.falls } else { if duel then line.rounds else line.kills, line.limbs, line.parries, line.falls }
			local words = {}
			for k, n in cells do
				words[k] = tostring(n)
			end
			out.rows[i] = { name = line.name, note = if endless and line.wave < r.wave then `until wave {line.wave}` else "", cells = words, own = line.id == me, first = line.id == r.winner or (endless and i == 1) }
		end
	end
	local own = SessionModel.person(state, me)
	if own and own.role == "In" then
		out.actions = {
			action(state, me, now, "again", "Once more", { kind = "again" }, true),
			action(state, me, now, "leave", "To the hall", { kind = "leave" }, false),
		}
	elseif own and own.role == "Hall" then
		out.actions = { action(state, me, now, "join", "Play the next match", { kind = "join" }, true) }
	end
	return out
end

-- Arenas by their id: the title, and a ground plan for a vote and for the change to it, which shows what makes the arena what it is.
local function ringOf(n: number, radius: number, size: number, from: number): { Shape }
	local out: { Shape } = {}
	for i = 0, n - 1 do
		local a = from + i * 2 * math.pi / n
		out[i + 1] = { x = 0.5 + math.cos(a) * radius, y = 0.5 + math.sin(a) * radius, w = size, h = size, round = 0.5 }
	end
	return out
end
local COLOSSEUM = ringOf(4, 0.27, 0.09, 0.67)
table.insert(COLOSSEUM, { x = 0.5, y = 0.5, w = 0.94, h = 0.94, round = 0.5, line = true })
table.insert(COLOSSEUM, { x = 0.5, y = 0.5, w = 0.24, h = 0.24, round = 0.5, line = true })
MenuModel.PLANS = {
	Colosseum = { title = "The Colosseum", shapes = COLOSSEUM },
	Underground = { title = "The Underground", shapes = {
		{ x = 0.5, y = 0.5, w = 0.96, h = 0.58, line = true }, { x = 0.5, y = 0.27, w = 0.8, h = 0.05 }, { x = 0.5, y = 0.73, w = 0.8, h = 0.05 },
		{ x = 0.3, y = 0.5, w = 0.12, h = 0.16 }, { x = 0.52, y = 0.44, w = 0.12, h = 0.1 }, { x = 0.72, y = 0.55, w = 0.16, h = 0.1 },
	} },
	Nexus = { title = "The Nexus", shapes = {
		{ x = 0.5, y = 0.5, w = 0.34, h = 0.34, line = true }, { x = 0.15, y = 0.5, w = 0.2, h = 0.2, line = true }, { x = 0.85, y = 0.5, w = 0.2, h = 0.2, line = true },
		{ x = 0.5, y = 0.13, w = 0.2, h = 0.2, line = true }, { x = 0.5, y = 0.87, w = 0.2, h = 0.2, line = true },
		{ x = 0.29, y = 0.5, w = 0.08, h = 0.05 }, { x = 0.71, y = 0.5, w = 0.08, h = 0.05 }, { x = 0.5, y = 0.28, w = 0.05, h = 0.1 }, { x = 0.5, y = 0.72, w = 0.05, h = 0.1 },
	} },
	Wasteland = { title = "The Wasteland", shapes = {
		{ x = 0.5, y = 0.5, w = 0.72, h = 0.72, turn = 12, line = true }, { x = 0.36, y = 0.42, w = 0.3, h = 0.05, turn = 28 },
		{ x = 0.68, y = 0.56, w = 0.22, h = 0.05, turn = 28 }, { x = 0.4, y = 0.7, w = 0.1, h = 0.1, turn = 40 }, { x = 0.66, y = 0.32, w = 0.08, h = 0.08, turn = 65 },
	} },
} :: { [string]: { title: string, shapes: { Shape } } }

return MenuModel
