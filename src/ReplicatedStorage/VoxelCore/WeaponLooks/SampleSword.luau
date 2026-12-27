-- Written by hand, to try out how a weapon gets another look; no player can have it. The Longsword with a blade of another
-- colour. Goes when the first look of the collection is there.
local parts = {}
for i, part in require(script.Parent.Parent.WeaponModels.Longsword).parts do
	local copy = table.clone(part)
	if part.cf[3] < -0.8 then
		copy.color = { 52, 196, 186 }
	end
	parts[i] = copy
end
return { id = "SampleSword", weapon = "Longsword", parts = parts }
