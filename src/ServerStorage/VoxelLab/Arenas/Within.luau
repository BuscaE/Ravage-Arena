--!strict
-- The ground bodies may be on: a convex plan of corners in order, either way round. Heights do not count.

local Within = {}

-- Studs from a point to the nearest edge; negative outside.
function Within.depth(corners: { Vector3 }, at: Vector3): number
	local least, turn = math.huge, 0
	local before = corners[#corners]
	for _, corner in corners do
		local ex, ez = corner.X - before.X, corner.Z - before.Z
		local side = ex * (at.Z - before.Z) - ez * (at.X - before.X)
		if turn == 0 then -- which way round they go: by the middle of all of them
			local x, z = 0, 0
			for _, c in corners do
				x += c.X / #corners
				z += c.Z / #corners
			end
			turn = math.sign(ex * (z - before.Z) - ez * (x - before.X))
		end
		least = math.min(least, side * turn / math.sqrt(ex * ex + ez * ez))
		before = corner
	end
	return least
end

function Within.has(corners: { Vector3 }, at: Vector3): boolean
	return Within.depth(corners, at) >= 0
end

return Within
