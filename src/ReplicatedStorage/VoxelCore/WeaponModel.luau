--!strict
-- What a weapon looks like, as parts: from the look it is given (WeaponLooks/*), else from its Blender model (WeaponModels/*) if
-- it has one, else from its hit boxes.

local Weapons = require(script.Parent.Weapons)

export type PartSpec = { shape: string, size: { number }, cf: { number }, color: { number }, material: string }

local WeaponModel = {}

local models = script.Parent:FindFirstChild("WeaponModels")
local looks = script.Parent:FindFirstChild("WeaponLooks")

-- The parts of a look, if there is one of that name for this weapon.
local function dressed(id: string, look: string?): { PartSpec }?
	local module = if look and looks then looks:FindFirstChild(look) else nil
	local data = if module then (require :: any)(module) else nil
	return if data and data.weapon == id then data.parts else nil
end

-- One part per hit box and a handle, for weapons without a model.
local function plain(id: string): { { part: BasePart, offset: CFrame } }
	local list = {}
	local function add(size: Vector3, offset: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Size, p.Color = size, color
		table.insert(list, { part = p :: BasePart, offset = offset })
	end
	add(Vector3.new(0.2, 0.2, 0.6), CFrame.identity, Color3.fromRGB(90, 60, 40))
	for _, box in Weapons.get(id).boxes do
		add(box.size, box.offset, Color3.fromRGB(230, 240, 255))
	end
	return list
end

-- Loose parts, each with its place in the space of the model. Also used by the arena's set pieces.
function WeaponModel.parts(specs: { PartSpec }): { { part: BasePart, offset: CFrame } }
	local list = {}
	for _, spec in specs do
		local p: BasePart
		if spec.shape == "Wedge" then
			p = Instance.new("WedgePart")
		else
			local block = Instance.new("Part")
			block.Shape = if spec.shape == "Cylinder" then Enum.PartType.Cylinder else Enum.PartType.Block
			p = block
		end
		p.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
		p.Color = Color3.fromRGB(spec.color[1], spec.color[2], spec.color[3])
		p.Material = (Enum.Material :: any)[spec.material]
		table.insert(list, { part = p, offset = (CFrame.new :: any)(table.unpack(spec.cf)) })
	end
	return list
end

-- What a weapon in this look is made of; nil: it has only its hit boxes.
function WeaponModel.specs(id: string, look: string?): { PartSpec }?
	local module = models and models:FindFirstChild(id)
	return dressed(id, look) or if module then (require :: any)(module).parts else nil
end

-- One assembly around an invisible, anchored handle whose CFrame is the grip.
-- look: one that is not made for this weapon is none.
function WeaponModel.build(id: string, collisionGroup: string?, look: string?): Model
	local specs = WeaponModel.specs(id, look)
	local model = Instance.new("Model")
	model.Name = "Weapon"
	model:SetAttribute("WeaponId", id)
	model:SetAttribute("Look", look)
	local handle = Instance.new("Part")
	handle.Name, handle.Size, handle.Transparency = "Handle", Vector3.one * 0.1, 1
	handle.Anchored = true
	for _, item in if specs then WeaponModel.parts(specs) else plain(id) do
		local p = item.part
		p.Name = "Part"
		p.CFrame = item.offset
		p.Massless = false
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = handle, p, item.offset
		weld.Parent = p
		p.Parent = model
	end
	handle.Parent = model
	model.PrimaryPart = handle
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
			d.CollisionGroup = collisionGroup or "Default"
		end
	end
	return model
end

-- Turns a held weapon into a loose object.
function WeaponModel.release(model: Model)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") and d ~= model.PrimaryPart then
			d.CanCollide, d.CanQuery = true, true
		end
	end
	(model.PrimaryPart :: BasePart).Anchored = false
end

return WeaponModel
