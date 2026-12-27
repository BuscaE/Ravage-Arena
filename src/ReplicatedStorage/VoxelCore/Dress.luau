--!strict
-- What a skin changes on a kit: the paint of its cells, and ornaments that lie on them. The cells, their bones and what they
-- endure stay those of the kit, so nobody is harder or easier to hit for what they wear. Ornaments are no part of a body:
-- the server does not have them, and clients draw them (VoxelNet/Adorn). Each lies on some cells and is there as long as all
-- of these are there and sound, so that none ever hides a wound.
--
-- The data of a skin (Looks/*, format in docs/ravage-shop-plan.md) names cells by their number in the kit: x fastest, then
-- y, then z, from 0.

local VoxelGrid = require(script.Parent.VoxelGrid)

export type Spec = {
	name: string, bone: string, shape: string, size: { number }, cf: { number }, color: { number }, material: string,
	on: { number }, -- first cell, how many along x; first cell, ...
}
export type Data = {
	id: string, kit: string,
	palette: { { any } }, -- r, g, b, material
	paint: { number }, -- how many, palette entry; how many, ...: over the filled cells of the kit in their order
	dress: { Spec },
}
export type Ornament = { spec: Spec, bone: number, offset: CFrame, on: { number } } -- on: cells of the whole body's grid
export type Dress = {
	ornaments: { Ornament },
	over: { [number]: { number } }, -- by cell: the ornaments that lie on it
	whole: VoxelGrid.VoxelGrid, -- the sound body in its paint
}

local Dress = {}

local function lookOf(data: Data, kit: VoxelGrid.Look): VoxelGrid.Look
	local palette = {}
	for i, p in data.palette do
		assert(#p == 4, `{data.id}: paint {i} is a colour and a material, nothing else`)
		palette[i] = { color = Color3.fromRGB(p[1], p[2], p[3]), material = (Enum.Material :: any)[p[4]] }
	end
	for _, p in kit.palette do
		assert(not p.plate, `{data.id}: a body with plates cannot be painted anew`)
	end
	table.insert(palette, kit.palette[kit.flesh]) -- a wound looks the same on everybody
	assert(#palette <= 255, `{data.id}: too many colours`)
	return { palette = palette, flesh = #palette, skin = data.id }
end

-- The same kit in this skin.
function Dress.wear(kit: any, data: Data): any
	local whole: VoxelGrid.VoxelGrid, rig = kit.build(1, 0, 1)
	local look = lookOf(data, assert(whole.look, `{kit.name} has no paint`))
	local cells, at = whole:occupied(), 0
	for i = 1, #data.paint, 2 do
		local count, entry = data.paint[i], data.paint[i + 1]
		assert(entry >= 1 and entry < look.flesh, `{data.id}: there is no paint {entry}`)
		for _ = 1, count do
			at += 1
			buffer.writeu8(whole.paint, assert(cells[at], `{data.id}: more paint than cells`), entry)
		end
	end
	assert(at == #cells, `{data.id}: paint for {at} of {#cells} cells`)
	whole.look = look

	local ornaments: { Ornament }, over: { [number]: { number } } = {}, {}
	for i, spec in data.dress do
		local bone = assert(rig.index[spec.bone], `{data.id}: {spec.name} is on no bone {spec.bone}`)
		local on: { number } = {}
		for run = 1, #spec.on, 2 do
			for n = spec.on[run], spec.on[run] + spec.on[run + 1] - 1 do
				local idx = whole:index(n % whole.sx, n // whole.sx % whole.sy, n // (whole.sx * whole.sy))
				assert(whole:isOccupied(idx) and buffer.readu8(whole.bone, idx) == bone, `{data.id}: {spec.name} lies on a cell that is not of {spec.bone}`)
				local list = over[idx] or {}
				over[idx] = list
				table.insert(list, i)
				table.insert(on, idx)
			end
		end
		assert(#on > 0, `{data.id}: {spec.name} lies on nothing`)
		ornaments[i] = { spec = spec, bone = bone, offset = (CFrame.new :: any)(table.unpack(spec.cf)), on = on }
	end

	local worn = table.clone(kit)
	worn.skin = data.id
	worn.dress = { ornaments = ornaments, over = over, whole = whole } :: Dress
	worn.build = function(resolution: number, base: number, durability: number)
		local grid, bones = kit.build(resolution, base, durability)
		buffer.copy(grid.paint, 0, whole.paint)
		grid.look = look
		return grid, bones
	end
	return worn
end

-- Whether an ornament has all it lies on.
function Dress.holds(ornament: Ornament, sound: (idx: number) -> boolean): boolean
	for _, idx in ornament.on do
		if not sound(idx) then
			return false
		end
	end
	return true
end

return Dress
