--!strict
-- What the server answers to a developer's command (VoxelLab/Shop/Developer), as a line in the own chat window. Nobody else gets it.

local TextChatService = game:GetService("TextChatService")
local Protocol = require(game:GetService("ReplicatedStorage"):WaitForChild("VoxelNet"):WaitForChild("Protocol")) :: any

local remote = game:GetService("ReplicatedStorage"):WaitForChild(Protocol.FOLDER):WaitForChild("Developer") :: RemoteEvent
remote.OnClientEvent:Connect(function(line: string)
	local channel = TextChatService:WaitForChild("TextChannels"):WaitForChild("RBXSystem") :: TextChannel
	channel:DisplaySystemMessage(line)
end)
