--!strict
-- The arenas' set pieces from their Blender data in ArenaPieces.
-- Anchored parts, of which only the few marked solid collide: those are walls to feet and blades (Obstacles), the rest is
-- looks. Parts of a group stand in a model of their own, so that a gate's Grille can slide and a barricade's Breaks fly.
-- A piece that names a body has no solid part: one unseen box, the part Body, stands for it. How a group moves is written on
-- its model as attributes (by, about, axis, turn; HazardMotion.Move), for the clients, who do not see ServerStorage.

local WeaponModel = require(game:GetService("ReplicatedStorage").VoxelCore.WeaponModel)

type Spec = WeaponModel.PartSpec & { name: string, solid: boolean?, group: string?, shadow: boolean?, hidden: boolean? } -- shadow: false casts none
type Triple = { number }
type Move = { by: Triple?, about: Triple?, axis: Triple?, turn: number? } -- from rest to the end: it slides by, or turns, in degrees
export type Data = {
	name: string, points: { [string]: Triple }, parts: { Spec },
	body: { size: Triple, offset: Triple }?, moves: { [string]: Move }?,
}

local ArenaPiece = {}

local pieces = script.Parent.ArenaPieces

local function vector(t: Triple): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

function ArenaPiece.data(name: string): Data
	return (require :: any)(pieces:FindFirstChild(name) or error(`no set piece {name}`))
end

-- at: the piece's origin, on the ground with its front to -Z. Named points of the data (a brazier's Flame) are attachments
-- of the part Origin.
function ArenaPiece.build(name: string, at: CFrame): Model
	local data = ArenaPiece.data(name)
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
		attachment.Position = vector(xyz)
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
		part.Transparency = if spec.hidden then 1 else 0 -- comes out when the piece breaks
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
	for group, move in data.moves or {} do
		for key, value in move :: any do
			groups[group]:SetAttribute(key, if type(value) == "table" then vector(value) else value)
		end
	end
	local body = data.body
	if body then
		local plain = Instance.new("Part")
		plain.Name, plain.Size, plain.CFrame = "Body", vector(body.size), at * CFrame.new(vector(body.offset))
		plain.Transparency, plain.CastShadow, plain.Anchored, plain.CanTouch = 1, false, true, false
		plain.Parent = model
	end
	return model
end

-- Lets go of every part of a group, or of the whole piece: from now on they fall and collide.
function ArenaPiece.release(piece: Model, group: string?): { BasePart }
	local loose = {}
	for _, d in (if group then (piece :: any)[group] else piece):GetDescendants() do
		if d:IsA("BasePart") and d ~= piece.PrimaryPart and d.Name ~= "Body" then
			d.Anchored, d.CanCollide, d.CanQuery = false, true, true
			table.insert(loose, d)
		end
	end
	return loose
end

return ArenaPiece
