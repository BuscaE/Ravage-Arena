--!strict
-- Bodies that a move of their own carries through a barricade: the Stalker's Drop and Pounce at a player, the Ravager's Ram, and a
-- player's own dash. Each is filmed on the server and on every screen, and both are compared: the way, how far they are apart,
-- where whoever was struck comes to rest, and whether the barricade is gone. The same steps run with real clients (Multiplayer,
-- phase "leaps") and over a simulated line in the local runner (Q_Leaps_Test); what differs between the two is the Stage.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VoxelLab = game:GetService("ServerStorage").VoxelLab
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
local Legs = require(VoxelLab.Legs)
local Checks = require(script.Parent.MultiplayerChecks)
local StepClock = require(script.Parent.StepClock)

export type Film = {
	server: { [number]: { Checks.Frame } }, -- by fighter
	gone: number?, -- when the barricade was gone there
	slow: StepClock.Frame?, heavy: StepClock.Frame?, -- the longest frame in it, and the one in which our scripts took longest
	screens: { { name: string, own: number?, bodies: { [number]: { Checks.Frame } }, gone: number?, lacked: boolean, drawn: number } },
}
export type Stage = {
	arena: any, place: any, -- an ArenaPlace in the Old Ring
	request: (fighter: any, intent: any) -> (boolean, string?),
	bound: () -> any, -- of the player it is about: fighter, guard
	put: (frame: CFrame) -> (), -- that player there, looking along it
	mend: () -> (), wait: (seconds: number) -> (),
	-- barricade: its number; toward: where the player looks; dash: they do their ultimate; begin: once it is running
	film: (seconds: number, ids: { number }, barricade: any, toward: Vector3, dash: boolean, begin: () -> ()) -> Film,
	check: (name: string, ok: boolean, detail: string?) -> (), untested: (name: string, why: string) -> (),
}
type Case = {
	name: string, move: string, weapon: string, kit: string?, -- kit: nil: the player does it
	from: CFrame, to: Vector3, victim: Vector3?, seconds: number, -- from the middle of the ring
}

local Leaps = {}

local BARRICADE = CFrame.new(-13, 0, 12.5) * CFrame.Angles(0, math.rad(180 + 42), 0) -- of the Old Ring (Arenas/Colosseum)
local WAY = 0.7 -- studs that a way may be longer or shorter than the move says, and on a screen than on the server
local APART = 1.5 -- studs between a beast on the server and on a screen, at the same moment of its own time
local STILL, FOR = 0.09, 0.3 -- studs that whoever has come to rest may still go in so many seconds
local REST = 0.5 -- studs between the places where somebody comes to rest here and there
local HEARD = 0.6 -- seconds after which a screen has heard of a barricade
local FELLED = { "Knockdown", "Thrown" }
local FLAT = Vector3.new(1, 0, 1)

local function front(along: number, to: number): (CFrame, Vector3) -- so far in front of the barricade, looking through it at a place behind
	local at = BARRICADE * CFrame.new(0, 0, along)
	return at, (BARRICADE * CFrame.new(0, 0, to)).Position
end
local function cases(): { Case }
	local pillar, player = Vector3.new(-17.6, 0, 18.5), Vector3.new(-5, 0, 10.6) -- a leap that went wrong in Studio
	local leap, leapt = front(6, -8)
	local ram, rammed = front(9, -13)
	local dash, dashed = front(4.5, -4.5)
	return {
		{ name = "Drop", kit = "Stalker", weapon = "StalkerClaws", move = "Drop", from = CFrame.lookAt(pillar, player), to = player, victim = player, seconds = 5.4 }, -- it lands where the player lies, and the two take 2 s to get apart
		{ name = "Pounce", kit = "Stalker", weapon = "StalkerClaws", move = "Pounce", from = leap, to = leapt, victim = (BARRICADE * CFrame.new(0, 0, -5)).Position, seconds = 5.4 },
		{ name = "Ram", kit = "Ravager", weapon = "RavagerFists", move = "Ram", from = ram, to = rammed, victim = (BARRICADE * CFrame.new(0, 0, -7)).Position, seconds = 5.4 },
		{ name = "dash", weapon = "Katana", move = "FlashDash", from = dash, to = dashed, seconds = 2.2 },
	}
end

local function barricadeOf(place: any): any
	for _, b in place.barricades do
		if ((b.at.Position - (place.center * BARRICADE).Position) * FLAT).Magnitude < 0.1 then
			return b
		end
	end
	error("no such barricade: this is not the Old Ring")
end

-- What one criterion has come to in every round, for one line of the report.
type Result = { name: string, ok: boolean, details: { string } }
type Judge = (name: string, ok: boolean, detail: string?) -> ()

local function one(S: Stage, case: Case, judge: Judge)
	local label = case.name
	local arena, place = S.arena, S.place
	local b = barricadeOf(place)
	local from, victim = place.center * case.from, case.victim and place.center * case.victim
	S.mend()
	S.put(if victim then CFrame.lookAt(victim, from.Position) else from)
	place:mend()
	S.wait(1.1) -- the client has the body, the capsule and the barricade by then
	local bound = S.bound()
	local hero = bound and bound.fighter
	if not hero or not hero.status.alive then
		judge("the player stands", false)
		return
	elseif not b.model then
		judge("the barricade stands", false)
		return
	end
	local beast: any = nil
	if case.kit then
		beast = arena:spawn({ kitName = case.kit, frame = from })
		Legs.new(beast.character, { exclude = arena.walls, group = arena.group })
		S.wait(0.3)
	end
	local actor = beast or hero
	local puts, reset = 0, bound.guard.reset
	bound.guard.reset = function(...)
		puts += 1
		return reset(...)
	end
	local ids = if beast then { beast.id, hero.id } else { hero.id }
	local film = S.film(case.seconds, ids, b, (if victim then from.Position - victim else from.LookVector) * FLAT, beast == nil, function()
		if beast then
			local ok, why = S.request(beast, { kind = "Attack", move = case.move, pitch = 0 })
			judge("it begins", ok, why)
		end
	end)
	bound.guard.reset = nil -- the class's own again
	if beast then
		arena:remove(beast)
	end

	-- The way of whoever does it
	local move = Weapons.get(case.weapon).moves[case.move]
	local distance = if move.rush then move.rush.distance else (move.ultimate :: any).distance
	local there = film.server[actor.id] or {}
	local far = Checks.ride(there)
	local lost, longest = Checks.lost(there)
	judge(`goes {distance} studs on the server`, math.abs(far - distance) < WAY, string.format("%.1f%s", far, if lost < 0.05 then ""
		else string.format(" (it hung: %.2f s dropped, longest frame %.0f ms)", lost, longest * 1000)))
	local slow, heavy = film.slow, film.heavy
	if slow and heavy then
		-- Never a fault: how long a frame takes depends on what else the computer has to do.
		judge("the server's longest frame", true, `\n      {StepClock.tell(slow)}{if heavy ~= slow then `\n      most of ours: {StepClock.tell(heavy)}` else ""}`)
	end
	judge("the barricade is gone on the server", film.gone ~= nil)
	for _, screen in film.screens do
		local whose = if screen.own == actor.id then "own screen" elseif screen.own == hero.id then "screen of the struck" else "screen of a third"
		if screen.drawn < 10 then
			S.untested(`{label}, {whose}`, `{screen.name} drew {screen.drawn} frames`)
			continue
		end
		local here = screen.bodies[actor.id] or {}
		local shown = Checks.ride(here)
		local most, late = Checks.apart(there, here)
		local rest = Checks.rest(there, here)
		judge(`{whose}: the same way, studs`, math.abs(shown - far) < WAY, string.format("%.1f", shown))
		-- a player's own dash is ahead of the server by the line, and is judged by its end
		judge(`{whose}: {if screen.own == actor.id then "ahead or behind" else "off the path"} by at most, studs`, screen.own == actor.id or most < APART,
			string.format("%.2f%s", most, if screen.own == actor.id then "" else string.format(" (shown %.0f ms later)", late * 1000)))
		judge(`{whose}: the same end, studs apart`, rest < REST, string.format("%.2f", rest))
		if screen.lacked then
			S.untested(`{label}, {whose}: the barricade`, `{screen.name} did not have it`)
		else
			local gone = if screen.gone and film.gone then screen.gone - film.gone else nil
			judge(`{whose}: the barricade is gone, ms after the server's`, gone ~= nil and gone < HEARD, if gone then string.format("%.0f", gone * 1000) else "it stands")
		end
	end
	if victim then
		-- The struck player: where the server has them at the end, and where every screen does
		local lies = film.server[hero.id] or {}
		local felled = Checks.did(lies, FELLED)
		judge("strikes the player down", felled ~= nil or not hero.status.alive, string.format("pushed %.1f", (Checks.ride(lies))))
		for _, screen in film.screens do
			if screen.drawn >= 10 and hero.status.alive and felled then
				local here = screen.bodies[hero.id] or {}
				local whose = if screen.own == hero.id then "their own screen" else "the screen of a third"
				local rest, fell = Checks.rest(lies, here), Checks.did(here, FELLED)
				local going = math.max(Checks.moving(lies, FOR), Checks.moving(here, FOR))
				if going > STILL then -- the own screen is ahead of the server as long as it moves
					S.untested(`{label}, the struck on {whose}: the same place`, string.format("still moving at the end of the film, %.1f studs/s", going / FOR))
				else
					judge(`the struck on {whose}: the same place, studs apart`, rest < REST, string.format("%.2f", rest))
				end
				judge(`the struck on {whose}: down, ms after the server`, fell ~= nil, if fell then string.format("%.0f", (fell - felled) * 1000) else "never")
			end
		end
	end
	judge("the player's capsule is never put back", puts == 0, `{puts} times`)
end

-- rounds: how often each of them.
function Leaps.run(S: Stage, rounds: number, only: { string }?)
	for _, case in cases() do
		if not only or table.find(only, case.name) then
			local results: { Result } = {}
			for _ = 1, rounds do
				one(S, case, function(name, ok, detail)
					local at = 0
					for i, r in results do
						at = if r.name == name then i else at
					end
					if at == 0 then
						table.insert(results, { name = name, ok = true, details = {} })
						at = #results
					end
					local r = results[at]
					r.ok = r.ok and ok
					if detail then
						table.insert(r.details, detail)
					end
				end)
			end
			for _, r in results do
				S.check(`{case.name}: {r.name}`, r.ok, if #r.details > 0 then table.concat(r.details, ", ") else nil)
			end
		end
	end
end

return Leaps
