--!strict
-- What one opponent can know of others: what is in front of it with nothing in the way, or close enough to hear. All of
-- it arrives a reaction time late and is remembered for a while. Only what shows on a body is read (its pose state and
-- whether it has collapsed), never a state machine or a player's requests.

local Weapons = require(game:GetService("ReplicatedStorage").VoxelCore.Weapons)

export type Seen = {
	at: number, -- when it was like this
	position: Vector3, velocity: Vector3, look: Vector3, height: number,
	alive: boolean, weapon: string?, side: number, -- 1 right hand, -1 left
	arms: number, legs: number,
	action: string?, actionId: number, move: string?, actionWeapon: string?, pitch: number,
	t: number, startup: number, stopped: boolean, lowered: boolean,
	over: number, -- when what it does will be over, for anybody who knows the blow; math.huge: that is up to it
	grown: number, -- how many times its own size the weapon is
}
export type Track = {
	fighter: any, history: { Seen },
	sensed: number, -- last time it was seen or heard
	visible: boolean, -- in sight right now (for not swinging at what is gone)
	felt: Seen?, -- as they were when their weapon last ran into its guard: hands need no reaction time
}
export type Senses = {
	sight: number, fov: number, hearing: number, memory: number,
	visible: (from: Vector3, to: Vector3) -> boolean,
}

local Perception = {}

local FLAT = Vector3.new(1, 0, 1)
local LOUD = 1.6 -- a fighter who is swinging is heard this much farther
local GROWN = 8 -- times as far as before a grown weapon reaches, near enough
local HISTORY = 0.7 -- seconds kept

local function heightOf(f: any): number
	local grid = f.character.structure.grid
	return grid.sy * grid.voxelSize
end

-- What somebody fights with: what they hold, or what a monster has instead of it, as long as a limb for it is left. A kick
-- is not a weapon.
local function armed(c: any): string?
	local natural = c.kit.natural
	local own = natural and natural[1]
	if c.now.weapon or not own or own == "Kick" then
		return c.now.weapon
	end
	for _, limb in Weapons.get(own).limbs do
		if not c.now.missing[limb] then
			return own
		end
	end
	return nil
end
Perception.armed = armed

function Perception.look(f: any, now: number): Seen
	local c = f.character
	local state = c.now
	local action = state.action
	local missing = state.missing
	local limb = if state.hand and c.kit.limbs then c.kit.limbs[state.hand] else nil
	return {
		at = now, position = state.frame.Position, velocity = state.frame:VectorToWorldSpace(state.vel),
		look = state.frame.LookVector, height = heightOf(f), alive = f.status.alive,
		weapon = armed(c), side = if limb then limb.side else 1,
		arms = (if missing.LeftArm then 0 else 1) + (if missing.RightArm then 0 else 1),
		legs = (if missing.LeftLeg then 0 else 1) + (if missing.RightLeg then 0 else 1),
		action = if action then action.kind else nil, actionId = if action then action.id else 0,
		move = if action then action.move else nil, actionWeapon = if action then action.weapon else nil,
		pitch = if action then action.pitch else 0, t = state.actionT,
		startup = if action then action.startup else 0,
		stopped = action ~= nil and action.stopAt ~= nil, lowered = action ~= nil and action.releasedAt ~= nil,
		over = if action then now + action.duration - state.actionT else now,
		grown = if f.growth then GROWN else 1,
	}
end

function Perception.eye(f: any): Vector3
	return f.character.now.frame.Position + Vector3.yAxis * (heightOf(f) * 0.85)
end

-- Updates the tracks with what `self` can sense of the candidates now. facing: where its eyes point.
function Perception.observe(tracks: { [any]: Track }, self: any, candidates: { any }, facing: Vector3, senses: Senses, now: number)
	local eye = Perception.eye(self)
	local position = self.character.now.frame.Position
	for _, other in candidates do
		local track = tracks[other]
		local to = (other.character.now.frame.Position - position) * FLAT
		local distance = to.Magnitude
		local swinging = other.character.now.action ~= nil and other.character.now.action.kind == "Attack"
		local heard = distance <= senses.hearing * (if swinging then LOUD else 1)
		local inSight = distance <= senses.sight
			and (distance < 1e-3 or facing:Dot(to / distance) >= math.cos(senses.fov))
		local clear = (inSight or heard) and senses.visible(eye, Perception.eye(other))
		if not (clear or heard) then
			if track then
				track.visible = false
			end
			continue
		end
		if not track then
			track = { fighter = other, history = {}, sensed = now, visible = false, felt = nil } :: Track
			tracks[other] = track
		end
		local t = track :: Track
		t.sensed, t.visible = now, clear and inSight
		table.insert(t.history, Perception.look(other, now))
		while #t.history > 1 and t.history[2].at < now - HISTORY do
			table.remove(t.history, 1)
		end
	end
	for fighter, track in tracks do
		if now - track.sensed > senses.memory or not table.find(candidates, fighter) then
			tracks[fighter] = nil
		end
	end
end

-- The latest thing the reaction time has let through, or that was felt since; nil when it is too new to have been noticed.
function Perception.known(track: Track, now: number, reaction: number): Seen?
	local history, felt = track.history, track.felt
	if felt and felt.at > now - reaction then
		return felt
	end
	for i = #history, 1, -1 do
		if history[i].at <= now - reaction then
			return history[i]
		end
	end
	return nil
end

return Perception
