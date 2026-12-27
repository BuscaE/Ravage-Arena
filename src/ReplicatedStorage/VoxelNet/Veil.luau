--!strict
-- Which pieces of the arena (pillars, barricades, braziers) stand between the lens and the fight, and how far each is
-- see-through by now. Only the eye of one player: nothing about the piece itself changes. Pure.
--
-- Bodies are another matter: whoever stands between the lens and the player may be about to strike, so only that part of a
-- body clears which covers the player, as if there were a window in it. Arms and head beside it stay solid.

-- What a piece fills, as a box.
export type Box = { at: CFrame, size: Vector3 }
export type Veil = { amount: number, hold: number }
-- What is to be seen through bodies, as somebody at the eye sees it: `along` to the middle of the player, `far` studs away,
-- `right` and `up` across that. ahead: the same way, but level, and how many studs that are.
export type Window = { eye: Vector3, along: Vector3, right: Vector3, up: Vector3, far: number, ahead: Vector3, level: number }

local Veil = {}

Veil.TAG = "ArenaCover" -- CollectionService: models that may become see-through. Walls do not, the camera stays inside them
Veil.CLEAR = 0.75 -- transparency of a piece that is in the way
Veil.AROUND = 6 -- studs around the body that are always to be seen: a blade's length and whoever it can reach
Veil.FAR = 25 -- studs to an opponent who counts as near

-- What shines by itself is a blot in the picture when it is close to the lens, whether it hides anything or not, and even at a
-- twentieth of its strength. Studs from the lens within which it is gone, and from which on it is as it is.
local BLOT, SHINES = 10, 13
local IN, OUT = 0.15, 0.3 -- seconds until it is see-through, and solid again
local HOLD = 0.15 -- seconds that it stays so after it was last in the way: an edge would flicker with every step
local AIR = 0.3 -- studs a sight line keeps from a piece

Veil.MIDDLE = Vector3.new(0, 2.8, 0) -- from the ground under a player to the middle of the body
-- Transparency of what covers the player, of what is close beside them, and of what is so near to the lens that it is only a
-- wall in front of everything. That much lies in as many layers as there are plates: any colour left would add up to a fog.
Veil.BODY, Veil.RIM, Veil.GONE = 0.95, 0.5, 1
Veil.AT = 5 -- studs from the lens within which everything goes, wherever in the picture it is
local WIDE, HIGH = 1.1, 2.4 -- studs from the middle of the player to the side and to the crown
local BESIDE, OVER = 2.6, 3.8 -- the same to the rim of the window
-- A giant hides more than the player: from between its legs nothing would be seen of the arena ahead, where the next one comes
-- from. With every ROOM studs that a body is taller than TALL the window is as large once more.
local TALL, ROOM, WIDEST = 11.5, 2.5, 3.2
local BEFORE = 0.6 -- studs in front of the player within which nothing clears: a claw that has them is to be seen

local RING: { Vector3 } = {}
for i = 0, 7 do
	local a = i * math.pi / 4
	table.insert(RING, Vector3.new(math.cos(a), 0, math.sin(a)) * Veil.AROUND)
end

function Veil.new(): Veil
	return { amount = 0, hold = 0 }
end

-- Does the straight way between two points go through the box?
function Veil.between(box: Box, from: Vector3, to: Vector3): boolean
	local a, b = box.at:PointToObjectSpace(from), box.at:PointToObjectSpace(to)
	local way, half = b - a, box.size / 2 + Vector3.one * AIR
	local enter, leave = 0, 1
	for _, axis in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis } do
		local p, d, h = a:Dot(axis), way:Dot(axis), half:Dot(axis)
		if math.abs(d) < 1e-6 then
			if math.abs(p) > h then
				return false
			end
		else
			local s, t = (-h - p) / d, (h - p) / d
			enter = math.max(enter, math.min(s, t))
			leave = math.min(leave, math.max(s, t))
		end
	end
	return enter <= leave
end

-- Is the piece in the way? body, foe: the middle of the own body, and of the nearest opponent.
function Veil.covers(box: Box, lens: Vector3, body: Vector3, foe: Vector3?): boolean
	if Veil.between(box, lens, body) then
		return true
	end
	for _, offset in RING do
		if Veil.between(box, lens, body + offset) then
			return true
		end
	end
	-- An opponent farther off, but not one whom the piece hides from the body itself: behind a pillar one is hidden.
	return foe ~= nil and (foe - body).Magnitude < Veil.FAR and Veil.between(box, lens, foe) and not Veil.between(box, body, foe)
end

-- How see-through something that shines has to be only because it is so close to the lens: 0 to GONE.
function Veil.glares(box: Box, lens: Vector3): number
	local gap = (box.at:PointToObjectSpace(lens):Abs() - box.size / 2):Max(Vector3.zero).Magnitude
	return Veil.GONE * math.clamp((SHINES - gap) / (SHINES - BLOT), 0, 1)
end

-- Where the feet of a body are (Pose.State): it may fly or fall, and its frame is on the ground then, or somewhere under it.
function Veil.stands(state: { frame: CFrame, air: number }): Vector3
	return state.frame.Position + Vector3.yAxis * math.max(0, state.air)
end

-- stands: the feet of the player.
function Veil.window(eye: Vector3, stands: Vector3): Window?
	local way = stands + Veil.MIDDLE - eye
	local side = way:Cross(Vector3.yAxis)
	if side.Magnitude < 1e-3 then
		return nil
	end
	local flat = way * Vector3.new(1, 0, 1)
	return { eye = eye, along = way.Unit, right = side.Unit, up = side:Cross(way).Unit, far = way.Magnitude, ahead = flat.Unit, level = flat.Magnitude }
end

-- The same window in the space of a bone. All parts of a bone stand straight in it, so this is done once for all of them.
function Veil.into(window: Window, frame: CFrame): Window
	return {
		eye = frame:PointToObjectSpace(window.eye), along = frame:VectorToObjectSpace(window.along),
		right = frame:VectorToObjectSpace(window.right), up = frame:VectorToObjectSpace(window.up), far = window.far,
		ahead = frame:VectorToObjectSpace(window.ahead), level = window.level,
	}
end

-- How far a box of this half size, straight in the space of the axis, reaches along it from its middle.
local function reach(axis: Vector3, half: Vector3): number
	return math.abs(axis.X) * half.X + math.abs(axis.Y) * half.Y + math.abs(axis.Z) * half.Z
end

-- How many times as large the window in a body of this height is as in one like the player's.
function Veil.wide(tall: number): number
	return math.clamp(1 + (tall - TALL) / ROOM, 1, WIDEST)
end

-- How see-through a box that stands straight in the space of the window has to be: BODY if it covers the player, RIM if it is
-- close beside them, GONE if it is right before the lens, else 0. From the eye the box and the window are two rectangles; the
-- nearer the box, the smaller the window. wide: see above.
function Veil.through(window: Window, at: Vector3, size: Vector3, wide: number): number
	local to, half = at - window.eye, size / 2
	if (to:Abs() - half):Max(Vector3.zero).Magnitude < Veil.AT then
		return Veil.GONE
	end
	local depth, deep = to:Dot(window.along), reach(window.along, half)
	if depth + deep < 0 or depth - deep > window.far - BEFORE then
		return 0
	end
	-- The lens looks down: the chest of a giant who stands before the player is nearer to it than they are, and hides nothing.
	if to:Dot(window.ahead) - reach(window.ahead, half) > window.level - BEFORE then
		return 0
	end
	local share = math.clamp(depth / window.far, 0, 1) * wide
	local across = math.abs(to:Dot(window.right)) - reach(window.right, half)
	if across > BESIDE * share then
		return 0
	end
	local upward = math.abs(to:Dot(window.up)) - reach(window.up, half)
	if upward > OVER * share then
		return 0
	end
	return if across < WIDE * share and upward < HIGH * share then Veil.BODY else Veil.RIM
end

-- One frame on; returns how see-through it is, 0 to CLEAR.
function Veil.step(self: Veil, covers: boolean, dt: number): number
	self.hold = if covers then HOLD else self.hold - dt
	local goal = if self.hold > 0 then Veil.CLEAR else 0
	local far = Veil.CLEAR * dt / (if goal > 0 then IN else OUT)
	self.amount += math.clamp(goal - self.amount, -far, far)
	return self.amount
end

return Veil
