--!strict
-- Which arena a match is played in, and how it is laid out this time: asks Arenas/Rotation and Arenas/Configure for something
-- that has not been played lately and that suits the mode, the wave and those who will come. Pure; remembers what was played on
-- this server.

local Lab = script.Parent.Parent
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Kit = require(ReplicatedStorage.VoxelCore.Kit)
local SessionModel = require(ReplicatedStorage.VoxelNet.SessionModel)
local Archetypes = require(Lab.AI.Archetypes)
local Configure = require(Lab.Arenas.Configure)
local Rotation = require(Lab.Arenas.Rotation)
local Schema = require(Lab.Arenas.Schema)
local Encounters = require(Lab.Encounters.Encounters)
local Difficulty = require(script.Parent.Difficulty)

type Fields = { arenas: { Schema.Definition }, history: { Schema.Played }, random: Random, say: (string) -> () }

local Venue = {}
Venue.__index = Venue
export type Venue = typeof(setmetatable({} :: Fields, Venue))

-- All there are. A new arena is one line here.
Venue.ARENAS = { require(Lab.Arenas.Colosseum), require(Lab.Arenas.Underground), require(Lab.Arenas.Nexus), require(Lab.Arenas.Wasteland) } :: { Schema.Definition }

local MAN = 1 -- Kit.radius of a player
local RISK = { 0.3, 0.9 } -- how dangerous the ground is where players fight each other
local WARY = 0.4 -- the same for two who want it in their duel

-- A layout by its name, as it was drawn by hand, whichever arena it belongs to; without a name the first of all. For whoever
-- wants to see that one (attribute Layout of the workspace).
function Venue.drawn(name: string?): Schema.Configuration
	local names = {}
	for _, definition in Venue.ARENAS do
		for _, layout in definition.layouts do
			if name == nil or layout.name == name then
				return Configure.of(definition, layout.name)
			end
			table.insert(names, layout.name)
		end
	end
	error(`there is no layout {name}, but {table.concat(names, ", ")}`, 0)
end

-- say: gets a line about everything that is chosen; nil: the output.
function Venue.new(seed: number, arenas: { Schema.Definition }?, say: ((string) -> ())?): Venue
	return setmetatable({ arenas = arenas or Venue.ARENAS, history = {}, random = Random.new(seed), say = say or print } :: Fields, Venue)
end

function Venue.titled(self: Venue, name: string): string
	for _, d in self.arenas do
		if d.name == name then
			return d.title
		end
	end
	return name
end

-- To vote for. With a single one there is nothing to vote about. Which layout it will be is nobody's business.
function Venue.choices(self: Venue): { SessionModel.Choice }
	local out: { SessionModel.Choice } = {}
	for i, d in if #self.arenas > 1 then self.arenas else {} do
		out[i] = { arena = d.name, title = d.title, votes = 0 }
	end
	return out
end

-- What an arena must be like for the waves that will be fought in it, from this one on.
function Venue.wish(match: SessionModel.Match, wave: number, source: Encounters.Source?, random: Random): Schema.Wish
	if match.mode == "Duel" then
		return { danger = if match.hazards then WARY else 0, entrances = 1, largest = MAN, duel = true }
	elseif match.mode ~= "Endless" or not source then
		return { danger = random:NextNumber(RISK[1], RISK[2]), entrances = 1, largest = MAN }
	end
	local profile = Difficulty.all[match.difficulty]
	local most = (SessionModel.mode(match.mode) :: SessionModel.ModeInfo).most
	local wish: Schema.Wish = { danger = profile.danger(wave), entrances = 1, largest = MAN }
	for w = wave, wave + profile.rotate - 1 do
		local fight = source(w, most) -- as many as may join yet
		wish.entrances = math.max(wish.entrances, fight.entrances)
		for _, comer in fight.comers do
			wish.largest = math.max(wish.largest, Kit.get(Archetypes[comer.kind].kit).radius or MAN)
		end
		if fight.last then
			break
		end
	end
	return wish
end

-- The next arena, and the number everything else about it is drawn from. arena: the one that was voted for.
function Venue.draw(self: Venue, arena: string?): (Schema.Definition, number)
	local definition: Schema.Definition? = nil
	for _, d in self.arenas do
		definition = if d.name == arena then d else definition
	end
	-- Two numbers: with one for both, the arena would have settled its layout as well, and some layouts would hardly ever come.
	local turn, seed = self.random:NextInteger(1, 1e6), self.random:NextInteger(1, 1e6)
	return definition or Rotation.next(self.arenas, turn, self.history), seed
end

-- One line that says what is played. With it and the lines before it (what was played here lately) `Configure.pick` draws the
-- same again: arena, seed, wish.
local function told(c: Schema.Configuration, wish: Schema.Wish): string
	local traps: { string }, entrances: { string } = {}, {}
	for i, trap in c.traps do
		traps[i] = trap.id
	end
	for i, e in c.entrances do
		entrances[i] = e.id
	end
	return string.format("%s, %s, seed %d; wish: danger %.6f, entrances %d, largest %.1f%s; traps: %s (%s); entrances: %s; props: %s", c.arena, c.layout, c.seed,
		wish.danger, wish.entrances, wish.largest, if wish.duel then ", duel" else "", c.trapSet, table.concat(traps, " "), table.concat(entrances, " "), if #c.props > 0 then table.concat(c.props, " ") else "none")
end

-- breathe: may yield; the choice takes up to a third of a second.
function Venue.pick(self: Venue, match: SessionModel.Match, wave: number, source: Encounters.Source?, arena: string?, breathe: (() -> ())?): Schema.Configuration
	local chosen, seed = self:draw(arena)
	local wish = Venue.wish(match, wave, source, self.random)
	local configuration, report = Configure.pick(chosen, seed, self.history, wish, { breathe = breathe })
	self.say(`[Venue] {told(configuration, wish)}`)
	if report.plain then
		warn(`[Venue] {chosen.name}, seed {seed}: nothing drawn has passed, {configuration.layout} as it was drawn by hand`)
	end
	self.history = Rotation.note(self.history, configuration)
	return configuration
end

return Venue
