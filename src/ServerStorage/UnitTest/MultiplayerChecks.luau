--!strict
-- The judgements of the multiplayer scenario, pure so that they can be shown to fail without a session.

local Checks = {}

export type Body = { alive: boolean, occupancy: string, missing: string, weapon: string?, hand: string? }

-- The engine's own complaint that this place does not let Studio at its data stores: no fault of the game, and counted apart.
function Checks.storeless(message: string): boolean
	return string.find(message, "StudioAccessToApisNotAllowed", 1, true) ~= nil
end

-- Every difference between what the server has and what one client shows. Empty = exact.
function Checks.compare(server: { [string]: Body }, client: { [string]: Body }): { string }
	local out: { string } = {}
	for id, s in server do
		local c = client[id]
		if not c then
			table.insert(out, `{id} absent`)
			continue
		end
		for _, key in { "alive", "occupancy", "missing", "weapon", "hand" } do
			if (s :: any)[key] ~= (c :: any)[key] then
				table.insert(out, `{id} {key}`)
			end
		end
	end
	for id in client do
		if not server[id] then
			table.insert(out, `{id} ghost`)
		end
	end
	table.sort(out)
	return out
end

export type Sample = { t: number, p: Vector3, clock: number?, move: string? } -- clock: server time, where two machines are compared

-- Largest amount, in studs, by which the horizontal travel between any two samples exceeds rate * time + allowance.
-- Zero or less = never outside the legal range.
function Checks.excess(samples: { Sample }, rate: number, allowance: number): number
	local worst = -allowance
	for i = 1, #samples do
		for j = i + 1, #samples do
			local d = samples[j].p - samples[i].p
			worst = math.max(worst, math.sqrt(d.X * d.X + d.Z * d.Z) - rate * (samples[j].t - samples[i].t) - allowance)
		end
	end
	return worst
end

-- A roll or a dash as it was seen: how far it went from where it began, the seconds until nine tenths of that were
-- covered, and the farthest the body came back from there.
function Checks.ride(samples: { Sample }): (number, number, number)
	local first = samples[1]
	if not first then
		return 0, 0, 0
	end
	local function away(s: Sample): number
		return ((s.p - first.p) * Vector3.new(1, 0, 1)).Magnitude
	end
	local far, back = 0, 0
	for _, s in samples do
		far = math.max(far, away(s))
		back = math.max(back, far - away(s))
	end
	for _, s in samples do
		if away(s) >= far * 0.9 then
			return far, s.t - first.t, back
		end
	end
	return far, 0, back
end

-- After a ride: seconds from the moment the body on the player's screen has arrived until the one on the server stays within
-- `near` studs of it, and how far apart the two are at the end. Whoever is hit in between is hit where they no longer stand.
-- Both lists with the same clock.
function Checks.behind(server: { Sample }, shown: { Sample }, near: number): (number, number)
	local last, final = shown[#shown], server[#server]
	if not last or not final then
		return 0, 0
	end
	local function off(s: Sample): number
		return ((s.p - last.p) * Vector3.new(1, 0, 1)).Magnitude
	end
	local arrived, there = last.clock or 0, server[1].clock or 0
	for i = #shown, 1, -1 do
		if off(shown[i]) > near then
			break
		end
		arrived = shown[i].clock or 0
	end
	for _, s in server do
		if off(s) > near then
			there = s.clock or 0
		end
	end
	return math.max(0, there - arrived), off(final)
end

-- One body in one frame, on the server or on a screen. clock: server time; t: its own time (Pose.State.time), by which the two sides
-- can be laid on each other although a screen shows the past; p: where its feet are, their height included.
export type Frame = Sample

-- The most studs between a body on the server and on a screen at the same moment of its own time, and how many seconds later the screen
-- shows it, in the middle. What only one of them has seen is left out.
function Checks.apart(server: { Frame }, shown: { Frame }): (number, number)
	local worst, late, i = 0, {} :: { number }, 1
	for _, s in shown do
		while server[i + 1] and server[i + 1].t < s.t do
			i += 1
		end
		local a, b = server[i], server[i + 1]
		if a and b and s.t >= a.t and b.t > a.t then
			local u = (s.t - a.t) / (b.t - a.t)
			worst = math.max(worst, (a.p:Lerp(b.p, u) - s.p).Magnitude)
			local from, to = a.clock or 0, b.clock or 0
			table.insert(late, (s.clock or 0) - (from + (to - from) * u))
		end
	end
	table.sort(late)
	return if #late > 0 then worst else math.huge, late[math.ceil(#late / 2)] or 0
end

-- A body's own time on the server at a moment of server time; nil: not seen then.
function Checks.timeAt(server: { Frame }, clock: number): number?
	for i = #server - 1, 1, -1 do
		local a, b = server[i], server[i + 1]
		local from, to = a.clock or 0, b.clock or 0
		if clock >= from then
			return a.t + (b.t - a.t) * (if to > from then math.min(1, (clock - from) / (to - from)) else 0)
		end
	end
	return nil
end

-- Seconds of the fight that a server has dropped since `since` because it hung (Config.MaxStep), and its longest frame.
function Checks.lost(server: { Frame }, since: number?): (number, number)
	local lost, longest = 0, 0
	for i = 2, #server do
		local a, b = server[i - 1], server[i]
		local passed = (b.clock or 0) - (a.clock or 0)
		if (b.clock or 0) >= (since or 0) then
			lost, longest = lost + passed - (b.t - a.t), math.max(longest, passed)
		end
	end
	return lost, longest
end

-- Studs that a body has still gone in the last `seconds` of what was seen.
function Checks.moving(frames: { Frame }, seconds: number): number
	local last, far = frames[#frames], 0
	for i = #frames, 1, -1 do
		if (last.clock or 0) - (frames[i].clock or 0) > seconds then
			break
		end
		far = math.max(far, (frames[i].p - last.p).Magnitude)
	end
	return far
end

-- Studs between the places where a body is at the end, here and there.
function Checks.rest(server: { Frame }, shown: { Frame }): number
	local a, b = server[#server], shown[#shown]
	return if a and b then (a.p - b.p).Magnitude else math.huge
end

-- When a body was first seen doing one of these; nil: never.
function Checks.did(frames: { Frame }, moves: { string }): number?
	for _, f in frames do
		if f.move and table.find(moves, f.move) then
			return f.clock or 0
		end
	end
	return nil
end

-- The most intents a token bucket lets through in this many seconds.
function Checks.allowed(seconds: number, burst: number, rate: number): number
	return math.floor(burst + rate * seconds) + 1
end

Checks.PHASES = { "rides", "fight", "join", "leave", "cheat", "traffic", "leaps" }

-- Which phases to run (nil = all), and the words the report's header uses for them. A partial run says so and names
-- what it left out, so that it cannot be read as a full one. Names that are not phases are returned to be failed.
-- "crowd" is extra: it runs only when a crowd size is given or it is asked for, and not running it takes nothing away.
function Checks.phases(asked: { string }?, crowd: number?): ({ [string]: boolean }, string, { string })
	local run: { [string]: boolean }, unknown: { string } = {}, {}
	if not asked and (crowd or 0) > 0 then
		run.crowd = true
	end
	for _, name in asked or Checks.PHASES do
		if name == "crowd" or table.find(Checks.PHASES, name) then
			run[name] = true
		else
			table.insert(unknown, name)
		end
	end
	local ran, skipped = {}, {}
	for _, name in Checks.PHASES do
		table.insert(if run[name] then ran else skipped, name)
	end
	local header = if #skipped == 0 then "all phases"
		else `PARTIAL: ran {if #ran > 0 then table.concat(ran, "+") else "no phase"}, NOT run {table.concat(skipped, "+")}`
	if run.crowd then
		header = if #skipped == 0 then header .. " + crowd" elseif #ran == 0 then `PARTIAL: ran crowd, NOT run {table.concat(skipped, "+")}`
			else `PARTIAL: ran {table.concat(ran, "+")}+crowd, NOT run {table.concat(skipped, "+")}`
	end
	return run, header, unknown
end

return Checks
