--!strict
-- The ring of the Colosseum: sixteen segments, each 20 wide. The walls are the same solid boxes in every layout; what stands on them may be
-- broken, so that a layout shows on its ring, too, what has happened there.

local Schema = require(script.Parent.Schema)

local ColosseumRing = {}
ColosseumRing.SEGMENTS = 16
ColosseumRing.INSIDE = 10 / math.tan(math.pi / 16) -- studs from the middle to the face of a wall: 50.3

local BANNER = 22.6 -- studs above the ground at which a banner hangs, on the pier between a wall's two arches

-- Segment k: on the ground, looking to the middle. Z runs outwards, X to the left of whoever looks out. The gates are 0, 4, 8 and 12 (south,
-- east, north, west), the side doors 2, 6, 10 and 14.
function ColosseumRing.segment(k: number): CFrame
	return CFrame.Angles(0, k * 2 * math.pi / ColosseumRing.SEGMENTS, 0) * CFrame.new(0, 0, ColosseumRing.INSIDE)
end

-- walls, banners: for segments that differ, the piece that stands or hangs there; false: no banner.
function ColosseumRing.items(walls: { [number]: string }?, banners: { [number]: string | false }?): { Schema.Item }
	local out: { Schema.Item } = {}
	for k = 0, ColosseumRing.SEGMENTS - 1 do
		if k % 4 ~= 0 then
			if k % 4 ~= 2 then -- a side door is its own wall
				table.insert(out, { piece = (walls and walls[k]) or "Wall", at = ColosseumRing.segment(k) })
			end
			local banner = banners and banners[k]
			if banner ~= false and (banner or k % 4 ~= 2) then -- over a side door only if a layout wants one
				table.insert(out, { piece = banner or "Banner", at = ColosseumRing.segment(k) * CFrame.new(0, BANNER, 0) })
			end
		end
	end
	return out
end

return ColosseumRing
