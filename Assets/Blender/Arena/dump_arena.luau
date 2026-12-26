-- For view_arena.py: writes every visible part of a layout as ArenaPlace builds it, with its traps and their signs, in the format of the
-- set pieces. view.sh puts a line before this file: local WHAT = { arena = "Colosseum", layout = "OldRing", set = 1, share = 0 }.
-- without: a piece to leave out, such as a ceiling. set: which of the trap sets, all of whose traps are drawn; share: how far these have moved, lit once it is above 0.
local Lab = game:GetService("ServerStorage").VoxelLab
local VoxelNet = game:GetService("ReplicatedStorage").VoxelNet
local ArenaPiece, ArenaPlace = require(Lab.ArenaPiece), require(Lab.ArenaPlace)
local ArenaSign, HazardMotion = require(VoxelNet.ArenaSign), require(VoxelNet.HazardMotion)

local definition = require(Lab.Arenas[WHAT.arena])
local layout
for _, l in definition.layouts do
	layout = if l.name == WHAT.layout then l else layout
end
local open, entrances, closed = layout.entrances[1], {}, {}
for _, e in definition.entrances do
	table.insert(if table.find(open, e.id) then entrances else closed, e)
end
local traps, ground, items = layout.traps[WHAT.set].of, table.clone(layout.ground or definition.ground), table.clone(definition.items)
for _, item in layout.items or {} do table.insert(items, item) end
for i = #items, 1, -1 do
	if items[i].piece == WHAT.without then table.remove(items, i) end
end
for _, set in layout.traps do -- where a pit is not taken the ground is shut
	for _, trap in set.of do
		if trap.plug and not table.find(traps, trap) and not table.find(ground, trap.plug) then table.insert(ground, trap.plug) end
	end
end
local folder = Instance.new("Folder"); folder.Parent = workspace
local place = ArenaPlace.build({
	arena = definition.name, layout = layout.name, title = layout.title, seed = 0, danger = 1, light = definition.light, items = items,
	obstacles = layout.obstacles, ground = ground, traps = traps, trapSet = "", entrances = entrances, closed = closed, starts = layout.starts,
	within = definition.within, edge = definition.edge or "Fence",
}, CFrame.new(), folder, { light = false })

local hazards = 0
for _, trap in traps do
	local before = #folder:GetDescendants()
	if not trap.of then
		local model = ArenaPiece.build(trap.kind, trap.at)
		for _, group in model:GetChildren() do
			local move = group:IsA("Model") and group:GetAttributes()
			if move and next(move) then
				for _, p in group:GetChildren() do
					p.CFrame = trap.at * HazardMotion.moved(move, WHAT.share) * trap.at:Inverse() * p.CFrame
					p.Transparency = if WHAT.share > 0 then 0 else p.Transparency
				end
			end
		end
		model.Parent = folder
	end
	for _, area in HazardMotion.areas(trap.kind, trap.size) do
		if trap.of and WHAT.share == 0 then break end -- what still stands shows no sign
		local sign = ArenaSign.build(area.size)
		for _, d in sign:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame = trap.at * area.at * d.CFrame
				if d.Name == "Tooth" and WHAT.share > 0 then d.Color, d.Material = HazardMotion.YELLOW, Enum.Material.Neon end
			end
		end
		sign.Parent = folder
		if trap.of then break end
	end
	hazards += #folder:GetDescendants() - before
end

local out, count, solid, lamps = {}, 0, 0, 0
for _, d in folder:GetDescendants() do
	if d:IsA("BasePart") then
		count += 1
		if d.CanCollide then solid += 1 end
		if d.Transparency < 1 then
			local shape = if d.ClassName == "WedgePart" then "Wedge" elseif d.Shape == Enum.PartType.Cylinder then "Cylinder" else "Block"
			local c, s = { d.CFrame:GetComponents() }, d.Size
			local color = d.Color
			table.insert(out, `\{ name = "{d.Name}", shape = "{shape}", size = \{ {s.X}, {s.Y}, {s.Z} \}, cf = \{ {table.concat(c, ", ")} \}, color = \{ {math.round(color.R * 255)}, {math.round(color.G * 255)}, {math.round(color.B * 255)} \}, material = "{d.Material.Name}"{if d.CastShadow then "" else ", shadow = false"} \},`)
		end
	elseif d:IsA("PointLight") or d:IsA("SpotLight") then
		lamps += 1
		local p = (d.Parent.Parent.CFrame * d.Parent.CFrame).Position
		table.insert(out, `-- LAMP {p.X} {p.Y} {p.Z} {d.Range} {d.Brightness} {d.Color.R} {d.Color.G} {d.Color.B} {if d:IsA("SpotLight") then d.Angle else 0}`)
	end
end
for _, e in definition.entrances do -- rooms in the dark: their middle, half their size
	local b = e.behind
	local a, z = e.at * Vector3.new(-b.X / 2, -0.1, 1.5), e.at * Vector3.new(b.X / 2, b.Y, b.Z)
	table.insert(out, `-- ROOM {math.min(a.X, z.X)} {a.Y} {math.min(a.Z, z.Z)} {math.max(a.X, z.X)} {z.Y} {math.max(a.Z, z.Z)}`)
end
print(`-- ARENA {definition.name}`)
print(table.concat(out, "\n"))
print(`-- COUNT {layout.name}: {count} parts, {solid} solid, {lamps} lights, {#place.solids} obstacles, {#traps} traps of {layout.traps[WHAT.set].name} ({hazards} instances)`)
