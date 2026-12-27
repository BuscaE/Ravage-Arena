--!strict
-- Severed parts, corpses and dropped weapons come from the engine, not in messages. Those that are here before the blade
-- that made them has arrived on this screen stay out of sight until then, so that a limb is never seen twice; and none is
-- shown before all of its parts are here. Until then ClientWorld draws what they were a part of (Remains).

local Protocol = require(game:GetService("ReplicatedStorage"):WaitForChild("VoxelNet").Protocol)

local PATIENCE = 0.5 -- seconds a piece may stay incomplete: another blow may have taken some of its parts meanwhile

export type World = {
	-- seconds until something that happened then, to that fighter, through that one's blow, is shown
	wait: (stamp: number, of: number?, by: number?) -> number,
	arrived: (stamp: number, of: number?, weapon: boolean) -> (), -- it is complete, and in sight from now on
	lies: ((piece: Instance) -> ())?, -- the same, for those too that nobody waited for
	dress: ((piece: Instance) -> ())?, -- it is in sight, so what its body wore can be hung on it
}

return function(folder: Instance, world: World)
	local function inSight(piece: Instance)
		if world.lies then
			world.lies(piece)
		end
		if world.dress then
			world.dress(piece)
		end
	end
	local function added(piece: Instance)
		local function told(name: string): any
			return piece:GetAttribute(name)
		end
		local stamp, of = told(Protocol.PIECE.stamp), told(Protocol.PIECE.of)
		if type(stamp) ~= "number" then
			return
		end
		local parts = told(Protocol.PIECE.parts)
		local function complete(): boolean
			local here = 0
			for _, child in piece:GetChildren() do
				here += if child:IsA("BasePart") then 1 else 0
			end
			return here >= (parts or 1)
		end
		local seconds = world.wait(stamp, of, told(Protocol.PIECE.by))
		if seconds <= 0 and complete() then
			world.arrived(stamp, of, parts == nil)
			inSight(piece)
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
		local due, shown = seconds <= 0, false
		local more: RBXScriptConnection
		local function show()
			if not shown then
				shown = true
				more:Disconnect()
				for _, part in hidden do
					part.LocalTransparencyModifier = 0
				end
				world.arrived(stamp, of, parts == nil)
				inSight(piece)
			end
		end
		more = piece.DescendantAdded:Connect(function(d: Instance)
			hide(d)
			if due and complete() then
				show()
			end
		end)
		task.delay(math.max(0, seconds), function()
			due = true
			if complete() then
				show()
			else
				task.delay(PATIENCE, show)
			end
		end)
	end
	folder.ChildAdded:Connect(added)
	for _, piece in folder:GetChildren() do -- what lies there already fell long ago
		inSight(piece)
	end
end
