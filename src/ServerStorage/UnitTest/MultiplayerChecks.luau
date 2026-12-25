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

export type Sample = { t: number, p: Vector3 }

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

-- The most intents a token bucket lets through in this many seconds.
function Checks.allowed(seconds: number, burst: number, rate: number): number
	return math.floor(burst + rate * seconds) + 1
end

return Checks
