--!strict
-- A danger as something that stands in the arena: its set piece, its sign on the ground, and what is solid of it. The server
-- never moves any of this. It writes on the model what HazardMotion needs, and the clients move and light it (HazardView).
--
-- The piece is the one of its name in ArenaPieces, the sign comes from ArenaSign. Where there is none yet, plain boxes stand in.

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Trap = require(script.Parent.Trap)
local Lab = script.Parent.Parent
local ArenaPiece = require(Lab.ArenaPiece)

export type Site = { model: Model, sign: Model?, solids: { Part } }

local Site = {}

local IRON, STONE, DARK = Color3.fromRGB(92, 94, 104), Color3.fromRGB(120, 112, 110), Color3.fromRGB(44, 40, 44)

local function box(name: string, size: Vector3, at: CFrame, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, at, color, Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = parent
	return p
end

local function group(model: Model, name: string, move: HazardMotion.Move?): Model
	local g = (model:FindFirstChild(name) or Instance.new("Model")) :: Model
	g.Name, g.Parent = name, model
	for key, value in (move or {}) :: { [string]: any } do
		g:SetAttribute(key, value)
	end
	return g
end

-- What stands there as long as there is no set piece for it.
local PLAIN: { [string]: (model: Model, at: CFrame, size: Vector3) -> () } = {
	Spikes = function(model, at, size)
		local spike = HazardMotion.SPIKE
		box("Bed", Vector3.new(size.X, 0.1, size.Z), at * CFrame.new(0, 0.02, 0), DARK, model)
		local points = group(model, "Spikes", { by = Vector3.new(0, spike.height, 0) })
		for _, foot in HazardMotion.spikes(size) do
			local low = at * CFrame.new(foot - Vector3.yAxis * spike.height)
			for i, share in { 0.55, 0.45 } do -- a thick half and a thin one
				local length = spike.height * share
				local wide = if i == 1 then spike.thick * 0.85 else spike.thick * 0.45
				box("Spike", Vector3.new(wide, length, wide), low * CFrame.new(0, if i == 1 then length / 2 else spike.height - length / 2, 0), IRON, points)
			end
		end
	end,
	FallingPillar = function(model, at, size)
		local falls = group(model, "Falls", { about = Vector3.new(0, 0, -size.Z / 2), axis = -Vector3.xAxis, turn = 90 })
		box("Shaft", size, at * CFrame.new(0, size.Y / 2, 0), STONE, falls)
		box("Head", Vector3.new(size.X + 0.6, 1.4, size.Z + 0.6), at * CFrame.new(0, size.Y - 0.7, 0), IRON, falls)
		local rubble, lies = group(model, "Rubble"), HazardMotion.areas("FallingPillar", size, 0)[1]
		for i = 1, 10 do -- lumps along the way it fell, always the same
			local across, along = (i * 0.618) % 1 - 0.5, (i - 0.5) / 10 - 0.5
			local high = 0.7 + 0.5 * ((i * 0.382) % 1)
			box("Lump", Vector3.new(size.X * 0.55, high, size.Y * 0.16), at * lies.at * CFrame.new(across * size.X * 0.45, high / 2, along * size.Y * 0.92) * CFrame.Angles(0, across, 0), STONE, rubble)
		end
	end,
}

local function pieceOf(trap: Trap.Trap): Model
	local kind = trap.kind.name
	local data = Lab.ArenaPieces:FindFirstChild(kind)
	if data then
		local model = ArenaPiece.build(kind, trap.at)
		for name, move in (require :: any)(data).moves or {} do
			local own: { [string]: any } = {} -- the data give vectors as lists
			for key, value in move do
				own[key] = if type(value) == "table" then Vector3.new(value[1], value[2], value[3]) else value
			end
			group(model, name, own :: any)
		end
		return model
	end
	local model = Instance.new("Model")
	model.Name = kind
	local origin = box("Origin", Vector3.one * 0.1, trap.at, DARK, model)
	origin.Transparency = 1
	model.PrimaryPart = origin
	local plain = PLAIN[kind]
	if plain then
		plain(model, trap.at, trap.size)
	end
	return model
end

-- The jaw: teeth round the danger, and a plate that the clients let grow from the rim to the middle.
local function signOf(trap: Trap.Trap): Model
	local area = trap:areas()[1]
	local made = Lab:FindFirstChild("ArenaSign")
	local sign: Model
	if made then
		sign = (require :: any)(made).build(area.size)
		sign:PivotTo(area.at)
	else
		sign = Instance.new("Model")
		local origin = box("Origin", Vector3.one * 0.1, area.at, DARK, sign)
		origin.Transparency = 1
		sign.PrimaryPart = origin
		local teeth, fill = group(sign, "Teeth"), group(sign, "Fill")
		for _, side in HazardMotion.rim(area.size, 0.3) do
			box("Tooth", side.size, area.at * side.at, HazardMotion.SOOT, teeth)
		end
		for _ = 1, 4 do
			box("Plate", Vector3.one * 0.05, area.at, HazardMotion.SOOT, fill).Transparency = 1
		end
	end
	sign.Name = "Sign"
	sign:SetAttribute("Size", area.size)
	return sign
end

-- Writes down where it is in its life. Call after every change.
function Site.write(site: Site, trap: Trap.Trap)
	local model = site.model
	if trap.heading and trap.began and not site.sign then
		local sign = signOf(trap) -- only now it is known where
		sign.Parent, site.sign = model, sign
	end
	model:SetAttribute("Heading", trap.heading)
	model:SetAttribute("Strength", trap.strength)
	model:SetAttribute("Gone", trap.gone and not trap.began)
	model:SetAttribute("Since", trap.began)
	for _, p in site.solids do
		p:Destroy()
	end
	table.clear(site.solids)
	local solid = trap.kind.solid
	for _, area in if solid and not (trap.gone and not trap.began) then solid(trap) else {} do
		local p = box("Solid", area.size, trap.at * area.at * CFrame.new(0, area.size.Y / 2, 0), DARK, model)
		p.Transparency, p.CastShadow, p.CanCollide, p.CanQuery = 1, false, true, true
		table.insert(site.solids, p)
	end
end

function Site.build(trap: Trap.Trap, parent: Instance): Site
	local model = pieceOf(trap)
	local site: Site = { model = model, sign = nil, solids = {} }
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery = false, false -- plain boxes stand for it
		end
	end
	model:SetAttribute("Id", trap.id)
	model:SetAttribute("Kind", trap.kind.name)
	model:SetAttribute("Size", trap.size)
	for state, seconds in trap.times :: any do
		model:SetAttribute(state, seconds)
	end
	if trap.when ~= "Struck" then
		local sign = signOf(trap)
		sign.Parent, site.sign = model, sign
	end
	Site.write(site, trap)
	model:AddTag(HazardMotion.TAG)
	model.Parent = parent
	return site
end

return Site
