--!strict
-- How a weapon looks while it is larger than itself. The head grows evenly. What the hands hold and what lies behind them
-- keeps its size, or it would swallow whoever wields it. The haft between the two becomes long, and thicker step by step
-- from the hand on, each step with a ring: as if it were drawn out of itself. Whom it strikes is Ultimates' business; the
-- boxes here are the same ones, for showing a contact in the instant it is seen.

local Styles = require(script.Parent.Styles)
local WeaponModel = require(script.Parent.Parent.VoxelCore.WeaponModel)
local Weapons = require(script.Parent.Parent.VoxelCore.Weapons)

type Role = "Head" | "Collar" | "Hand" | "Haft"
type Item = { part: BasePart, weld: Weld, role: Role, size: Vector3, at: CFrame, opens: Vector3 } -- opens: this way, as far, when it is a giant's
type Fields = {
	model: Model, items: { Item }, haft: Item?, steps: { { part: BasePart, weld: Weld, ring: boolean } },
	points: { { attachment: Attachment, position: Vector3 } }, -- on the handle, for trails
	neck: number, -- studs from the grip to the head
}
export type Box = { size: Vector3, offset: CFrame }

local Giant = {}
Giant.__index = Giant
export type Giant = typeof(setmetatable({} :: Fields, Giant))

local HAND = 0.77 -- studs from the grip that keep their size
local STEPS = 5 -- of the haft
local OPEN = 3 -- times larger than itself, and a look that opens is quite open
local THICK = 0.45 -- share of the haft after which it is as thick as it gets
local RING, RIM = 0.35, 1.25 -- length and thickness of a ring, as shares of the haft's thickness there
local GOLD = Color3.fromRGB(178, 138, 66)

-- The boxes of the grown weapon, as Ultimates.scaled has them.
function Giant.boxes(boxes: { Box }, scale: number, shaft: number): { Box }
	local out: { Box } = {}
	for i, box in boxes do
		local size, at = box.size, box.offset.Position
		if i == 1 then
			out[i] = { size = size * scale, offset = box.offset.Rotation + at * scale }
		else
			local near, far = -at.Z - size.Z / 2, (-at.Z + size.Z / 2) * scale
			out[i] = { size = Vector3.new(size.X * shaft, size.Y * shaft, far - near), offset = CFrame.new(at.X * shaft, at.Y * shaft, -(near + far) / 2) }
		end
	end
	return out
end

-- Where the parts lie that open in this look, and which way each goes. The parts of a model have no names of their own.
local function opening(id: string, look: string?): { { at: Vector3, way: Vector3 } }
	local style = Styles.of(look, id, id)
	local giant, out = style and style.giant, {}
	for _, spec in if giant then WeaponModel.specs(id, look) or {} else {} do
		if giant and string.match((spec :: any).name or "", giant.names) then
			local at = Vector3.new(spec.cf[1], spec.cf[2], spec.cf[3])
			table.insert(out, { at = at, way = ((at - giant.middle) * Vector3.new(1, 0, 1)).Unit * giant.by })
		end
	end
	return out
end

-- model: from WeaponModel.build, in its own size.
function Giant.new(model: Model, id: string): Giant
	local head = Weapons.get(id).boxes[1]
	local neck = -head.offset.Position.Z - head.size.Z / 2
	local self: Giant = setmetatable({ model = model, items = {}, haft = nil, steps = {}, points = {}, neck = neck } :: Fields, Giant)
	local opens = opening(id, model:GetAttribute("Look") :: string?)
	for _, d in model:GetDescendants() do
		if d:IsA("Weld") and d.Part1 then
			local part = d.Part1 :: BasePart
			local size, at = part.Size, d.C0
			local extent = at.Rotation:Inverse() * Vector3.zAxis
			local half = (math.abs(extent.X) * size.X + math.abs(extent.Y) * size.Y + math.abs(extent.Z) * size.Z) / 2
			local z = -at.Position.Z
			local role: Role = if z - half < 0 and z + half > neck * 0.9 then "Haft" elseif z >= neck then "Head" elseif z > HAND then "Collar" else "Hand"
			local way = Vector3.zero
			for _, o in opens do
				way = if (o.at - at.Position).Magnitude < 1e-3 then o.way else way
			end
			local item: Item = { part = part, weld = d, role = role, size = size, at = at, opens = way }
			table.insert(self.items, item)
			if role == "Haft" then
				self.haft = item
			end
		end
	end
	return self
end

-- Which thickness the haft has at this share of its way to the head.
local function thickness(shaft: number, u: number): number
	return 1 + (shaft - 1) * math.min(1, u / THICK)
end

local function addSteps(self: Giant, haft: Item)
	local handle = self.model.PrimaryPart :: BasePart
	for i = 1, STEPS * 2 do
		local ring = i > STEPS
		local part = haft.part:Clone()
		part:ClearAllChildren()
		if ring then
			part.Color, part.Material = GOLD, Enum.Material.Metal
		end
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = handle, part
		weld.Parent = part
		part.Parent = self.model
		self.steps[i] = { part = part, weld = weld, ring = ring }
	end
end

-- scale: of the head, 1 its own size. shaft: how many times as thick the haft is.
function Giant.set(self: Giant, scale: number, shaft: number)
	local handle = self.model.PrimaryPart :: BasePart
	if #self.points == 0 then
		for _, d in handle:GetChildren() do
			if d:IsA("Attachment") then
				table.insert(self.points, { attachment = d, position = d.Position })
			end
		end
	end
	for _, p in self.points do
		p.attachment.Position = p.position * scale
	end
	local neck = self.neck * scale
	local open = math.clamp((scale - 1) / OPEN, 0, 1)
	for _, item in self.items do
		if item.role == "Head" then
			item.part.Size, item.weld.C0 = item.size * scale, item.at.Rotation + (item.at.Position + item.opens * open) * scale
		elseif item.role == "Collar" then
			local at = item.at.Position
			item.part.Size = item.size * shaft
			item.weld.C0 = item.at.Rotation + Vector3.new(at.X * shaft, at.Y * shaft, -neck + (at.Z + self.neck) * shaft)
		end
	end
	local haft = self.haft
	if not haft then
		return
	end
	if scale <= 1 then
		for _, s in self.steps do
			s.part:Destroy()
		end
		table.clear(self.steps)
		return
	end
	if #self.steps == 0 then
		addSteps(self, haft)
	end
	-- the haft is a cylinder: its length is X
	local length = neck - HAND
	for i, s in self.steps do
		local n = if s.ring then i - STEPS else i
		local from = length * THICK * (n - 1) / (STEPS - 1)
		local to = if n == STEPS then length else length * THICK * n / (STEPS - 1)
		local thick = haft.size.Y * thickness(shaft, THICK * (n - 1) / (STEPS - 1))
		local along = if s.ring then thick * RING else to - from
		s.part.Size = Vector3.new(along, thick * (if s.ring then RIM else 1), thick * (if s.ring then RIM else 1))
		s.weld.C0 = haft.at.Rotation + Vector3.new(haft.at.X, haft.at.Y, -(HAND + from + (if s.ring then 0 else along / 2)))
	end
end

return Giant
