--!strict
-- Server-side owner of voxel structures. Runs the cut transaction:
--   collect contacts -> damage -> snap weak bridges -> relabel -> update boxes -> split off components -> impulses.
-- Contacts with a structure are gathered while the weapon passes through it and committed once, when it has left it (see
-- ahead) or the swing ends. What lands in the same step is committed together, so every struck structure gets one
-- mutation batch, one connectivity pass and one verdict, and the result depends neither on frame rate nor on the order
-- in which attackers are listed.

local Debris = game:GetService("Debris")

local Core = game:GetService("ReplicatedStorage").VoxelCore
local Config = require(Core.Config)
local VoxelGrid = require(Core.VoxelGrid)
local VoxelView = require(Core.VoxelView)
local BladeSweep = require(Core.BladeSweep)
local Connectivity = require(Core.Connectivity)
local Shatter = require(Core.Shatter)
local Rubble = require(Core.Rubble)
local Attack = require(Core.Attack)
local Integrity = require(Core.Integrity)
local Weapons = require(Core.Weapons)
local Impact = require(Core.Impact)

export type Structure = {
	id: number,
	source: number, -- id of the original model; (source, voxelId) identifies a voxel for its whole life
	grid: VoxelGrid.VoxelGrid,
	view: VoxelView.VoxelView,
	standing: boolean, -- held upright (anchored) while it is alive, or without a body plan while it reaches the ground
	body: Integrity.Body?, status: Integrity.Status?, -- what its parts are for, and the verdict of the last batch
	proofs: Integrity.Proofs?,
	ways: Integrity.Ways, -- what is known about how it holds a light cut
	lastCorner: CFrame, -- corner pose at the previous step, for relative motion
	isFragment: boolean, born: number, -- os.clock when it came loose
	building: boolean?, -- it is not in the world yet: its parts are being made (World.build)
	bones: { VoxelGrid.BoneBounds },
	coreRegion: number, -- region that identifies "the body" after a split
	regionTotals: { [number]: number }, -- voxels per region when spawned
	-- Set while something animates this structure: corner and bone poses at a fraction of the current step
	-- (0 = step start, 1 = now). Cleared when the body loses its support; the pose then freezes.
	-- With rewind the pose is taken that many seconds earlier.
	sample: ((alpha: number, rewind: number?) -> (CFrame, VoxelView.Poses))?,
	-- With sample: where it stands, much cheaper than its pose, and how far any voxel can be from there sideways.
	place: ((alpha: number, rewind: number?) -> Vector3)?,
	reach: number,
	stepDt: number, -- duration of the current step, for pose velocities
	-- With sample: whether nothing can hit it at that instant or, with rewind, that long before (it rolls out of the way). A weapon that would have touched it
	-- then has missed it for good.
	evades: ((alpha: number, rewind: number?) -> boolean)?,
	clings: number?, -- how firmly its flesh holds a blade (BodyPlan.Anatomy); nil: a blade passes through
	firm: { [number]: number }?, -- by bone, how many times as firmly (BodyPlan.Anatomy); nil: 1
	dense: { [number]: number }?, -- by bone, how much harder than a man it is to crush (BodyPlan.Anatomy); nil: 1
	-- Asked when a body with a plan dies: true keeps it posed until World.release. It is dead all the same.
	collapses: ((Integrity.Status) -> boolean)?,
}
export type Report = {
	structure: number, revision: number, attacks: { number },
	contacts: number, destroyed: number, cracked: number, snapped: number, stale: number,
	components: number, detached: number, largestBridgeLoad: number,
	unresolved: boolean, -- overloaded bridges remain because the snap budget ran out
	ids: { number },
	cells: { number }, velocity: Vector3, -- destroyed cells and the mean blade velocity through them, for effects
	marks: { Mark },
	ms: { mutate: number, connect: number, bridge: number, view: number, split: number, total: number },
}
-- What one attack did to a body, for feedback; at most one per attack and kind. Armor: voxels too tough for a blade, whether
-- they broke or not; Shield: the same on a plate of that name. ArmorBreak: a plate gave way as a whole. Sever: the largest
-- piece of the body that came off.
export type MarkKind = "Flesh" | "Crush" | "Armor" | "Shield" | "ArmorBreak" | "Sever"
export type Mark = {
	attack: number, kind: MarkKind,
	point: Vector3, direction: Vector3, -- world; direction of the blow, a unit vector or zero
	volume: number, -- cubic studs destroyed (cracked ones count half) or cut off
	plate: string?, -- ArmorBreak: which one
}
type Contacts = { [Structure]: BladeSweep.Hits }
export type Options = {
	hidden: Instance?, -- container for standing bodies; clients draw those themselves
	collisionGroup: string?,
	looseCubes: boolean?, -- false: destroyed voxels are shown by the clients
	spread: boolean?, -- pieces and corpses get their parts over several steps, for clients that draw them until then
}
type Batch = { hits: BladeSweep.Hits, profile: Weapons.DamageProfile, attack: number }
type Piece = { s: Structure, dx: number, dy: number, dz: number } -- a component on its own, and where its grid was cropped
type Job = { s: Structure, covering: VoxelView.Covering?, launches: { (root: Part) -> () }, waited: number }
export type Evasion = { structure: Structure, point: Vector3, velocity: Vector3 } -- where and how the weapon went by
export type Drop = { model: Model, weapon: string, at: number }

local FLAT = Vector3.new(1, 0, 1)
local SPIN = 8 -- rad/s, the most that a burst turns a chunk
local FULL_BURST, FEWEST = 240, 5 -- parts from which on a burst makes all its chunks; fewer parts, fewer chunks, down to five
local MARGIN = 0.25 -- studs, for the bend of a path between two samples
local AHEAD, AHEAD_STEPS = 0.05, 5 -- seconds a weapon is followed beyond its last contact, and in how many pieces
local AHEAD_ROOM = 0.12 -- studs by which it is taken for thicker then: what it does next is a guess

local World = {}
World.__index = World

type Fields = {
	folder: Folder, hidden: Instance?, mode: VoxelView.Mode, options: Options, nextId: number,
	structures: { Structure }, contacts: { [Attack.Attack]: Contacts },
	-- Structures a running attack has left: false until that is committed, true afterwards. It never touches them again,
	-- nor the pieces it cut from them.
	left: { [Attack.Attack]: { [Structure]: boolean } },
	sweepStats: BladeSweep.Stats, looseCubes: Folder, destroyedTotal: number, looseOmitted: number,
	culled: number, culledVoxels: number, drops: { Drop },
	bursts: { { at: number, parts: number } }, -- of the last Config.ShatterWindow seconds
	jobs: { Job }, -- pieces that are there, but have not got all their parts yet, the oldest first
}
export type World = typeof(setmetatable({} :: Fields, World))

function World.new(folder: Folder, mode: VoxelView.Mode?, options: Options?): World
	local loose = Instance.new("Folder")
	loose.Name = "LooseCubes"
	loose.Parent = folder
	return setmetatable({
		folder = folder, hidden = if options then options.hidden else nil, mode = mode or "Greedy", options = options or {}, nextId = 1, structures = {}, contacts = {}, left = {},
		sweepStats = BladeSweep.newStats(), looseCubes = loose, destroyedTotal = 0, looseOmitted = 0,
		culled = 0, culledVoxels = 0, drops = {}, bursts = {}, jobs = {},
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
-- visibly nearby but cut off counts as lost.
function World.integrity(s: Structure): { [number]: number }
	local now = World.regionCounts(s.grid)
	local out: { [number]: number } = {}
	for region, total in s.regionTotals do
		out[region] = (now[region] or 0) / total
	end
	return out
end

-- Corner and bone poses at a fraction of the current step.
local function sampleAt(s: Structure, alpha: number, rewind: number?): (CFrame, VoxelView.Poses)
	if s.sample then
		return s.sample(alpha, rewind)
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

local SIGHT, FRESH = 0.5, 0.017 -- studs and seconds within which the contacts of a blow share one look for a wall in between
local HALVES = 5 -- studs/s at which the halves of something cut in two part
local function middleOf(s: Structure, cells: { number }): Vector3
	local sum = Vector3.zero
	for _, idx in cells do
		sum += World.cellPosition(s, idx)
	end
	return sum / math.max(1, #cells)
end

-- World direction and speed of a motion through a voxel, as contacts record it.
function World.cellMotion(s: Structure, idx: number, velocity: Vector3): Vector3
	local world = posed(s.view.root.CFrame, s.view.poses, buffer.readu8(s.grid.bone, idx)):VectorToWorldSpace(velocity)
	return world
end

function World.spawn(self: World, grid: VoxelGrid.VoxelGrid, corner: CFrame, standing: boolean, isFragment: boolean?, poses: VoxelView.Poses?, coreRegion: number?, body: Integrity.Body?): Structure
	local id = self.nextId
	self.nextId += 1
	local parent = if standing and self.hidden then self.hidden else self.folder
	-- Nobody sees or touches the server's hidden standing bodies as parts, so they have none.
	local mode: VoxelView.Mode = if parent == self.hidden then "Bare" else self.mode
	local view = VoxelView.new(if isFragment then `Fragment_{id}` else `Structure_{id}`, corner, mode, standing, nil, poses, self.options.collisionGroup)
	local proofs = if body then table.clone(body.proofs) else nil
	if body then
		grid.thin = table.clone(body.thin)
		table.clear(grid.changed)
	end
	local s: Structure = {
		id = id, source = id, grid = grid, view = view, standing = standing, body = body, proofs = proofs, ways = {},
		status = if body then Integrity.evaluate(body, grid, proofs) else nil, lastCorner = corner, isFragment = isFragment == true, born = os.clock(),
		bones = grid:boneBounds(), coreRegion = coreRegion or VoxelGrid.Region.Torso, regionTotals = World.regionCounts(grid),
		sample = nil, place = nil, reach = 0, stepDt = 1 / 60,
	}
	if not isFragment then -- else resolve gives it its parts and puts it into the world
		view:cover(grid, grid:occupied())
		view.model.Parent = parent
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
	for _, left in self.left do
		left[s] = nil :: any
	end
	for at, job in self.jobs do
		if job.s == s then
			table.remove(self.jobs, at)
			break
		end
	end
	s.view.model:Destroy()
end

-- Pieces are built over several steps: a part costs the engine 0.12 ms, a corpse has 230 of them, and the step in which it falls has the
-- blow to work out as well. What is cut is cut at once: the piece has its grid and can be struck. Only its parts are made step by step,
-- outside the world, and it comes in whole, with the momentum it got; the clients draw it themselves for as long (Remains).
local function later(self: World, s: Structure)
	s.building = true
	table.insert(self.jobs, { s = s, covering = nil, launches = {}, waited = 0 })
end

-- What has to be done to its root once it is in the world: at once, if it is.
local function whenIn(self: World, s: Structure, launch: (root: Part) -> ())
	for _, job in self.jobs do
		if job.s == s then
			table.insert(job.launches, launch)
			return
		end
	end
	launch(s.view.root)
end

-- Makes at most so many parts of a piece. Returns whether it is in the world now, and how many it has got.
local function build(self: World, job: Job, most: number): (boolean, number)
	local s = job.s
	local view = s.view
	local had = view.boxCount
	local covering = job.covering or VoxelView.covering(s.grid, s.grid:occupied())
	job.covering = covering
	if not view:coverSome(s.grid, covering, most) then
		return false, view.boxCount - had
	end
	table.remove(self.jobs, table.find(self.jobs, job))
	s.building = nil
	view.model.Parent = self.folder
	for _, launch in job.launches do
		launch(view.root)
	end
	return true, view.boxCount - had
end

-- Something is about to change it: then all of it now.
local function finish(self: World, s: Structure)
	for _, job in self.jobs do
		if job.s == s then
			build(self, job, math.huge)
			return
		end
	end
end

-- Goes on with the pieces that wait for their parts. Once a step, after the cuts.
function World.build(self: World)
	local first = self.jobs[1]
	if not first then
		return
	end
	debug.profilebegin("VoxelBuild")
	local left = math.min(Config.BuildMost, Config.BuildParts + Config.BuildMore * first.waited)
	while left > 0 and self.jobs[1] do
		local _, made = build(self, self.jobs[1], left)
		left -= made
	end
	for _, job in self.jobs do
		job.waited += 1
	end
	debug.profileend()
end

function World.clear(self: World)
	for i = #self.structures, 1, -1 do
		self:remove(self.structures[i])
	end
	for _, d in self.drops do
		d.model:Destroy()
	end
	table.clear(self.drops)
	table.clear(self.bursts)
	table.clear(self.jobs)
	self.looseCubes:ClearAllChildren()
	table.clear(self.contacts)
	table.clear(self.left)
	self.sweepStats = BladeSweep.newStats()
	self.destroyedTotal, self.looseOmitted, self.culled, self.culledVoxels = 0, 0, 0, 0
end

-- Seconds until the weapon meets a cell it has not touched yet, if it and the body keep moving as they did in this
-- segment; nil if it has left the body behind. A weapon passes gaps on its way (between arm and chest, from leg to leg),
-- so a moment without contact alone does not mean that it is through.
local function ahead(self: World, attack: Attack.Attack, s: Structure, seg: Attack.Segment, hits: BladeSweep.Hits,
	corner0: CFrame, poses0: VoxelView.Poses, corner1: CFrame, poses1: VoxelView.Poses): number?
	local rest = attack.startup + attack.active - (seg.time + seg.dt)
	local time = math.min(AHEAD, rest)
	if time < 1e-6 then
		return nil
	end
	local piece = time / AHEAD_STEPS
	local ticks = piece / seg.dt
	local whole = math.floor(ticks)
	local found: number? = nil
	local boxes = {}
	for i, box in attack.boxes do
		boxes[i] = { size = box.size + Vector3.one * AHEAD_ROOM, offset = box.offset }
	end
	for _, part in s.bones do
		local from = posed(corner0, poses0, part.bone):ToObjectSpace(seg.from)
		local at = posed(corner1, poses1, part.bone):ToObjectSpace(seg.to)
		local tick = from:ToObjectSpace(at) -- the motion of one tick, carried on: a turn about a fixed axis stays one
		local remainder = CFrame.identity:Lerp(tick, ticks - whole)
		for i = 1, AHEAD_STEPS do
			if found and i * piece >= found then
				break
			end
			local to = at
			for _ = 1, whole do
				to *= tick
			end
			to *= remainder
			local probe = BladeSweep.newHits()
			for _, box in boxes do
				BladeSweep.sweep(s.grid, box, at, to, piece, probe, self.sweepStats, false, part, attack.profile.minSpeed)
			end
			for _, idx in probe.order do
				if not hits.map[idx] then
					found = i * piece
					break
				end
			end
			at = to
		end
	end
	return found
end

-- Tests this step's weapon path against every structure, in each structure's own moving frame. Returns the bodies that
-- got out of its way in this step.
function World.sweep(self: World, attack: Attack.Attack, segments: { Attack.Segment }): { Evasion }?
	if #segments == 0 then
		return nil
	end
	local evasions: { Evasion }? = nil
	local contacts = self.contacts[attack]
	if not contacts then
		contacts = {}
		self.contacts[attack] = contacts
	end
	local weaponReach, travel = 0, 0
	local heart, radius = attack.boxes[1].offset.Position, 0 -- a ball around the weapon, in grip space
	for _, box in attack.boxes do
		weaponReach = math.max(weaponReach, box.offset.Position.Magnitude + box.size.Magnitude / 2)
		radius = math.max(radius, (box.offset.Position - heart).Magnitude + box.size.Magnitude / 2)
	end
	for _, seg in segments do
		travel += (seg.to.Position - seg.from.Position).Magnitude
	end
	local first, last = segments[1], segments[#segments]
	local rewind, visible, past = attack.rewind, attack.visible, attack.past
	local passes = not attack.profile.stops -- else World.spent says when the blow is over
	local most = attack.profile.maxCells or math.huge
	local left = self.left[attack]
	for _, s in self.structures do
		if s == attack.owner or (left and left[s] ~= nil) or (attack.spares and s.isFragment) or (past and past[s] and s.standing) then
			continue
		end
		local hits = contacts[s] or BladeSweep.newHits()
		local grid = s.grid
		-- A posed limb can leave the rest-pose bounds, but never by more than the grid's full diagonal.
		local extent = Vector3.new(grid.sx, grid.sy, grid.sz) * grid.voxelSize
		local reach = extent.Magnitude * 1.5 + weaponReach
		local place = if s.sample then s.place else nil
		local stood = if place then place(first.alpha0, rewind) else Vector3.zero
		if not place then
			local start, finish = sampleAt(s, first.alpha0, rewind) * (extent / 2), sampleAt(s, last.alpha1, rewind) * (extent / 2)
			if (last.to.Position - finish).Magnitude > reach + travel + (finish - start).Magnitude then
				continue
			end
		end
		local corner0, poses0, sampled = CFrame.identity, {} :: VoxelView.Poses, nil :: number?
		local gone = false
		-- Contacts close together share one look for a wall in between, for a moment: those behind one are met again in every segment.
		local looked: { [number]: boolean }, lookedAt = {}, -math.huge
		local block = math.max(1, math.floor(SIGHT / grid.voxelSize + 1e-6))
		for _, seg in segments do
			if place then
				-- Poses are solved only for a body that the weapon can touch in this segment.
				local stands = place(seg.alpha1, rewind)
				local blade = seg.to * heart
				local moved = ((stands - stood) * FLAT).Magnitude + (blade - seg.from * heart).Magnitude
				stood = stands
				if ((blade - stands) * FLAT).Magnitude > s.reach + radius + moved + MARGIN then
					if passes and #hits.order > 0 then
						gone = true
						break
					end
					continue
				end
			end
			if sampled ~= seg.alpha0 then
				corner0, poses0 = sampleAt(s, seg.alpha0, rewind)
			end
			local corner1, poses1 = sampleAt(s, seg.alpha1, rewind)
			if (seg.to.Position - corner1 * (extent / 2)).Magnitude < reach + (seg.to.Position - seg.from.Position).Magnitude then
				local known = #hits.order
				for _, part in s.bones do
					local from = posed(corner0, poses0, part.bone):ToObjectSpace(seg.from)
					local to = posed(corner1, poses1, part.bone):ToObjectSpace(seg.to)
					for _, box in attack.boxes do
						BladeSweep.sweep(grid, box, from, to, seg.dt, hits, self.sweepStats, false, part, attack.profile.minSpeed, seg.time)
					end
				end
				if visible then
					if seg.time - lookedAt > FRESH then
						table.clear(looked)
						lookedAt = seg.time
					end
					for i = #hits.order, known + 1, -1 do
						local idx = hits.order[i]
						local x, y, z = grid:coords(idx)
						local bone = buffer.readu8(grid.bone, idx)
						local key = bone + 256 * (x // block + 256 * (y // block + 256 * (z // block)))
						local sees = looked[key]
						if sees == nil then
							sees = visible(posed(corner1, poses1, bone) * grid:center(idx))
							looked[key] = sees
						end
						if not sees then
							table.remove(hits.order, i) -- behind something solid; a later contact may still count
							hits.map[idx] = nil :: any
							hits.at[idx] = nil :: any
						end
					end
				end
				local now = seg.time + seg.dt
				if #hits.order > known and s.evades and s.evades(seg.alpha1, rewind) then
					local idx = hits.order[known + 1]
					local frame = posed(corner1, poses1, buffer.readu8(grid.bone, idx))
					local list = evasions or {}
					evasions = list
					table.insert(list, { structure = s, point = frame * grid:center(idx), velocity = frame:VectorToWorldSpace(hits.map[idx]) })
					for i = #hits.order, known + 1, -1 do
						local late = hits.order[i]
						hits.order[i], hits.map[late], hits.at[late] = nil :: any, nil :: any, nil :: any
					end
					gone = attack.danger == nil -- what it had cut before stays cut; but spikes are still there after the roll
				elseif #hits.order >= most then
					gone = true -- it takes no more than that, first contacted first
				elseif passes and #hits.order > known then
					hits.due = nil
				elseif passes and known > 0 and now >= (hits.due or 0) - 1e-9 then
					local wait = ahead(self, attack, s, seg, hits, corner0, poses0, corner1, poses1)
					gone = wait == nil
					hits.due = if wait then now + wait else nil
				end
				if gone then
					break
				end
			end
			corner0, poses0, sampled = corner1, poses1, seg.alpha1
		end
		if #hits.order > 0 or hits.pressed then
			contacts[s] = hits
		end
		if gone then
			left = left or {}
			self.left[attack] = left :: any;
			(left :: any)[s] = #hits.order == 0 -- nothing to commit: it is over
		end
	end
	return evasions
end

-- For an attack that may harm only so many bodies: those it met first, whichever were tested first. Ask after every sweep.
-- True when it has harmed as many as it may and has left them all.
function World.limit(self: World, attack: Attack.Attack): boolean
	local most = attack.most
	if not most then
		return false
	end
	local contacts, left = self.contacts[attack] or {}, self.left[attack] or {}
	local met = attack.met or {}
	local count = 0
	for _ in met do
		count += 1
	end
	type Met = { s: Structure, at: number }
	local new: { Met } = {}
	for s, hits in contacts do
		if not met[s] and #hits.order > 0 then
			local first = math.huge
			for _, idx in hits.order do
				first = math.min(first, hits.at[idx] or 0)
			end
			table.insert(new, { s = s, at = first })
		end
	end
	table.sort(new, function(a: Met, b: Met): boolean
		return a.at < b.at or (a.at == b.at and a.s.id < b.s.id)
	end)
	for _, n in new do
		if count < most then
			met[n.s] = true
			count += 1
		else
			contacts[n.s], left[n.s] = nil :: any, true
		end
	end
	attack.met, self.left[attack] = met, left
	if count < most then
		return false
	end
	for s in met do
		if left[s] == nil then
			return false
		end
	end
	return true
end

-- A blow too large for its voxels to be looked at one by one, or without a surface that could touch them: it takes those that
-- are inside of a shape, by rank, the lowest first, and never more than `most`. rank: of a point in the world; nil: outside.
-- skin: only voxels that lie open. bounds: a box around the shape, to pass over limbs that are far from it. Committed like the
-- contacts of a weapon that has left the body. Returns how many it took.
function World.take(self: World, attack: Attack.Attack, s: Structure, rank: (Vector3) -> number?, most: number, velocity: Vector3, skin: boolean?, bounds: { at: CFrame, size: Vector3 }?): number
	local grid, corner, poses = s.grid, s.view.root.CFrame, s.view.poses
	type Near = { idx: number, d: number }
	local near: { Near } = {}
	local far: { [number]: boolean } = {}
	for _, b in if bounds then s.bones else {} do
		local low, high = Vector3.new(b.x0, b.y0, b.z0) * grid.voxelSize, Vector3.new(b.x1 + 1, b.y1 + 1, b.z1 + 1) * grid.voxelSize
		local middle = (bounds :: any).at:PointToObjectSpace(posed(corner, poses, b.bone) * ((low + high) / 2))
		local out = middle:Abs() - (bounds :: any).size / 2
		far[b.bone] = math.max(out.X, out.Y, out.Z) > (high - low).Magnitude / 2
	end
	for _, idx in grid:occupied() do
		if far[buffer.readu8(grid.bone, idx)] then
			continue
		end
		if skin then
			local open = false
			for _, off in grid.offsets do
				open = open or not grid:isOccupied(idx + off)
			end
			if not open then
				continue
			end
		end
		local d = rank(posed(corner, poses, buffer.readu8(grid.bone, idx)) * grid:center(idx))
		if d then
			table.insert(near, { idx = idx, d = d })
		end
	end
	if #near == 0 then
		return 0
	end
	table.sort(near, function(a: Near, b: Near): boolean
		return a.d < b.d or (a.d == b.d and a.idx < b.idx)
	end)
	local hits = BladeSweep.newHits()
	for i = 1, math.min(#near, most) do
		local idx = near[i].idx
		hits.order[i] = idx
		hits.map[idx] = posed(corner, poses, buffer.readu8(grid.bone, idx)):VectorToObjectSpace(velocity)
		hits.at[idx] = attack.elapsed
	end
	local contacts, left = self.contacts[attack] or {}, self.left[attack] or {}
	self.contacts[attack], self.left[attack] = contacts, left
	contacts[s], left[s] = hits, false
	return #hits.order
end

-- Those of a ball, the nearest to its middle first.
function World.crush(self: World, attack: Attack.Attack, s: Structure, middle: Vector3, radius: number, most: number, velocity: Vector3)
	self:take(attack, s, function(at: Vector3): number?
		local d = (at - middle).Magnitude
		return if d <= radius then d else nil
	end, most, velocity)
end

-- Cubic studs of flesh among what a weapon has touched of a body and not yet harmed.
function World.wound(_: World, s: Structure, hits: BladeSweep.Hits): number
	local n = 0
	for _, idx in hits.order do
		n += if s.grid:isOccupied(idx) and not s.grid:plateAt(idx) and not s.grid:armored(idx) then 1 else 0
	end
	return n * s.grid.voxelSize ^ 3
end

-- This attack has nothing to do with that body any more, whatever it has touched of it.
function World.pass(self: World, attack: Attack.Attack, s: Structure)
	local contacts, left = self.contacts[attack], self.left[attack] or {}
	if contacts then
		contacts[s] = nil :: any
	end
	left[s], self.left[attack] = true, left
end

-- Whether the weapon has left a body whose cut has not been committed yet.
function World.landed(self: World, attack: Attack.Attack): boolean
	for _, committed in self.left[attack] or {} do
		if not committed then
			return true
		end
	end
	return false
end

-- Takes over a weapon that nobody holds any more. Oldest first beyond the budget.
function World.drop(self: World, model: Model, weapon: string)
	table.insert(self.drops, { model = model, weapon = weapon, at = os.clock() })
	if #self.drops > Config.MaxDrops then
		(table.remove(self.drops, 1) :: Drop).model:Destroy()
	end
end

local function crumb(s: Structure): boolean
	return s.grid.count <= Config.CrumbVoxels
end

local function cull(self: World, s: Structure)
	self.culledVoxels += s.grid.count
	self.culled += 1
	self:remove(s)
end

-- Call once per simulation step, after sweeping.
function World.endStep(self: World)
	for i = #self.structures, 1, -1 do
		local s = self.structures[i]
		if s.view.root.Parent == nil then
			self:remove(s) -- fell out of the world
		elseif s.isFragment and os.clock() - s.born > (if crumb(s) then Config.CrumbLifetime else Config.FragmentLifetime) then
			cull(self, s)
		else
			s.lastCorner = s.view.root.CFrame
		end
	end
	for i = #self.drops, 1, -1 do
		local d = self.drops[i]
		if d.model.Parent == nil or os.clock() - d.at > Config.DropLifetime then
			d.model:Destroy()
			table.remove(self.drops, i)
		end
	end
	self:build()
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
	local points: { Vector3 }, speeds: { Vector3 } = table.create(#cells, Vector3.zero), table.create(#cells, Vector3.zero)
	local starts: { [number]: CFrame }, ends: { [number]: CFrame } = {}, {} -- of the bones
	for i, idx in cells do
		local bone, center = buffer.readu8(grid.bone, idx), grid:center(idx)
		local at = ends[bone]
		if not at then
			at = posed(c1, p1, bone)
			starts[bone], ends[bone] = posed(c0, p0, bone), at
		end
		local p = at * center
		local v = (p - starts[bone] * center) / s.stepDt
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

-- Leaves a standing body to physics, in the pose and with the motion it has.
function World.release(self: World, s: Structure)
	if not s.standing then
		return
	end
	local view = s.view
	local linear, angular = rigidMotion(s, s.grid:occupied())
	s.standing = false
	s.sample = nil
	s.lastCorner = view.root.CFrame
	if self.options.spread and view.mode == "Bare" then
		view.mode = self.mode
		later(self, s)
	else
		view.model.Parent = nil
		view:materialize(s.grid, self.mode)
		view.model.Parent = self.folder
	end
	whenIn(self, s, function(root: Part)
		root.Anchored = false
		root:SetNetworkOwner(nil)
		root.AssemblyLinearVelocity = linear
		root.AssemblyAngularVelocity = angular
	end)
end

function World.spawnLoose(self: World, s: Structure, destroyed: { number }, velocities: { [number]: Vector3 })
	if self.options.looseCubes == false then
		return
	end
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
		cube.Color = VoxelView.cellColor(s.grid, idx)
		cube.CanTouch = false
		cube.CollisionGroup = self.options.collisionGroup or "Default"
		cube.CFrame = at * CFrame.new(s.grid:center(idx))
		cube.Parent = self.looseCubes
		cube:SetNetworkOwner(nil)
		cube.AssemblyLinearVelocity = own + at:VectorToWorldSpace(clampSpeed(velocities[idx] or Vector3.zero)) * Config.ImpulseTransfer
		Debris:AddItem(cube, Config.LooseCubeLifetime)
	end
end

-- Contacts of attacks that are still running follow their voxels into the fragments of a split. A weapon that has left
-- the body has left its pieces too.
local function followContacts(self: World, s: Structure, labels: buffer, pieces: { [number]: Piece })
	for _, left in self.left do
		if left[s] ~= nil then
			for _, piece in pieces do
				left[piece.s] = left[s]
			end
		end
	end
	for _, contacts in self.contacts do
		local hits = contacts[s]
		if not hits then
			continue
		end
		local stay = {}
		for _, idx in hits.order do
			local piece = pieces[buffer.readu16(labels, idx * 2)]
			if piece then
				local x, y, z = s.grid:coords(idx)
				local to = piece.s.grid:index(x - piece.dx, y - piece.dy, z - piece.dz)
				local other = contacts[piece.s]
				if not other then
					other = BladeSweep.newHits()
					contacts[piece.s] = other
				end
				table.insert(other.order, to)
				other.map[to], other.at[to] = hits.map[idx], hits.at[idx]
				hits.map[idx], hits.at[idx] = nil :: any, nil :: any
			else
				table.insert(stay, idx)
			end
		end
		hits.order = stay
	end
end

-- The plate that a component is made of; nil if there is anything else in it.
local function plateOf(grid: VoxelGrid.VoxelGrid, c: Connectivity.Component): string?
	local first = c.cells[1]
	local region = buffer.readu8(grid.region, first)
	return if region >= VoxelGrid.PLATE and c.regions[region] == c.count then grid:plateAt(first) else nil
end

-- Makes a structure of its own of some cells of another one. corner: frame of that one's root. whole: every box of its view
-- lies within these cells or outside of them.
-- With options.spread the parts of a piece that has none yet are made over the next steps (see `later`).
local function takeOff(self: World, s: Structure, corner: CFrame, cells: { number }, whole: boolean): Piece
	local grid, view = s.grid, s.view
	local fragGrid, dx, dy, dz = grid:extract(cells)
	-- The fragment keeps the pose it was cut in. Its frame is rebased onto one of its own bones, so its root
	-- stays next to its material: pose' = shift^-1 * base^-1 * pose * shift.
	local shift = CFrame.new(Vector3.new(dx, dy, dz) * grid.voxelSize)
	local base = view:pose(buffer.readu8(grid.bone, cells[1]))
	local toFrag = (base * shift):Inverse()
	local poses: VoxelView.Poses = {}
	for bone, pose in view.poses do
		poses[bone] = toFrag * pose * shift
	end
	local frag = self:spawn(fragGrid, corner * base * shift, false, true, poses, s.coreRegion)
	frag.source = s.source
	if self.options.spread and (not whole or view.mode == "Bare") then
		later(self, frag)
		return { s = frag, dx = dx, dy = dy, dz = dz }
	elseif not whole then
		frag.view:cover(fragGrid, fragGrid:occupied())
	else
		-- New parts are cheaper to make outside the world, parts that are in it already are cheaper to hand over inside.
		if view.mode ~= "Bare" then
			frag.view.model.Parent = self.folder
		end
		view:transfer(grid, cells, frag.view, fragGrid, dx, dy, dz)
	end
	frag.view.model.Parent = self.folder
	return { s = frag, dx = dx, dy = dy, dz = dz }
end

-- Fragment budget: crumbs, then the oldest; counted, and never a piece that was just cut off.
local function makeRoom(self: World, s: Structure, fresh: { [Structure]: boolean })
	local fragments, crumbs, others = 0, {}, {}
	for _, other in self.structures do
		if other.isFragment then
			fragments += 1
			if other ~= s and not fresh[other] then
				table.insert(if crumb(other) then crumbs else others, other)
			end
		end
	end
	for _, list in { crumbs, others } do
		for _, other in list do
			if fragments <= Config.MaxFragments then
				break
			end
			cull(self, other)
			fragments -= 1
		end
	end
end

-- Resolves one mutation batch on one structure: everything that all attacks ending now did to it.
function World.resolve(self: World, s: Structure, batches: { Batch }): Report
	finish(self, s)
	local grid, view = s.grid, s.view
	local report: Report = {
		structure = s.id, revision = grid.revision, attacks = {}, contacts = 0, destroyed = 0, cracked = 0, snapped = 0, stale = 0,
		components = 1, detached = 0, largestBridgeLoad = 0, unresolved = false, ids = {}, cells = {}, velocity = Vector3.zero, marks = {},
		ms = { mutate = 0, connect = 0, bridge = 0, view = 0, split = 0, total = 0 },
	}
	local t0 = os.clock()
	debug.profilebegin("VoxelCut")

	-- 1. Canonical mutation. Cells destroyed since the contact was recorded are skipped, not re-hit.
	local destroyed: { number } = report.cells
	local velocities: { [number]: Vector3 } = {} -- bone rest space, of the blade that destroyed the cell
	local source: { [number]: Batch } = {} -- the batch that harmed the cell last
	local cracked: { number } = {}
	local function harm(idx: number, amount: number, velocity: Vector3, batch: Batch)
		table.insert(if grid:damage(idx, amount) then destroyed else cracked, idx)
		velocities[idx], source[idx] = velocity, batch
	end
	for _, batch in batches do
		local hits, profile = batch.hits, batch.profile
		if profile.impact then
			table.insert(report.attacks, batch.attack)
			report.contacts += #hits.order
			for _, idx in hits.order do
				report.stale += if grid:isOccupied(idx) then 0 else 1
			end
			for _, blow in Impact.strike(grid, hits, profile, s.dense) do
				table.insert(report.ids, grid:voxelId(blow.idx))
				harm(blow.idx, blow.damage, blow.velocity, batch)
			end
			continue
		end
		local order = table.clone(hits.order)
		local left = profile.maxCells or math.huge
		if left < #order then
			table.sort(order, function(a, b)
				local ta, tb = hits.at[a] or 0, hits.at[b] or 0
				return ta < tb or (ta == tb and a < b)
			end)
		else
			table.sort(order)
		end
		table.insert(report.attacks, batch.attack)
		report.contacts += #order
		for _, idx in order do
			table.insert(report.ids, grid:voxelId(idx))
			if not grid:isOccupied(idx) then
				report.stale += 1
			elseif left > 0 then
				left -= 1
				harm(idx, profile.damage, hits.map[idx], batch)
			end
		end
	end
	local changed = #destroyed + #cracked > 0
	if changed then
		grid.revision += 1
	end
	report.revision = grid.revision
	report.destroyed, report.cracked = #destroyed, #cracked
	local t1 = os.clock()
	report.ms.mutate = (t1 - t0) * 1000
	if not changed then
		debug.profileend()
		report.ms.total = report.ms.mutate
		return report
	end

	-- 2. Connectivity, after breaking overstretched links and overloaded one-voxel bridges.
	-- A head cut in two comes apart: the smaller half lets go of the neck.
	local fatal: string?, halves: { { number } } = nil, {}
	if s.body and s.standing and s.status and s.status.alive then
		local cause, holds, pieces = Integrity.split(s.body, grid)
		fatal, halves = cause, pieces
		for _, idx in holds do
			grid:damage(idx, 255)
			table.insert(destroyed, idx)
			report.snapped += 1
		end
	end
	if s.body then
		for _ = 1, #s.body.bound do
			local weak = Integrity.weakCells(s.body, grid, s.proofs)
			if #weak == 0 then
				break
			end
			for _, idx in weak do
				grid:damage(idx, 255)
				table.insert(destroyed, idx)
				report.snapped += 1
			end
		end
	end
	local result = Connectivity.label(grid)
	local t2 = os.clock()
	report.ms.connect = (t2 - t1) * 1000
	local limit = math.floor(Config.BridgeStrength / grid.voxelSize + 1e-6)
	local core = if s.standing then s.coreRegion else nil
	local apart: { [number]: boolean }? = nil -- plates that fall off
	for pass = 1, Config.MaxBridgeSnapsPerCut + 1 do
		-- A plate of which too little is left on the body lets go of it as it is.
		while s.body do
			local held = Connectivity.body(result.components, core)
			local loose = if held then Integrity.loosePlates(s.body, held.regions) else nil
			if not loose then
				break
			end
			for region in apart or {} do
				loose[region] = true
			end
			apart = loose
			result = Connectivity.label(grid, apart)
		end
		local worst, worstLoad = Connectivity.weakest(grid, result, limit, apart)
		if pass == 1 then
			report.largestBridgeLoad = worstLoad
		end
		if not worst or pass > Config.MaxBridgeSnapsPerCut then
			report.unresolved = worst ~= nil
			break
		end
		grid:damage(worst, 255)
		table.insert(destroyed, worst)
		report.snapped += 1
		result = Connectivity.label(grid, apart)
	end
	self.destroyedTotal += #destroyed
	report.components = #result.components
	local t3 = os.clock()
	report.ms.bridge = (t3 - t2) * 1000

	-- 3. Rebuild only the boxes that lost cells or look different: cracked, or a new cut surface.
	local restyled = grid:markWounds(destroyed)
	if grid.look then
		table.move(cracked, 1, #cracked, #restyled + 1, restyled)
	end
	view:refresh(grid, if #restyled > 0 then table.move(destroyed, 1, #destroyed, #restyled + 1, restyled) else destroyed)
	self:spawnLoose(s, destroyed, velocities)
	local t4 = os.clock()
	report.ms.view = (t4 - t3) * 1000

	-- 4. Contact point and blade velocity (relative to the target, world axes) per component, from destroyed cells
	-- that touched it.
	local components = result.components
	local contactN = table.create(#components, 0)
	local contactP = table.create(#components, Vector3.zero)
	local contactV = table.create(#components, Vector3.zero)
	local contactM = table.create(#components, 0) -- striking mass
	local contactI = table.create(#components, 0) -- share of momentum passed on
	local contactTotal, struck = 0, 0
	local cutBy: { [number]: number } = {} -- attack that touched a component last
	local struckPlates: { [string]: Mark } = {} -- the last blow on each
	local marks: { [number]: { [string]: Mark } } = {}
	local function mark(attack: number, kind: MarkKind, point: Vector3, direction: Vector3, volume: number)
		local own = marks[attack]
		if not own then
			own = {}
			marks[attack] = own
		end
		local m = own[kind]
		if not m then
			local new: Mark = { attack = attack, kind = kind, point = Vector3.zero, direction = Vector3.zero, volume = 0 }
			m = new
			own[kind] = new
			table.insert(report.marks, new)
		end
		m.point += point * volume
		m.direction += direction * volume
		m.volume += volume
	end
	local cube = grid.voxelSize ^ 3
	for _, idx in if #cracked > 0 then table.move(cracked, 1, #cracked, #destroyed + 1, table.clone(destroyed)) else destroyed do
		local velocity = velocities[idx]
		if velocity then
			local at = posed(view.root.CFrame, view.poses, buffer.readu8(grid.bone, idx))
			local center = at * grid:center(idx)
			velocity = at:VectorToWorldSpace(velocity)
			report.velocity += velocity
			struck += 1
			local batch = source[idx]
			local profile = batch.profile
			local plate = grid:plateAt(idx)
			if plate then
				struckPlates[plate] = { attack = batch.attack, kind = "ArmorBreak", point = center, direction = velocity, volume = 0, plate = plate }
			end
			mark(batch.attack, if plate == "Shield" then "Shield" elseif plate or grid:armored(idx) then "Armor"
				elseif profile.kind == "Blunt" then "Crush" else "Flesh", center, velocity, if grid:isOccupied(idx) then cube / 2 else cube)
			local own = buffer.readu16(result.labels, idx * 2) -- cracked: the blow went straight into its own component
			for _, off in if own > 0 then { 0 } else grid.offsets do
				local label = buffer.readu16(result.labels, (idx + off) * 2)
				if label > 0 then
					contactN[label] += 1
					contactP[label] += center
					contactV[label] += velocity
					contactM[label] += profile.mass
					contactI[label] += profile.impulse
					contactTotal += 1
					cutBy[label] = batch.attack
				end
			end
		end
	end
	report.velocity /= math.max(1, struck)
	for _, m in report.marks do
		m.point /= m.volume
		m.direction = if m.direction.Magnitude > 1e-6 then m.direction.Unit else Vector3.zero
	end

	if #components == 0 then
		if s.body and s.status and s.status.alive then
			s.status = Integrity.evaluate(s.body, grid) -- nothing left of it is a death like any other
		end
		self:remove(s)
		debug.profileend()
		report.ms.total = (os.clock() - t0) * 1000
		return report
	end

	-- 5. Every component except the body becomes its own structure and rigid body.
	local body = Connectivity.body(components, core) :: Connectivity.Component
	local corner = view.root.CFrame
	local function push(root: Part, label: number)
		if contactN[label] == 0 then
			return
		end
		-- Partly inelastic hit between the blade and this body; the blade's momentum is shared by contact area.
		local n = contactN[label]
		local m, striking = root.AssemblyMass, contactM[label] / n
		local reduced = striking * m / (striking + m)
		root:ApplyImpulseAtPosition(clampSpeed(contactV[label] / n) * (reduced * contactI[label] / contactTotal), contactP[label] / n)
	end
	local vel, ang = view.root.AssemblyLinearVelocity, view.root.AssemblyAngularVelocity
	local com = view.root.AssemblyCenterOfMass
	local wasAnchored = view.root.Anchored
	local pieces: { [number]: Piece } = {}
	local fresh: { [Structure]: boolean } = {}
	local largest: Connectivity.Component? = nil -- without fallen plates
	local fallen: { [string]: { count: number, middle: Vector3 } } = {}
	for _, c in components do
		if c ~= body then
			local linear, angular = Vector3.zero, Vector3.zero
			if wasAnchored then
				linear, angular = rigidMotion(s, c.cells)
			end
			local plate = plateOf(grid, c)
			if plate then
				local f = fallen[plate] or { count = 0, middle = Vector3.zero }
				for _, idx in c.cells do
					f.middle += World.cellPosition(s, idx)
				end
				f.count += c.count
				fallen[plate] = f
			end
			local piece = takeOff(self, s, corner, c.cells, true)
			local frag = piece.s
			whenIn(self, frag, function(root: Part)
				root:SetNetworkOwner(nil)
				if wasAnchored then
					root.AssemblyLinearVelocity = linear
					root.AssemblyAngularVelocity = angular
				else
					root.AssemblyLinearVelocity = vel + ang:Cross(root.AssemblyCenterOfMass - com)
					root.AssemblyAngularVelocity = ang
				end
				push(root, c.label)
			end)
			report.detached += 1
			if c.count > (if largest then largest.count else Config.CrumbVoxels) and not plate then
				largest = c
			end
			pieces[c.label] = piece
			fresh[frag] = true
		end
	end
	followContacts(self, s, result.labels, pieces)
	-- The halves of a head part to the sides, so that one sees what has happened to it.
	for i = 2, #halves do
		for _, idx in halves[i] do
			local piece = pieces[buffer.readu16(result.labels, idx * 2)]
			if piece then
				local way = middleOf(s, halves[i]) - middleOf(s, halves[1])
				if way.Magnitude > 1e-3 then
					whenIn(self, piece.s, function(root: Part)
						root.AssemblyLinearVelocity += way.Unit * HALVES
					end)
				end
				break
			end
		end
	end
	if largest then
		local n = contactN[largest.label]
		local piece = pieces[largest.label].s
		local direction = if n > 0 then contactV[largest.label] / n else report.velocity
		local sever: Mark = {
			attack = cutBy[largest.label] or batches[#batches].attack, kind = "Sever",
			-- where the blow parted it; a piece that broke off elsewhere is marked by its own place
			point = if n > 0 then contactP[largest.label] / n else World.cellPosition(piece, piece.grid:occupied()[1]),
			direction = if direction.Magnitude > 1e-6 then direction.Unit else Vector3.zero,
			volume = largest.count * cube,
		}
		table.insert(report.marks, sever)
	end

	-- 6. One verdict per batch. A body with a plan stands while it is alive, anything else while it reaches the ground.
	local stands = body.grounded
	if s.standing and s.body then
		local before = s.status
		local status = Integrity.evaluate(s.body, grid, s.proofs, body.regions, fatal)
		s.status = status
		for _, part in s.body.plan.parts do
			local name = part.name
			if part.kind ~= "Plate" or status.plates[name] or not before or not before.plates[name] then
				continue
			end
			local f, blow = fallen[name], struckPlates[name]
			local away = false -- it went with a severed limb and did not break
			for _, c in components do
				away = away or (c ~= body and not f and (c.regions[part.region] or 0) > 0)
			end
			if away then
				continue
			end
			local m: Mark = blow or {
				attack = batches[#batches].attack, kind = "ArmorBreak", point = Vector3.zero, direction = report.velocity, volume = 0, plate = name,
			}
			m.direction = if m.direction.Magnitude > 1e-6 then m.direction.Unit else Vector3.zero
			m.volume = if f then f.count * cube else cube
			if f then
				m.point = f.middle / f.count
			end
			table.insert(report.marks, m)
		end
		stands = status.alive or (s.collapses ~= nil and s.collapses(status))
	end
	if not stands then
		self:release(s)
	end
	if not s.standing then
		whenIn(self, s, function(root: Part)
			push(root, body.label)
		end)
	end

	-- Shrink the sweep bounds to what is left.
	local lost: { [number]: boolean } = {}
	for _, idx in destroyed do
		lost[buffer.readu8(grid.bone, idx)] = true
	end
	for _, c in components do
		if c ~= body then
			for _, idx in c.cells do
				lost[buffer.readu8(grid.bone, idx)] = true
			end
		end
	end
	s.bones = grid:shrunk(s.bones, lost, body.cells)

	makeRoom(self, s, fresh)

	debug.profileend()
	local t5 = os.clock()
	report.ms.split = (t5 - t4) * 1000
	report.ms.total = (t5 - t0) * 1000
	return report
end

-- How many parts the next burst may have.
local function allowance(self: World): number
	local now, spent = os.clock(), 0
	for i = #self.bursts, 1, -1 do
		if now - self.bursts[i].at > Config.ShatterWindow then
			table.remove(self.bursts, i)
		else
			spent += self.bursts[i].parts
		end
	end
	return math.min(Config.ShatterParts, math.floor((Config.ShatterPartsTogether - spent) * Config.ShatterShare))
end

-- Bursts a body, whatever is left of it, into at most `pieces` rigid chunks (Config.ShatterPieces), small ones near `point`
-- and larger ones further away. A living body dies of it. velocity: of the blow, world, studs/s. The chunks fly along it and
-- away from the point, the faster the nearer, never faster than Config.ShatterSpeed.
-- The chunks keep within Config.ShatterParts. Bodies that burst soon after one another share a budget: the later ones break
-- into fewer chunks and lose more to loose cubes. Nothing else is destroyed.
-- For the clients this is one change of the body like any cut, and the chunks are ordinary fragments.
function World.shatter(self: World, s: Structure, point: Vector3, velocity: Vector3, pieces: number?): Report
	local grid, view = s.grid, s.view
	local t0 = os.clock()
	if not table.find(self.structures, s) then -- the blow that bursts it may have destroyed it already
		return {
			structure = s.id, revision = grid.revision, attacks = {}, contacts = 0, destroyed = 0, cracked = 0, snapped = 0, stale = 0,
			components = 0, detached = 0, largestBridgeLoad = 0, unresolved = false, ids = {}, cells = {}, velocity = velocity, marks = {},
			ms = { mutate = 0, connect = 0, bridge = 0, view = 0, split = 0, total = 0 },
		}
	end
	debug.profilebegin("VoxelShatter")
	finish(self, s)
	local all = grid:occupied()
	local corner = view.root.CFrame
	local struck, nearest = all[1], math.huge
	local frames: { [number]: CFrame } = {}
	for _, idx in all do
		local bone = buffer.readu8(grid.bone, idx)
		local at = frames[bone]
		if not at then
			at = posed(corner, view.poses, bone)
			frames[bone] = at
		end
		local away = (at * grid:center(idx) - point).Magnitude
		if away < nearest then
			struck, nearest = idx, away
		end
	end
	-- Half of a body that makes half of the chunks gets half of the parts.
	local most = math.clamp(math.floor(pieces or Config.ShatterPieces), 1, Config.MaxFragments)
	local share = math.min(1, most / Config.ShatterPieces)
	local budget = math.min(allowance(self), math.ceil(Config.ShatterParts * share))
	local result = Shatter.chunks(grid, struck, math.max(math.min(FEWEST, most), math.round(most * math.min(1, budget / (FULL_BURST * share)))))
	local components, labels = result.components, result.labels
	local body = Connectivity.body(components, s.coreRegion) :: Connectivity.Component
	grid.revision += 1
	local report: Report = {
		structure = s.id, revision = grid.revision, attacks = {}, contacts = 0, destroyed = 0, cracked = 0, snapped = 0, stale = 0,
		components = #components, detached = #components - 1, largestBridgeLoad = 0, unresolved = false, ids = {}, cells = {}, velocity = velocity, marks = {},
		ms = { mutate = 0, connect = (os.clock() - t0) * 1000, bridge = 0, view = 0, split = 0, total = 0 },
	}
	if grid.look then
		for _, idx in all do -- the faces along which it broke are cut surfaces
			local own, mark = buffer.readu16(labels, idx * 2), buffer.readu8(grid.mark, idx)
			if mark % 2 == 0 then
				for _, off in grid.offsets do
					local other = buffer.readu16(labels, (idx + off) * 2)
					if other > 0 and other ~= own then
						buffer.writeu8(grid.mark, idx, mark + VoxelGrid.WOUND)
						break
					end
				end
			end
		end
	end

	-- Within the budget: specks are painted over, and what is still too much falls off as loose cubes.
	if self.mode ~= "Voxel" then
		local settled = Rubble.settle(grid, labels, all, budget)
		table.insert(self.bursts, { at = t0, parts = settled.parts })
		local shed = settled.shed
		if #shed > 0 then
			local velocities: { [number]: Vector3 } = {}
			for _, idx in shed do
				velocities[idx] = (frames[buffer.readu8(grid.bone, idx)] :: CFrame):VectorToObjectSpace(velocity)
			end
			self:spawnLoose(s, shed, velocities)
			for _, idx in shed do
				local c, region = components[buffer.readu16(labels, idx * 2)], buffer.readu8(grid.region, idx)
				c.count -= 1
				if region > 0 then
					c.regions[region] -= 1
				end
				buffer.writeu16(labels, idx * 2, 0)
				grid:damage(idx, 255)
			end
			for _, c in components do
				local kept: { number } = {}
				for _, idx in c.cells do
					if grid:isOccupied(idx) then
						table.insert(kept, idx)
					end
				end
				c.cells = kept
			end
			report.destroyed, report.cells = #shed, shed
			self.destroyedTotal += #shed
		end
	end

	-- What every chunk has from the motion of the body, before anything about the body changes.
	local anchored, com = view.root.Anchored, view.root.AssemblyCenterOfMass
	local vel, ang = view.root.AssemblyLinearVelocity, view.root.AssemblyAngularVelocity
	local linear: { Vector3 }, angular: { Vector3 } = {}, {}
	for i, c in components do
		if anchored then
			linear[i], angular[i] = rigidMotion(s, c.cells)
		end
	end
	local size = (Vector3.new(grid.sx, grid.sy, grid.sz) * grid.voxelSize).Magnitude / 2
	local along = if velocity.Magnitude > 1e-6 then velocity.Unit else Vector3.zero
	local function burst(i: number, root: Part)
		local own, spin = linear[i], angular[i]
		if not anchored then
			own, spin = vel + ang:Cross(root.AssemblyCenterOfMass - com), ang
		end
		local away = root.AssemblyCenterOfMass - point
		local out = if away.Magnitude > 1e-3 then away.Unit else along
		local way = along + out * 0.8 + Vector3.yAxis * 0.3
		local speed = math.min(velocity.Magnitude * Config.ImpulseTransfer, Config.ShatterSpeed) / (1 + away.Magnitude / size)
		local push = way.Unit * speed
		local turn = out:Cross(push) / math.max(1, size / 2)
		root.AssemblyLinearVelocity = own + push
		root.AssemblyAngularVelocity = spin + (if turn.Magnitude > SPIN then turn.Unit * SPIN else turn)
	end

	local taken: { [number]: Piece }, fresh: { [Structure]: boolean } = {}, {}
	for i, c in components do
		if c ~= body then
			local piece = takeOff(self, s, corner, c.cells, view.mode == "Bare")
			whenIn(self, piece.s, function(root: Part)
				root:SetNetworkOwner(nil)
				burst(i, root)
			end)
			taken[c.label], fresh[piece.s] = piece, true
		end
	end
	view:refresh(grid, all) -- everything may look different, and must be made of as few boxes as were counted
	followContacts(self, s, labels, taken)
	if s.body then
		local status = Integrity.evaluate(s.body, grid, s.proofs, body.regions)
		status.alive, status.cause, status.locomotion, status.canKick = false, status.cause or "Shattered", "Dead", false
		s.status = status
	end
	self:release(s)
	whenIn(self, s, function(root: Part)
		burst(body.label, root)
	end)
	s.bones = grid:boneBounds()
	makeRoom(self, s, fresh)
	debug.profileend()
	report.ms.total = (os.clock() - t0) * 1000
	report.ms.split = report.ms.total - report.ms.connect
	return report
end

-- Applies one set of contacts to one structure.
function World.cut(self: World, s: Structure, hits: BladeSweep.Hits, damage: number): Report
	local profile = table.clone(Weapons.SCRIPTED)
	profile.damage = damage
	return self:resolve(s, { { hits = hits, profile = profile, attack = 0 } })
end

-- When a blow of a head that does not pass through bodies has spent itself on the first one it met.
local function blowOver(self: World, attack: Attack.Attack, window: number): number?
	local first = math.huge
	for _, hits in self.contacts[attack] do
		for _, idx in hits.order do
			first = math.min(first, hits.at[idx])
		end
	end
	local over = first + window
	return if attack.elapsed < over then nil else over
end

-- When armour of this body held a blade: the moment that had met as much of what it cannot destroy as holds it. Loose pieces
-- give way and hold nothing.
local function jam(s: Structure, hits: BladeSweep.Hits, damage: number): number?
	local grid = s.grid
	if not s.standing or grid.hardest <= damage then
		return nil
	end
	local times: { number } = {}
	local pressed: { [number]: number } = hits.pressed or {}
	for _, idx in hits.order do
		if grid:endures(idx, damage) then
			table.insert(times, math.min(hits.at[idx] or 0, pressed[idx] or math.huge))
		end
	end
	for idx, touched in pressed do
		if not hits.map[idx] and grid:endures(idx, damage) then
			table.insert(times, touched)
		end
	end
	local holds = math.max(2, math.ceil(Config.BladeJam / grid.voxelSize ^ 2 - 1e-6))
	table.sort(times)
	return times[holds]
end

-- The first of all its bodies whose armour held it, and when.
local function jammed(self: World, attack: Attack.Attack): (number?, Structure?)
	local at, holder = math.huge, nil :: Structure?
	for s, hits in self.contacts[attack] do
		local held = jam(s, hits, attack.profile.damage)
		if held and held < at then
			at, holder = held, s
		end
	end
	return if holder then at else nil, holder
end

-- When a body held a blade that would have killed it: the bone of a head that was still whole (Integrity.sticks), just before the edge
-- would have cut it in two; and, on a body of that kind, whatever a light cut would have parted that it cannot live without
-- (Integrity.holds).
local function lodged(s: Structure, hits: BladeSweep.Hits, damage: number, light: boolean): number?
	local grid, head = s.grid, false
	if not s.body or not s.standing or not s.status or not s.status.alive or #hits.order == 0 then
		return nil
	end
	local met: { number } = {}
	for _, idx in hits.order do
		if grid:isOccupied(idx) and not grid:endures(idx, damage) then
			table.insert(met, idx)
			head = head or s.body.guarded[buffer.readu8(grid.region, idx)] == true
		end
	end
	light = light and s.body.plan.holds == true
	if not head and not light then
		return nil
	end
	table.sort(met, function(a: number, b: number): boolean
		local ta, tb = hits.at[a] or 0, hits.at[b] or 0
		return ta < tb or (ta == tb and a < b)
	end)
	local last = if head then Integrity.sticks(s.body, grid, met, if light then s.ways else nil) else nil
	if not light then
		return if last then (hits.at[met[last]] or 0) - 1e-6 else nil
	end
	local held = Integrity.holds(s.body, grid, met, s.ways)
	last = if held then math.min(last or math.huge, held) else last
	if not last then
		return nil
	end
	-- To the very voxel, also among those it touched at the same moment: stopped earlier it would leave more than half, and the link would
	-- pass for unhurt once more.
	local stop = hits.at[met[last]] or 0
	for n = last, #met do
		if (hits.at[met[n]] or 0) > stop then
			break
		end
		hits.at[met[n]] = stop + 2e-6
	end
	return stop + 1e-6
end

-- When flesh held a blade: the moment its edge had gone through as much of one standing body that clings to it as it is good
-- for (DamageProfile.depth), or was held by the bone of a head.
local function stuck(self: World, attack: Attack.Attack): number?
	local depth, damage = attack.profile.depth, attack.profile.damage
	local at, holder = nil :: number?, nil :: BladeSweep.Hits?
	for s, hits in if attack.profile.kind == "Cut" then self.contacts[attack] else {} do
		local held = lodged(s, hits, damage, attack.light == true)
		if held and held < (at or math.huge) then
			at, holder = held, hits
		end
	end
	for s, hits in if depth then self.contacts[attack] else {} do
		local grid = s.grid
		local holds = if s.clings and s.standing then math.max(1, math.floor((depth :: number) / s.clings / grid.voxelSize ^ 2 + 1e-6)) else math.huge
		if holds == math.huge then
			continue
		end
		local firm = s.firm
		local through: { number }, sum = {}, 0
		for _, idx in hits.order do
			if not grid:endures(idx, damage) then
				table.insert(through, idx)
				sum += if firm then firm[buffer.readu8(grid.bone, idx)] or 1 else 1
			end
		end
		if sum < holds then
			continue
		end
		table.sort(through, function(a: number, b: number): boolean
			local ta, tb = hits.at[a] or 0, hits.at[b] or 0
			return ta < tb or (ta == tb and a < b)
		end)
		local left = holds
		for _, idx in through do
			left -= if firm then firm[buffer.readu8(grid.bone, idx)] or 1 else 1
			if left <= 0 then
				if (hits.at[idx] or 0) < (at or math.huge) then
					at, holder = hits.at[idx] or 0, hits
				end
				break
			end
		end
	end
	if holder then
		holder.held = true
	end
	return at
end

local function drop(hits: BladeSweep.Hits, unwanted: (idx: number, at: number) -> boolean)
	local stay: { number } = {}
	for _, idx in hits.order do
		if unwanted(idx, hits.at[idx] or 0) then
			hits.map[idx], hits.at[idx] = nil :: any, nil :: any
		else
			table.insert(stay, idx)
		end
	end
	hits.order = stay
end

-- What the edge touched between its first armour and the moment it was held lies partly behind that armour, which is still
-- there: the edge has not been in those voxels. Followed back along the blade's path from voxel to voxel.
local function behindArmor(grid: VoxelGrid.VoxelGrid, hits: BladeSweep.Hits, damage: number): { [number]: boolean }
	local order = table.clone(hits.order)
	local at = table.clone(hits.at)
	for idx, touched in hits.pressed or {} :: { [number]: number } do
		if not hits.map[idx] then
			table.insert(order, idx)
		end
		at[idx] = math.min(at[idx] or math.huge, touched)
	end
	table.sort(order, function(a: number, b: number): boolean
		local ta, tb = at[a] or 0, at[b] or 0
		return ta < tb or (ta == tb and a < b)
	end)
	local solid: { [number]: boolean }, covered: { [number]: boolean } = {}, {}
	for _, idx in order do
		if grid:endures(idx, damage) then
			solid[idx] = true
			continue
		end
		local v = hits.map[idx]
		if v and v.Magnitude > 1e-6 then
			local x, y, z = grid:coords(idx)
			local from = Vector3.new(x + 0.5, y + 0.5, z + 0.5) - v.Unit
			local fx, fy, fz = math.floor(from.X), math.floor(from.Y), math.floor(from.Z)
			if grid:inBounds(fx, fy, fz) and solid[grid:index(fx, fy, fz)] then
				solid[idx], covered[idx] = true, true
			end
		end
	end
	return covered
end

-- Until when a blade still cracks the armour that held it at that moment.
local function bites(profile: Weapons.DamageProfile, at: number): number
	return at + (if profile.dent then profile.dent.bite else Config.BladeBite)
end

-- The plates beside those that a heavy edge has met crack with them, so that the next blow need not land exactly there.
local function dent(grid: VoxelGrid.VoxelGrid, hits: BladeSweep.Hits, damage: number, around: number)
	local reach = math.floor(around / grid.voxelSize + 0.5)
	local beside: { number } = {}
	for _, idx in hits.order do
		if not grid:endures(idx, damage) then
			continue
		end
		local x, y, z = grid:coords(idx)
		for nx = x - reach, x + reach do
			for ny = y - reach, y + reach do
				for nz = z - reach, z + reach do
					local near = if grid:inBounds(nx, ny, nz) then grid:index(nx, ny, nz) else idx
					if not hits.map[near] and grid:isOccupied(near) and grid:endures(near, damage) then
						hits.map[near], hits.at[near] = hits.map[idx], hits.at[idx]
						table.insert(beside, near)
					end
				end
			end
		end
	end
	table.move(beside, 1, #beside, #hits.order + 1, hits.order)
end

-- What is left of the contacts with a body whose armour held the edge at that moment. It still bites into that armour until `bite`.
local function trim(grid: VoxelGrid.VoxelGrid, hits: BladeSweep.Hits, at: number, bite: number, profile: Weapons.DamageProfile)
	local damage = profile.damage
	drop(hits, function(idx, t) return t > at and (t > bite or not grid:endures(idx, damage)) end)
	local covered = behindArmor(grid, hits, damage)
	drop(hits, function(idx) return covered[idx] == true end)
	if profile.dent then
		dent(grid, hits, damage, profile.dent.around)
	end
end

-- A danger of the arena, or a body that rushes on, is not over with the first body and may be in one for a long time. So each has
-- its own end of it: at the armour that holds it back there, or when a blunt blow is spent on that body. What cuts goes on, and
-- what it has touched is committed every now and then. Ask after every sweep, in place of World.spent.
function World.hold(self: World, attack: Attack.Attack)
	local profile, now = attack.profile, attack.elapsed
	local over = now >= attack.startup + attack.active
	local left = self.left[attack] or {}
	for s, hits in self.contacts[attack] or {} do
		if left[s] ~= nil then
			continue
		end
		local first = math.huge
		for _, idx in hits.order do
			first = math.min(first, hits.at[idx] or 0)
		end
		if profile.impact then
			local spent = first + profile.impact.window
			if now >= spent then
				drop(hits, function(_, t) return t > spent end)
				left[s] = false
			end
			continue
		end
		local at = jam(s, hits, profile.damage)
		if at then
			local bite = bites(profile, at)
			if now >= bite or over then
				trim(s.grid, hits, at, bite, profile)
				left[s] = false
			end
		elseif not profile.maxCells and now >= first + Config.DangerCut then
			left[s], hits.again = false, true
		end
	end
	self.left[attack] = left
end

-- When something ended this attack on its way (attack time), and what: a blow that does not pass through bodies has spent
-- itself on the first one, armour held a blade, or the flesh of something large did. nil while nothing has. Contacts after that moment are dropped. Ask in
-- every step, also when the swing ends or is stopped by something else, and before anything it touched is committed.
function World.spent(self: World, attack: Attack.Attack): (number?, ("Blow" | "Armor" | "Flesh")?)
	local profile = attack.profile
	if not self.contacts[attack] then
		return nil, nil
	end
	if profile.impact then
		local over = if profile.stops then blowOver(self, attack, profile.impact.window) else nil
		if over then
			for _, hits in self.contacts[attack] do
				drop(hits, function(_, at) return at > over end)
			end
		end
		return over, if over then "Blow" else nil
	elseif profile.kind ~= "Cut" then
		return nil, nil
	end
	local at, holder = jammed(self, attack)
	local sunk = stuck(self, attack)
	if sunk and sunk <= (at or math.huge) then
		for _, hits in self.contacts[attack] do
			drop(hits, function(_, t) return t > sunk end)
		end
		return sunk, "Flesh"
	elseif not at or not holder then
		return nil, nil
	end
	-- The edge still bites into the armour that holds it for a moment. Whatever happens first ends the wait; a blade that
	-- seems to have left the body in that time is held all the same.
	local bite = bites(profile, at)
	local left = self.left[attack]
	if attack.elapsed < bite and not attack.stoppedAt and attack.elapsed < attack.startup + attack.active and not (left and left[holder] ~= nil) then
		return nil, nil
	end
	for s, hits in self.contacts[attack] do
		if s ~= holder then
			drop(hits, function(_, t) return t > at end)
		else
			trim(s.grid, hits, at, bite, profile)
		end
	end
	return at, "Armor"
end

-- Forgets everything an attack touched.
function World.cancel(self: World, attack: Attack.Attack)
	self.contacts[attack] = nil :: any
	self.left[attack] = nil :: any
end

-- Commits everything these attacks touched, merged per structure. Attacks that hit nothing cost nothing. running: attacks
-- that go on, of which only the bodies they have left are committed.
function World.commitAll(self: World, attacks: { Attack.Attack }, running: { Attack.Attack }?): { Report }
	local ordered = table.clone(attacks)
	for _, attack in running or {} do
		table.insert(ordered, attack)
	end
	local place: { [Attack.Attack]: number } = {}
	for i, attack in ordered do
		place[attack] = i
	end
	local ended = #attacks
	table.sort(ordered, function(a: Attack.Attack, b: Attack.Attack): boolean
		return a.id < b.id or (a.id == b.id and place[a] < place[b])
	end)
	local perStructure: { [Structure]: { Batch } } = {}
	for _, attack in ordered do
		local goesOn = place[attack] > ended
		local left = self.left[attack] or {}
		for s, hits in self.contacts[attack] or {} do
			if goesOn then
				if left[s] ~= false then
					continue
				end
				left[s] = if hits.again then nil :: any else true
				self.contacts[attack][s] = nil :: any
			end
			if #hits.order > 0 then
				local list = perStructure[s] or {}
				perStructure[s] = list
				table.insert(list, { hits = hits, profile = attack.profile, attack = attack.id })
			end
		end
		if not goesOn then
			self:cancel(attack)
		end
	end
	local reports: { Report } = {}
	for _, s in table.clone(self.structures) do
		local batches = perStructure[s]
		if batches and table.find(self.structures, s) then
			table.insert(reports, self:resolve(s, batches))
		end
	end
	return reports
end

function World.commit(self: World, attack: Attack.Attack): { Report }
	return self:commitAll({ attack })
end

return World
