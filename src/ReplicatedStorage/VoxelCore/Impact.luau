--!strict
--!native
--!optimize 2
-- A blunt blow turned into per-voxel damage. Pure: reads the grid, changes nothing.
--
-- A blade destroys what it crosses. A hammer head does not pass through: only what it touches in the first instant
-- belongs to the blow. From that patch the energy (0.5 * mass * speed^2) spreads through connected material, further
-- along the blow than sideways. Close by, voxels are crushed; further out they only lose durability, less and less,
-- so they stay but are weakened. The energy bounds how much volume that can be, and only part of it can go into
-- crushing: the rest runs on as cracks, so a blow never merely punches a clean hole.
--
-- Armour turns an edge, not a weight: a blow harms it ARMOR times as much as flesh for the same energy and goes on into
-- what lies behind it.
--
-- A large body is made of larger voxels. The profiles are measured on bodies of up to FINE studs a voxel; on a coarser one
-- a blow reaches and crushes as many voxels as on those, so that a giant is worn down in blows and not in minutes. `dense` is
-- what the body itself has to say about that, bone by bone (BodyPlan.Anatomy): such a voxel takes that many times its share.

local VoxelGrid = require(script.Parent.VoxelGrid)
local BladeSweep = require(script.Parent.BladeSweep)
local Weapons = require(script.Parent.Weapons)
local Work = require(script.Parent.Work)

local Impact = {}

local FULL = 100 -- durability of a sound voxel
local MAX_CRACK, MIN_CRACK = 75, 10 -- so that one blow never finishes a sound voxel outside the crushed ones
local DEPTH = 1.5 -- how much further the blow reaches along its direction than across it
local CRUSH_SHARE = 0.55
local FINE = 0.25 -- studs
local FINEST = 1e6 -- distances (squared studs) that differ by less than its inverse are the same
local ARMOR = 2.55 -- what is crushed is gone, be it iron or stone (255); what is only cracked hangs by a thread

export type Blow = {
	idx: number,
	damage: number, -- 1 .. 100 on flesh, 100 crushes a sound voxel; up to 255 on armour
	velocity: Vector3, -- of the contact the damage came from, grid-local, studs/s
}

function Impact.strike(grid: VoxelGrid.VoxelGrid, hits: BladeSweep.Hits, profile: Weapons.DamageProfile, dense: { [number]: number }?): { Blow }
	local spec = assert(profile.impact, `{profile.id}: not a blunt head`)
	local blows: { Blow } = {}

	local first = math.huge
	for _, idx in hits.order do
		if grid:isOccupied(idx) then
			first = math.min(first, hits.at[idx] or 0)
		end
	end
	local patch: { number } = {}
	for _, idx in hits.order do
		if grid:isOccupied(idx) and (hits.at[idx] or 0) <= first + spec.window then
			table.insert(patch, idx)
		end
	end
	if #patch == 0 then
		return blows
	end
	table.sort(patch) -- the sums below must not depend on the order of the contacts
	local sum, speed = Vector3.zero, 0
	for _, idx in patch do
		sum += hits.map[idx]
		speed += hits.map[idx].Magnitude
	end
	speed /= #patch
	local direction = if sum.Magnitude > 1e-6 then sum.Unit else Vector3.zero
	local energy = 0.5 * profile.mass * speed * speed
	local coarse = math.max(1, grid.voxelSize / FINE)
	local core, reach = spec.core * coarse, spec.reach * coarse

	-- Flood outwards from the patch. A cell takes the source that is nearest to it. Along the blow a stud counts for less. In plain
	-- numbers, because this is the longest part of a giant's blow.
	local state, px, pxy = grid.state, grid.px, grid.px * grid.py
	local ux, uy, uz = direction.X * grid.voxelSize, direction.Y * grid.voxelSize, direction.Z * grid.voxelSize
	local square = grid.voxelSize * grid.voxelSize
	local along2 = 1 / (DEPTH * DEPTH) - 1
	local limit = reach * reach
	local source = buffer.create(grid.cells * 4) -- 0: not reached
	local away = buffer.create(grid.cells * 8) -- squared
	local queue: { number } = table.clone(patch)
	local tail = #queue
	for _, idx in patch do
		buffer.writeu32(source, idx * 4, idx)
	end
	local found: { number } = table.clone(patch)
	local head = 1
	while head <= tail do
		local idx = queue[head]
		head += 1
		local from = buffer.readu32(source, idx * 4)
		local dx = idx % px - from % px
		local dy = idx % pxy // px - from % pxy // px
		local dz = idx // pxy - from // pxy
		for i = 1, 6 do
			local n, x, y, z = idx, dx, dy, dz
			if i == 1 then
				n += 1
				x += 1
			elseif i == 2 then
				n -= 1
				x -= 1
			elseif i == 3 then
				n += px
				y += 1
			elseif i == 4 then
				n -= px
				y -= 1
			elseif i == 5 then
				n += pxy
				z += 1
			else
				n -= pxy
				z -= 1
			end
			if buffer.readu8(state, n) ~= 1 then
				continue
			end
			local other = buffer.readu32(source, n * 4)
			if other == from then
				continue
			end
			local along = x * ux + y * uy + z * uz
			local at = (x * x + y * y + z * z) * square + (if along > 0 then along * along * along2 else 0)
			if at <= limit and (other == 0 or at < buffer.readf64(away, n * 8) - 1e-9) then
				if other == 0 then
					table.insert(found, n)
				end
				buffer.writef64(away, n * 8, at)
				buffer.writeu32(source, n * 4, from)
				tail += 1
				queue[tail] = n
			end
		end
	end
	Work.strike += tail
	-- Nearest first, on a tie the lower index: both in one number, which sorts much faster than a comparison of two.
	for i, idx in found do
		found[i] = math.floor(buffer.readf64(away, idx * 8) * FINEST + 0.5) * grid.cells + idx
	end
	table.sort(found)

	local worth = coarse ^ 3
	local budget = math.min(energy / spec.cost, spec.limit or math.huge) * worth -- cubic studs crushed
	local crush = math.min(budget * CRUSH_SHARE, spec.most * worth)
	local size = grid.voxelSize ^ 3
	local taken: { number }, amounts = {}, buffer.create(grid.cells)
	for _, key in found do
		local idx = key % grid.cells
		local volume = if dense then size * (dense[buffer.readu8(grid.bone, idx)] or 1) else size
		local amount = FULL
		local d = math.sqrt(buffer.readf64(away, idx * 8))
		if d > core or crush < volume - 1e-9 then
			local fade = 1 - math.max(0, d - core) / math.max(reach - core, 1e-6)
			amount = math.clamp(math.ceil(MAX_CRACK * fade - 1e-6), MIN_CRACK, MAX_CRACK)
		else
			crush -= volume
		end
		local cost = volume * amount / FULL
		if cost > budget + 1e-9 then
			break
		end
		budget -= cost
		if grid:armored(idx) then
			local crushed = amount == FULL
			amount = math.round(amount * ARMOR)
			if not crushed then
				amount = math.min(amount, buffer.readu8(grid.tough, idx) - 1)
			end
		end
		table.insert(taken, idx)
		buffer.writeu8(amounts, idx, amount)
	end
	table.sort(taken)
	for i, idx in taken do
		blows[i] = { idx = idx, damage = buffer.readu8(amounts, idx), velocity = hits.map[buffer.readu32(source, idx * 4)] }
	end
	return blows
end

return Impact
