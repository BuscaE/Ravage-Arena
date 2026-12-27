--!strict
-- The session in the real world: tells it who is here, carries out what it decides, writes for the clients what it says, and
-- takes their asks. All decisions are in Session and the courses; here is only what joins them to players, arena and remotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lab = script.Parent.Parent
local HudModel = require(ReplicatedStorage.VoxelNet.HudModel)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Schema = require(Lab.Arenas.Schema)
local Encounters = require(Lab.Encounters.Encounters)
local PlayerBinding = require(Lab.Net.PlayerBinding)
local Course = require(script.Parent.Course)
local Difficulty = require(script.Parent.Difficulty)
local Duel = require(script.Parent.Duel)
local Endless = require(script.Parent.Endless)
local FreeForAll = require(script.Parent.FreeForAll)
local Records = require(script.Parent.Records)
local Report = require(script.Parent.Report)
local Scene = require(script.Parent.Scene)
local Session = require(script.Parent.Session)
local Tally = require(script.Parent.Tally)
local Venue = require(script.Parent.Venue)
local Waves = require(script.Parent.Waves)

export type Options = {
	arena: any, scene: Scene.Scene, net: Instance, remote: RemoteEvent,
	auto: SessionModel.Ask?, -- see Session.new
	records: Records.Records,
	-- What was done in a wave, or in a match against each other. It gets a table of its own each time, and cannot hurt the match.
	report: ((report: Report.Report) -> ())?,
	fixed: Schema.Configuration?, -- every match in this one, and the first in the one that stands already (tests)
}
type Asker = { tokens: number, at: number }
type Fields = {
	options: Options, binding: PlayerBinding.PlayerBinding, session: Session.Session,
	heard: { [Player]: boolean }, askers: { [Player]: Asker }, told: { [string]: any },
	venue: Venue.Venue, source: Encounters.Source?, -- who comes in the run that is played
	first: number, -- wave in this arena
	used: boolean, -- the arena that stands has seen a match
	changing: boolean, -- another one is being built
	coming: Schema.Configuration?, -- it, as soon as it is chosen
	lost: { [any]: { [string]: boolean } }, -- body -> its limbs that no longer work
}

local Host = {}
Host.__index = Host
export type Host = typeof(setmetatable({} :: Fields, Host))

local CLOSE = 25 -- seconds the engine gives a server that closes, less a few
local RATE, BURST = 4, 8 -- asks per second of one client

local function playerOf(id: number): Player?
	for _, player in Players:GetPlayers() do
		if player.UserId == id then
			return player
		end
	end
	return nil
end

local function describe(o: any): string
	local f = o.fighter
	return if f then `{o.spawn.kind} at {f.character.now.frame.Position}` else o.spawn.kind
end

-- The arena -------------------------------------------------------------------------------------------------------
-- Goes over to the arena that has been prepared, as soon as it stands. Whoever is in the match enters it anew.
local function changed(self: Host): boolean
	local scene = self.options.scene
	if not self.changing then
		return true
	elseif not scene:ready() then
		return false
	end
	self.changing = false
	scene:swap()
	for player in self.binding.bound do
		if self.binding:standing(player) then
			self.binding:respawn(player)
		end
	end
	return true
end

-- arena: the one that was voted for.
local function change(self: Host, match: SessionModel.Match, wave: number, arena: string?)
	local scene, fixed = self.options.scene, self.options.fixed
	if scene.place then -- else there is only a floor
		self.changing, self.coming = true, nil
		scene:prepare(function(breathe: () -> ()): Schema.Configuration
			local chosen = fixed or self.venue:pick(match, wave, self.source, arena, breathe)
			self.coming = chosen
			return chosen
		end)
	end
end

-- Courses ------------------------------------------------------------------------------------------------------------
local function endless(self: Host, match: SessionModel.Match, io: Course.Io): Course.Course
	local scene = self.options.scene
	local ground: Endless.Ground = {
		next = self.source :: Encounters.Source,
		enter = function(comer: Encounters.Comer): any
			return scene:enter(comer)
		end,
		stands = function(o: any): boolean
			return scene:stands(o)
		end,
		leave = function(o: any)
			scene:leave(o)
		end,
		mend = function()
			self.binding:mend()
			scene:mend()
		end,
		clean = function()
			scene:clean()
		end,
		call = if scene.gates then function(fight: Encounters.Fight)
			scene:call(fight)
		end else nil,
		begin = function(fight: Encounters.Fight)
			scene:begin(fight)
		end,
		ended = function()
			scene:rest()
		end,
		mood = function(o: any): Encounters.Mood
			return scene:mood(o)
		end,
		bring = function(o: any): any
			return scene:bring(o)
		end,
		event = function(fight: Encounters.Fight)
			return scene:event(fight.wave - self.first + 1, fight.boss, Difficulty.all[match.difficulty].danger(fight.wave))
		end,
		move = function(wave: number)
			self.first = wave
			change(self, match, wave)
		end,
		moved = function(): boolean
			return changed(self)
		end,
		report = function(o: any, what: string)
			warn(`[Endless] {describe(o)} {what}`)
		end,
	}
	return Endless.new(io, ground, Difficulty.all[match.difficulty].breath) :: any
end

-- Players against each other: no gates, no opponents, only the arena and its dangers.
local function versus(self: Host, match: SessionModel.Match, io: Course.Io): Course.Course
	local scene = self.options.scene
	local format = SessionModel.format(match) :: SessionModel.Format
	local function begin()
		if match.hazards then
			scene:wake()
		end
	end
	local function ended()
		scene:rest()
	end
	if match.mode == "Duel" then
		return Duel.new(io, format, {
			begin = begin, ended = ended,
			fresh = function()
				scene:clean()
				scene:mend()
				for _, p in io.players() do
					local player = playerOf(p.id)
					if player then
						self.binding:respawn(player)
					end
				end
			end,
		}) :: any
	end
	return FreeForAll.new(io, format, { begin = begin, ended = ended }) :: any
end

-- Session ------------------------------------------------------------------------------------------------------------
local function people(self: Host): { Session.Someone }
	local out: { Session.Someone } = {}
	for i, player in Players:GetPlayers() do
		local fighter = self.binding:fighterOf(player)
		out[i] = {
			id = player.UserId, name = player.DisplayName, loaded = self.heard[player] == true and self.binding:loaded(player),
			fighter = if fighter then fighter.id else 0, alive = fighter ~= nil and fighter.status.alive,
			whole = self.binding:whole(player), blind = fighter ~= nil and not self.binding:awake(fighter, os.clock()),
		}
	end
	return out
end

local function tell(self: Host, state: SessionModel.State)
	for name, value in SessionModel.write(state) do
		if self.told[name] ~= value then
			self.told[name] = value
			self.options.net:SetAttribute(name, value)
		end
	end
end

function Host.new(options: Options): Host
	local self: Host = setmetatable({
		options = options, binding = nil :: any, session = nil :: any, heard = {}, askers = {}, told = {}, venue = Venue.new(Random.new():NextInteger(1, 1e6)), source = nil, first = 1, used = false, changing = false, coming = nil,
		lost = setmetatable({}, { __mode = "k" }) :: any,
	} :: Fields, Host)
	self.session = Session.new({
		now = function(): number
			return workspace:GetServerTimeNow()
		end,
		people = function(): { Session.Someone }
			return people(self)
		end,
		tell = function(state: SessionModel.State)
			tell(self, state)
		end,
		choices = function(): { SessionModel.Choice }
			return self.venue:choices()
		end,
		build = function(match: SessionModel.Match, arena: string?)
			self.first = 1
			self.source = if match.mode == "Endless" then Waves.new(match.difficulty, Random.new():NextInteger(1, 1e6)) :: any else nil
			if self.used or not options.fixed then
				change(self, match, 1, arena)
			end
			self.used = true
		end,
		built = function(): boolean
			return changed(self)
		end,
		arena = function(): (string, string)
			local place = options.scene.place
			local shown = if self.changing then self.coming elseif place then place.configuration else nil
			return if shown then self.venue:titled(shown.arena) else "", if shown then shown.title else ""
		end,
		course = function(match: SessionModel.Match, io: Course.Io): Course.Course
			return if match.mode == "Endless" then endless(self, match, io) else versus(self, match, io)
		end,
		clean = function()
			options.scene.director:clear()
			options.scene:clean()
			options.scene:mend()
		end,
		record = function(match: SessionModel.Match, entry: Tally.Entry, wave: number, won: boolean): (number, boolean)
			return options.records:note(entry.id, {
				mode = match.mode, difficulty = match.difficulty, wave = wave, kills = entry.kills, monsters = entry.monsters, won = won,
			})
		end,
		report = function(report: Report.Report)
			if options.report then
				task.spawn(function()
					local ok, why = pcall(options.report :: any, report)
					if not ok then
						warn(`[Session] the report of a {report.kind} was not taken: {why}`)
					end
				end)
			end
		end,
		warn = function(text: string)
			warn(`[Session] {text}`)
		end,
	}, options.auto)
	return self
end

-- For PlayerBinding.Options.
function Host.start(self: Host, player: Player): CFrame
	local match, seat = self.session.match, nil :: number?
	if match and match.mode == "Duel" then
		seat = self.session:seat(player.UserId)
	end
	return self.options.scene:start(match ~= nil and match.mode ~= "Endless", seat)
end
function Host.body(self: Host, player: Player): boolean
	return self.session:body(player.UserId)
end
function Host.returns(self: Host, fallen: number, player: Player): boolean
	return self.session:returns(player.UserId, fallen)
end
function Host.stance(self: Host, player: Player): (string?, boolean, boolean)
	return self.session:stance(player.UserId)
end

-- The mode of the match this player is in, from the moment it is loaded until its results; nil: in none.
function Host.plays(self: Host, player: Player): string?
	local session = self.session
	local match, seat = session.match, session.seats[player.UserId]
	return if match and seat and seat.role == "In" and (session.stage == "Loading" or session.stage == "Match") then match.mode else nil
end

-- What a client asks for. Whatever it sends costs it the same; who sends too much is not heard.
function Host.asked(self: Host, player: Player, payload: unknown, now: number)
	local a = self.askers[player] or { tokens = BURST, at = now }
	self.askers[player] = a
	a.tokens, a.at = math.min(BURST, a.tokens + (now - a.at) * RATE), now
	if a.tokens < 1 then
		return
	end
	a.tokens -= 1
	local ask = SessionModel.ask(payload)
	if ask then
		local ok, why = self.session:ask(player.UserId, ask)
		if not ok then
			self.options.remote:FireClient(player, { refused = ask.kind, why = why })
		end
	end
end

-- Its client is running and listens.
function Host.hears(self: Host, player: Player)
	if not self.heard[player] then
		self.heard[player] = true
		self.options.records:load(player.UserId)
	end
end

-- The server closes. Yields until what has been done is written.
function Host.close(self: Host)
	self.session:close()
	self.options.records:finish(CLOSE)
end

function Host.forget(self: Host, player: Player)
	self.heard[player], self.askers[player] = nil, nil
end

-- For the arena's listener -------------------------------------------------------------------------------------------
local function idOf(self: Host, fighter: any): number?
	local b = if fighter then self.binding.byId[fighter.id] else nil
	return if b then b.player.UserId else nil
end

-- The archetype of an opponent.
local function kindOf(self: Host, fighter: any): string?
	for _, o in self.options.scene.director.opponents do
		if o.fighter == fighter then
			return o.spawn.kind
		end
	end
	return nil
end

-- As it is written on the screens.
local function nameOf(self: Host, fighter: any): string
	local b = self.binding.byId[fighter.id]
	return if b then b.player.DisplayName else HudModel.names({ kindOf(self, fighter) or fighter.character.kit.name })
end

-- what: the danger that did it; nil: a blow. Only arms and legs that a blow has taken count as such: a spike or an abyss takes them all.
function Host.damaged(self: Host, f: any, by: number?, what: string?)
	if f.reported then
		return -- it is dead already, and that has been told: nobody earns anything by a corpse
	end
	local lost, taken = self.lost[f] or {}, 0
	self.lost[f] = lost
	for name, limb in f.character.kit.limbs or {} do
		if limb.kind ~= "Jaw" and f.status.limbs[name] == false and not lost[name] then
			lost[name] = true
			taken += if what then 0 else 1
		end
	end
	local b = if by and by ~= f.id then self.binding.byId[by] else nil
	if b then
		self.session:wounded(f, b.player.UserId, idOf(self, f))
		self.session:maimed(b.player.UserId, taken)
	end
end

-- What a weapon has met.
function Host.impact(self: Host, e: { kind: string, on: number?, [any]: any })
	local b = if e.kind == "Parried" and e.on then self.binding.byId[e.on] else nil
	if b then
		self.session:parried(b.player.UserId)
	end
end

-- what: the weapon or the danger that did it.
function Host.died(self: Host, f: any, by: any?, what: string?)
	local id, byId = idOf(self, f), idOf(self, by)
	self.session:fell(f, { player = id, kind = kindOf(self, f), by = byId })
	-- For the line of kills on every screen.
	local other = by ~= nil and by ~= f
	local fell: SessionModel.Fell = {
		name = nameOf(self, f), id = id, by = if other then nameOf(self, by) else nil, byId = if other then byId else nil, edge = what == "Abyss" or nil,
	}
	for _, player in Players:GetPlayers() do
		self.options.remote:FireClient(player, { fell = fell })
	end
end

-- This player has struck.
function Host.struck(self: Host, player: Player)
	self.session:struck(player.UserId)
end

function Host.step(self: Host, dt: number)
	self.session:step(dt)
end

return Host
