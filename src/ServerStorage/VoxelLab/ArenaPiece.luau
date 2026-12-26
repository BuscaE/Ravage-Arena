--!strict
-- The arena's set pieces (wall, gate, pillar, barricade, brazier, banner) from their Blender data in ArenaPieces.
-- Anchored parts, of which only the few marked solid collide: those are walls to feet and blades (Obstacles), the rest is
-- looks. Parts of a group stand in a model of their own, so that a gate's Grille can slide and a barricade's Breaks fly.

local WeaponModel = require(game:GetService("ReplicatedStorage").VoxelCore.WeaponModel)

type Spec = WeaponModel.PartSpec & { name: string, solid: boolean?, group: string?, shadow: boolean? } -- shadow: false casts none
type Data = { name: string, points: { [string]: { number } }, parts: { Spec } }

local ArenaPiece = {}

local pieces = script.Parent.ArenaPieces

-- at: the piece's origin, on the ground with its front to -Z. Named points of the data (a brazier's Flame) are attachments
-- of the part Origin.
function ArenaPiece.build(name: string, at: CFrame): Model
	local data: Data = (require :: any)(pieces:FindFirstChild(name) or error(`no set piece {name}`))
	local model = Instance.new("Model")
	model.Name = name
	local origin = Instance.new("Part")
	origin.Name, origin.Size, origin.Transparency, origin.CFrame = "Origin", Vector3.one * 0.1, 1, at
	origin.Anchored, origin.CanCollide, origin.CanQuery, origin.CanTouch = true, false, false, false
	origin.Parent = model
	model.PrimaryPart = origin
	for point, xyz in data.points do
		local attachment = Instance.new("Attachment")
		attachment.Name = point
		attachment.Position = Vector3.new(xyz[1], xyz[2], xyz[3])
		attachment.Parent = origin
	end
	local groups: { [string]: Model } = {}
	for i, item in WeaponModel.parts(data.parts :: any) do
		local spec, part = data.parts[i], item.part
		local solid = spec.solid == true
		part.Name = spec.name
		part.CFrame = at * item.offset
		part.Anchored = true
		part.CastShadow = spec.shadow ~= false
		part.CanCollide, part.CanQuery, part.CanTouch = solid, solid, false
		local home = model
		if spec.group then
			home = groups[spec.group]
			if not home then
				home = Instance.new("Model")
				home.Name = spec.group
				home.Parent = model
				groups[spec.group] = home
			end
		end
		part.Parent = home
	end
	return model
end

-- Lets go of every part of a group, or of the whole piece: from now on they fall and collide.
function ArenaPiece.release(piece: Model, group: string?): { BasePart }
	local loose = {}
	for _, d in (if group then (piece :: any)[group] else piece):GetDescendants() do
		if d:IsA("BasePart") and d ~= piece.PrimaryPart then
			d.Anchored, d.CanCollide, d.CanQuery = false, true, true
			table.insert(loose, d)
		end
	end
	return loose
end

return ArenaPiece
