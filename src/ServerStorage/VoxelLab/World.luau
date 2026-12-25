--!strict
-- Server-side owner of voxel structures. Runs the cut transaction:
--   collect contacts -> damage -> snap weak bridges -> relabel -> update boxes -> split off components -> impulses.
-- Contacts are gathered over the whole active window and committed once, when it ends. That gives one mutation
-- batch and one connectivity pass per attack, and a result that does not depend on frame rate.

local Debris = game:GetService("Debris")

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local VoxelGrid = require(Core.VoxelGrid)
local VoxelView = require(Core.VoxelView)
local BladeSweep = require(Core.BladeSweep)
local Connectivity = require(Core.Connectivity)
local Attack = require(Core.Attack)

export type Structure = {
	id: number,
	source: number, -- id of the original model; (source, voxelId) identifies a voxel for its whole life
	grid: VoxelGrid.VoxelGrid,
	view: VoxelView.VoxelView,
	standing: boolean, -- held upright (anchored) while its body component still reaches its feet
	lastCorner: CFrame, -- corner pose at the previous step, for relative motion
	isFragment: boolean,
	bones: { VoxelGrid.BoneBounds },
	coreRegion: number, -- region that identifies "the body" after a split
	regionTotals: { [number]: number }, -- voxels per region when spawned
	-- Set while something animates this structure: corner and bone poses at a fraction of the current step
	-- (0 = step start, 1 = now). Cleared when the body loses its support; the pose then freezes.
	sample: ((alpha: number) -> (CFrame, VoxelView.Poses))?,
	stepDt: number, -- duration of the current step, for pose velocities
}
export type Report = {
	structure: number, revision: number,
	contacts: number, destroyed: number, snapped: number, stale: number,
	components: number, detached: number, largestBridgeLoad: number,
	ids: { number },
	ms: { mutate: number, connect: number, bridge: number, view: number, split: number, total: number },
}
type Contacts = { [Structure]: BladeSweep.Hits }

local World = {}
World.__index = World

type Fields = {
	folder: Folder, mode: VoxelView.Mode, nextId: number,
	structures: { Structure }, contacts: { [Attack.Attack]: Contacts },
	sweepStats: BladeSweep.Stats, looseCubes: Folder, destroyedTotal: number, looseOmitted: number, culled: number,
}
export type World = typeof(setmetatable({} :: Fields, World))

function World.new(folder: Folder, mode: VoxelView.Mode?): World
	local loose = Instance.new("Folder")
	loose.Name = "LooseCubes"
	loose.Parent = folder
	return setmetatable({
		folder = folder, mode = mode or "Greedy", nextId = 1, structures = {}, contacts = {},
		sweepStats = BladeSweep.newStats(), looseCubes = loose, destroyedTotal = 0, looseOmitted = 0, culled = 0,
	} :: Fields, World)
end

function World.regionCounts(grid: VoxelGrid.VoxelGrid): { [number]: number }
	local counts: { [number]: number } = {}
	for _, idx in grid:occupied() do
		local r = buffer.readu8(grid.region, idx)
		counts[r] = (counts[r] or 0) + 1
	end
	return counts
end

-- Fraction of each region still structurally part of this body. Severed voxels live in other grids, so a limb that is
-- visibly nearby but cut off counts as lost. This is the input a survival evaluator needs; it decides nothing itself.
function World.integrity(s: Structure): { [number]: number }
	local now = World.regionCounts(s.grid)
	local out: { [number]: number } = {}
	for region, total in s.regionTotals do
		out[region] = (now[region] or 0) / total
	end
	return out
end

-- Corner and bone poses at a fraction of the current step.
local function sampleAt(s: Structure, alpha: number): (CFrame, VoxelView.Poses)
	if s.sample then
		return s.sample(alpha)
	end
	return s.lastCorner:Lerp(s.view.root.CFrame, alpha), s.view.poses
end

local function posed(corner: CFrame, poses: VoxelView.Poses, bone: number): CFrame
	local p = poses[bone]
	return if p then corner * p else corner
end

-- World position of a cell in the current pose.
function World.cellPosition(s: Structure, idx: number): Vector3
	return posed(s.view.root.CFrame, s.view.poses, buffer.readu8(s.grid.bone, idx)) * s.grid:center(idx)
end

function World.spawn(self: World, grid: VoxelGrid.VoxelGrid, corner: CFrame, standing: boolean, isFragment: boolean?, poses: VoxelView.Poses?, coreRegion: number?): Structure
	local id = self.nextId
	self.nextId += 1
	local view = VoxelView.new(if isFragment then `Fragment_{id}` else `Structure_{id}`, corner, self.mode, standing, self.folder, poses)
	local s: Structure = {
		id = id, source = id, grid = grid, view = view, standing = standing, lastCorner = corner, isFragment = isFragment == true,
		bones = grid:boneBounds(), coreRegion = coreRegion or VoxelGrid.Region.Torso, regionTotals = World.regionCounts(grid),
		sample = nil, stepDt = 1 / 60,
	}
	if not isFragment then
		view:cover(grid, grid:occupied())
	end
	table.insert(self.structures, s)
	return s
end

function World.remove(self: World, s: Structure)
	local i = table.find(self.structures, s)
	if i then
		table.remove(self.structures, i)
	end
	for _, contacts in self.contacts do
		contacts[s] = nil :: any
	end
	s.view.model:Destroy()
end

function World.clear(self: World)
	for i = #self.structures, 1, -1 do
		self:remove(self.structures[i])
	end
	self.looseCubes:ClearAllChildren()
	table.clear(self.contacts)
	self.sweepStats = BladeSweep.newStats()
	self.destroyedTotal, self.looseOmitted, self.culled = 0, 0, 0
end

-- Tests this step's weapon path against every structure, in each structure's own moving frame.
function World.sweep(self: World, attack: Attack.Attack, segments: { Attack.Segment })
	if #segments == 0 then
		return
	end
	local contacts = self.contacts[attack]
	if not contacts then
		contacts = {}
		self.contacts[attack] = contacts
	end
	local bladeReach = Attack.BLADE.offset.Position.Magnitude + Attack.BLADE.size.Magnitude / 2
	for _, s in self.structures do
		if s == attack.owner then
			continue
		end
		local hits = contacts[s] or BladeSweep.newHits()
		local grid = s.grid
		-- A posed limb can leave the rest-pose bounds, but never by more than the grid's full diagonal.
		local extent = Vector3.new(grid.sx, grid.sy, grid.sz) * grid.voxelSize
		local reach = extent.Magnitude * 1.5 + bladeReach
		local corner0, poses0, sampled = CFrame.identity, {} :: VoxelView.Poses, nil :: number?
		for _, seg in segments do
			if sampled ~= seg.alpha0 then
				corner0, poses0 = sampleAt(s, seg.alpha0)
			end
			local corner1, poses1 = sampleAt(s, seg.alpha1)
			if (seg.to.Position - corner1 * (extent / 2)).Magnitude < reach + (seg.to.Position - seg.from.Position).Magnitude then
				for _, part in s.bones do
					BladeSweep.sweep(grid, Attack.BLADE,
						posed(corner0, poses0, part.bone):Inverse() * seg.from,
						posed(corner1, poses1, part.bone):Inverse() * seg.to,
						seg.dt, hits, self.sweepStats, false, part)
				end
			end
			corner0, poses0, sampled = corner1, poses1, seg.alpha1
		end
		if #hits.order > 0 then
			contacts[s] = hits
		end
	end
end

-- Call once per simulation step, after sweeping.
function World.endStep(self: World)
	for i = #self.structures, 1, -1 do
		local s = self.structures[i]
		if s.view.root.Parent == nil then
			self:remove(s) -- fell out of the world
		else
			s.lastCorner = s.view.root.CFrame
		end
	end
end

local function clampSpeed(v: Vector3): Vector3
	local m = v.Magnitude
	return if m > Config.MaxBladeSpeed then v * (Config.MaxBladeSpeed / m) else v
end

-- Best-fit rigid motion of a set of cells during the current step, from their posed positions at its start and end.
-- The engine reports zero velocity for bodies moved by script, so this is how a severed part inherits running,
-- turning and limb-swing motion. Conserves the cells' linear and angular momentum.
local function rigidMotion(s: Structure, cells: { number }): (Vector3, Vector3)
	local grid = s.grid
	local c0, p0 = sampleAt(s, 0)
	local c1, p1 = sampleAt(s, 1)
	if c0 == c1 and p0 == p1 then
		return Vector3.zero, Vector3.zero -- nothing is moving it
	end
	local com, vel = Vector3.zero, Vector3.zero
	local points, speeds = table.create(#cells), table.create(#cells)
	for i, idx in cells do
		local bone, center = buffer.readu8(grid.bone, idx), grid:center(idx)
		local p = posed(c1, p1, bone) * center
		local v = (p - posed(c0, p0, bone) * center) / s.stepDt
		points[i], speeds[i] = p, v
		com += p
		vel += v
	end
	com /= #cells
	vel /= #cells
	local L = Vector3.zero
	local self_ = grid.voxelSize ^ 2 / 6 -- a cube's own inertia keeps thin pieces well conditioned
	local xx, yy, zz, xy, xz, yz = 0, 0, 0, 0, 0, 0
	for i, p in points do
		local r = p - com
		L += r:Cross(speeds[i] - vel)
		xx += r.Y * r.Y + r.Z * r.Z + self_
		yy += r.X * r.X + r.Z * r.Z + self_
		zz += r.X * r.X + r.Y * r.Y + self_
		xy -= r.X * r.Y; xz -= r.X * r.Z; yz -= r.Y * r.Z
	end
	local a, b, c = Vector3.new(xx, xy, xz), Vector3.new(xy, yy, yz), Vector3.new(xz, yz, zz)
	local bc, ca, ab = b:Cross(c), c:Cross(a), a:Cross(b)
	return vel, Vector3.new(bc:Dot(L), ca:Dot(L), ab:Dot(L)) / a:Dot(bc)
end

-- Which component stays "the body". For a standing model: most core-region (torso) voxels, then size, then lowest index.
-- Fragments: size only. This picks who keeps the anchor; it does not decide what separates.
local function pickBody(components: { Connectivity.Component }, standing: boolean, core: number): Connectivity.Component
	local best = components[1]
	for _, c in components do
		local a = if standing then c.regions[core] or 0 else 0
		local b = if standing then best.regions[core] or 0 else 0
		if a > b or (a == b and c.count > best.count) then
			best = c
		end
	end
	return best
end

function World.spawnLoose(self: World, s: Structure, destroyed: { number }, hits: BladeSweep.Hits)
	local room = math.min(Config.MaxLooseCubesPerCut, Config.MaxLooseCubes - #self.looseCubes:GetChildren())
	local n = math.clamp(#destroyed, 0, math.max(0, room))
	self.looseOmitted += #destroyed - n
	if n == 0 then
		return
	end
	local own = if s.standing then (rigidMotion(s, destroyed)) else s.view.root.AssemblyLinearVelocity
	for i = 1, n do
		local idx = destroyed[math.ceil(i * #destroyed / n)]
		local cube = Instance.new("Part")
		cube.Name = "Loose"
		cube.Size = Vector3.one * (s.grid.voxelSize * 0.9) -- slack so it is not wedged in the kerf
		local at = posed(s.view.root.CFrame, s.view.poses, buffer.readu8(s.grid.bone, idx))
		cube.Color = VoxelView.color(buffer.readu8(s.grid.region, idx))
		cube.CanTouch = false
		cube.CFrame = at * CFrame.new(s.grid:center(idx))
		cube.Parent = self.looseCubes
		cube:SetNetworkOwner(nil)
		cube.AssemblyLinearVelocity = own + at:VectorToWorldSpace(clampSpeed(hits.map[idx] or Vector3.zero)) * Config.ImpulseTransfer
		Debris:AddItem(cube, Config.LooseCubeLifetime)
	end
end

function World.cut(self: World, s: Structure, hits: BladeSweep.Hits, damage: number): Report
	local grid, view = s.grid, s.view
	local report: Report = {
		structure = s.id, revision = grid.revision, contacts = #hits.order, destroyed = 0, snapped = 0, stale = 0,
		components = 1, detached = 0, largestBridgeLoad = 0, ids = {},
		ms = { mutate = 0, connect = 0, bridge = 0, view = 0, split = 0, total = 0 },
	}
	local t0 = os.clock()
	debug.profilebegin("VoxelCut")

	-- 1. Canonical mutation. Cells destroyed since the contact was recorded are skipped, not re-hit.
	local order = table.clone(hits.order)
	table.sort(order)
	local destroyed: { number } = {}
	for _, idx in order do
		table.insert(report.ids, grid:voxelId(idx))
		if not grid:isOccupied(idx) then
			report.stale += 1
		elseif grid:damage(idx, damage) then
			table.insert(destroyed, idx)
		end
	end
	grid.revision += 1
	report.revision = grid.revision
	report.destroyed = #destroyed
	local t1 = os.clock()
	report.ms.mutate = (t1 - t0) * 1000
	if #destroyed == 0 then
		debug.profileend()
		report.ms.total = report.ms.mutate
		return report
	end

	-- 2. Connectivity, including overloaded one-voxel bridges.
	local result = Connectivity.label(grid)
	local t2 = os.clock()
	report.ms.connect = (t2 - t1) * 1000
	local limit = math.floor(Config.BridgeStrength / grid.voxelSize + 1e-6)
	for pass = 1, Config.MaxBridgeSnapsPerCut + 1 do
		local worst: number?, worstLoad = nil, 0
		for _, c in result.components do
			local idx, load = Connectivity.worstBridge(grid, c, limit)
			if load > worstLoad then
				worst, worstLoad = idx, load
			end
		end
		if pass == 1 then
			report.largestBridgeLoad = worstLoad
		end
		if not worst or pass > Config.MaxBridgeSnapsPerCut then
			break
		end
		grid:damage(worst, 255)
		table.insert(destroyed, worst)
		report.snapped += 1
		result = Connectivity.label(grid)
	end
	self.destroyedTotal += #destroyed
	report.components = #result.components
	local t3 = os.clock()
	report.ms.bridge = (t3 - t2) * 1000

	-- 3. Rebuild only the boxes that lost cells.
	view:refresh(grid, destroyed)
	self:spawnLoose(s, destroyed, hits)
	local t4 = os.clock()
	report.ms.view = (t4 - t3) * 1000

	-- 4. Contact point and blade velocity (relative to the target, world axes) per component, from destroyed cells
	-- that touched it.
	local components = result.components
	local contactN = table.create(#components, 0)
	local contactP = table.create(#components, Vector3.zero)
	local contactV = table.create(#components, Vector3.zero)
	local contactTotal = 0
	for _, idx in destroyed do
		local velocity = hits.map[idx]
		if velocity then
			local at = posed(view.root.CFrame, view.poses, buffer.readu8(grid.bone, idx))
			local center = at * grid:center(idx)
			velocity = at:VectorToWorldSpace(velocity)
			for _, off in grid.offsets do
				local label = buffer.readu16(result.labels, (idx + off) * 2)
				if label > 0 then
					contactN[label] += 1
					contactP[label] += center
					contactV[label] += velocity
					contactTotal += 1
				end
			end
		end
	end

	if #components == 0 then
		self:remove(s)
		debug.profileend()
		report.ms.total = (os.clock() - t0) * 1000
		return report
	end

	-- 5. Every component except the body becomes its own structure and rigid body.
	local body = pickBody(components, s.standing, s.coreRegion)
	local corner = view.root.CFrame
	local function push(root: Part, label: number)
		if contactN[label] == 0 then
			return
		end
		-- Partly inelastic hit between the blade and this body; the blade's momentum is shared by contact area.
		local m = root.AssemblyMass
		local reduced = Config.BladeMass * m / (Config.BladeMass + m)
		local v = clampSpeed(contactV[label] / contactN[label])
		local share = contactN[label] / contactTotal
		root:ApplyImpulseAtPosition(v * (reduced * Config.ImpulseTransfer * share), contactP[label] / contactN[label])
	end
	local vel, ang = view.root.AssemblyLinearVelocity, view.root.AssemblyAngularVelocity
	local com = view.root.AssemblyCenterOfMass
	local wasAnchored = view.root.Anchored
	for _, c in components do
		if c ~= body then
			local linear, angular = Vector3.zero, Vector3.zero
			if wasAnchored then
				linear, angular = rigidMotion(s, c.cells)
			end
			local fragGrid, dx, dy, dz = grid:extract(c.cells)
			-- The fragment keeps the pose it was cut in. Its frame is rebased onto one of its own bones, so its root
			-- stays next to its material: pose' = shift^-1 * base^-1 * pose * shift.
			local shift = CFrame.new(Vector3.new(dx, dy, dz) * grid.voxelSize)
			local base = view:pose(buffer.readu8(grid.bone, c.cells[1]))
			local toFrag = (base * shift):Inverse()
			local poses: VoxelView.Poses = {}
			for bone, pose in view.poses do
				poses[bone] = toFrag * pose * shift
			end
			local frag = self:spawn(fragGrid, corner * base * shift, false, true, poses, s.coreRegion)
			frag.source = s.source
			view:transfer(grid, c.cells, frag.view, fragGrid, dx, dy, dz)
			local root = frag.view.root
			root:SetNetworkOwner(nil)
			if wasAnchored then
				root.AssemblyLinearVelocity = linear
				root.AssemblyAngularVelocity = angular
			else
				root.AssemblyLinearVelocity = vel + ang:Cross(root.AssemblyCenterOfMass - com)
				root.AssemblyAngularVelocity = ang
			end
			push(root, c.label)
			report.detached += 1
		end
	end

	-- 6. The body keeps standing only while it still reaches its own feet.
	if s.standing and not body.grounded then
		local linear, angular = rigidMotion(s, body.cells)
		s.standing = false
		s.sample = nil
		s.lastCorner = corner
		view.root.Anchored = false
		view.root:SetNetworkOwner(nil)
		view.root.AssemblyLinearVelocity = linear
		view.root.AssemblyAngularVelocity = angular
	end
	if not s.standing then
		push(view.root, body.label)
	end

	s.bones = grid:boneBounds() -- shrink the sweep bounds to what is left

	-- 7. Fragment budget: oldest first, and counted.
	local fragments = 0
	for _, other in self.structures do
		if other.isFragment then fragments += 1 end
	end
	local i = 1
	while fragments > Config.MaxFragments and i <= #self.structures do
		if self.structures[i].isFragment then
			self:remove(self.structures[i])
			self.culled += 1
			fragments -= 1
		else
			i += 1
		end
	end

	debug.profileend()
	local t5 = os.clock()
	report.ms.split = (t5 - t4) * 1000
	report.ms.total = (t5 - t0) * 1000
	return report
end

-- Commits everything an attack touched. Safe to call for a miss.
function World.commit(self: World, attack: Attack.Attack, damage: number?): { Report }
	local contacts = self.contacts[attack]
	self.contacts[attack] = nil :: any
	local reports: { Report } = {}
	if contacts then
		for _, s in table.clone(self.structures) do
			if contacts[s] and table.find(self.structures, s) then
				table.insert(reports, self:cut(s, contacts[s], damage or 1))
			end
		end
	end
	return reports
end

return World
