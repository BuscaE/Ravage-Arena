--!strict
-- The sign of danger, the same in every arena so that it has to be learned once: a jaw, a border of saw teeth round the place
-- that bites, their points inwards. At rest it is soot, so that the place is known before anything happens; it is lit in signal
-- yellow only while something is coming or there (HazardMotion.sign says when and how brightly). Four plates grow from the rim to the
-- middle in the meantime and meet when it strikes: the clock.
--
-- Yellow, because it is far from open flesh in every light (CIEDE2000 49) and from sand, concrete, steel and rock (30 to 65).

local ArenaSign = {}

ArenaSign.YELLOW, ArenaSign.SOOT = Color3.fromRGB(255, 236, 40), Color3.fromRGB(30, 27, 30)
local TOOTH, DEEP = 2.6, 1.2 -- studs of rim for each tooth, and from the rim to its point
local THICK, LIFT = 0.08, 0.13 -- and how high its upper face lies: above everything that is painted on the ground

local function flat(part: BasePart, name: string, size: Vector3, at: CFrame, parent: Instance)
	part.Name, part.Size, part.CFrame, part.Color, part.Material = name, size, at, ArenaSign.SOOT, Enum.Material.SmoothPlastic
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Parent = parent
end

-- size: of the danger's box; only its ground counts. The model lies in the middle of it, at rest.
function ArenaSign.build(size: Vector3): Model
	local model, teeth, fill = Instance.new("Model"), Instance.new("Model"), Instance.new("Model")
	model.Name, teeth.Name, fill.Name = "Sign", "Teeth", "Fill"
	local middle = Instance.new("Part")
	flat(middle, "Middle", Vector3.one * 0.1, CFrame.new(), model)
	middle.Transparency = 1
	model.PrimaryPart = middle
	for side = 0, 3 do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		local long, far = if side % 2 == 0 then size.X else size.Z, (if side % 2 == 0 then size.Z else size.X) / 2
		local count = math.max(1, math.round(long / TOOTH))
		local base, deep = long / count, math.min(DEEP, far)
		for k = 1, count do
			-- A wedge on its side: its right angle on the rim, X up, Y inwards, Z along the rim.
			local at = turn * CFrame.fromMatrix(Vector3.new((k - 0.5) * base - long / 2, LIFT - THICK / 2, deep / 2 - far), Vector3.yAxis, Vector3.zAxis, Vector3.xAxis)
			flat(Instance.new("WedgePart"), "Tooth", Vector3.new(THICK, deep, base), at, teeth)
		end
		local plate = Instance.new("Part")
		flat(plate, `Plate{side + 1}`, Vector3.new(long, 0.05, 0.05), turn * CFrame.new(0, LIFT - 0.05, 0.025 - far), fill)
		plate.Transparency = 1
	end
	teeth.Parent, fill.Parent = model, model
	return model
end

return ArenaSign
