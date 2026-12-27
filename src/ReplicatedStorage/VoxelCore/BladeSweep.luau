--!strict
--!native
--!optimize 2
-- Swept oriented box versus voxel cells. Pure math; no Workspace queries.
--
-- The motion between two grip poses is split into substeps. Inside a substep the blade keeps its mid orientation
-- and translates, which a moving separating-axis test solves exactly. Substep count bounds the tip error from
-- ignoring rotation to RotationTolerance voxels, so nothing can tunnel, however fast the blade moves.
--
-- Moving targets: from/to are the blade RELATIVE to the target at each end of the step. For an articulated target
-- call once per bone with that bone's frame and its bounds in `only`; the motion of blade and bone cancel into one
-- relative path, so neither can tunnel through the other.
--
-- Works in grid space: one unit is one voxel and cell (x,y,z) is the box [x,x+1]^3.

local Config = require(script.Parent.Config)
local VoxelGrid = require(script.Parent.VoxelGrid)

export type Blade = {
	size: Vector3, -- studs: X = edge direction, Y = thickness, Z = length
	offset: CFrame, -- blade centre relative to the grip
}
-- hits maps cell index -> blade velocity at first contact (studs/s, grid-local axes). at holds the attack time of that
-- contact when the caller passes `time`, so "first contacted" can be decided across bones and boxes.
-- due: World asks again at this attack time whether the weapon has left the body.
-- pressed: armour that the weapon touched too slowly to harm it, and when. It is no hit, but iron stops an edge that only
-- leans on it as well: without this the slow part of a blade near the hand would pass through a plate.
export type Hits = {
	map: { [number]: Vector3 }, at: { [number]: number }, order: { number }, duplicates: number, due: number?,
	pressed: { [number]: number }?,
	again: boolean?, -- committed now, although what made them has not left the body
	held: boolean?, -- its flesh or bone has held the blade
}
export type Stats = { substeps: number, candidates: number, tests: number, capped: boolean }

local BladeSweep = {}

function BladeSweep.newHits(): Hits
	return { map = {}, at = {}, order = {}, duplicates = 0 }
end

function BladeSweep.newStats(): Stats
	return { substeps = 0, candidates = 0, tests = 0, capped = false }
end

-- Adds every occupied cell touched while the grip moves from -> to (both relative to the grid corner, in studs).
-- Cells already in hits are never added twice. countDuplicates re-tests them, for diagnostics only.
-- A contact slower than minSpeed (studs/s of blade relative to the cell) is not a hit; a later, faster one still is.
-- time is the attack time at `from`.
function BladeSweep.sweep(grid: VoxelGrid.VoxelGrid, blade: Blade, from: CFrame, to: CFrame, dt: number, hits: Hits, stats: Stats, countDuplicates: boolean?, only: VoxelGrid.BoneBounds?, minSpeed: number?, time: number?)
	local inv = 1 / grid.voxelSize
	local half = blade.size * (0.5 * inv)
	local hx, hy, hz = half.X, half.Y, half.Z
	local reach = half.Magnitude

	local gx0, gy0, gz0 = 0, 0, 0
	local gx1, gy1, gz1 = grid.sx - 1, grid.sy - 1, grid.sz - 1
	local bone = -1
	if only then
		gx0, gy0, gz0, gx1, gy1, gz1, bone = only.x0, only.y0, only.z0, only.x1, only.y1, only.z1, only.bone
	end

	-- Reject the whole tick if the blade's bounding sphere never comes near these cells.
	local b0 = (from * blade.offset).Position * inv
	local b1 = (to * blade.offset).Position * inv
	local pad = reach + (b1 - b0).Magnitude
	if math.min(b0.X, b1.X) - pad > gx1 + 1 or math.max(b0.X, b1.X) + pad < gx0
		or math.min(b0.Y, b1.Y) - pad > gy1 + 1 or math.max(b0.Y, b1.Y) + pad < gy0
		or math.min(b0.Z, b1.Z) - pad > gz1 + 1 or math.max(b0.Z, b1.Z) + pad < gz0 then
		return
	end
	-- Then by the blade's length: the distance from its centre line to the sphere around these cells, less the furthest
	-- any point of the line gets from its final place during the tick: its chord, plus at most half the part of the
	-- chord that comes from turning, because that part is really an arc.
	local along = Vector3.new(0, 0, half.Z)
	local e0, e1 = (from * blade.offset).Rotation * along, (to * blade.offset).Rotation * along
	local low, high = Vector3.new(gx0, gy0, gz0), Vector3.new(gx1 + 1, gy1 + 1, gz1 + 1)
	local toCentre = (low + high) * 0.5 - b1
	local nearest = e1 * math.clamp(toCentre:Dot(e1) / math.max(e1:Dot(e1), 1e-9), -1, 1)
	local arc = (b1 - b0 - (to.Position - from.Position) * inv).Magnitude
	local room = (high - low).Magnitude * 0.5 + math.sqrt(hx * hx + hy * hy) + (b1 - b0).Magnitude + 1.5 * (e1 - e0).Magnitude + 0.5 * arc
	if (toCentre - nearest).Magnitude > room + 1e-3 then
		return
	end

	local _, angle = from:ToObjectSpace(to):ToAxisAngle()
	local wanted = math.max(1, math.ceil(reach * math.abs(angle) / (2 * Config.RotationTolerance)))
	local steps = math.min(wanted, Config.MaxSubstepsPerTick)
	if steps < wanted then
		stats.capped = true
	end

	local state, bones, tough = grid.state, grid.bone, grid.tough
	local px, pxy = grid.px, grid.px * grid.py
	local map, order = hits.map, hits.order
	local eps = Config.ContactEpsilon

	local axes: { Vector3 } = table.create(15, Vector3.zero)
	local base = table.create(15, 0)
	local vel = table.create(15, 0)
	local rad = table.create(15, 0)
	local n = 0
	-- The current substep: blade axes, centre at its start, travel.
	local ux, uy, uz, c0, d = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis, Vector3.zero, Vector3.zero
	local function addAxis(a: Vector3)
		local m = a.Magnitude
		if m < 1e-4 then
			return -- parallel edges: already covered by a face axis
		end
		a /= m
		n += 1
		axes[n] = a
		base[n] = c0:Dot(a)
		vel[n] = d:Dot(a)
		rad[n] = 0.5 * (math.abs(a.X) + math.abs(a.Y) + math.abs(a.Z))
			+ hx * math.abs(ux:Dot(a)) + hy * math.abs(uy:Dot(a)) + hz * math.abs(uz:Dot(a)) - eps
	end
	local candidates, tests = 0, 0

	local prev = from * blade.offset
	for step = 1, steps do
		local nextPose = from:Lerp(to, step / steps) * blade.offset
		local mid = prev:Lerp(nextPose, 0.5)
		local c1 = nextPose.Position * inv
		c0 = prev.Position * inv
		d = c1 - c0
		ux, uy, uz = mid.XVector, mid.YVector, mid.ZVector
		n = 0

		-- Broad phase: cells inside the bounds of the translating box.
		local ex = math.abs(ux.X) * hx + math.abs(uy.X) * hy + math.abs(uz.X) * hz
		local ey = math.abs(ux.Y) * hx + math.abs(uy.Y) * hy + math.abs(uz.Y) * hz
		local ez = math.abs(ux.Z) * hx + math.abs(uy.Z) * hy + math.abs(uz.Z) * hz
		local x0 = math.max(gx0, math.floor(math.min(c0.X, c1.X) - ex))
		local y0 = math.max(gy0, math.floor(math.min(c0.Y, c1.Y) - ey))
		local z0 = math.max(gz0, math.floor(math.min(c0.Z, c1.Z) - ez))
		local x1 = math.min(gx1, math.floor(math.max(c0.X, c1.X) + ex))
		local y1 = math.min(gy1, math.floor(math.max(c0.Y, c1.Y) + ey))
		local z1 = math.min(gz1, math.floor(math.max(c0.Z, c1.Z) + ez))

		if x0 <= x1 and y0 <= y1 and z0 <= z1 then
			for z = z0, z1 do
				for y = y0, y1 do
					local row = 1 + px * (y + 1) + pxy * (z + 1)
					for x = x0, x1 do
						local idx = row + x
						if buffer.readu8(state, idx) ~= 1 or (bone >= 0 and buffer.readu8(bones, idx) ~= bone) then
							continue
						end
						local seen = map[idx] ~= nil
						if seen and not countDuplicates then
							continue
						end
						candidates += 1
						if n == 0 then
							-- Blade face axes first: they reject most candidates.
							addAxis(uy); addAxis(ux); addAxis(uz)
							addAxis(Vector3.xAxis); addAxis(Vector3.yAxis); addAxis(Vector3.zAxis)
							addAxis(Vector3.xAxis:Cross(ux)); addAxis(Vector3.yAxis:Cross(ux)); addAxis(Vector3.zAxis:Cross(ux))
							addAxis(Vector3.xAxis:Cross(uy)); addAxis(Vector3.yAxis:Cross(uy)); addAxis(Vector3.zAxis:Cross(uy))
							addAxis(Vector3.xAxis:Cross(uz)); addAxis(Vector3.yAxis:Cross(uz)); addAxis(Vector3.zAxis:Cross(uz))
						end

						-- Narrow phase: intersect the overlap interval of every axis.
						local p = Vector3.new(x + 0.5, y + 0.5, z + 0.5)
						local t0, t1 = 0, 1
						local hit = true
						for i = 1, n do
							tests += 1
							local s = p:Dot(axes[i]) - base[i]
							local r, v = rad[i], vel[i]
							if math.abs(v) < 1e-7 then
								if math.abs(s) >= r then
									hit = false
									break
								end
							else
								local a, b = (s - r) / v, (s + r) / v
								if a > b then
									a, b = b, a
								end
								if a > t0 then t0 = a end
								if b < t1 then t1 = b end
								if t0 > t1 then
									hit = false
									break
								end
							end
						end

						if hit then
							if seen then
								hits.duplicates += 1
							else
								local studs = p / inv
								local velocity = (nextPose * prev:PointToObjectSpace(studs) - studs) * (steps / dt)
								local at = (time or 0) + (step - 1 + t0) / steps * dt
								if not minSpeed or velocity.Magnitude >= minSpeed then
									map[idx] = velocity
									if time then
										hits.at[idx] = at
									end
									table.insert(order, idx)
								elseif buffer.readu8(tough, idx) > VoxelGrid.ARMOR then
									local pressed: { [number]: number } = hits.pressed or {}
									hits.pressed = pressed
									pressed[idx] = pressed[idx] or at
								end
							end
						end
					end
				end
			end
		end
		prev = nextPose
	end
	stats.substeps += steps
	stats.candidates += candidates
	stats.tests += tests
end

return BladeSweep
