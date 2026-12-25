--!strict
-- Studio measurement: what there is to replicate, counted in whichever datamodel asks. The difference between a quiet
-- session and a fought-over one is what fragments, corpses and dropped weapons cost.

return function(): string
	local combat = workspace:FindFirstChild("Combat")
	local all, parts, loose, moving = 0, 0, 0, 0
	for _, d in if combat then combat:GetDescendants() else {} do
		all += 1
		if d:IsA("BasePart") then
			parts += 1
			if not d.Anchored then
				loose += 1
				moving += if d.AssemblyLinearVelocity.Magnitude > 0.5 then 1 else 0
			end
		end
	end
	local view = workspace:FindFirstChild("CombatView") -- the client's own drawing
	local other = 0
	for _, d in workspace:GetDescendants() do
		if d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Camera") and not (combat and d:IsDescendantOf(combat)) and not (view and d:IsDescendantOf(view)) then
			other += 1
		end
	end
	return `Combat {all} instances, {parts} parts, {loose} unanchored, {moving} moving; {other} parts elsewhere`
end
