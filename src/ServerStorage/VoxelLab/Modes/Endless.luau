--!strict
-- Endless: up to four together against wave after wave, one shared run. The course of the waves is Encounters'; here is what
-- it means for those who play. They cannot harm each other. Whoever falls is back, whole, with the next wave, and so whoever
-- joins later comes in: never into a wave that is being fought. The run is over when nobody stands. Pure.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Encounters = require(script.Parent.Parent.Encounters.Encounters)
local Course = require(script.Parent.Course)
local Events = require(script.Parent.Events)

-- What the arena does for it: Encounters.Io without what the session provides.
export type Ground = {
	next: Encounters.Source,
	enter: (comer: Encounters.Comer) -> any, stands: (opponent: any) -> boolean, leave: (opponent: any) -> (),
	mend: () -> (), clean: () -> (),
	call: ((fight: Encounters.Fight) -> ())?, begin: ((fight: Encounters.Fight) -> ())?, ended: (() -> ())?,
	mood: ((opponent: any) -> Encounters.Mood)?, bring: ((opponent: any) -> any)?, report: ((opponent: any, what: string) -> ())?,
	move: ((wave: number) -> ())?, moved: (() -> boolean)?,
	event: ((fight: Encounters.Fight) -> Events.Event?)?, -- what the arena does of its own in this fight, if anything
}
type Fields = { run: Encounters.Encounters, state: any, outcome: Course.Outcome?, event: Events.Event?, told: () -> () }

local Endless = {}
Endless.__index = Endless
export type Endless = typeof(setmetatable({} :: Fields, Endless))

Endless.SIDE = "Players"
Endless.ELITE = "*" -- behind the name of the kind, for the clients

local function kindsOf(fight: Encounters.Fight): { string }
	local out: { string } = {}
	for i, comer in fight.comers do
		out[i] = comer.kind .. (if comer.elite then Endless.ELITE else "")
	end
	return out
end

-- breath: seconds of rest between two waves.
function Endless.new(io: Course.Io, ground: Ground, breath: number?): Endless
	local self: Endless = setmetatable({
		run = nil :: any, outcome = nil, event = nil, told = io.told,
		state = { phase = "Empty", title = "", wave = 0, left = 0, kinds = {}, boss = false, returns = 0, round = 0, goal = 0, won = 0 },
	} :: Fields, Endless)
	local with: any = table.clone(ground)
	with.players = function(): (number, number)
		local all, alive = 0, 0
		for _, p in io.players() do
			all += 1
			alive += if p.alive then 1 else 0
		end
		return all, alive
	end
	with.tell = function(s: Encounters.State)
		if s.phase == "Over" then
			return -- what is shown stays as it was: it was the end
		end
		local fight = s.fight
		self.state = {
			phase = s.phase, seconds = s.seconds, title = fight.title, wave = fight.wave, left = s.left, kinds = kindsOf(fight), boss = fight.boss,
			returns = 0, round = 0, goal = 0, won = 0, counts = self.run:counted(), lost = self.run.lost,
			event = if self.event then self.event:shown() else nil,
		}
		io.told()
	end
	if ground.event then
		with.begin = function(fight: Encounters.Fight)
			if ground.begin then
				ground.begin(fight)
			end
			self.event = (ground.event :: any)(fight)
		end
		with.ended = function()
			self.event = nil
			if ground.ended then
				ground.ended()
			end
		end
	end
	self.run = Encounters.new(with, breath)
	return self
end

function Endless.step(self: Endless, dt: number)
	local run = self.run
	run:step(dt)
	local event = self.event
	if event and run.phase == "Fight" and event:step(dt) then
		self.state.event = event:shown()
		self.told()
	end
	if run.why and not self.outcome then
		self.outcome = { why = run.why, wave = run.wave, winner = 0 }
	end
end

function Endless.admits(self: Endless, _: number, fallen: number?): boolean
	return self.run:admits(fallen)
end

function Endless.stance(_: Endless, _: number): (string?, boolean)
	return Endless.SIDE, false
end

function Endless.hurry(self: Endless)
	self.run:hurry(SessionModel.HURRY)
end

function Endless.struck(_: Endless, _: number) end
function Endless.fell(_: Endless, _: Course.Fall) end
function Endless.left(_: Endless, _: number) end

return Endless
