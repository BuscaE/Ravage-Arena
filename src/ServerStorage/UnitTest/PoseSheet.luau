-- Prints posed bodies for tools/poses/sheet.py, which draws them: how a pose looks without Studio. Not a case itself.
--   local sheet = require(ServerStorage.UnitTest.PoseSheet).new()
--   sheet:add("label", kit, state, { weapon = "RavagerFists", move = "Maul", limb = "RightArm" })
local Core = game:GetService("ReplicatedStorage").VoxelCore
local Pose = require(Core.Pose)
local Weapons = require(Core.Weapons)

local PoseSheet = {}
PoseSheet.__index = PoseSheet

function PoseSheet.new()
	return setmetatable({ bodies = {} }, PoseSheet)
end

function PoseSheet:body(kit)
	local b = self.bodies[kit]
	if not b then
		local grid, rig = kit.build(1, 0.3, 100)
		b = { grid = grid, rig = rig, center = Pose.center(grid.sx, grid.sz, grid.voxelSize), skin = {} }
		for _, idx in grid:occupied() do
			for _, offset in grid.offsets do
				if not grid:isOccupied(idx + offset) then
					table.insert(b.skin, idx)
					break
				end
			end
		end
		self.bodies[kit] = b
	end
	return b
end

function PoseSheet:rest(kit, frame)
	return Pose.rest(frame or CFrame.identity, self:body(kit).rig.supports)
end

local function colorOf(grid, idx)
	local look = grid.look
	local paint = look and look.palette[buffer.readu8(grid.paint, idx)]
	local c = if paint then paint.color else Color3.new(0.6, 0.6, 0.6)
	return math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255)
end

-- One picture; several bodies are drawn into the same one when `more` lists further { kit, state } pairs.
function PoseSheet:add(label, kit, state, strike, more)
	print("F " .. label)
	local list = { { kit, state } }
	for _, other in more or {} do table.insert(list, other) end
	for _, pair in list do
		local b = self:body(pair[1])
		local corner, poses, grips = Pose.solve(pair[1], b.rig, b.center, pair[2])
		for _, idx in b.skin do
			local p = corner * (poses[buffer.readu8(b.grid.bone, idx)] * b.grid:center(idx))
			print(string.format("V %.2f %.2f %.2f %.2f %d %d %d", p.X, p.Y, p.Z, b.grid.voxelSize, colorOf(b.grid, idx)))
		end
		if strike and pair == list[1] then
			local limb = pair[1].limbs[strike.limb]
			local grip = corner * poses[limb.tail or limb.lower] * CFrame.new(limb.tip * pair[1].unit) * grips[strike.limb]
			for _, box in Weapons.boxes(Weapons.get(strike.weapon), strike.move) do
				for _, x in { -0.5, 0.5 } do for _, y in { -0.5, 0.5 } do for _, z in { -0.5, 0.5 } do
					local p = grip * box.offset * (box.size * Vector3.new(x, y, z))
					print(string.format("B %.2f %.2f %.2f", p.X, p.Y, p.Z))
				end end end
			end
		end
	end
end

return PoseSheet
