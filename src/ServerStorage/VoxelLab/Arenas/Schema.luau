--!strict
-- What an arena is, in types: the contract between whoever draws arenas, whoever chooses between them, whoever builds them
-- and whoever runs what is dangerous in them (docs/ravage-modes-plan.md). Everything is given as seen from the middle of the
-- arena on its ground; nothing here knows where in the world that is.

-- A piece out of ArenaPieces.
export type Item = { piece: string, at: CFrame }

-- Something bodies and blades meet. breaks: it can be destroyed (ArenaPlace says by what). id: only where a trap names it.
export type Obstacle = { piece: string, at: CFrame, breaks: boolean?, id: string? }

-- Ground a body can stand on. Without any the arena has one level floor at height 0. at: the middle of its upper face. A ramp
-- is a slab that leans. What no slab covers is a drop. look: a name in ArenaLook.
export type Slab = { at: CFrame, size: Vector3, look: string? }

-- Where a trap may be. kind: a file in Hazards/Kinds. at, size: the danger's box; at is the middle of its lower face. set: numbers that
-- differ here from those of the kind. turn: 0..1, where in its round it begins, so that neighbours take turns. of: the id of the
-- obstacle it belongs to (a pillar that falls); any other obstacle in the danger's box is a fault. plug: ground that lies there in a game
-- without this trap (over a pit); with it the trap itself is the ground while it rests.
export type Trap = { id: string, kind: string, at: CFrame, size: Vector3, turn: number?, set: { [string]: any }?, of: string?, plug: Slab? }

-- Where opponents come in. at: the threshold on the ground, looking into the arena. waiting: where they stand before, seen from it;
-- large: there is room for a monster. width, height: what fits through.
-- piece: what is built there; its groups that move (`moves` in its data) are what opens. Shut, one box of width x height x 1.2 stands for them, its middle
-- 1.4 studs behind the threshold. room: the piece behind it, with the same origin; where the entrance stays shut and is not made of
-- bars (a group Grille), nobody sees it and it is left out. behind: what is free there: width, height,
-- and studs from the threshold to the back wall; it does not shut while somebody is in it. Entrances are for opponents only: across
-- every threshold stands an unseen fence that stops players and nothing else (ArenaPlace), so nobody has to draw it.
export type Entrance = {
	id: string, kind: "Gate" | "Door" | "Hatch" | "Drop", at: CFrame, width: number, height: number,
	piece: string, room: string?, behind: Vector3,
	waiting: { { at: CFrame, large: boolean } },
}

-- One choice of traps for a layout. of: those that may be active. least, most: how many of them are taken. danger: 0..1, how much
-- it asks of a player with `most` of them; with fewer it is less in proportion.
export type TrapSet = { name: string, of: { Trap }, least: number, most: number, danger: number }

-- What may stand on a plot, as seen from it. mirror: as well with left and right changed over. of: may be empty, the plot is free then.
-- closes: whoever is on foot has to go another way until it is broken. most: on so many sides at once at most.
-- often: how likely it is beside the others (1); a plot where one of them says so is drawn without looking at the times before.
-- ground: what one can stand on there besides the layout's own, and items: what lies on it. An empty ground is a hole, and no bare place.
export type Props = { name: string, of: { Obstacle }, mirror: boolean?, closes: boolean?, most: number?, often: number?, ground: { Slab }?, items: { Item }? }

-- A place in a layout where not the same stands every time. of: two to four sets, each drawn in its turn; the first one belongs to the
-- layout as it was drawn by hand. sides: so many times round the middle, each side with a set of its own, and for two duellists the same on
-- those that lie opposite each other. keeps: on so many sides at least stands the first set.
export type Plot = { name: string, at: CFrame, sides: number?, of: { Props }, keeps: number? }

-- Made by hand and tried out. obstacles: its bones, by which one knows it again, and which are always there; plots: what stands between them.
export type Layout = {
	name: string, title: string,
	items: { Item }?, obstacles: { Obstacle }, ground: { Slab }?, -- ground: instead of the arena's own
	plots: { Plot }?,
	traps: { TrapSet }, -- the first one is plain: always right, the one to fall back on
	entrances: { { string } }, -- groups of ids that go well together; the first one is for the plain set
	starts: { CFrame }, -- of players, at least eight, looking to where it is worth looking
	duel: { CFrame }?, -- two mirrored places: this layout is fair for two
}

-- What never changes about an arena.
export type Definition = {
	name: string, title: string, light: string,
	items: { Item }, ground: { Slab }?, entrances: { Entrance }, layouts: { Layout },
	within: { Vector3 }, -- corners of the ground the middle of a body may be on, convex, in order
	edge: Edge?,
	event: Event?, -- what it does of its own now and then
}
-- id: in Modes/Events. from: where it comes from, seen from the middle of the arena.
export type Event = { id: string, from: Vector3 }
-- What holds players at the edge of `within`; opponents never cross it of their own will. Wall: walls that stand at most 3.5 studs
-- outside of it. Drop: nothing, whoever goes too far falls. Fence, and nil: one that is not seen, a man's width outside.
export type Edge = "Wall" | "Fence" | "Drop"

-- What is played. The same arena and seed always give the same one.
export type Configuration = {
	arena: string, layout: string, title: string, seed: number, danger: number, light: string,
	items: { Item }, obstacles: { Obstacle }, ground: { Slab }?, traps: { Trap }, trapSet: string,
	props: { string }, -- what stands on the plots: the plot with the number of its side, =, the set, and a * if it is mirrored
	entrances: { Entrance }, -- those that open
	closed: { Entrance }, -- those that are there and stay shut
	starts: { CFrame }, duel: { CFrame }?, within: { Vector3 }, edge: Edge, event: Event?,
}

-- What is asked of the choice. danger: at most so much. entrances: so many or more, if the layout has them. largest: radius (Kit.radius)
-- of the largest body that has to get about. duel: fair for two. layout: only this one, to try it out.
export type Wish = { danger: number, entrances: number, largest: number, duel: boolean?, layout: string? }

-- What was played lately, newest last.
export type Played = { arena: string, layout: string, trapSet: string, entrances: { string }, props: { string } }

return {}
