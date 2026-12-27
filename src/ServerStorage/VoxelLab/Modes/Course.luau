--!strict
-- What a match is to the session. Endless, FreeForAll and Duel are made like this; the session steps whichever runs and knows
-- no more of it. All of them are pure and are handed what they need.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Events = require(script.Parent.Events)
local Tally = require(script.Parent.Tally)

-- One who takes part, as the surroundings see them. fighter: id of the body, 0: none. whole: share of the body that is left.
-- blind: their client does not show this body yet, or has only just begun to.
export type Player = { id: number, alive: boolean, fighter: number, whole: number, blind: boolean? }
-- Somebody has fallen. player: UserId, if it was one. kind: of the opponent, if it was one. by: UserId of who did it.
export type Fall = { player: number?, kind: string?, by: number? }
export type Outcome = { why: string, wave: number, winner: number }

export type Course = {
	-- What clients are told of it; ends: seconds until the phase is over by itself.
	state: { phase: string, seconds: number?, title: string, wave: number, left: number, kinds: { string }, boss: boolean, returns: number, round: number, goal: number, won: number,
		event: Events.Shown?, -- what the arena does of its own now, or in a moment
		counts: number?, -- the wave that counts for the best one; nil: `wave` does
		lost: number? }, -- how many of this wave were taken out; it counts only if none was
	outcome: Outcome?, -- set when it is over
	step: (self: Course, dt: number) -> (),
	-- Whether somebody may have a (new) body now: who fell so many seconds ago, or, without that, somebody who is new.
	admits: (self: Course, id: number, fallen: number?) -> boolean,
	-- What the body is born with, and what it has as long as it is this one's: see Arena.spares.
	stance: (self: Course, id: number) -> (string?, boolean),
	struck: (self: Course, id: number) -> (), -- this one has struck, or tried to
	fell: (self: Course, fall: Fall) -> (), -- counted already
	left: (self: Course, id: number) -> (), -- has gone for good
	hurry: ((self: Course) -> ())?, -- everybody is ready before the rest is over: it need not last as long
}
export type Io = {
	players: () -> { Player }, -- those who take part
	tally: Tally.Tally,
	told: () -> (), -- `state` has changed
}
export type Match = SessionModel.Match

local Course = {}

Course.WAIT = 6 -- seconds a fight against others begins later at most for somebody who sees nothing yet

-- The countdown is over: may it begin? late: seconds since then.
function Course.sighted(players: { Player }, late: number): boolean
	for _, p in players do
		if p.alive and p.blind and late < Course.WAIT then
			return false
		end
	end
	return true
end

return Course
