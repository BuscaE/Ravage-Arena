-- For view_arena.py: writes every visible part of a layout as ArenaPlace builds it, with its traps and their signs, in the format of the
-- set pieces. view.sh puts a line before this file: local WHAT = { arena = "Colosseum", layout = "OldRing", set = 1, share = 0 }.
-- without: a piece to leave out, such as a ceiling. set: which of the trap sets, all of whose traps are drawn; share: how far these have moved, lit once it is above 0.
-- doors: how far all doors stand open, 0 to 1. seed: above 0: what the game draws from it, at that danger, instead of the set.
local Lab = game:GetService("ServerStorage").VoxelLab
local VoxelNet = game:GetService("ReplicatedStorage").VoxelNet
local ArenaPiece, ArenaPlace = require(Lab.ArenaPiece), require(Lab.ArenaPlace)
local Configure = require(Lab.Arenas.Configure)
local ArenaSign, GateMotion, HazardMotion = require(VoxelNet.ArenaSign), require(VoxelNet.GateMotion), require(VoxelNet.HazardMotion)

local definition = require(Lab.Arenas[WHAT.arena])
local layout
for _, l in definition.layouts do
	layout = if l.name == WHAT.layout then l else layout
end
local drawn = if WHAT.seed > 0 then Configure.pick(definition, WHAT.seed, {}, { danger = WHAT.danger, entrances = 2, largest = 3, layout = layout.name }) else nil
local open, entrances, closed = layout.entrances[1], {}, {}
if drawn then
	open = {}
	for i, e in drawn.entrances do open[i] = e.id end
end
for _, e in definition.entrances do
	table.insert(if table.find(open, e.id) then entrances else closed, e)
end
local traps, ground, items = if drawn then drawn.traps else layout.traps[WHAT.set].of, table.clone(layout.ground or definition.ground), table.clone(definition.items)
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
	obstacles = (drawn or Configure.of(definition, layout.name)).obstacles, ground = ground, traps = traps, trapSet = "", entrances = entrances, closed = closed, starts = layout.starts,
	within = definition.within, edge = definition.edge or "Fence",
}, CFrame.new(), folder, { light = false })

-- Moves the groups of a piece that stands at `at` as far as said.
local function move(model, at, share)
	for _, group in model:GetChildren() do
		local by = group:IsA("Model") and (if next(group:GetAttributes()) then group:GetAttributes() elseif group.Name == "Grille" then { by = Vector3.yAxis * GateMotion.LIFT } else nil)
		if by then
			for _, p in group:GetChildren() do
				p.CFrame = at * HazardMotion.moved(by, share) * at:Inverse() * p.CFrame
			end
		end
	end
end
for _, gate in place.gates do
	move(gate.model, gate.frame, WHAT.doors)
end

local hazards = 0
for _, trap in traps do
	local before = #folder:GetDescendants()
	if not trap.of then
		local model = ArenaPiece.build(trap.kind, trap.at)
		move(model, trap.at, WHAT.share)
		for _, group in model:GetChildren() do
			for _, p in if WHAT.share > 0 and group:IsA("Model") and next(group:GetAttributes()) then group:GetChildren() else {} do
				p.Transparency = 0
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
print(`-- COUNT {layout.name}: {count} parts, {solid} solid, {lamps} lights, {#place.solids} obstacles, {#traps} traps of {if drawn then `{drawn.trapSet}; {table.concat(drawn.props, " ")}` else layout.traps[WHAT.set].name} ({hazards} instances)`)
