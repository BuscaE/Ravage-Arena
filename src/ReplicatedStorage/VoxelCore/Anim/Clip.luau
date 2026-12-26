--!strict
--!native
--!optimize 2
-- Clips exported from Blender (Assets/Blender/Animation): keys per channel, turned once into evenly spaced postures so that
-- sampling is two rows and one interpolation.
--
-- A clip has one or more stretches (windup, active window, recovery). It is sampled by stretch, not by seconds: 1.5 is the
-- middle of the second one, however long that lasts in the running action.

local Posture = require(script.Parent.Posture)

export type Track = { number } -- one number: constant. Else triples: seconds, value, slope per second
export type Data = {
	marks: { number }, -- seconds at which each stretch ends
	loop: boolean?,
	tracks: { [string]: Track }, -- by Posture.NAMES; missing = 0
	info: { [string]: number }?,
}
-- What the rows of a clip are, for a body that is not a Posture.
export type Layout = { NAMES: { string }, new: () -> { number }, mirror: ({ number }) -> () }
export type Clip = { rows: { Posture.Posture }, stretches: number, loop: boolean, marks: { number }, length: number, info: { [string]: number } }

local ROWS = 24 -- per stretch
local COUNT = Posture.COUNT

local Clip = {}

local function value(track: Track, t: number): number
	if #track == 1 then
		return track[1]
	end
	local last = #track - 2
	if t <= track[1] then
		return track[2]
	elseif t >= track[last] then
		return track[last + 1]
	end
	local i = 1
	while track[i + 3] < t do
		i += 3
	end
	local h = track[i + 3] - track[i]
	local u = (t - track[i]) / h
	local u2, u3 = u * u, u * u * u
	return (2 * u3 - 3 * u2 + 1) * track[i + 1] + (u3 - 2 * u2 + u) * h * track[i + 2]
		+ (3 * u2 - 2 * u3) * track[i + 4] + (u3 - u2) * h * track[i + 5]
end

function Clip.load(data: Data, mirrored: boolean?, layout: Layout?): Clip
	local make: Layout = layout or Posture
	local rows = {}
	local start = 0
	for stretch, stop in data.marks do
		for r = if stretch == 1 then 0 else 1, ROWS do
			local row = make.new()
			for i, name in make.NAMES do
				local track = data.tracks[name]
				if track then
					row[i] = value(track, start + (stop - start) * r / ROWS)
				end
			end
			if mirrored then
				make.mirror(row)
			end
			table.insert(rows, row)
		end
		start = stop
	end
	return { rows = rows, stretches = #data.marks, loop = data.loop == true, marks = data.marks, length = start, info = data.info or {} }
end

-- Channels first..last at s stretches from the start.
function Clip.sample(clip: Clip, s: number, out: Posture.Posture, first: number?, last: number?)
	local x = (if clip.loop then s % clip.stretches else math.clamp(s, 0, clip.stretches)) * ROWS
	local i = math.min(math.floor(x), clip.stretches * ROWS - 1)
	local k = x - i
	local a, b = clip.rows[i + 1], clip.rows[i + 2]
	for c = first or 1, last or math.min(COUNT, #a) do
		local v = a[c]
		out[c] = v + (b[c] - v) * k
	end
end

return Clip
