--!strict
-- A pillar that heavy blows bring down. It cracks, leans, and falls away from the blow over the nearest of its four edges, onto
-- whoever stands there. It breaks as it lands: from then on it is low rubble that feet walk over, until the arena is cleaned.

local HazardMotion = require(game:GetService("ReplicatedStorage").VoxelNet.HazardMotion)
local Trap = require(script.Parent.Parent.Trap)

-- As a hammer, only that nobody could lift it: it crushes a man where it meets him, and into a giant it breaks a hole.
local STONE = {
	id = "FallingPillar", kind = "Blunt", damage = 100, minSpeed = 8, mass = 40, impulse = 0.5, stagger = 1, shove = 6,
	impact = { window = 0.05, core = 1.7, reach = 2.8, cost = 420, most = 8, limit = 10 },
}
local FROM = 0.3 -- share of its way after which it can meet somebody
local RUBBLE = 1.2 -- studs high, less than a step
local FLAT = Vector3.new(1, 0, 1)

-- Over the front edge of its foot.
local function over(size: Vector3): HazardMotion.Move
	return { about = Vector3.new(0, 0, -size.Z / 2), axis = -Vector3.xAxis, turn = 90 }
end

-- Studs from a point to the standing pillar.
local function gap(trap: Trap.Trap, point: Vector3): number
	local p, size = trap.at:PointToObjectSpace(point), trap.size
	return Vector3.new(math.max(0, math.abs(p.X) - size.X / 2), math.max(0, p.Y - size.Y, -p.Y), math.max(0, math.abs(p.Z) - size.Z / 2)).Magnitude
end

-- Is there another danger on that ground? Of a pillar that still stands only its foot counts.
local function crowded(area: HazardMotion.Area, trap: Trap.Trap, others: { Trap.Trap }): boolean
	for _, other in others do
		if other ~= trap and not other.gone then
			local stands = other.when == "Struck" and not other.began
			for _, own in if stands then { { at = other.at, size = other.size } } else other:areas() do
				if Trap.overlap(area, own) then
					return true
				end
			end
		end
	end
	return false
end

-- The heading that goes away from the blow; if there is another danger, the next best that does not go back over whoever struck.
local function headingFor(trap: Trap.Trap, away: Vector3, others: { Trap.Trap }): number
	local best, most = 0, -math.huge
	for _, heading in { 0, 90, 180, 270 } do
		local area = HazardMotion.areas("FallingPillar", trap.size, heading)[1]
		area.at = trap.at * area.at
		local way = ((area.at.Position - trap.at.Position) * FLAT).Unit
		local worth = way:Dot(away) - (if crowded(area, trap, others) then 0.9 else 0)
		if worth > most + 1e-6 then
			best, most = heading, worth
		end
	end
	return best
end

local FallingPillar: Trap.Kind = {
	name = "FallingPillar", when = "Struck", idle = 0, deadly = 1, once = true,
	-- heavy: power of a blow that counts whole (a weapon of heft 0.65 or more). holds: how many of those it stands. quake: studs at
	-- which a shaking ground harms it.
	set = { heavy = 0.75, holds = 2, light = 0.08, quake = 7 },
	times = { Warning = 1.1, Activation = 1.25, Active = 0.25, Deactivation = HazardMotion.EVER, Cooldown = 0 },
	struck = function(trap: Trap.Trap, blow: Trap.Blow, io: Trap.Io): boolean
		local quake = blow.kind == "Quake"
		if trap.began or trap.gone or not (quake or blow.kind == "Wall") or gap(trap, blow.point) > (if quake then trap.set.quake * blow.power else 0.6) then
			return false
		end
		-- A blow that makes the ground shake is one of a giant or of a hammer at its full size.
		trap.strength -= if quake then 1 elseif blow.power >= trap.set.heavy then 1 / trap.set.holds else blow.power * trap.set.light
		if trap.strength > 1e-6 then
			return false
		end
		local away = (if quake then trap.at.Position - blow.point else blow.direction) * FLAT
		if away.Magnitude < 0.05 then
			away = (trap.at.Position - blow.point) * FLAT
		end
		trap.heading = headingFor(trap, if away.Magnitude > 0.05 then away.Unit else trap.at.LookVector, io.others)
		return true
	end,
	-- Not before it has leaned so far that somebody could be under it.
	step = function(trap: Trap.Trap, io: Trap.Io)
		if trap.stop or trap.state ~= "Activation" or trap:share(io.now) < FROM then
			return
		end
		local size, times, starts = trap.size, trap.times, io.now - (trap.began :: number)
		local turn = trap.at * CFrame.Angles(0, math.rad(trap.heading or 0), 0)
		trap.stop = io.strike({
			what = "FallingPillar", profile = STONE, by = trap.by,
			time = math.max(0.02, times.Warning + times.Activation - starts),
			boxes = { { size = Vector3.new(size.X, size.Z, size.Y), offset = CFrame.new(0, size.Y / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0) } },
			at = function(t: number): CFrame
				return turn * HazardMotion.moved(over(size), HazardMotion.share("FallingPillar", times, math.min(starts + t, times.Warning + times.Activation)))
			end,
		})
	end,
	-- Where it is going to lie, nothing else begins any more.
	enter = function(trap: Trap.Trap, state: Trap.State, io: Trap.Io)
		if state == "Warning" then
			local lies = trap:areas()[1]
			for _, other in io.others do
				for _, own in if other ~= trap and other.when ~= "Struck" then other:areas() else {} do
					other.under = if Trap.overlap(lies, own) then trap else other.under
				end
			end
		end
	end,
	-- Standing, falling, lying: the shaft, nothing, the rubble from its foot to its head. Later the foot alone.
	solid = function(trap: Trap.Trap): { HazardMotion.Area }
		local size = trap.size
		if trap.gone then
			return { { at = CFrame.identity, size = Vector3.new(size.X, RUBBLE, size.Z) } }
		elseif not trap.began or trap.state == "Warning" then
			return { { at = CFrame.identity, size = size } }
		elseif trap.state == "Activation" then
			return {}
		end
		local turn = CFrame.Angles(0, math.rad(trap.heading or 0), 0)
		return { { at = turn * CFrame.new(0, 0, -size.Y / 2), size = Vector3.new(size.X, RUBBLE, size.Y + size.X) } }
	end,
}

return FallingPillar
