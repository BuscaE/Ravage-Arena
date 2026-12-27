--!strict
--!native
-- What the weapon of a fighter meets, in the poses on screen: the first body, armour, guard or blade on its way since the
-- frame before. The server's sweep decides what is hit; this is only for showing a contact in the instant it is seen, and
-- for not letting a blade run through what will most likely stop it. Moves and changes nothing.

local Core = script.Parent.Parent.VoxelCore
local CombatState = require(Core.CombatState)
local ClashSweep = require(Core.ClashSweep)
local Locomotion = require(Core.Locomotion)
local VoxelGrid = require(Core.VoxelGrid)
local Weapons = require(Core.Weapons)

export type What = "Flesh" | "Armor" | "Shield" | "Guard" | "Blade"
-- stops: the weapon will most likely come no further.
export type Meeting = { point: Vector3, with: any, what: What, stops: boolean }
type Skip = { [number]: any }?
type Box = Weapons.Box
export type Path = { from: CFrame?, to: CFrame } -- of a grip, since the frame before; from: nil if it was not swinging yet

local Contact = {}

local FLAT = Vector3.new(1, 0, 1)
local WIDE = 0.6 -- studs
local REACH, STEP = 4, 0.3 -- studs from a man's axis; between tested points along a weapon
local LIMBS = 2.5 -- studs an outstretched limb reaches beyond the standing body
local STRIDE, STRIDES = 0.6, 4 -- studs a weapon's tip goes between two looks at the bodies, and how many looks a frame is worth
local ROOM = 0.4 -- studs between the flanks of two blades that count as met, as in Arena
local FAR = 14 -- studs between two fighters whose weapons can meet

local function reachOf(f: any): number
	return math.max(REACH, math.max(f.grid.sx, f.grid.sz) * f.grid.voxelSize / 2 + LIMBS)
end

local function passed(f: any, other: any, skip: Skip): boolean
	return other == f or not other.view or (skip ~= nil and skip[other.id] ~= nil) or CombatState.spares(f, other)
end

-- A giant weapon: whom it runs over is told by the axis of the body, as on the server.
function Contact.overrun(f: any, fighters: { [number]: any }, grip: CFrame, boxes: { Box }, skip: Skip): Meeting?
	for _, other in fighters do
		if passed(f, other, skip) then
			continue
		end
		local foot, height, radius = other.state.frame.Position, other.grid.sy * other.grid.voxelSize, other.kit.radius or Locomotion.RADIUS
		for _, box in boxes do
			local frame, half = grip * box.offset, box.size / 2
			for y = radius, height, radius do
				local p = foot + Vector3.yAxis * y
				local at = frame:PointToObjectSpace(p)
				if (at - at:Max(-half):Min(half)).Magnitude <= radius then
					return { point = p, with = other, what = "Flesh", stops = false }
				end
			end
		end
	end
	return nil
end

-- Whether this fighter's weapon can stop a blow of `f` now, by the rules of the arena.
local function holds(f: any, other: any, own: Weapons.Weapon, move: Weapons.Move): What?
	local a = other.state.action
	if not a or not other.grips or not other.grips[a.limb] then
		return nil
	end
	local weapon, t = Weapons.all[a.weapon], other.state.actionT
	if not weapon then
		return nil
	end
	local way = (f.state.frame.Position - other.state.frame.Position) * FLAT
	if a.kind == "Guard" then
		local from, guard = a.from, weapon.guard :: Weapons.Guard
		local moved = from ~= nil and from.kind == "Guard" and not from.releasedAt
		local held = t >= (if moved then 0 else guard.raise) and not a.releasedAt and way:Dot(other.state.frame.LookVector) > 0
			and CombatState.holds(weapon, own, move, not moved and t <= guard.parryWindow)
		return if not held then nil elseif weapon.strapped then "Shield" else "Guard"
	end
	local theirs = if a.kind == "Attack" then weapon.moves[a.move] else nil
	local live = theirs and not theirs.ultimate and not weapon.flesh and not a.stopAt and t >= a.startup and t <= a.startup + theirs.active
	return if live and not CombatState.spares(other, f) then "Blade" else nil
end

-- Whether two boxes are too far from each other to meet on these paths: most are, and the exact test is dear.
local function apart(x: Box, a: Path, y: Box, b: Path, room: number): boolean
	local p1, q1 = (a.to * x.offset).Position, (b.to * y.offset).Position
	local p0 = if a.from then (a.from * x.offset).Position else p1
	local q0 = if b.from then (b.from * y.offset).Position else q1
	return ((p0 + p1) / 2 - (q0 + q1) / 2).Magnitude > (x.size.Magnitude + y.size.Magnitude + (p1 - p0).Magnitude + (q1 - q0).Magnitude) / 2 + room
end

-- The first weapon in its way, and how far along the path.
local function steel(f: any, fighters: { [number]: any }, own: Path, path: (any, string) -> Path, boxes: { Box }, weapon: Weapons.Weapon, move: Weapons.Move, skip: Skip): (number, Meeting?)
	local first, found = math.huge, nil :: Meeting?
	for _, other in fighters do
		if passed(f, other, skip) or ((other.state.frame.Position - f.state.frame.Position) * FLAT).Magnitude > FAR then
			continue
		end
		local what = holds(f, other, weapon, move)
		if not what then
			continue
		end
		local a = other.state.action
		local theirs, blades = path(other, a.limb), Weapons.boxes(Weapons.get(a.weapon), a.move)
		local room = if what == "Blade" and f.state.frame.LookVector:Dot(other.state.frame.LookVector) < 0 then ROOM else 0
		for _, x in boxes do
			for _, y in blades do
				if apart(x, own, y, theirs, room) then
					continue
				end
				local at = ClashSweep.time(x, own.from or own.to, own.to, y, theirs.from or theirs.to, theirs.to, room)
				if at and at < first then
					first = at
					found = { point = ClashSweep.point(boxes, (own.from or own.to):Lerp(own.to, at), blades, (theirs.from or theirs.to):Lerp(theirs.to, at)), with = other, what = what, stops = true }
				end
			end
		end
	end
	return first, found
end

-- Whether a body that a blade touches on screen has its guard up by the time the blow is judged, so many seconds later: the
-- guard is only rising here, or the word of it waits for its time, and what looks like flesh is steel. ahead: see
-- ClientWorld.contact.
local function rising(f: any, other: any, own: Weapons.Weapon, move: Weapons.Move, ahead: number): What?
	local s = other.state
	local a, t = s.action, s.actionT + ahead
	for _, m in other.actions do
		if m.time <= s.time + ahead then
			a, t = m.action, s.time + ahead - m.startTime
		end
	end
	local with = if a and a.kind == "Guard" then Weapons.all[a.weapon] else nil
	local guard = with and with.guard
	if not with or not guard or a.releasedAt or move.ultimate or not CombatState.holds(with, own, move, t <= guard.parryWindow) then
		return nil
	end
	local limb = f.kit.limbs[f.state.action.limb]
	local way = (f.state.frame.Position - s.frame.Position) * FLAT
	if t < guard.raise or way:Dot(s.frame.LookVector) <= 0 or Weapons.open(with, move.id, if limb then limb.side else 1) then
		return nil
	end
	return if with.strapped then "Shield" else "Guard"
end

-- Of a cell that a weapon is in.
local function made(other: any, idx: number, p: Vector3, profile: Weapons.DamageProfile): Meeting
	local grid = other.grid
	local plate = grid:plateAt(idx)
	local what: What = if plate == "Shield" then "Shield" elseif plate or grid:armored(idx) then "Armor" else "Flesh"
	-- a blunt blow is spent on whatever it meets, a blade on iron it cannot break and in flesh that clings
	local stops = profile.stops == true or (if what == "Flesh" then other.kit.clings ~= nil and profile.depth ~= nil else grid:endures(idx, profile.damage))
	return { point = p, with = other, what = what, stops = stops }
end

-- What each bone of a kind of body carries while it is whole: of one of them it only ever becomes less. Measuring takes
-- milliseconds, so it is done when the first of a kind is built and not in the middle of a blow.
type Whole = { sx: number, sy: number, sz: number, list: { VoxelGrid.BoneBounds } }
local whole: { [any]: Whole } = setmetatable({}, { __mode = "k" }) :: any
function Contact.measure(kit: any, grid: any): { VoxelGrid.BoneBounds }
	local before = whole[kit]
	if before and before.sx == grid.sx and before.sy == grid.sy and before.sz == grid.sz then
		return before.list
	end
	local list = grid:boneBounds()
	whole[kit] = { sx = grid.sx, sy = grid.sy, sz = grid.sz, list = list }
	return list
end

-- The bones of a body that a ball meets, each with the way from the world into its cells, as numbers: this runs in the middle of
-- a fight for everybody near, and nothing in it makes a new value.
type Bone = { bounds: VoxelGrid.BoneBounds, at: { number } }
local function bonesOf(other: any, middle: Vector3, radius: number): { Bone }
	local grid, list = other.grid, {} :: { Bone }
	local size = grid.voxelSize
	for _, b in Contact.measure(other.kit, grid) do
		local pose = other.poses[b.bone]
		if pose then
			local frame = other.corner * pose
			local half = Vector3.new(b.x1 + 1 - b.x0, b.y1 + 1 - b.y0, b.z1 + 1 - b.z0) * (size / 2)
			local centre = frame * (Vector3.new(b.x0, b.y0, b.z0) * size + half)
			if (centre - middle).Magnitude <= radius + half.Magnitude then
				table.insert(list, { bounds = b, at = { frame:Inverse():GetComponents() } :: { any } })
			end
		end
	end
	return list
end

-- Of the points along a weapon, counted from the tip, which comes there soonest: the first that is in this body, and in which cell. most: only those
-- before it. A line is cut to what a bone has, so few cells are looked at.
type Line = { from: Vector3, to: Vector3, count: number, first: number }
local function inside(grid: any, bones: { Bone }, lines: { Line }, most: number): (number, number?)
	local size, found = grid.voxelSize, nil :: number?
	for _, line in lines do
		local ax, ay, az = line.from.X, line.from.Y, line.from.Z
		local bx, by, bz = line.to.X - ax, line.to.Y - ay, line.to.Z - az
		for _, bone in bones do
			if line.first >= most then
				break
			end
			local m, b = bone.at, bone.bounds
			local px = (m[1] + m[4] * ax + m[5] * ay + m[6] * az) / size
			local py = (m[2] + m[7] * ax + m[8] * ay + m[9] * az) / size
			local pz = (m[3] + m[10] * ax + m[11] * ay + m[12] * az) / size
			local dx = (m[4] * bx + m[5] * by + m[6] * bz) / size
			local dy = (m[7] * bx + m[8] * by + m[9] * bz) / size
			local dz = (m[10] * bx + m[11] * by + m[12] * bz) / size
			local t0, t1 = 0, 1
			for axis = 1, 3 do
				local at = if axis == 1 then px elseif axis == 2 then py else pz
				local way = if axis == 1 then dx elseif axis == 2 then dy else dz
				local low = if axis == 1 then b.x0 elseif axis == 2 then b.y0 else b.z0
				local high = (if axis == 1 then b.x1 elseif axis == 2 then b.y1 else b.z1) + 1
				if math.abs(way) < 1e-6 then
					if at < low or at > high then
						t1 = -1
					end
				else
					local x, y = (low - at) / way, (high - at) / way
					t0, t1 = math.max(t0, math.min(x, y)), math.min(t1, math.max(x, y))
				end
			end
			for i = math.ceil(t0 * line.count), math.min(math.floor((t1 :: number) * line.count), most - line.first - 1) do
				local t = i / line.count
				local x, y, z = math.floor(px + dx * t), math.floor(py + dy * t), math.floor(pz + dz * t)
				if grid:inBounds(x, y, z) then
					local idx = grid:index(x, y, z)
					if grid:isOccupied(idx) and buffer.readu8(grid.bone, idx) == b.bone then
						most, found = line.first + i, idx
						break
					end
				end
			end
		end
	end
	return most, found
end

-- path: of a grip of a fighter, by its limb. skip: ids of fighters that do not count any more.
function Contact.find(f: any, fighters: { [number]: any }, path: (any, string) -> Path, skip: Skip, ahead: number?): Meeting?
	local a = f.state.action
	local weapon = Weapons.all[a.weapon]
	local move = weapon.moves[a.move]
	if not move then
		return nil
	end
	local own, boxes = path(f, a.limb), Weapons.boxes(weapon, a.move)
	local at, met = math.huge, nil :: Meeting?
	if not move.ultimate then -- those go past every weapon
		at, met = steel(f, fighters, own, path, boxes, weapon, move, skip)
	end
	-- whoever is out of its reach in this frame is not looked at more closely
	local from = own.from or own.to
	local tip = boxes[1].offset * Vector3.new(0, 0, -boxes[1].size.Z / 2)
	local travel = (own.to * tip - from * tip).Magnitude
	local grip, point: Vector3 = own.to.Position, own.to * tip
	local way = (point - grip) * FLAT
	local near = {}
	for _, other in fighters do
		if not passed(f, other, skip) then
			local foot = other.state.frame.Position
			local along = if way.Magnitude > 1e-3 then math.clamp((foot - grip):Dot(way) / way:Dot(way), 0, 1) else 0
			if ((grip + (point - grip) * along - foot) * FLAT).Magnitude <= reachOf(other) + travel then
				local bones = bonesOf(other, (grip + point) / 2, (point - grip).Magnitude / 2 + travel)
				if #bones > 0 then
					table.insert(near, { body = other, bones = bones })
				end
			end
		end
	end
	local looks = if #near == 0 then 0 else math.clamp(math.ceil(travel / STRIDE), 1, STRIDES)
	for look = 1, looks do
		if look / looks > at then
			break
		end
		local now = from:Lerp(own.to, look / looks)
		local lines: { Line } = {}
		for _, box in boxes do
			local frame, half = now * box.offset, box.size / 2
			for _, side in if box.size.X > WIDE then { -half.X, 0, half.X } else { 0 } do -- a hammer's head strikes with its ends, a blade is a line
				table.insert(lines, { from = frame * Vector3.new(side, 0, -half.Z), to = frame * Vector3.new(side, 0, half.Z), count = math.ceil(box.size.Z / STEP), first = #lines * 1000 })
			end
		end
		local first, cell, struck = math.huge, nil :: number?, nil :: any
		for _, other in near do
			local n, idx = inside(other.body.grid, other.bones, lines, first)
			if idx then
				first, cell, struck = n, idx, other.body
			end
		end
		if cell and struck then
			local line = lines[first // 1000 + 1]
			local found = made(struck, cell, line.from:Lerp(line.to, first % 1000 / line.count), move.profile)
			local raised = if found.what == "Shield" then nil else rising(f, struck, weapon, move, ahead or 0)
			if raised then
				found.what, found.stops = raised, true
			end
			return found
		end
	end
	return met
end

return Contact
