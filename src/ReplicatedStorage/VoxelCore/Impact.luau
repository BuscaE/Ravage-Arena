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

local VoxelGrid = require(script.Parent.VoxelGrid)
local BladeSweep = require(script.Parent.BladeSweep)
local Weapons = require(script.Parent.Weapons)

local Impact = {}

local FULL = 100 -- durability of a sound voxel
local MAX_CRACK, MIN_CRACK = 75, 10 -- so that one blow never finishes a sound voxel outside the crushed ones
local DEPTH = 1.5 -- how much further the blow reaches along its direction than across it
local CRUSH_SHARE = 0.55
local ARMOR = 2 -- 200: iron goes at once where it is crushed, and hangs by a thread where it is only cracked

export type Blow = {
	idx: number,
	damage: number, -- 1 .. 100 on flesh, 100 crushes a sound voxel; up to 200 on armour
	velocity: Vector3, -- of the contact the damage came from, grid-local, studs/s
}

function Impact.strike(grid: VoxelGrid.VoxelGrid, hits: BladeSweep.Hits, profile: Weapons.DamageProfile): { Blow }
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

	local function distance(source: number, idx: number): number
		local d = grid:center(idx) - grid:center(source)
		local along = d:Dot(direction)
		if along <= 0 then
			return d.Magnitude
		end
		return math.sqrt(math.max(0, d:Dot(d) - along * along) + (along / DEPTH) ^ 2)
	end

	-- Flood outwards from the patch. A cell takes the source that is nearest to it.
	local source: { [number]: number }, away: { [number]: number } = {}, {}
	local queue = table.clone(patch)
	for _, idx in patch do
		source[idx], away[idx] = idx, 0
	end
	local head = 1
	while head <= #queue do
		local idx = queue[head]
		head += 1
		for _, offset in grid.offsets do
			local n = idx + offset
			if not grid:isOccupied(n) then
				continue
			end
			local at = distance(source[idx], n)
			if at <= spec.reach and (not away[n] or at < away[n] - 1e-9) then
				away[n], source[n] = at, source[idx]
				table.insert(queue, n)
			end
		end
	end

	local found: { number } = {}
	for idx in away do
		table.insert(found, idx)
	end
	table.sort(found, function(a: number, b: number): boolean
		return away[a] < away[b] or (away[a] == away[b] and a < b)
	end)

	local budget = energy / spec.cost -- cubic studs crushed
	local crush = math.min(budget * CRUSH_SHARE, spec.most)
	local volume = grid.voxelSize ^ 3
	for _, idx in found do
		local amount = FULL
		local d = away[idx]
		if d > spec.core or crush < volume - 1e-9 then
			local fade = 1 - math.max(0, d - spec.core) / math.max(spec.reach - spec.core, 1e-6)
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
			amount *= ARMOR
			if not crushed then
				amount = math.min(amount, buffer.readu8(grid.tough, idx) - 1)
			end
		end
		table.insert(blows, { idx = idx, damage = amount, velocity = hits.map[source[idx]] })
	end
	table.sort(blows, function(a: Blow, b: Blow): boolean
		return a.idx < b.idx
	end)
	return blows
end

return Impact
