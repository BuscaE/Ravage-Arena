--!strict
-- The ground bodies may be on: a convex plan of corners in order, either way round. Heights do not count.

local Within = {}

-- The lines of the edges as plain numbers, for whoever asks often: how far inside x, z is = x * line[1] + z * line[2] + line[3].
function Within.lines(corners: { Vector3 }): { { number } }
	local x, z = 0, 0
	for _, c in corners do
		x += c.X / #corners
		z += c.Z / #corners
	end
	local out = {}
	for i, corner in corners do
		local before = corners[(i - 2) % #corners + 1]
		local ex, ez = corner.X - before.X, corner.Z - before.Z
		local long = math.sqrt(ex * ex + ez * ez)
		local a, b = -ez / long, ex / long
		local c = -(a * before.X + b * before.Z)
		local turn = if a * x + b * z + c < 0 then -1 else 1 -- whichever way round they go: the middle of them all is inside
		out[i] = { a * turn, b * turn, c * turn }
	end
	return out
end

local known: { [any]: { { number } } } = setmetatable({}, { __mode = "k" }) :: any

-- Studs from a point to the nearest edge; negative outside.
function Within.depth(corners: { Vector3 }, at: Vector3): number
	local lines = known[corners]
	if not lines then
		lines = Within.lines(corners)
		known[corners] = lines
	end
	local x, z, least = at.X, at.Z, math.huge
	for _, line in lines do
		least = math.min(least, x * line[1] + z * line[2] + line[3])
	end
	return least
end

function Within.has(corners: { Vector3 }, at: Vector3): boolean
	return Within.depth(corners, at) >= 0
end

return Within
