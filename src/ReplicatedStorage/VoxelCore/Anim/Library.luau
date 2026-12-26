--!strict
-- All clips by name, prepared once per side: a fighter who holds the weapon in the left hand plays them mirrored.

local Clip = require(script.Parent.Clip)
local Weapons = require(script.Parent.Parent.Weapons)

local sources: { [string]: Clip.Data } = {}
for _, module in script.Parent.Clips:GetChildren() do
	for name, data in (require :: any)(module) do
		assert(not sources[name], `clip {name} exists twice`)
		sources[name] = data
	end
end

local plain: { [string]: Clip.Clip }, mirrored: { [string]: Clip.Clip } = {}, {}

-- Weapons without clips of their own move like this one.
local LIKE: { [string]: string } = {
	Sword = "Longsword", Greatsword = "Longsword",
	Gladius = "Longsword", TwinBlades = "Katana", Spear = "Longsword", Cleaver = "Hammer",
}
-- And a move without a clip like this one, until it has its own.
local MOVE_LIKE: { [string]: string } = {
	Gladius_Cut = "Longsword_Slash", Gladius_Cleave = "Katana_Kesa", Gladius_Stab = "Longsword_Slash",
	TwinBlades_RightCut = "Katana_Crosscut", TwinBlades_LeftCut = "Katana_Crosscut", TwinBlades_Cross = "Katana_Kesa",
	TwinBlades_Dart = "Longsword_Slash", Spear_Thrust = "Longsword_Slash", Spear_Sweep = "Longsword_Slash",
	Shield_Bash = "Longsword_Slash",
	Longsword_AirSlash = "Longsword_Backslash", Katana_FlashDash = "Katana_Crosscut", Hammer_Titan = "Hammer_Smash",
	Cleaver_Execute = "Hammer_Smash", Cleaver_Reap = "Hammer_Swing", Cleaver_Cleave = "Hammer_Swing",
}

local function source(name: string): Clip.Data?
	local set, action = string.match(name, "^(%a+)_(.+)$")
	local like = set and LIKE[set]
	return sources[name] or (if like then sources[`{like}_{action}`] else nil) or sources[MOVE_LIKE[name] or ""]
end

local Library = {}

function Library.has(name: string): boolean
	return source(name) ~= nil
end

function Library.get(name: string, mirror: boolean?): Clip.Clip
	local cache = if mirror then mirrored else plain
	local clip = cache[name]
	if not clip then
		clip = Clip.load(assert(source(name), `there is no clip {name}`), mirror)
		cache[name] = clip
	end
	return clip
end

-- What decides where the weapon goes in the active window of a move, whatever the clip looks like (Clips/Strike): the body the
-- fights were tuned with. nil: the clip itself.
function Library.tuned(name: string, mirror: boolean?): Clip.Clip?
	local set, move = string.match(name, "^(%a+)_(.+)$")
	-- of the move whose clip it plays: one with a clip of its own does not borrow the way of another
	local of = if sources[name] then name
		elseif set and LIKE[set] and sources[`{LIKE[set]}_{move}`] then `{LIKE[set]}_{move}`
		else MOVE_LIKE[name] or name
	return if sources[`{of}_Strike`] then Library.get(`{of}_Strike`, mirror) else nil
end

function Library.names(): { string }
	local list = {}
	for name in sources do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

-- Any weapon may be picked up in a fight: what is missing has to show now, not then.
-- Limbs of other anatomies are moved by their own animators.
local BIPED = { RightArm = true, LeftArm = true, RightLeg = true, LeftLeg = true }
for id, w in Weapons.all do
	if not BIPED[w.limbs[1]] then
		continue
	end
	for move in w.moves do
		assert(Library.has(`{id}_{move}`), `there is no clip for {id} {move}`)
	end
	for _, name in if w.guard then { "Guard", "Idle", "Walk", "Run" } else {} do
		assert(Library.has(`{id}_{name}`), `there is no clip for {id} {name}`)
	end
end

return Library
