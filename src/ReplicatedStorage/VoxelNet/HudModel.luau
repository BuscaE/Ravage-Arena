--!strict
-- What the HUD says, worked out from what the client knows: no instances here, CombatHud draws it.
-- There are no health bars: a body's state is which of its parts are whole, wounded or gone.

local VoxelGrid = require(script.Parent.Parent.VoxelCore.VoxelGrid)
local MenuModel = require(script.Parent.MenuModel)
local SessionModel = require(script.Parent.SessionModel)

type State = SessionModel.State

export type Part = {
	name: string, kind: string, -- as in the body plan: Vital, Arm, Leg, Jaw, Plate, Other
	left: number, -- share of its voxels that is still there
	lost: boolean, -- it does not work, or is not on, any more
}
export type Slot = { weapon: string?, held: boolean, meter: number, ready: boolean, ultimate: boolean }
export type Foe = { id: number, title: string, parts: { Part } }
export type Word = { title: string, below: string, strength: number, grave: boolean }
-- The line at the top: how far it is. sides: the two of a duel, with the rounds they have won.
export type Side = { name: string, won: number, own: boolean }
export type Header = { line: string, below: string, hurry: boolean, sides: { Side }?, goal: number }
-- One line of those who play: the others of a run with what is left of them, or the ranking of a free for all.
export type Row = { id: number, name: string, note: string, fighter: number, alive: boolean, own: boolean, first: boolean }
-- What somebody without a body reads while they watch: whom, and how it goes on for them.
export type Watch = { title: string, below: string, several: boolean }
-- One line of the side that says who felled whom. mine: whoever looks did it. own: or it happened to them. strength: 1, less as it goes.
export type Kill = { line: string, mine: boolean, own: boolean, strength: number }
type Known = { rev: number, missing: any, alive: boolean, parts: { Part } }
type Fields = {
	known: { [number]: Known }, foe: number?,
	phase: string, since: number, -- of the course, and when this screen saw it begin
	fell: number?, -- when the own fighter was first seen dead
	news: { { fell: SessionModel.Fell, at: number } }, -- the last ones who fell
	coins: { line: string, since: number, at: number?, row: number }?, -- what a wave has brought; at: since when it stands there
}

local HudModel = {}
HudModel.__index = HudModel
export type HudModel = typeof(setmetatable({} :: Fields, HudModel))

HudModel.SLOTS = 3
-- Opponents worth a line of their own at the top of the screen, by kit.
HudModel.TITLES = table.freeze({
	Champion = "The Champion", Ravager = "The Ravager", Stalker = "The Stalker", Colossus = "The Colossus",
}) :: { [string]: string }
-- Who comes alone for the first time is named by the title; the line below says what helps against them.
HudModel.HINTS = table.freeze({
	Gladiator = "Guard the blow, then strike back", Raider = "Changes weapons: watch the hands", Assassin = "Two quick blades: never show your back",
	Brute = "Iron on chest and shoulders: go for the legs", Sentinel = "Get around the shield, or kick it", Executioner = "A long, slow blade: roll in, not away",
	Champion = "Parries what you do too often", Ravager = "All its strength is in its arms", Stalker = "Takes its speed from four legs", Colossus = "Too tall to kill standing: break the shins",
}) :: { [string]: string }
local FOE_RANGE, FOE_LEAD = 80, 12 -- studs; how much nearer another must be to take the line over

function HudModel.new(): HudModel
	return setmetatable({ known = {}, foe = nil, phase = "", since = 0, fell = nil, news = {}, coins = nil } :: Fields, HudModel)
end

-- The parts of a fighter as ClientWorld keeps it, worked out again only when its body has changed.
function HudModel.parts(self: HudModel, f: any): { Part }
	local known = self.known[f.id]
	if known and known.rev == f.rev and known.missing == f.state.missing and known.alive == f.alive then
		return known.parts
	end
	local grid: VoxelGrid.VoxelGrid = f.grid
	local whole: { [number]: number }, left: { [number]: number } = {}, {}
	for idx = 0, grid.cells - 1 do
		local state = buffer.readu8(grid.state, idx)
		if state > 0 then
			local region = buffer.readu8(grid.region, idx)
			whole[region] = (whole[region] or 0) + 1
			if state == 1 then
				left[region] = (left[region] or 0) + 1
			end
		end
	end
	local parts: { Part } = {}
	for i, p in f.kit.body.parts do
		local share = if whole[p.region] then (left[p.region] or 0) / whole[p.region] else 0
		local lost = f.state.missing[p.name] == true
		if p.kind == "Plate" then
			lost = share < p.keep
		elseif p.kind == "Vital" then
			lost = not f.alive
		end
		parts[i] = { name = p.name, kind = p.kind, left = share, lost = lost }
	end
	self.known[f.id] = { rev = f.rev, missing = f.state.missing, alive = f.alive, parts = parts }
	return parts
end

-- 0 whole, 1 as badly hurt as something that still works can be.
function HudModel.hurt(part: Part): number
	return if part.lost then 1 else math.clamp((1 - part.left) / 0.55, 0, 1)
end

-- The great opponent the fight is about: the nearest one, and the same one as long as it is about as near as any other.
function HudModel.foeOf(self: HudModel, fighters: { [number]: any }, from: Vector3?): Foe?
	local best: any, nearest = nil, math.huge
	if from then
		for id, f in fighters do
			if f.alive and HudModel.TITLES[f.kit.name] then
				local away = (f.state.frame.Position - from).Magnitude - (if id == self.foe then FOE_LEAD else 0)
				if away < nearest and away < FOE_RANGE then
					best, nearest = f, away
				end
			end
		end
	end
	self.foe = if best then best.id else nil
	return if best then { id = best.id, title = HudModel.TITLES[best.kit.name], parts = self:parts(best) } else nil
end

-- The gates to look at now, as the server says it: Gate1, Gate2 and so on, points on the ground.
function HudModel.gates(attributes: { [string]: any }): { Vector3 }
	local out: { Vector3 } = {}
	while typeof(attributes[`Gate{#out + 1}`]) == "Vector3" do
		table.insert(out, attributes[`Gate{#out + 1}`])
	end
	return out
end

-- Where on the screen something is, for a mark that points to it: over it when it is in view, else at the edge on that side.
-- fov: degrees from top to bottom. margin: points that stay free around the edge. angle: which way the mark points, degrees
-- clockwise from the right; 90 (down) when it stands over the thing.
function HudModel.pointer(eye: CFrame, fov: number, viewport: Vector2, at: Vector3, margin: number): (Vector2, number, boolean)
	local p = eye:PointToObjectSpace(at)
	local half = viewport / 2
	local focal = half.Y / math.tan(math.rad(fov) / 2)
	local inner = half - Vector2.one * margin
	if p.Z < -0.1 then
		local on = Vector2.new(p.X, -p.Y) * (focal / -p.Z)
		if math.abs(on.X) <= inner.X then -- a camera that looks down may have its top above the picture
			return half + Vector2.new(on.X, math.clamp(on.Y, -inner.Y, inner.Y)), 90, true
		end
	end
	-- to the side by which one gets there turning, not up or down: a gate is never overhead
	local side = if p.X >= 0 then 1 else -1
	return half + Vector2.new(side * inner.X, 0), if side > 0 then 0 else 180, false
end

-- { "Raider", "Gladiator*", "Raider" } -> "Raider x2, Elite Gladiator".
function HudModel.names(kinds: { string }): string
	local count: { [string]: number }, order: { string } = {}, {}
	for _, kind in kinds do
		if not count[kind] then
			table.insert(order, kind)
		end
		count[kind] = (count[kind] or 0) + 1
	end
	for i, kind in order do
		local plain, elite = string.gsub(kind, "%*$", "")
		local name = HudModel.TITLES[plain] or plain
		name = if elite > 0 then `Elite {name}` else name
		order[i] = if count[kind] > 1 then `{name} x{count[kind]}` else name
	end
	return table.concat(order, ", ")
end

local SHOWN, FADE = 1.6, 0.6 -- seconds a word stands that has no time of its own, and takes to go
local FALLEN, GONE = 0.7, 3.2 -- seconds after which a fallen player is told so, and after which only the watching goes on
local HURRY = 10 -- seconds before the end from which the clock is ember

local function nameOf(state: State, id: number): string
	local p = SessionModel.person(state, id)
	return if p then p.name else "Somebody"
end

-- When those who have fallen are back.
local function back(state: State, seconds: number): string
	local course = state.course
	if not course or not state.match or (state.match.mode == "FreeForAll" and state.match.format == "Last") then
		return ""
	elseif course.returns > 0 then
		return if seconds > 0 then `Back in {math.ceil(seconds)}` else "Back in a moment"
	end
	return if state.match.mode == "Endless" then "Back with the next wave" else ""
end

-- The words in the middle of the screen, if there are any now. me: UserId of whoever looks. alive: the own fighter, nil when
-- there is none.
function HudModel.word(self: HudModel, state: State?, me: number, alive: boolean?, now: number): Word?
	self.fell = if alive == false then self.fell or now elseif alive then nil else self.fell
	local course, match = state and state.course, state and state.match
	if not state or not course or not match or state.stage ~= "Match" then
		self.phase, self.fell = "", nil
		return nil
	end
	if course.phase ~= self.phase then
		self.phase, self.since = course.phase, now
	end
	local shown = now - self.since
	local rest = math.max(0, math.ceil(course.ends - now))
	local rising = math.clamp(shown / 0.25, 0, 1)
	local passing = math.min(rising, 1 - math.clamp((shown - SHOWN) / FADE, 0, 1))
	local function word(title: string, below: string, strength: number, grave: boolean?): Word?
		return if strength > 0 then { title = string.upper(title), below = below, strength = strength, grave = grave == true } else nil
	end
	local great = if course.boss and course.kinds[1] then HudModel.names({ course.kinds[1] }) else nil
	local own = SessionModel.person(state, me)
	local plays = own ~= nil and own.role == "In"

	if course.phase == "Breath" then
		local title = if great then great elseif course.wave == 1 and course.title ~= "" then course.title else `Wave {course.wave}`
		local kind = string.gsub(course.kinds[1] or "", "%*$", "")
		local hint = if #course.kinds == 1 and (great or title == `The {kind}`) then HudModel.HINTS[kind] else nil
		return word(title, if hint then `{hint}   {rest}` else `{HudModel.names(course.kinds)} in {rest}`, rising)
	elseif course.phase == "Won" then
		return word(if great then `{great} has fallen` else "Wave cleared", "", rising)
	elseif course.phase == "Lost" then
		return word("Defeated", `Wave {course.wave}`, rising, true)
	elseif course.phase == "Move" then
		return nil -- the change of the arena has a screen of its own
	elseif course.phase == "Ready" then
		-- nobody can leave their place yet: how long that lasts is the largest thing to be read
		local what = if match.mode == "Duel" then `Round {math.max(1, course.round)}` else (SessionModel.mode(match.mode) :: SessionModel.ModeInfo).title
		return word(tostring(math.max(1, rest)), what, rising)
	elseif course.phase == "Round" then
		return word(if course.won == 0 then "Drawn" elseif course.won == me then "Round won" elseif plays then "Round lost" else `{nameOf(state, course.won)} takes the round`, "", rising, plays and course.won ~= 0 and course.won ~= me)
	elseif course.phase == "Over" then
		return word("The end", "", rising)
	end
	local fell = self.fell
	if fell and plays then
		local since = now - fell
		if match.mode ~= "Duel" and since >= FALLEN and since < GONE then
			return word("Fallen", back(state, course.returns - since), 1, true)
		end
		return nil
	end
	if course.phase == "Overtime" then
		return word("Overtime", "The next kill decides", math.min(rising, 1 - math.clamp((shown - 2 * SHOWN) / FADE, 0, 1)))
	end
	return word("Fight", "", passing)
end

local WORTH = 2 -- seconds that must be won by it: before the first wave it is less, and a button that is there for a moment only confuses

-- Under the words between two waves: whether one can say to be ready for the next wave, and who has. nil: nothing to say.
function HudModel.ready(state: State?, me: number, now: number): { offer: boolean, note: string }?
	local course = state and state.course
	if not state or not course or not SessionModel.rests(course.phase) then
		return nil
	end
	local offer = SessionModel.hurries(state, me, now + WORTH)
	local all, said = 0, 0
	for _, p in state.people do
		if p.role == "In" then
			all += 1
			said += if p.ready then 1 else 0
		end
	end
	local note = if all > 1 and said > 0 then `{said} of {all} are ready` else ""
	return if offer or note ~= "" then { offer = offer, note = note } else nil
end

function HudModel.header(state: State?, now: number): Header?
	local course, match = state and state.course, state and state.match
	if not state or not course or not match or state.stage ~= "Match" or course.phase == "Move" then
		return nil
	end
	local place = MenuModel.placed(state.arena, state.layout)
	if match.mode == "Endless" then
		if course.wave == 0 then
			return nil
		end
		local line = `WAVE {course.wave}`
		if course.phase == "Fight" then
			line ..= `   {course.left} LEFT`
		end
		local all, stand = 0, 0
		for _, p in state.people do
			all += if p.role == "In" then 1 else 0
			stand += if p.role == "In" and p.alive then 1 else 0
		end
		if all > 1 and course.phase == "Fight" then
			line ..= `   {stand} OF {all} STAND`
		end
		return { line = line, below = `{MenuModel.terms(match)}, {place}`, hurry = false, sides = nil, goal = 0 }
	end
	local rest = if course.ends > now and (course.phase == "Fight" or course.phase == "Overtime") then course.ends - now else 0
	local clock = if course.phase == "Overtime" then "OVERTIME" elseif rest > 0 then MenuModel.time(math.ceil(rest)) else ""
	local header: Header = { line = clock, below = if match.mode == "Duel" then place else `{MenuModel.terms(match)}, {place}`, hurry = course.phase == "Overtime" or (rest > 0 and rest <= HURRY), sides = nil, goal = course.goal }
	if match.mode == "Duel" then
		local sides: { Side } = {}
		for _, p in state.people do
			if p.role == "In" and #sides < 2 then
				table.insert(sides, { name = p.name, won = p.rounds, own = false })
			end
		end
		header.sides = sides
	end
	return header
end

HudModel.ROWS = 4
-- Those who play, for the list at the side. me: is left out of a run's list, for their own body stands elsewhere.
function HudModel.rows(state: State?, me: number): { Row }
	local rows: { Row } = {}
	local match = state and state.match
	if not state or not match or state.stage ~= "Match" or match.mode == "Duel" then
		return rows
	end
	if match.mode == "Endless" then
		for _, p in state.people do
			if p.id ~= me and (p.role == "In" or p.role == "Next") and #rows < HudModel.ROWS then
				local note = if p.role == "Next" then "Next wave" elseif not p.alive then "Fallen" else ""
				table.insert(rows, { id = p.id, name = p.name, note = note, fighter = p.fighter, alive = p.alive and p.role == "In", own = false, first = false })
			end
		end
		return rows
	end
	local list: { SessionModel.Person } = {}
	for _, p in state.people do
		if p.role == "In" then
			table.insert(list, p)
		end
	end
	table.sort(list, function(a: SessionModel.Person, b: SessionModel.Person): boolean
		if a.kills ~= b.kills then
			return a.kills > b.kills
		elseif a.falls ~= b.falls then
			return a.falls < b.falls
		end
		return a.id < b.id
	end)
	local last = match.format == "Last"
	for i, p in list do
		if #rows == HudModel.ROWS - 1 and i < #list and p.id ~= me then
			-- the last line is the own one, wherever that stands
			local mine = SessionModel.person(state, me)
			if mine and mine.role == "In" and table.find(list, mine) :: number > i then
				continue
			end
		end
		if #rows < HudModel.ROWS then
			table.insert(rows, {
				id = p.id, name = `{i}  {p.name}`, note = if last then (if p.alive then "Stands" else "Fallen") else tostring(p.kills),
				fighter = p.fighter, alive = p.alive, own = p.id == me, first = i == 1 and p.kills > 0,
			})
		end
	end
	return rows
end

HudModel.KILLS = 3
local STANDS, LEAVES = 4, 0.5 -- seconds a line of these is there, the last of them going
HudModel.STANDS = STANDS
local WAITS = 8 -- seconds after which coins that found no place are not told any more; the results count them anyway
local LONG = 14 -- letters of a player's name that such a line has room for; the opponents' all have it

local function short(name: string, id: number?): string
	if not id then
		return name
	end
	local cut = utf8.offset(name, LONG)
	return if cut and (utf8.len(name) or 0) > LONG then `{string.sub(name, 1, cut - 1)}…` else name
end

-- Somebody has fallen, as the server says it.
function HudModel.told(self: HudModel, fell: SessionModel.Fell, now: number)
	table.insert(self.news, { fell = fell, at = now })
end
-- A wave has brought coins (Earned). They come in the same moment as the last kill, and that is the event: they stand below.
function HudModel.paid(self: HudModel, line: string, now: number)
	self.coins = { line = line, since = now, at = nil, row = 0 }
end

-- The lines that stand there now, the newest first. most: how many there is room for.
function HudModel.kills(self: HudModel, state: State?, me: number, now: number, most: number): { Kill }
	if not state or state.stage ~= "Match" then
		table.clear(self.news)
		self.coins = nil
		return {}
	end
	while self.news[1] and now - self.news[1].at >= STANDS do
		table.remove(self.news, 1)
	end
	local news = table.clone(self.news)
	while #news > most do
		-- the oldest makes room, but not what one has done oneself as long as there is another
		local out = 1
		for i, n in news do
			if n.fell.byId ~= me and n.fell.id ~= me then
				out = i
				break
			end
		end
		table.remove(news, out)
	end
	local kills: { Kill } = {}
	for i = #news, 1, -1 do
		local fell, strength = news[i].fell, math.clamp((STANDS - (now - news[i].at)) / LEAVES, 0, 1)
		local name, what = short(fell.name, fell.id), if fell.edge then "over the edge" elseif fell.by then "felled" else "fell"
		table.insert(kills, {
			line = if fell.by then `{short(fell.by, fell.byId)}  {what}  {name}` else `{name}  {what}`,
			mine = fell.byId == me, own = fell.byId == me or fell.id == me, strength = strength,
		})
	end
	return kills
end

-- The line of the coins and its row, after `kills` lines about who fell and with `room` rows in all. It never takes a row from
-- those: without a free one it waits, and has its whole time afterwards. It does not move up when they go, for that would look
-- like news.
function HudModel.gain(self: HudModel, now: number, kills: number, room: number): (Kill?, number)
	local coins = self.coins
	if not coins then
		return nil, 0
	end
	if kills >= room then
		coins.at, coins.row = nil, 0
		self.coins = if now - coins.since < WAITS then coins else nil
		return nil, 0
	end
	local at = coins.at or math.max(now, coins.since)
	if now - at >= STANDS then
		self.coins = nil
		return nil, 0
	end
	coins.at, coins.row = at, math.min(math.max(coins.row, kills + 1), room)
	return { line = coins.line, mine = true, own = true, strength = math.clamp((STANDS - (now - at)) / LEAVES, 0, 1) }, coins.row
end

-- What stands under the picture while somebody watches. watched: the fighter the camera follows, nil when nobody is there.
-- name: what it is called when no player plays it. fell: seconds since the own body fell, if it did.
function HudModel.watch(state: State?, me: number, watched: number?, name: string?, several: boolean, fell: number?): Watch?
	local course = state and state.course
	if not state or not course or state.stage ~= "Match" then
		return nil
	end
	local who = name
	for _, p in state.people do
		who = if watched and p.fighter == watched then p.name else who
	end
	local own = SessionModel.person(state, me)
	local below = ""
	if own and own.role == "In" then
		below = back(state, course.returns - (fell or 0))
	elseif own then
		below = if own.role == "Next" then MenuModel.enters(state) elseif own.role == "Queue" then "You play the next match" else ""
	end
	return { title = if watched and who then who else "", below = below, several = several }
end

-- Forgets fighters that are gone.
function HudModel.prune(self: HudModel, fighters: { [number]: any })
	for id in self.known do
		if not fighters[id] then
			self.known[id] = nil
		end
	end
end

-- loadout: place -> weapon. weapons: Weapons.all. meter: OwnVitals.meter of one weapon.
function HudModel.slots(loadout: { [number]: string }, held: string?, weapons: { [string]: any }, meter: (string) -> number): { Slot }
	local slots: { Slot } = {}
	for place = 1, HudModel.SLOTS do
		local id = loadout[place]
		local weapon = if id then weapons[id] else nil
		local full = if weapon and weapon.ultimate then meter(id) else 0
		slots[place] = {
			weapon = id, held = id ~= nil and id == held, meter = full, ready = full >= 1,
			ultimate = weapon ~= nil and weapon.ultimate ~= nil,
		}
	end
	return slots
end

-- The place of the next weapon after the one in hand, or nil when there is no other.
function HudModel.after(loadout: { [number]: string }, held: string?): number?
	local current = 0
	for place = 1, HudModel.SLOTS do
		if held and loadout[place] == held then
			current = place
		end
	end
	for i = 1, HudModel.SLOTS do
		local place = (current + i - 1) % HudModel.SLOTS + 1
		if loadout[place] and place ~= current then
			return place
		end
	end
	return nil
end

-- "LeftArm" -> "L ARM", "FrontLeftLeg" -> "FRONT L LEG", "ChestPlate" -> "CHEST PLATE".
function HudModel.label(name: string): string
	local words = string.gsub(name, "(%l)(%u)", "%1 %2")
	words = string.gsub(words, "Left", "L")
	words = string.gsub(words, "Right", "R")
	return string.upper(words)
end

-- Size of everything on this screen: phones by their short side, large monitors a little larger, never tiny.
function HudModel.scale(viewport: Vector2): number
	return math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.8, 1.6)
end

-- Touch buttons around the right thumb: middle, in points from the lower right corner, and diameter.
HudModel.TOUCH = table.freeze({
	Attack1 = { x = 62, y = 62, size = 88 },
	Roll = { x = 146, y = 44, size = 68 },
	Guard = { x = 134, y = 122, size = 68 },
	Attack2 = { x = 54, y = 144, size = 60 },
	Attack3 = { x = 204, y = 92, size = 58 },
	Kick = { x = 214, y = 30, size = 50 },
	Ultimate = { x = 98, y = 200, size = 60 },
	Feint = { x = 190, y = 154, size = 50 },
	Pickup = { x = 36, y = 212, size = 50 },
	Swap = { x = 156, y = 212, size = 50 },
}) :: { [string]: { x: number, y: number, size: number } }
function HudModel.touchScale(viewport: Vector2): number
	return math.clamp(math.min(viewport.X, viewport.Y) / 390, 0.9, 1.5)
end

-- How far they reach into the screen from that corner.
function HudModel.thumbs(viewport: Vector2): Vector2
	local x, y = 0, 0
	for _, b in HudModel.TOUCH do
		x, y = math.max(x, b.x + b.size / 2), math.max(y, b.y + b.size / 2)
	end
	return Vector2.new(x, y) * HudModel.touchScale(viewport)
end

-- Middle of the bar at the lower edge, in points from the left: the middle of the screen, or as near to it as the touch
-- buttons leave room for. wide: of the part of the screen that is free; width: of the bar as it is drawn.
function HudModel.middle(viewport: Vector2, wide: number, width: number, touch: boolean): number
	local middle = wide / 2
	if touch then
		middle = math.min(middle, wide - HudModel.thumbs(viewport).X - 10 - width / 2)
	end
	return middle
end

return HudModel
