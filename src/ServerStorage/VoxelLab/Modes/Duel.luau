--!strict
-- Duel: two, best of three or five. Every round begins with whole bodies at two mirrored places. Fall both in the same step,
-- the round is drawn and fought again, at most REPEATS times, then it counts for nobody. When the time of a round is over it
-- goes to the one who has kept clearly more of the body. Whoever leaves loses the match, not the round. Pure.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Course = require(script.Parent.Course)

export type Ground = {
	fresh: () -> (), -- both get a whole body at their places, and what lies about goes
	begin: () -> (), ended: () -> (), -- the dangers wake, if there are any, and rest
}
type Fields = {
	io: Course.Io, ground: Ground, format: SessionModel.Format, clock: number, ends: number?,
	state: any, outcome: Course.Outcome?, ending: Course.Outcome?,
	fallen: { [number]: boolean }, -- in this round
	repeats: number, -- how often this round has been drawn
}

local Duel = {}
Duel.__index = Duel
export type Duel = typeof(setmetatable({} :: Fields, Duel))

Duel.READY = 4 -- seconds before a round, nobody can be hurt
Duel.ROUND, Duel.OVER = 3, 4 -- seconds an end is left to be seen
Duel.REPEATS = 2
Duel.EVEN = 0.05 -- share of the body by which one must have kept more when the time is over

function Duel.new(io: Course.Io, format: SessionModel.Format, ground: Ground): Duel
	return setmetatable({
		io = io, ground = ground, format = format, clock = 0, ends = nil, outcome = nil, ending = nil, fallen = {}, repeats = 0,
		state = {
			phase = "Empty", title = format.title, wave = 0, left = 0, kinds = {}, boss = false, returns = 0, round = 1, goal = format.goal, won = 0,
		},
	} :: Fields, Duel)
end

local function enter(self: Duel, phase: string, seconds: number)
	self.ends = self.clock + seconds
	self.state.phase, self.state.seconds = phase, seconds
	self.io.told()
end

local function over(self: Duel, why: string, winner: number)
	self.ending = { why = why, wave = 0, winner = winner }
	enter(self, "Over", Duel.OVER)
end

local function rounds(self: Duel, p: Course.Player): number
	local e = self.io.tally.entries[p.id]
	return if e then e.rounds else 0
end

-- The round is decided. winner: 0: drawn.
local function finish(self: Duel, players: { Course.Player }, winner: number)
	self.ground.ended()
	self.state.won = winner
	if winner ~= 0 then
		self.repeats = 0
		self.io.tally.entries[winner].rounds += 1
	else
		self.repeats += 1
	end
	local again = winner == 0 and self.repeats <= Duel.REPEATS
	local a, b = rounds(self, players[1]), rounds(self, players[2])
	if math.max(a, b) >= self.state.goal then
		over(self, "Goal", winner)
	elseif not again and self.state.round >= 2 * self.state.goal - 1 then
		-- all rounds have been fought, and some of them counted for nobody
		over(self, if a == b then "Draw" else "Goal", if a == b then 0 elseif a > b then players[1].id else players[2].id)
	else
		if not again then
			self.state.round += 1
			self.repeats = 0
		end
		enter(self, "Round", Duel.ROUND)
	end
end

local function fight(self: Duel, players: { Course.Player })
	local a, b = players[1], players[2]
	local first, second = self.fallen[a.id] or not a.alive, self.fallen[b.id] or not b.alive
	if first or second then
		finish(self, players, if first and second then 0 elseif first then b.id else a.id)
	elseif self.clock >= (self.ends or math.huge) then
		local more = a.whole - b.whole
		finish(self, players, if math.abs(more) < Duel.EVEN then 0 elseif more > 0 then a.id else b.id)
	end
end

local function ready(self: Duel)
	table.clear(self.fallen)
	self.ground.fresh()
	enter(self, "Ready", Duel.READY)
end

function Duel.step(self: Duel, dt: number)
	if self.outcome then
		return
	end
	self.clock += dt
	local players, phase = self.io.players(), self.state.phase
	local due = self.clock >= (self.ends or 0)
	if phase == "Over" then
		if due or #players == 0 then
			self.outcome = self.ending
		end
	elseif #players < 2 then
		self.ground.ended()
		over(self, "Left", if players[1] then players[1].id else 0)
	elseif phase == "Empty" then
		if players[1].alive and players[2].alive then
			ready(self)
		end
	elseif phase == "Ready" then
		if due and Course.sighted(players, self.clock - (self.ends or 0)) then
			table.clear(self.fallen)
			enter(self, "Fight", self.format.seconds)
			self.ground.begin()
		end
	elseif phase == "Fight" then
		fight(self, players)
	elseif due then
		ready(self)
	end
end

function Duel.admits(self: Duel, _: number, fallen: number?): boolean
	return self.state.phase == "Ready" and fallen ~= nil -- between the rounds `fresh` puts them there
end

function Duel.stance(self: Duel, _: number): (string?, boolean)
	return nil, self.state.phase ~= "Fight"
end

function Duel.struck(_: Duel, _: number) end

function Duel.fell(self: Duel, fall: Course.Fall)
	if fall.player then
		self.fallen[fall.player] = true
	end
end

function Duel.left(_: Duel, _: number) end

return Duel
