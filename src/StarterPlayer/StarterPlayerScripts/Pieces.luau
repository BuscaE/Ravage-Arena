--!strict
-- Severed parts, corpses and dropped weapons come from the engine, not in messages, and are here before the blade that made
-- them has arrived on this screen. They stay out of sight until then, so that a limb is never seen twice.

local Protocol = require(game:GetService("ReplicatedStorage"):WaitForChild("VoxelNet").Protocol)

-- wait: seconds until something that happened then, to that fighter, through that one's blow, is shown (ClientWorld.wait).
return function(folder: Instance, wait: (stamp: number, of: number?, by: number?) -> number)
	local function arrived(piece: Instance)
		local stamp: any = piece:GetAttribute(Protocol.PIECE.stamp)
		if type(stamp) ~= "number" then
			return
		end
		local seconds = wait(stamp, piece:GetAttribute(Protocol.PIECE.of) :: any, piece:GetAttribute(Protocol.PIECE.by) :: any)
		if seconds <= 0 then
			return
		end
		local hidden: { BasePart } = {}
		local function hide(d: Instance)
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
				table.insert(hidden, d)
			end
		end
		for _, d in piece:GetDescendants() do
			hide(d)
		end
		local more = piece.DescendantAdded:Connect(hide) -- its parts may still be on their way
		task.delay(seconds, function()
			more:Disconnect()
			for _, part in hidden do
				part.LocalTransparencyModifier = 0
			end
		end)
	end
	folder.ChildAdded:Connect(arrived) -- what lies there already fell long ago
end
