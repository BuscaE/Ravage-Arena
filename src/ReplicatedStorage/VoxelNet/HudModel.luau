--!strict
-- What the HUD says, worked out from what the client knows: no instances here, CombatHud draws it.
-- There are no health bars: a body's state is which of its parts are whole, wounded or gone.

local VoxelGrid = require(script.Parent.Parent.VoxelCore.VoxelGrid)

export type Part = {
	name: string, kind: string, -- as in the body plan: Vital, Arm, Leg, Jaw, Plate, Other
	left: number, -- share of its voxels that is still there
	lost: boolean, -- it does not work, or is not on, any more
}
export type Slot = { weapon: string?, held: boolean, meter: number, ready: boolean, ultimate: boolean }
export type Foe = { id: number, title: string, parts: { Part } }
type Known = { rev: number, missing: any, alive: boolean, parts: { Part } }
type Fields = { known: { [number]: Known }, foe: number? }

local HudModel = {}
HudModel.__index = HudModel
export type HudModel = typeof(setmetatable({} :: Fields, HudModel))

HudModel.SLOTS = 3
-- Opponents worth a line of their own at the top of the screen, by kit.
HudModel.TITLES = table.freeze({
	Champion = "The Champion", Ravager = "The Ravager", Stalker = "The Stalker", Colossus = "The Colossus",
}) :: { [string]: string }
local FOE_RANGE, FOE_LEAD = 80, 12 -- studs; how much nearer another must be to take the line over

function HudModel.new(): HudModel
	return setmetatable({ known = {}, foe = nil } :: Fields, HudModel)
end

-- The parts of a fighter as ClientWorld keeps it, worked out again only when its body has changed.
function HudModel.parts(self: HudModel, f: any): { Part }
	local known = self.known[f.id]
	if known and known.rev == f.rev and known.missing == f.state.missing and known.alive == f.alive then
		return known.parts
	end
	local grid: VoxelGrid.VoxelGrid = f.grid
	local whole: { [number]: number }, left: { [number]: number } = {}, {}
	for idx = 0, grid.cells - 1 do
		local state = buffer.readu8(grid.state, idx)
		if state > 0 then
			local region = buffer.readu8(grid.region, idx)
			whole[region] = (whole[region] or 0) + 1
			if state == 1 then
				left[region] = (left[region] or 0) + 1
			end
		end
	end
	local parts: { Part } = {}
	for i, p in f.kit.body.parts do
		local share = if whole[p.region] then (left[p.region] or 0) / whole[p.region] else 0
		local lost = f.state.missing[p.name] == true
		if p.kind == "Plate" then
			lost = share < p.keep
		elseif p.kind == "Vital" then
			lost = not f.alive
		end
		parts[i] = { name = p.name, kind = p.kind, left = share, lost = lost }
	end
	self.known[f.id] = { rev = f.rev, missing = f.state.missing, alive = f.alive, parts = parts }
	return parts
end

-- 0 whole, 1 as badly hurt as something that still works can be.
function HudModel.hurt(part: Part): number
	return if part.lost then 1 else math.clamp((1 - part.left) / 0.55, 0, 1)
end

-- The great opponent the fight is about: the nearest one, and the same one as long as it is about as near as any other.
function HudModel.foeOf(self: HudModel, fighters: { [number]: any }, from: Vector3?): Foe?
	local best: any, nearest = nil, math.huge
	if from then
		for id, f in fighters do
			if f.alive and HudModel.TITLES[f.kit.name] then
				local away = (f.state.frame.Position - from).Magnitude - (if id == self.foe then FOE_LEAD else 0)
				if away < nearest and away < FOE_RANGE then
					best, nearest = f, away
				end
			end
		end
	end
	self.foe = if best then best.id else nil
	return if best then { id = best.id, title = HudModel.TITLES[best.kit.name], parts = self:parts(best) } else nil
end

-- Forgets fighters that are gone.
function HudModel.prune(self: HudModel, fighters: { [number]: any })
	for id in self.known do
		if not fighters[id] then
			self.known[id] = nil
		end
	end
end

-- loadout: place -> weapon. weapons: Weapons.all. meter: OwnVitals.meter of one weapon.
function HudModel.slots(loadout: { [number]: string }, held: string?, weapons: { [string]: any }, meter: (string) -> number): { Slot }
	local slots: { Slot } = {}
	for place = 1, HudModel.SLOTS do
		local id = loadout[place]
		local weapon = if id then weapons[id] else nil
		local full = if weapon and weapon.ultimate then meter(id) else 0
		slots[place] = {
			weapon = id, held = id ~= nil and id == held, meter = full, ready = full >= 1,
			ultimate = weapon ~= nil and weapon.ultimate ~= nil,
		}
	end
	return slots
end

-- The place of the next weapon after the one in hand, or nil when there is no other.
function HudModel.after(loadout: { [number]: string }, held: string?): number?
	local current = 0
	for place = 1, HudModel.SLOTS do
		if held and loadout[place] == held then
			current = place
		end
	end
	for i = 1, HudModel.SLOTS do
		local place = (current + i - 1) % HudModel.SLOTS + 1
		if loadout[place] and place ~= current then
			return place
		end
	end
	return nil
end

-- "LeftArm" -> "L ARM", "FrontLeftLeg" -> "FRONT L LEG", "ChestPlate" -> "CHEST PLATE".
function HudModel.label(name: string): string
	local words = string.gsub(name, "(%l)(%u)", "%1 %2")
	words = string.gsub(words, "Left", "L")
	words = string.gsub(words, "Right", "R")
	return string.upper(words)
end

-- Size of everything on this screen: phones by their short side, large monitors a little larger, never tiny.
function HudModel.scale(viewport: Vector2): number
	return math.clamp(math.min(viewport.X / 1280, viewport.Y / 720), 0.8, 1.6)
end

-- Touch buttons around the right thumb: middle, in points from the lower right corner, and diameter.
HudModel.TOUCH = table.freeze({
	Attack1 = { x = 62, y = 62, size = 88 },
	Roll = { x = 146, y = 44, size = 68 },
	Guard = { x = 134, y = 122, size = 68 },
	Attack2 = { x = 54, y = 144, size = 60 },
	Attack3 = { x = 204, y = 92, size = 58 },
	Kick = { x = 214, y = 30, size = 50 },
	Ultimate = { x = 98, y = 200, size = 60 },
	Feint = { x = 190, y = 154, size = 50 },
	Pickup = { x = 36, y = 212, size = 50 },
	Swap = { x = 156, y = 212, size = 50 },
}) :: { [string]: { x: number, y: number, size: number } }
function HudModel.touchScale(viewport: Vector2): number
	return math.clamp(math.min(viewport.X, viewport.Y) / 390, 0.9, 1.5)
end

-- Middle of the bar at the lower edge, in points from the left: the middle of the screen, or as near to it as the touch
-- buttons leave room for. width: of the bar as it is drawn.
function HudModel.middle(viewport: Vector2, width: number, touch: boolean): number
	local middle = viewport.X / 2
	if touch then
		local buttons = 0
		for _, b in HudModel.TOUCH do
			buttons = math.max(buttons, b.x + b.size / 2)
		end
		middle = math.min(middle, viewport.X - buttons * HudModel.touchScale(viewport) - 10 - width / 2)
	end
	return middle
end

return HudModel
