--!strict
--!native
--!optimize 2
-- The outside of a body for lying and rolling on the ground: of each bone with all its plates a few balls that reach as far
-- as its cells do in 26 directions. A box would count the tip of a crest or of a cape as a solid block, and the bare cells
-- would make the body tumble from edge to edge. What stands out thinly (a crest, a corner) digs into the ground a little.

local VoxelGrid = require(script.Parent.Parent.VoxelGrid)
local Rig = require(script.Parent.Parent.Rig)

local Outline = {}
export type Ball = { at: Vector3, radius: number }

local ROUND = 0.35 -- studs: the largest ball
local OVER = 0.1 -- studs: how far a ball may stand out beside the cells it is for
local THIN = 9 -- so many ends of rows of cells do not carry a body yet
local DIG = 0.25 -- studs: how deep those go into the ground at most

local DIRECTIONS: { Vector3 } = {}
for x = -1, 1 do
	for y = -1, 1 do
		for z = -1, 1 do
			if x ~= 0 or y ~= 0 or z ~= 0 then
				table.insert(DIRECTIONS, Vector3.new(x, y, z).Unit)
			end
		end
	end
end

-- By bone, its balls in rest space.
function Outline.of(grid: VoxelGrid.VoxelGrid, rig: Rig.Rig): { [string]: { Ball } }
	local ends: { { Vector3 } } = {} -- by bone the ends of its rows of cells: nothing between them can stand out
	local bone, last = 0, nil :: Vector3?
	for _, cell in grid:occupied() do
		local at, b = grid:center(cell), buffer.readu8(grid.bone, cell)
		if last and (b ~= bone or at.Y ~= last.Y or at.Z ~= last.Z) then
			table.insert(ends[bone], last)
			last = nil
		end
		if not last then
			ends[b] = ends[b] or {}
			table.insert(ends[b], at)
		end
		bone, last = b, at
	end
	if last then
		table.insert(ends[bone], last)
	end
	local half = grid.voxelSize / 2
	local out: { [string]: { Ball } } = {}
	local most = table.create(THIN, 0)
	for b, list in ends do
		local tips: { Vector3 }, reach: { number } = {}, {} -- by direction: where the cells end, and how far that is
		for i, dir in DIRECTIONS do
			table.clear(most) -- the farthest ends, falling
			for _, at in list do
				local d = at:Dot(dir)
				local n = #most
				if n < THIN or d > most[n] then
					if n == THIN then
						most[n] = nil
					end
					local place = #most + 1
					while place > 1 and most[place - 1] < d do
						place -= 1
					end
					table.insert(most, place, d)
				end
			end
			local far = math.max(most[1] - DIG, most[#most])
			local sum, count = Vector3.zero, 0
			for _, at in list do
				local over = at:Dot(dir) - far
				if over > -0.01 then
					sum += at - dir * over
					count += 1
				end
			end
			tips[i] = sum / count + Vector3.new(math.sign(dir.X), math.sign(dir.Y), math.sign(dir.Z)) * half
			reach[i] = tips[i]:Dot(dir)
		end
		local balls: { Ball } = {}
		for i, dir in DIRECTIONS do
			local radius = ROUND
			for e, other in DIRECTIONS do
				if e ~= i then
					radius = math.min(radius, (reach[e] + OVER - tips[i]:Dot(other)) / (1 - dir:Dot(other)))
				end
			end
			radius = math.max(radius, 0)
			balls[i] = { at = tips[i] - dir * radius, radius = radius }
		end
		out[rig.bones[b].name] = balls
	end
	return out
end

return Outline
