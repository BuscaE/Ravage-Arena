-- For view_arena.py: writes every visible part of the arena as ArenaPlace builds it, in the format of the set pieces..
local Lab = game:GetService("ServerStorage").VoxelLab
local ArenaPlace = require(Lab.ArenaPlace)
local folder = Instance.new("Folder"); folder.Parent = workspace
local configuration = require(Lab.Arenas.Configure).of(require(Lab.Arenas.Colosseum)) -- another layout: its name as second argument
local place = ArenaPlace.build(configuration, CFrame.new(), folder, { light = false })
local out, count, solid, emit = {}, 0, 0, 0
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") then
		count += 1
		if d.CanCollide then solid += 1 end
		if d.Transparency < 1 then
			local shape = if d.ClassName == "WedgePart" then "Wedge" elseif d.Shape == Enum.PartType.Cylinder then "Cylinder" else "Block"
			local c, s = { d.CFrame:GetComponents() }, d.Size
			local color = d.Color
			table.insert(out, `\{ name = "{d.Name}", shape = "{shape}", size = \{ {s.X}, {s.Y}, {s.Z} \}, cf = \{ {table.concat(c, ", ")} \}, color = \{ {math.round(color.R * 255)}, {math.round(color.G * 255)}, {math.round(color.B * 255)} \}, material = "{d.Material.Name}" \},`)
		end
	elseif d:IsA("PointLight") then
		emit += 1
		local p = (d.Parent.Parent.CFrame * d.Parent.CFrame).Position
		table.insert(out, `-- LAMP {p.X} {p.Y} {p.Z}`)
	end
end
print(table.concat(out, "\n"))
print(`-- COUNT {count} parts, {solid} solid, {emit} lights, {#place.solids} solids to go round`)
