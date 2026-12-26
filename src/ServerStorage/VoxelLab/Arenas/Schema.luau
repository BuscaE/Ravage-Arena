--!strict
-- What an arena is, in types: the contract between whoever draws arenas, whoever chooses between them, whoever builds them
-- and whoever runs what is dangerous in them (docs/ravage-modes-plan.md). Everything is given as seen from the middle of the
-- arena on its ground; nothing here knows where in the world that is.

-- A piece out of ArenaPieces.
export type Item = { piece: string, at: CFrame }

-- Something bodies and blades meet. breaks: it can be destroyed (ArenaPlace says by what).
export type Obstacle = { piece: string, at: CFrame, breaks: boolean? }

-- Ground a body can stand on. Without any the arena has one level floor at height 0. at: the middle of its upper face. A ramp
-- is a slab that leans. What no slab covers is a drop.
export type Slab = { at: CFrame, size: Vector3, look: string? }

-- Where a trap may be. kind: a file in Hazards/Kinds. at, size: the danger's box; at is the middle of its lower face. set: numbers that
-- differ here from those of the kind. turn: 0..1, where in its round it begins, so that neighbours take turns.
export type Trap = { id: string, kind: string, at: CFrame, size: Vector3, turn: number?, set: { [string]: any }? }

-- Where opponents come in. at: the threshold on the ground, looking into the arena. waiting: where they stand before, seen from it;
-- large: there is room for a monster. width, height: what fits through.
export type Entrance = {
	id: string, kind: "Gate" | "Door" | "Hatch" | "Drop", at: CFrame, width: number, height: number,
	waiting: { { at: CFrame, large: boolean } },
}

-- One choice of traps for a layout. of: those that may be active. least, most: how many of them are taken. danger: 0..1, how much
-- it asks of a player with all of them.
export type TrapSet = { name: string, of: { Trap }, least: number, most: number, danger: number }

-- Made by hand and tried out.
export type Layout = {
	name: string, title: string,
	items: { Item }?, obstacles: { Obstacle }, ground: { Slab }?, -- ground: instead of the arena's own
	traps: { TrapSet }, -- the first one is plain: always right, the one to fall back on
	entrances: { { string } }, -- groups of ids that go well together
	starts: { CFrame }, -- of players, at least eight, looking to where it is worth looking
	duel: { CFrame }?, -- two mirrored places: this layout is fair for two
}

-- What never changes about an arena.
export type Definition = {
	name: string, title: string, light: string,
	items: { Item }, ground: { Slab }?, entrances: { Entrance }, layouts: { Layout },
	within: { Vector3 }, -- corners of the ground bodies may be on, convex, in order
}

-- What is played. The same arena and seed always give the same one.
export type Configuration = {
	arena: string, layout: string, title: string, seed: number, danger: number, light: string,
	items: { Item }, obstacles: { Obstacle }, ground: { Slab }?, traps: { Trap }, trapSet: string,
	entrances: { Entrance }, starts: { CFrame }, duel: { CFrame }?, within: { Vector3 },
}

-- What is asked of the choice. largest: radius of the largest body that has to get about.
export type Wish = { danger: number, entrances: number, largest: number, duel: boolean? }

-- What was played lately, newest last.
export type Played = { arena: string, layout: string, trapSet: string, entrances: { string } }

return {}
