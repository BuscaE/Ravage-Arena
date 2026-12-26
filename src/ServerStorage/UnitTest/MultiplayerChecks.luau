--!strict
-- The judgements of the multiplayer scenario, pure so that they can be shown to fail without a session.

local Checks = {}

export type Body = { alive: boolean, occupancy: string, missing: string, weapon: string?, hand: string? }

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

export type Sample = { t: number, p: Vector3, clock: number? } -- clock: server time, where two machines are compared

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

-- The most intents a token bucket lets through in this many seconds.
function Checks.allowed(seconds: number, burst: number, rate: number): number
	return math.floor(burst + rate * seconds) + 1
end

Checks.PHASES = { "rides", "fight", "join", "leave", "cheat", "traffic" }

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
