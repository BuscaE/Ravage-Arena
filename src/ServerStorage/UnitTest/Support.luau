-- Shared by the test cases: invariants, exact voxel-id sets and builders. Not a case itself.
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Connectivity = require(Core.Connectivity)

local Support = {}

local function ensure(ok: any, message: string)
	if not ok then error(message, 3) end
end

-- Builders ------------------------------------------------------------------------------------------------------
-- Every cell of an inclusive box, as {x, y, z}.
function Support.slab(x0, y0, z0, x1, y1, z1)
	local list = {}
	for z = z0, z1 do for y = y0, y1 do for x = x0, x1 do table.insert(list, { x, y, z }) end end end
	return list
end

-- Cuts hand-picked cells through the same transaction the sword uses. Empty cells are not contacted.
function Support.cutCells(w, s, cells, velocity: Vector3?)
	local hits = { map = {}, order = {}, duplicates = 0 }
	for _, c in cells do
		local idx = s.grid:index(c[1], c[2], c[3])
		if s.grid:isOccupied(idx) and not hits.map[idx] then
			hits.map[idx] = velocity or Vector3.zero
			table.insert(hits.order, idx)
		end
	end
	return w:cut(s, hits, 255)
end

-- The cells a character still has on a bone of its kit.
function Support.boneCells(character, bone: string)
	local grid, cells = character.structure.grid, {}
	for _, idx in grid:occupied() do
		if buffer.readu8(grid.bone, idx) == character.rig.index[bone] then
			table.insert(cells, { grid:coords(idx) })
		end
	end
	return cells
end

-- Voxel ids -----------------------------------------------------------------------------------------------------
function Support.id(x: number, y: number, z: number): number
	return x + 1024 * y + 1048576 * z
end

-- Sets are { [id]: true }.
function Support.set(cells): { [number]: boolean }
	local out = {}
	for _, c in cells do out[Support.id(c[1], c[2], c[3])] = true end
	return out
end

function Support.gridIds(grid): { [number]: boolean }
	local out = {}
	for _, idx in grid:occupied() do out[grid:voxelId(idx)] = true end
	return out
end

-- Live voxel ids of every structure that came from `source` (all structures if nil).
function Support.liveIds(w, source: number?): { [number]: boolean }
	local out = {}
	for _, s in w.structures do
		if source == nil or s.source == source then
			for id in Support.gridIds(s.grid) do
				ensure(not out[id], `voxel {id} exists twice`)
				out[id] = true
			end
		end
	end
	return out
end

function Support.minus(a, b)
	local out = {}
	for k in a do if not b[k] then out[k] = true end end
	return out
end

function Support.count(set): number
	local n = 0
	for _ in set do n += 1 end
	return n
end

local function names(set): string
	local list = {}
	for id in set do table.insert(list, id) end
	table.sort(list)
	local shown = {}
	for i = 1, math.min(#list, 8) do
		local id = list[i]
		shown[i] = `({id % 1024},{id // 1024 % 1024},{id // 1048576})`
	end
	return `{#list} [{table.concat(shown, " ")}{if #list > 8 then " ..." else ""}]`
end

function Support.sameIds(actual, expected, what: string?)
	local missing, extra = Support.minus(expected, actual), Support.minus(actual, expected)
	ensure(next(missing) == nil and next(extra) == nil, `{what or "voxel ids"}: missing {names(missing)}, extra {names(extra)}`)
end

function Support.subset(part, whole, what: string?)
	local extra = Support.minus(part, whole)
	ensure(next(extra) == nil, `{what or "voxel ids"}: unexpected {names(extra)}`)
end

-- Geometry ------------------------------------------------------------------------------------------------------
-- Height of the lowest point of any box of a structure.
function Support.lowest(s): number
	local y = math.huge
	if s.view.mode == "Bare" then
		local g, half = s.grid, Vector3.one * (s.grid.voxelSize / 2)
		for _, idx in g:occupied() do
			local at = s.view.root.CFrame * (s.view.poses[buffer.readu8(g.bone, idx)] or CFrame.identity)
			local c = at * g:center(idx)
			y = math.min(y, c.Y - math.abs(at.XVector.Y) * half.X - math.abs(at.YVector.Y) * half.Y - math.abs(at.ZVector.Y) * half.Z)
		end
		return y
	end
	for _, box in s.view.owner do
		local c, h = box.part.CFrame, box.part.Size / 2
		y = math.min(y, c.Y - math.abs(c.XVector.Y) * h.X - math.abs(c.YVector.Y) * h.Y - math.abs(c.ZVector.Y) * h.Z)
	end
	return y
end

-- Invariants ----------------------------------------------------------------------------------------------------
-- Canonical voxels, parts and assemblies must describe the same thing, and no voxel may appear or vanish
-- unaccounted: live + destroyed + culled = initial.
function Support.check(w, initial: number, tolerance: number?)
	local ids, total, rootOf = {}, 0, {}
	local bareOk = w.hidden ~= nil
	for _, s in w.structures do
		local g, v = s.grid, s.view
		total += g.count
		ensure(#g:occupied() == g.count, "count does not match state")
		ensure(#Connectivity.label(g).components == 1, `structure {s.id} is not one component`)
		local carriers = {}
		for _, c in v.carriers do carriers[c] = true end
		for _, idx in g:occupied() do
			local key = `{s.source}:{g:voxelId(idx)}`
			ensure(not ids[key], `voxel {key} exists twice`)
			ids[key] = true
			if v.mode == "Bare" then continue end
			local box = v.owner[idx]
			ensure(box and box.part.Parent == v.model, `voxel {key} is not covered by a box in its own model`)
			local x, y, z = g:coords(idx)
			local inBox = Vector3.new(x - box.x + 0.5, y - box.y + 0.5, z - box.z + 0.5) * g.voxelSize - box.part.Size / 2
			local at = v.root.CFrame
			local pose = v.poses[buffer.readu8(g.bone, idx)]
			if pose then at *= pose end
			local gap = (box.part.CFrame * inBox - at * g:center(idx)).Magnitude
			ensure(gap < (tolerance or 0.01), `voxel {key} is drawn {gap} studs from its posed position`)
		end
		if v.mode == "Bare" then
			-- A standing body whose drawing is left to the clients. It must not have any geometry at all.
			ensure(bareOk and s.standing, `structure {s.id} has no parts but is not a hidden standing body`)
			ensure(v.boxCount == 0 and next(v.owner) == nil, `structure {s.id} should have no boxes`)
			for _, p in v.model:GetChildren() do ensure(p == v.root or carriers[p], `unexpected {p.Name} in a body without parts`) end
			continue
		end
		for idx in v.owner do ensure(g:isOccupied(idx), "a box covers a destroyed voxel") end
		local volume, boxes = 0, 0
		for _, p in v.model:GetChildren() do
			if p ~= v.root and not carriers[p] and p:IsA("BasePart") then
				boxes += 1
				volume += p.Size.X * p.Size.Y * p.Size.Z
				ensure(p.CanCollide, "box is not collidable")
			end
			if p:IsA("BasePart") then
				ensure(p.AssemblyRootPart == v.root.AssemblyRootPart, "a part is outside its structure's assembly")
			end
		end
		ensure(boxes == v.boxCount, `box count {v.boxCount}, but {boxes} boxes`)
		ensure(math.abs(volume / g.voxelSize ^ 3 - g.count) < 0.1, -- a whole voxel is 1; the rest is float32 rounding
			 `part volume {volume / g.voxelSize ^ 3} for {g.count} voxels`)
		ensure(not rootOf[v.root.AssemblyRootPart], "one assembly spans two structures")
		rootOf[v.root.AssemblyRootPart] = true
		for _, d in v.model:GetDescendants() do
			ensure(not d:IsA("Constraint") and not d:IsA("WeldConstraint"), "constraint inside a structure")
			if d:IsA("JointInstance") then
				ensure(d.Part0:IsDescendantOf(v.model) and d.Part1:IsDescendantOf(v.model), "weld to another structure")
			end
		end
	end
	if w.culled > 0 then ensure(w.culledVoxels, "structures were culled but World.culledVoxels does not exist") end
	local accounted = total + w.destroyedTotal + (w.culledVoxels or 0)
	ensure(accounted == initial, `voxels not conserved: live {total} + destroyed {w.destroyedTotal} + culled {w.culledVoxels or 0} = {accounted}, started with {initial}`)
end

return Support
