--!strict
-- Clips written by hand: keys are a moment and a value, slopes follow from them. For bodies that Blender has no rig for.
-- Moments of a blow are stretches as in Clip.sample (0..1 windup, 1..2 active window, 2..3 recovery), so changing the times of
-- a move does not change its keys; moments of a loop are shares of it.

local Clip = require(script.Parent.Clip)

local Keys = {}

-- Slopes that never overshoot (Fritsch, Butland): flat where the values turn round, else between the two neighbours'.
local function track(list: { number }, seconds: (number) -> number, loop: boolean): Clip.Track
	local n = #list // 2
	if n <= 1 then
		return { list[#list] }
	end
	local t, v = {}, {}
	for i = 1, n do
		t[i], v[i] = seconds(list[2 * i - 1]), list[2 * i]
		assert(i == 1 or t[i] > t[i - 1], "keys must be in order")
	end
	local function slope(i: number): number
		return (v[i + 1] - v[i]) / (t[i + 1] - t[i])
	end
	local function between(a: number, b: number, ha: number, hb: number): number
		if a * b <= 0 then
			return 0
		end
		return 3 * (ha + hb) / ((2 * hb + ha) / a + (hb + 2 * ha) / b)
	end
	local out: Clip.Track = {}
	for i = 1, n do
		local k = 0
		if i > 1 and i < n then
			k = between(slope(i - 1), slope(i), t[i] - t[i - 1], t[i + 1] - t[i])
		elseif loop then
			k = between(slope(n - 1), slope(1), t[n] - t[n - 1], t[2] - t[1])
		end
		table.insert(out, t[i]); table.insert(out, v[i]); table.insert(out, k)
	end
	return out
end

-- One cycle of `length` seconds.
function Keys.loop(length: number, tracks: { [string]: { number } }, info: { [string]: number }?): Clip.Data
	local out = {}
	for name, list in tracks do
		out[name] = track(list, function(at: number): number
			return at * length
		end, true)
	end
	return { marks = { length }, loop = true, tracks = out, info = info }
end

-- A foot is somewhere else only after it has been lifted: when it leaves the ground, when it stands again, where (channels X
-- and Z of that foot) and how high it goes. It is back where the stance has it with its last step.
export type Step = { number }
local LIFT = 0.12 -- leg lengths

local function stepped(foot: string, steps: { Step }, stance: { [string]: number }, tracks: { [string]: { number } })
	local x, z = stance[foot .. "X"] or 0, stance[foot .. "Z"] or 0
	local xs, ys, zs = {}, {}, {}
	for i, step in steps do
		local off, down, lift = step[1], step[2], step[5] or LIFT
		local nx, nz = step[3], step[4]
		if i == #steps then
			nx, nz = stance[foot .. "X"] or 0, stance[foot .. "Z"] or 0
		end
		for _, key in { { xs, x, nx }, { zs, z, nz } } :: { { any } } do
			table.move({ off, key[2], down, key[3] }, 1, 4, #key[1] + 1, key[1])
		end
		table.move({ off, 0, (off + down) / 2, lift, down, 0 }, 1, 6, #ys + 1, ys)
		x, z = nx, nz
	end
	tracks[foot .. "X"], tracks[foot .. "Y"], tracks[foot .. "Z"] = xs, ys, zs
end

-- A blow whose stretches last this many seconds. Every channel begins and ends as in `stance`, so a track gives only what
-- happens in between; one that is not named keeps the stance's value. steps: { RightFoot = { Step }, ... }.
function Keys.blow(stretches: { number }, stance: { [string]: number }, tracks: { [string]: { number } }, steps: { [string]: { Step } }?, info: { [string]: number }?): Clip.Data
	for foot, list in steps or {} do
		stepped(foot, list, stance, tracks)
	end
	local marks, total = {}, 0
	for i, length in stretches do
		total += length
		marks[i] = total
	end
	local function seconds(at: number): number
		local whole = math.min(math.floor(at), #stretches - 1)
		return (if whole > 0 then marks[whole] else 0) + (at - whole) * stretches[whole + 1]
	end
	local out = {}
	for name, value in stance do
		out[name] = { value }
	end
	for name, list in tracks do
		local rest = stance[name] or 0
		local full = { 0, rest }
		table.move(list, 1, #list, 3, full)
		table.insert(full, #stretches); table.insert(full, rest)
		out[name] = track(full, seconds, false)
	end
	return { marks = marks, tracks = out, info = info }
end

-- Something that begins in `stance` and ends elsewhere, over `length` seconds; moments are shares of it.
function Keys.once(length: number, stance: { [string]: number }, tracks: { [string]: { number } }, info: { [string]: number }?): Clip.Data
	local out = {}
	for name, value in stance do
		out[name] = { value }
	end
	for name, list in tracks do
		local full = { 0, stance[name] or 0 }
		table.move(list, 1, #list, 3, full)
		out[name] = track(full, function(at: number): number
			return at * length
		end, false)
	end
	return { marks = { length }, tracks = out, info = info }
end

return Keys
