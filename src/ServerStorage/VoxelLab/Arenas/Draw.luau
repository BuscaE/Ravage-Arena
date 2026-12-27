--!strict
-- What drawing an arena by hand takes: things repeated round its middle or across it. For the files with definitions and layouts.

local Draw = {}

-- Everything in the list, repeated so many times round the middle. What has an id gets the number of its turn behind it.
function Draw.turned<T>(list: { T & { at: CFrame } }, times: number): { T }
	local out: { any } = {}
	for i = 1, times do
		local turn = CFrame.Angles(0, (i - 1) * 2 * math.pi / times, 0)
		for _, item in list :: { any } do
			local copy = table.clone(item)
			copy.at = turn * item.at
			copy.id = if item.id then `{item.id}{i}` else nil
			table.insert(out, copy)
		end
	end
	return out
end

-- A place on the ground, turned by so many degrees. For what stands on a plot.
function Draw.at(x: number, z: number, degrees: number?): CFrame
	return CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(degrees or 0), 0)
end

-- The same for bare places.
function Draw.round(list: { CFrame }, times: number): { CFrame }
	local out = {}
	for i = 1, times do
		for _, at in list do
			table.insert(out, CFrame.Angles(0, (i - 1) * 2 * math.pi / times, 0) * at)
		end
	end
	return out
end

-- A place so many degrees round (0 is +Z, on towards +X) and so far from the middle. turn: degrees; 0 looks at the middle.
function Draw.polar(degrees: number, radius: number, turn: number?): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0) * CFrame.new(0, 0, radius) * CFrame.Angles(0, math.rad(turn or 0), 0)
end

-- Corners of a regular ground plan, for `within`. radius: from the middle to a corner.
function Draw.ring(corners: number, radius: number): { Vector3 }
	local out = {}
	for i = 1, corners do
		local angle = (i - 1) / corners * 2 * math.pi
		out[i] = Vector3.new(math.sin(angle) * radius, 0, math.cos(angle) * radius)
	end
	return out
end

-- Corners of a rectangle round the middle, for `within`.
function Draw.hall(width: number, length: number): { Vector3 }
	local x, z = width / 2, length / 2
	return { Vector3.new(-x, 0, -z), Vector3.new(x, 0, -z), Vector3.new(x, 0, z), Vector3.new(-x, 0, z) }
end

return Draw
