--!strict
-- All clips by name, prepared once per side: a fighter who holds the weapon in the left hand plays them mirrored.

local Clip = require(script.Parent.Clip)

local sources: { [string]: Clip.Data } = {}
for _, module in script.Parent.Clips:GetChildren() do
	for name, data in (require :: any)(module) do
		assert(not sources[name], `clip {name} exists twice`)
		sources[name] = data
	end
end

local plain: { [string]: Clip.Clip }, mirrored: { [string]: Clip.Clip } = {}, {}

local Library = {}

function Library.has(name: string): boolean
	return sources[name] ~= nil
end

function Library.get(name: string, mirror: boolean?): Clip.Clip
	local cache = if mirror then mirrored else plain
	local clip = cache[name]
	if not clip then
		clip = Clip.load(assert(sources[name], `there is no clip {name}`), mirror)
		cache[name] = clip
	end
	return clip
end

function Library.names(): { string }
	local list = {}
	for name in sources do
		table.insert(list, name)
	end
	table.sort(list)
	return list
end

return Library
