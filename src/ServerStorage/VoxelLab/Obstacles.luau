--!strict
-- World geometry against weapons and against contacts. Only solid parts (CanCollide) and terrain count; the caller
-- excludes fighters, fragments, dropped weapons and anything else that must not act as a wall. With a collision group,
-- parts that this group passes through (player capsules) are not walls either.

local Obstacles = {}

local FLOOR = 0.7 -- a surface whose normal points this far up is ground: a blade grazing it carries on

local function cast(from: Vector3, to: Vector3, exclude: { Instance }, group: string?): RaycastResult?
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	if group then
		params.CollisionGroup = group
	end
	return workspace:Raycast(from, to - from, params)
end

-- Where the weapon, held at `grip`, is inside a wall: the point its line from grip to tip enters one, else nil.
function Obstacles.wallAt(grip: CFrame, box: { size: Vector3, offset: CFrame }, exclude: { Instance }, group: string?): Vector3?
	local tip = (grip * box.offset * CFrame.new(0, 0, -box.size.Z / 2)).Position
	local hit = cast(grip.Position, tip, exclude, group)
	return if hit and hit.Normal.Y < FLOOR then hit.Position else nil
end

-- Where a path first meets anything solid, the ground included.
function Obstacles.hit(from: Vector3, to: Vector3, exclude: { Instance }, group: string?): Vector3?
	local hit = cast(from, to, exclude, group)
	return if hit then hit.Position else nil
end

-- Which way the first solid surface on a path looks; nil: there is none, or the path begins inside of one.
function Obstacles.normal(from: Vector3, to: Vector3, exclude: { Instance }, group: string?): Vector3?
	local hit = cast(from, to, exclude, group)
	return if hit then hit.Normal else nil
end

-- Is there nothing solid between the two points? Cast both ways, because a ray does not report a part it starts in.
function Obstacles.visible(from: Vector3, to: Vector3, exclude: { Instance }, group: string?): boolean
	return cast(from, to, exclude, group) == nil and cast(to, from, exclude, group) == nil
end

return Obstacles
