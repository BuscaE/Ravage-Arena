--!strict
-- Types only: what a match is to the session. Endless, FreeForAll and Duel are made like this; the session steps whichever
-- runs and knows no more of it. All of them are pure and are handed what they need.

local SessionModel = require(game:GetService("ReplicatedStorage").VoxelNet.SessionModel)
local Tally = require(script.Parent.Tally)

-- One who takes part, as the surroundings see them. fighter: id of the body, 0: none. whole: share of the body that is left.
export type Player = { id: number, alive: boolean, fighter: number, whole: number }
-- Somebody has fallen. player: UserId, if it was one. kind: of the opponent, if it was one. by: UserId of who did it.
export type Fall = { player: number?, kind: string?, by: number? }
export type Outcome = { why: string, wave: number, winner: number }

export type Course = {
	-- What clients are told of it; ends: seconds until the phase is over by itself.
	state: { phase: string, seconds: number?, title: string, wave: number, left: number, kinds: { string }, boss: boolean, returns: number, round: number, goal: number, won: number,
		counts: number? }, -- the wave that counts for the best one; nil: `wave` does
	outcome: Outcome?, -- set when it is over
	step: (self: Course, dt: number) -> (),
	-- Whether somebody may have a (new) body now: who fell so many seconds ago, or, without that, somebody who is new.
	admits: (self: Course, id: number, fallen: number?) -> boolean,
	-- What the body is born with, and what it has as long as it is this one's: see Arena.spares.
	stance: (self: Course, id: number) -> (string?, boolean),
	struck: (self: Course, id: number) -> (), -- this one has struck, or tried to
	fell: (self: Course, fall: Fall) -> (), -- counted already
	left: (self: Course, id: number) -> (), -- has gone for good
}
export type Io = {
	players: () -> { Player }, -- those who take part
	tally: Tally.Tally,
	told: () -> (), -- `state` has changed
}
export type Match = SessionModel.Match

return {}
