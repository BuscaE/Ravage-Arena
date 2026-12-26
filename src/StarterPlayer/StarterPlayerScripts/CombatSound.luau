--!strict
-- Sounds in the world, from a fixed set of voices. Which recordings, and how many voices each has, is in Feedback.

local Feedback = require(game:GetService("ReplicatedStorage").VoxelNet.Feedback)

local FADE = { [0] = 1, [12] = 1, [35] = 0.35, [90] = 0 } -- volume over distance, studs

type Voice = { at: Attachment, player: AudioPlayer }
type Fields = { voices: { [string]: { Voice } }, next: { [string]: number } }

local CombatSound = {}
CombatSound.__index = CombatSound
export type CombatSound = typeof(setmetatable({} :: Fields, CombatSound))

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance, w.TargetInstance = from, to
	w.Parent = to
end

function CombatSound.new(parent: Instance): CombatSound
	local listener = Instance.new("AudioListener")
	local output = Instance.new("AudioDeviceOutput")
	wire(listener, output)
	output.Parent = parent
	listener.Parent = workspace.CurrentCamera
	local anchor = Instance.new("Part")
	anchor.Name = "Sounds"
	anchor.Anchored, anchor.Transparency, anchor.Size = true, 1, Vector3.one * 0.1
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.CFrame = CFrame.identity
	anchor.Parent = parent
	local voices: { [string]: { Voice } }, next: { [string]: number } = {}, {}
	for name, sound in Feedback.SOUNDS :: any do
		local list: { Voice } = {}
		for i = 1, sound.voices do
			local at = Instance.new("Attachment")
			local player = Instance.new("AudioPlayer")
			player.Asset = sound.id :: any
			local emitter = Instance.new("AudioEmitter")
			emitter:SetDistanceAttenuation(FADE)
			wire(player, emitter)
			player.Parent, emitter.Parent, at.Parent = at, at, anchor
			list[i] = { at = at, player = player }
		end
		voices[name], next[name] = list, 1
	end
	return setmetatable({ voices = voices, next = next } :: Fields, CombatSound)
end

-- speed above 1 is higher and shorter.
function CombatSound.play(self: CombatSound, name: string, position: Vector3, volume: number, speed: number)
	local list = self.voices[name]
	-- a voice that is free, or else the one that has been at it longest
	local pick = self.next[name]
	for i = 0, #list - 1 do
		local at = (self.next[name] - 1 + i) % #list + 1
		if not list[at].player.IsPlaying then
			pick = at
			break
		end
	end
	local voice = list[pick]
	self.next[name] = pick % #list + 1
	voice.at.Position = position
	voice.player.Volume = volume
	voice.player.PlaybackSpeed = speed * (0.94 + math.random() * 0.12)
	voice.player.TimePosition = 0
	voice.player:Play()
end

return CombatSound
