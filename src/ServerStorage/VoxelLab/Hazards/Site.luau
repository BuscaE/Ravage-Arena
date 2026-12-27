--!strict
-- A danger as something that stands in the arena: its set piece, its sign on the ground, and what is solid of it. The server
-- never moves any of this. It writes on the model what HazardMotion needs, and the clients move and light it (HazardView).

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local ArenaSign = require(game:GetService("ReplicatedStorage").VoxelNet.ArenaSign)
local Trap = require(script.Parent.Trap)
local ArenaPiece = require(script.Parent.Parent.ArenaPiece)

-- waits: it cannot be solid yet, because somebody stands in it (write).
export type Site = { model: Model, sign: Model?, solids: { Part }, shut: string, waits: boolean }

local Site = {}

local INSIDE = 0.3 -- studs from the edge at which somebody's middle is still in it
local COVER, HIGH = "ArenaCover", 5 -- what the camera looks through where it hides the fight (VoxelNet/Veil), and from how many studs on
local STEP = 1.5 -- studs that feet step up: what is lower is in nobody's way
local DEEP = 0.5 -- studs that a solid thing reaches into the ground, so that no ray slips between the two

local function sign(trap: Trap.Trap, parent: Model): Model
	local area = trap:areas()[1]
	local model = ArenaSign.build(area.size)
	model:PivotTo(area.at)
	model:SetAttribute("Size", area.size)
	model.Parent = parent
	return model
end

-- Does somebody stand where this would be solid?
local function taken(trap: Trap.Trap, area: HazardMotion.Area, bodies: { any }): boolean
	local there = { at = trap.at * area.at, size = area.size }
	for _, body in bodies do
		local at = body.character.now.frame.Position
		local up = there.at:PointToObjectSpace(at).Y
		if up > -STEP and up < area.size.Y - STEP and (Trap.gap(there, at)) < INSIDE then
			return true
		end
	end
	return false
end

-- Plain boxes stand for it, to feet, blades and rays. A wall comes only where nobody is inside of it.
local function harden(site: Site, trap: Trap.Trap, bodies: { any })
	local solid = trap.kind.solid
	local areas, shut = {}, {}
	site.waits = false
	for _, area in if solid then solid(trap) else {} do
		if area.size.Y > STEP and #site.solids == 0 and taken(trap, area, bodies) then
			site.waits = true
			continue
		end
		table.insert(areas, area)
		table.insert(shut, `{area.at.Position} {area.size}`)
	end
	local now = table.concat(shut, " ")
	if now == site.shut then
		return
	end
	site.shut = now
	for _, p in site.solids do
		p:Destroy()
	end
	table.clear(site.solids)
	local high = 0
	for _, area in areas do
		local p = Instance.new("Part")
		p.Name, p.Size = "Solid", area.size + Vector3.yAxis * DEEP
		p.CFrame = trap.at * area.at * CFrame.new(0, (area.size.Y - DEEP) / 2, 0)
		p.Anchored, p.CanTouch, p.CastShadow, p.Transparency = true, false, false, 1
		p.Parent = site.model
		table.insert(site.solids, p)
		high = math.max(high, area.size.Y)
	end
	if high >= HIGH then
		site.model:AddTag(COVER)
	else
		site.model:RemoveTag(COVER)
	end
end

-- What of it comes and goes and is in the way at this moment, higher over its ground than a step (at: the middle of the lower face, in the world).
function Site.walls(site: Site, trap: Trap.Trap): { { at: CFrame, size: Vector3 } }
	local out = {}
	for _, p in site.solids do
		if trap.at:PointToObjectSpace(p.CFrame.Position).Y + p.Size.Y / 2 > STEP then -- the lid of a pit is deep, and level with the ground
			table.insert(out, { at = p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0), size = p.Size })
		end
	end
	return out
end

-- Writes down where it is in its life. Call after every change, and as long as it waits. bodies: all that live.
function Site.write(site: Site, trap: Trap.Trap, bodies: { any })
	local model = site.model
	if trap.when == "Struck" then -- only now it is known where
		if trap.began and not trap.gone and not site.sign then
			site.sign = sign(trap, model)
		elseif trap.gone and site.sign then
			site.sign:Destroy()
			site.sign = nil
		end
	end
	model:SetAttribute("Heading", trap.heading)
	model:SetAttribute("Strength", trap.strength)
	model:SetAttribute("Held", trap.held)
	model:SetAttribute("Gone", if trap.gone then trap.since else nil)
	model:SetAttribute("Since", trap.began)
	harden(site, trap, bodies)
end

-- own: its model, if it stands there already (an obstacle that belongs to a trap); from now on it is this trap's.
function Site.build(trap: Trap.Trap, parent: Instance, own: Model?): Site
	local model = own or ArenaPiece.build(trap.kind.name, trap.at)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and (d.Parent ~= model or (own and trap.kind.solid)) then
			d.CanCollide, d.CanQuery = false, false -- what moves, and what the kind itself says about; posts and walls stay as they are
		end
	end
	model:SetAttribute("Id", trap.id)
	model:SetAttribute("Kind", trap.kind.name)
	model:SetAttribute("Size", trap.size)
	model:SetAttribute("Cast", if trap.cast then true else nil)
	for state, seconds in trap.times :: any do
		model:SetAttribute(state, seconds)
	end
	local site: Site = { model = model, sign = if trap.when == "Struck" then nil else sign(trap, model), solids = {}, shut = "", waits = false }
	Site.write(site, trap, {})
	model:AddTag(HazardMotion.TAG)
	if not own then
		model.Parent = parent
	end
	return site
end

return Site
