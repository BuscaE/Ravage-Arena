--!strict
-- Ties a player to a fighter. The player's Character is an invisible capsule (root part + Humanoid) that gives input
-- on every device, collision, camera and prediction; the voxel body follows its validated position. The client's Mover
-- moves the capsule (Locomotion). Humanoid.Health is not used.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config: any = require(ReplicatedStorage.VoxelCore.Config)
local Locomotion = require(ReplicatedStorage.VoxelCore.Locomotion)
local Weapons = require(ReplicatedStorage.VoxelCore.Weapons)
local Follow = require(script.Parent.Follow)
local MovementGuard = require(script.Parent.MovementGuard)
local Replicator = require(script.Parent.Replicator)

local PlayerBinding = {}
PlayerBinding.__index = PlayerBinding

PlayerBinding.WALK_SPEED = Config.WalkSpeed or 12
PlayerBinding.HOP_SPEED = Config.HopSpeed or 6
PlayerBinding.RESPAWN = 5
PlayerBinding.PINNED = 1.5 -- studs/s for somebody who lies on the ground
PlayerBinding.HEARD = 0.25 -- seconds after which a client has surely heard that it was knocked down
PlayerBinding.ROOT_SIZE = Vector3.new(2, 2, 1)
PlayerBinding.CAPSULE_GROUP = "Capsule"
PlayerBinding.VOXEL_GROUP = "Voxel" -- World puts every voxel part, fragment and dropped weapon in it
PlayerBinding.FENCE_GROUP = "Fence" -- unseen parts in it stop players' capsules and nothing else (gateways)
PlayerBinding.RIDE_GROUP = "Ride" -- no part is in it: the server's rays ask with it what a player's roll or dash runs into
PlayerBinding.GRACE = 3 -- seconds after a player first sees the own body in which no opponent goes for it
PlayerBinding.UNSEEN = 20 -- seconds after which it is fair game although its client has never said that it sees it
local PING_SAMPLES = 9
local FALLEN = 10 -- studs under a start place at which somebody has fallen out of the world

-- skin: see Kit.get. looks: by weapon, see WeaponModel.build. loadout: nil: that of the options.
export type Outfit = { skin: string?, looks: { [string]: string }?, loadout: { string }? }
export type Options = {
	arena: any,
	replicator: Replicator.Replicator,
	kit: string, -- name of the kit, as Kit.get takes it
	loadout: { string }, -- of whoever has no other; the first is in hand
	spawnFrame: (player: Player) -> CFrame, -- ground frame
	groundAt: (Vector3) -> number?,
	holds: ((at: Vector3) -> boolean)?, -- whether a player may be there; nil: everywhere
	returns: ((fallen: number, player: Player) -> boolean)?, -- whether somebody who fell so many seconds ago stands up again; nil: after RESPAWN
	body: ((player: Player) -> boolean)?, -- whether this player has a body now, asked in every step; nil: always
	-- Side and safe of the body (Arena.spares), and whether it has to stay where it is; asked in every step. nil: none of it.
	stance: ((player: Player) -> (string?, boolean, boolean?))?,
}
type Bound = {
	player: Player, outfit: Outfit, fighter: any, model: Model?, humanoid: Humanoid?, guard: MovementGuard.MovementGuard?,
	pings: { number }, rtt: number, fellAt: number?,
	voxels: number, -- of the whole body
	bornAt: number, awakeAt: number?, -- when it was put in, and from when on opponents may go for it
	known: boolean, -- this player's client has shown a body before
	connected: boolean, -- its game has loaded (Player.Presence)
	follow: Follow.Follow?,
	still: boolean, -- its feet stay where they are
}
type Fields = { options: Options, bound: { [Player]: Bound }, byId: { [number]: Bound }, wokeAt: number? }
export type PlayerBinding = typeof(setmetatable({} :: Fields, PlayerBinding))

function PlayerBinding.speedFor(status: any, action: any?, actionT: number?): number
	if status == nil then
		return PlayerBinding.WALK_SPEED
	elseif not status.alive then
		return 0
	elseif action and action.move == "Knockdown" and (actionT or 0) > PlayerBinding.HEARD then
		return PlayerBinding.PINNED
	end
	return if status.locomotion == "Hop" then PlayerBinding.HOP_SPEED else PlayerBinding.WALK_SPEED
end

-- Studs and seconds of an action that carries its body (Locomotion.carried); 0 for any other.
function PlayerBinding.ride(action: any?): (number, number)
	if action and action.kind == "Roll" then
		return Locomotion.ROLL.distance, Locomotion.ROLL.time
	elseif action and action.kind == "Attack" then
		local weapon = Weapons.all[action.weapon]
		local move = weapon and weapon.moves[action.move]
		local dash = move and move.ultimate
		if move and dash and dash.kind == "Dash" then
			return dash.distance, action.startup + move.active
		end
	end
	return 0, 0
end

-- Median of recent samples: one stalled packet must not stretch the rewind.
function PlayerBinding.median(samples: { number }): number
	if #samples == 0 then
		return 0
	end
	local sorted = table.clone(samples)
	table.sort(sorted)
	return sorted[(#sorted + 1) // 2]
end

function PlayerBinding.new(options: Options): PlayerBinding
	return setmetatable({ options = options, bound = {}, byId = {} } :: Fields, PlayerBinding)
end

function PlayerBinding.setupCollisions()
	local physics = game:GetService("PhysicsService")
	physics:RegisterCollisionGroup(PlayerBinding.CAPSULE_GROUP)
	physics:RegisterCollisionGroup(PlayerBinding.VOXEL_GROUP)
	-- A severed piece appears inside its owner's capsule; colliding would throw both.
	physics:CollisionGroupSetCollidable(PlayerBinding.CAPSULE_GROUP, PlayerBinding.VOXEL_GROUP, false)
	physics:RegisterCollisionGroup(PlayerBinding.FENCE_GROUP)
	physics:RegisterCollisionGroup(PlayerBinding.RIDE_GROUP)
	for _, group in { "Default", PlayerBinding.VOXEL_GROUP, PlayerBinding.FENCE_GROUP } do
		physics:CollisionGroupSetCollidable(PlayerBinding.FENCE_GROUP, group, false)
	end
	for _, group in { PlayerBinding.VOXEL_GROUP, PlayerBinding.CAPSULE_GROUP } do
		physics:CollisionGroupSetCollidable(PlayerBinding.RIDE_GROUP, group, false)
	end
end

function PlayerBinding.capsule(name: string, frame: CFrame): (Model, BasePart, Humanoid)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = PlayerBinding.ROOT_SIZE
	root.Transparency = 1
	root.CollisionGroup = PlayerBinding.CAPSULE_GROUP
	root.CFrame = frame * CFrame.new(0, MovementGuard.ROOT_HEIGHT, 0)
	root.Parent = model
	model.PrimaryPart = root
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15 -- HipHeight applies to R15 only
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.HipHeight = MovementGuard.ROOT_HEIGHT - PlayerBinding.ROOT_SIZE.Y / 2
	humanoid.WalkSpeed = PlayerBinding.WALK_SPEED
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model
	return model, root, humanoid
end

-- What takes the body along with a capsule that this guard watches.
function PlayerBinding.follow(arena: any, fighter: any, guard: MovementGuard.MovementGuard): Follow.Follow
	return Follow.new(fighter.character, guard, {
		exclude = arena.walls, group = PlayerBinding.RIDE_GROUP,
		ground = function(): { Instance }?
			return arena.ground
		end,
		others = function(): { any }
			local list = {}
			for _, f in arena.fighters do
				table.insert(list, f.character)
			end
			return list
		end,
	})
end

-- The body goes with its capsule from here on.
local function lead(self: PlayerBinding, b: Bound, fighter: any, root: BasePart, guard: MovementGuard.MovementGuard, frame: CFrame)
	local options = self.options
	guard.ride, guard.rode = nil, nil -- a new body counts its actions from the start
	local follow = PlayerBinding.follow(options.arena, fighter, guard)
	fighter.character.drive = function(dt: number): (CFrame, number)
		local now = os.clock()
		-- A client can delete or move anything in its own character; only the root position is read.
		if not root.Parent then
			return follow:alone(dt, now)
		end
		local status, state = fighter.status, fighter.character.now
		local studs, seconds = PlayerBinding.ride(state.action)
		if studs > 0 then
			guard:grant(state.action.id, studs, seconds, now)
		end
		return follow:step(dt, {
			root = root, now = now, speedCap = if b.still then 0 else PlayerBinding.speedFor(status, state.action, state.actionT),
			groundAt = options.groundAt, hop = status ~= nil and status.locomotion == "Hop", advance = fighter.machine.advance,
		})
	end
	b.follow = follow
end

local function loadoutOf(self: PlayerBinding, b: Bound): { string }
	return b.outfit.loadout or self.options.loadout
end

-- A whole body for the capsule, where that stands. meters: what an earlier body had earned.
local function embody(self: PlayerBinding, b: Bound, root: BasePart, guard: MovementGuard.MovementGuard, frame: CFrame, weapon: string, meters: { [string]: number }?)
	local options = self.options
	local side: string?, safe: boolean? = nil, nil
	if options.stance then
		local still: boolean? = nil
		side, safe, still = options.stance(b.player)
		b.still = still == true
	end
	local loadout, looks = loadoutOf(self, b), {} :: { [number]: string }
	for place, id in loadout do
		looks[place] = (b.outfit.looks or {})[id]
	end
	local fighter = options.arena:spawn({ kitName = options.kit, skin = b.outfit.skin, frame = frame, weapon = weapon, loadout = loadout, looks = looks, side = side, safe = safe })
	if meters then
		fighter.vitals.meters = table.clone(meters)
	end
	lead(self, b, fighter, root, guard, frame)
	b.fighter, b.fellAt, b.voxels = fighter, nil, fighter.character.structure.grid.count
	self.byId[fighter.id] = b
	options.replicator:assign(b.player, fighter.id)
end

local function encapsulate(self: PlayerBinding, b: Bound, frame: CFrame): (BasePart, MovementGuard.MovementGuard)
	local model, root, humanoid = PlayerBinding.capsule(b.player.Name, frame)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	b.player.Character = model
	model.Parent = workspace
	root:SetNetworkOwner(b.player)

	local guard = MovementGuard.new(root.CFrame.Position, os.clock())
	guard.holds = self.options.holds
	b.model, b.humanoid, b.guard = model, humanoid, guard
	return root, guard
end

local function spawnFighter(self: PlayerBinding, b: Bound)
	local frame = self.options.spawnFrame(b.player)
	local root, guard = encapsulate(self, b, frame)
	b.bornAt, b.awakeAt = os.clock(), nil
	embody(self, b, root, guard, frame, loadoutOf(self, b)[1])
end

local function disembody(self: PlayerBinding, b: Bound)
	if b.fighter then
		self.byId[b.fighter.id] = nil
		self.options.arena:remove(b.fighter)
		b.fighter, b.follow = nil, nil
	end
end

local function uncase(b: Bound)
	if b.model then
		b.model:Destroy()
		b.model = nil
	end
	b.humanoid, b.guard = nil, nil
end

local function despawn(self: PlayerBinding, b: Bound)
	disembody(self, b)
	uncase(b)
end

-- A new capsule for a body that has lost its own (a client can throw it out of the world). It is the same body, where it
-- was, with all its wounds: nobody gains anything by it.
local function recase(self: PlayerBinding, b: Bound)
	uncase(b)
	local frame = b.fighter.character.now.frame
	local start = self.options.spawnFrame(b.player)
	if frame.Position.Y < start.Position.Y - FALLEN then
		frame = start
	end
	local root, guard = encapsulate(self, b, frame)
	lead(self, b, b.fighter, root, guard, frame)
	b.fellAt = nil
end

local function wanted(self: PlayerBinding, b: Bound): boolean
	return b.connected and (not self.options.body or self.options.body(b.player))
end

-- Another whole body in place of the one that stands there, on the spot, with what that has earned.
local function renew(self: PlayerBinding, b: Bound)
	local fighter, guard = b.fighter, b.guard
	local root = b.model and b.model.PrimaryPart
	if not fighter or not fighter.status.alive or not guard or not root then
		return
	end
	local loadout, held = loadoutOf(self, b), fighter.character.now.weapon
	local frame, meters = fighter.character.now.frame, fighter.vitals.meters
	disembody(self, b)
	embody(self, b, root, guard, frame, if table.find(loadout, held) then held else loadout[1], meters)
end

-- What this player's bodies wear and carry from the next one on; now: and the one that stands there, which is whole again by it.
function PlayerBinding.dress(self: PlayerBinding, player: Player, outfit: Outfit, now: boolean?)
	local b = self.bound[player]
	if b then
		b.outfit = outfit
		if now then
			renew(self, b)
		end
	end
end

-- A new, whole fighter now, at a new place.
function PlayerBinding.respawn(self: PlayerBinding, player: Player)
	local b = self.bound[player]
	if b and wanted(self, b) then
		despawn(self, b)
		spawnFighter(self, b)
	end
end

-- Everybody who stands gets back what they have lost, limbs and weapons, on the spot; what they have earned they keep.
function PlayerBinding.mend(self: PlayerBinding)
	for _, b in self.bound do
		local fighter = b.fighter
		if not fighter or not fighter.status.alive then
			continue
		end
		local complete = true
		for place, weapon in loadoutOf(self, b) do
			complete = complete and fighter.loadout[place] == weapon
		end
		if fighter.character.structure.grid.count < b.voxels or not complete then
			renew(self, b)
		end
	end
end

-- The way a player looked who asks for a roll: its capsule tells that too late.
function PlayerBinding.turned(self: PlayerBinding, player: Player, facing: number, now: number)
	local b = self.bound[player]
	if b and b.follow then
		b.follow.facing = { yaw = facing, at = now }
	end
end

-- The player's client shows this body.
function PlayerBinding.seen(self: PlayerBinding, player: Player, id: number, now: number)
	local b = self.bound[player]
	if b and b.fighter and b.fighter.id == id then
		b.known = true
		b.awakeAt = b.awakeAt or now + PlayerBinding.GRACE
	end
end

-- Who strikes needs no protection any more.
function PlayerBinding.struck(self: PlayerBinding, player: Player, now: number)
	local b = self.bound[player]
	if b then
		b.awakeAt = math.min(b.awakeAt or now, now)
	end
end

-- Whether this is the body of a player and opponents may go for it.
function PlayerBinding.awake(self: PlayerBinding, fighter: any, now: number): boolean
	local b = self.byId[fighter.id]
	return b ~= nil and now >= (b.awakeAt or b.bornAt + PlayerBinding.UNSEEN)
end

-- Players in the game, and how many of them stand. Whose client is still loading is not in it yet.
function PlayerBinding.count(self: PlayerBinding): (number, number)
	local all, alive = 0, 0
	for _, b in self.bound do
		if b.fighter and (b.known or self:awake(b.fighter, os.clock())) then
			all += 1
			alive += if b.fighter.status.alive then 1 else 0
		end
	end
	return all, alive
end

function PlayerBinding.add(self: PlayerBinding, player: Player)
	if self.bound[player] then
		return
	end
	local b: Bound = { player = player, outfit = {}, fighter = nil, model = nil, humanoid = nil, guard = nil, pings = {}, rtt = 0, fellAt = nil, voxels = 0, bornAt = 0, awakeAt = nil, known = false, connected = false, follow = nil, still = false }
	self.bound[player] = b
	local function connected()
		b.connected = true
		if self.bound[player] == b and not b.fighter and wanted(self, b) then
			spawnFighter(self, b)
		end
	end
	if player.Presence == Enum.PlayerPresence.Connected then
		connected()
		return
	end
	local connection: RBXScriptConnection
	connection = player:GetPropertyChangedSignal("Presence"):Connect(function()
		if player.Presence == Enum.PlayerPresence.Connected then
			connection:Disconnect()
			connected()
		end
	end)
end

function PlayerBinding.remove(self: PlayerBinding, player: Player)
	local b = self.bound[player]
	if b then
		self.bound[player] = nil
		despawn(self, b)
		self.options.replicator:leave(player)
	end
end

function PlayerBinding.start(self: PlayerBinding)
	Players.PlayerAdded:Connect(function(player)
		self:add(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		self:remove(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:add(player)
		end)
	end
end

-- Seconds of round trip to assume for this player. Never zero: that means "run by the server" to the arena, which
-- would skip the view-delay rewind for a player whose ping reads as nothing.
function PlayerBinding.latency(self: PlayerBinding, player: Player): number
	local b = self.bound[player]
	return math.max(if b then b.rtt else 0, 0.001)
end

function PlayerBinding.fighterOf(self: PlayerBinding, player: Player): any
	local b = self.bound[player]
	return b and b.fighter
end

function PlayerBinding.standing(self: PlayerBinding, player: Player): boolean
	local b = self.bound[player]
	return b ~= nil and b.fighter ~= nil and b.fighter.status.alive
end

-- Whether this one may not leave its place now.
function PlayerBinding.still(self: PlayerBinding, player: Player): boolean
	local b = self.bound[player]
	return b ~= nil and b.still
end

-- Share of the body that is left, 0 for none.
function PlayerBinding.whole(self: PlayerBinding, player: Player): number
	local b = self.bound[player]
	return if b and b.fighter and b.voxels > 0 then b.fighter.character.structure.grid.count / b.voxels else 0
end

-- Whether this player's game has loaded.
function PlayerBinding.loaded(self: PlayerBinding, player: Player): boolean
	local b = self.bound[player]
	return b ~= nil and b.connected
end

function PlayerBinding.shove(self: PlayerBinding, fighter: any, velocity: Vector3)
	local b = self.byId[fighter.id]
	if b and b.guard then
		b.guard:shove(velocity.Magnitude, os.clock())
		self.options.replicator:shove(fighter, velocity)
	end
end

-- Call every frame, before the arena steps: what its clock went on by while this server stood still, everybody has walked.
function PlayerBinding.wake(self: PlayerBinding, now: number)
	local gap = now - (self.wokeAt or now)
	self.wokeAt = now
	for _, b in self.bound do
		if b.guard then
			b.guard:hung(gap, now)
		end
	end
end

-- Call every frame, after the arena has stepped.
function PlayerBinding.step(self: PlayerBinding, now: number)
	local stance = self.options.stance
	for player, b in self.bound do
		if not wanted(self, b) then
			if b.fighter then
				despawn(self, b)
				player.Character = nil
				b.fellAt, b.awakeAt = nil, nil
			end
			continue
		elseif not b.fighter then
			spawnFighter(self, b)
			continue
		end
		if stance then
			local side, safe, still = stance(player)
			b.fighter.side, b.fighter.safe, b.still = side, safe, still == true
		end
		if not b.fellAt then
			table.insert(b.pings, player:GetNetworkPing())
			if #b.pings > PING_SAMPLES then
				table.remove(b.pings, 1)
			end
			b.rtt = PlayerBinding.median(b.pings)
		end
		local lost = not b.model or not b.model:FindFirstChild("HumanoidRootPart")
		local dead = b.fighter.status ~= nil and not b.fighter.status.alive
		if dead or lost then
			local fellAt = b.fellAt or now
			b.fellAt = fellAt
			local returns = self.options.returns
			if not dead then
				if now - fellAt >= PlayerBinding.RESPAWN then
					recase(self, b)
				end
			elseif if returns then returns(now - fellAt, player) else now - fellAt >= PlayerBinding.RESPAWN then
				despawn(self, b)
				spawnFighter(self, b)
			end
		end
	end
end

return PlayerBinding
