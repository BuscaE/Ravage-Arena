--!strict
-- What the weapon of a fighter meets, in the poses on screen: the first body, armour, guard or blade on its way since the
-- frame before. The server's sweep decides what is hit; this is only for showing a contact in the instant it is seen, and
-- for not letting a blade run through what will most likely stop it. Moves and changes nothing.

local Core = script.Parent.Parent.VoxelCore
local CombatState = require(Core.CombatState)
local ClashSweep = require(Core.ClashSweep)
local Locomotion = require(Core.Locomotion)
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
local function holds(f: any, other: any, move: Weapons.Move): What?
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
		local from = a.from
		local up = if from and from.kind == "Guard" and not from.releasedAt then 0 else (weapon.guard :: Weapons.Guard).raise
		return if t >= up and not a.releasedAt and not move.profile.unblockable and way:Dot(other.state.frame.LookVector) > 0 then "Guard" else nil
	end
	local theirs = if a.kind == "Attack" then weapon.moves[a.move] else nil
	local live = theirs and not theirs.ultimate and not weapon.flesh and not a.stopAt and t >= a.startup and t <= a.startup + theirs.active
	return if live and not CombatState.spares(other, f) then "Blade" else nil
end

-- The first weapon in its way, and how far along the path.
local function steel(f: any, fighters: { [number]: any }, own: Path, path: (any, string) -> Path, boxes: { Box }, move: Weapons.Move, skip: Skip): (number, Meeting?)
	local first, found = math.huge, nil :: Meeting?
	for _, other in fighters do
		if passed(f, other, skip) or ((other.state.frame.Position - f.state.frame.Position) * FLAT).Magnitude > FAR then
			continue
		end
		local what = holds(f, other, move)
		if not what then
			continue
		end
		local a = other.state.action
		local theirs, blades = path(other, a.limb), Weapons.boxes(Weapons.get(a.weapon), a.move)
		local room = if what == "Blade" and f.state.frame.LookVector:Dot(other.state.frame.LookVector) < 0 then ROOM else 0
		for _, x in boxes do
			for _, y in blades do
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
local function rising(f: any, other: any, move: Weapons.Move, ahead: number): boolean
	local s = other.state
	local a, t = s.action, s.actionT + ahead
	for _, m in other.actions do
		if m.time <= s.time + ahead then
			a, t = m.action, s.time + ahead - m.startTime
		end
	end
	local guard = a and a.kind == "Guard" and Weapons.all[a.weapon] and Weapons.all[a.weapon].guard
	if not guard or a.releasedAt or move.profile.unblockable or move.ultimate then
		return false
	end
	local way = (f.state.frame.Position - s.frame.Position) * FLAT
	return t >= guard.raise and way:Dot(s.frame.LookVector) > 0
end

-- What of a body a point of a weapon is in.
local function inside(other: any, p: Vector3, profile: Weapons.DamageProfile): Meeting?
	local grid = other.grid
	for bone, pose in other.poses do
		local q = (other.corner * pose):PointToObjectSpace(p) / grid.voxelSize
		local x, y, z = math.floor(q.X), math.floor(q.Y), math.floor(q.Z)
		if grid:inBounds(x, y, z) then
			local idx = grid:index(x, y, z)
			if grid:isOccupied(idx) and buffer.readu8(grid.bone, idx) == bone then
				local plate = grid:plateAt(idx)
				local what: What = if plate == "Shield" then "Shield" elseif plate or grid:armored(idx) then "Armor" else "Flesh"
				-- a blunt blow is spent on whatever it meets, a blade on iron it cannot break and in flesh that clings
				local stops = profile.stops == true or (if what == "Flesh" then other.kit.clings ~= nil and profile.depth ~= nil else grid:endures(idx, profile.damage))
				return { point = p, with = other, what = what, stops = stops }
			end
		end
	end
	return nil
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
		at, met = steel(f, fighters, own, path, boxes, move, skip)
	end
	local from = own.from or own.to
	local tip = boxes[1].offset * Vector3.new(0, 0, -boxes[1].size.Z / 2)
	local looks = math.clamp(math.ceil((own.to * tip - from * tip).Magnitude / STRIDE), 1, STRIDES)
	for look = 1, looks do
		if look / looks > at then
			break
		end
		local grip = from:Lerp(own.to, look / looks)
		for _, box in boxes do
			local count = math.ceil(box.size.Z / STEP)
			local rows = if box.size.X > WIDE then 3 else 1 -- a hammer's head strikes with its ends, a blade is a line
			for n = 0, (count + 1) * rows - 1 do
				local i, side = n // rows, if rows == 1 then 0 else n % rows / 2 - 0.5
				local p = grip * (box.offset * Vector3.new(side * box.size.X, 0, (i / count - 0.5) * box.size.Z))
				for _, other in fighters do
					if passed(f, other, skip) or ((other.state.frame.Position - p) * FLAT).Magnitude > reachOf(other) then
						continue
					end
					local found = inside(other, p, move.profile)
					if found then
						if rising(f, other, move, ahead or 0) then
							found.what, found.stops = "Guard", true
						end
						return found
					end
				end
			end
		end
	end
	return met
end

return Contact
