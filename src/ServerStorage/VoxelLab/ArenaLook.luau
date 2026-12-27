--!strict
-- What ground is made of, by name (Schema.Slab.look). A few large quiet shapes: feet, shadows and wounds are read on it, and a pattern
-- would flicker under a moving camera.

export type Look = { color: Color3, material: Enum.Material }

return {
	Paving = { color = Color3.fromRGB(132, 120, 108), material = Enum.Material.SmoothPlastic },
	Stone = { color = Color3.fromRGB(122, 113, 108), material = Enum.Material.SmoothPlastic }, -- platforms: darker than sand, so that their edge is seen
	Sand = { color = Color3.fromRGB(172, 148, 114), material = Enum.Material.Sand },
	Concrete = { color = Color3.fromRGB(132, 134, 136), material = Enum.Material.Concrete },
	Deck = { color = Color3.fromRGB(214, 212, 202), material = Enum.Material.SmoothPlastic }, -- pale: what is seen of it is the rim along every drop
	Hatch = { color = Color3.fromRGB(124, 126, 128), material = Enum.Material.SmoothPlastic }, -- a hole in the decks that is shut: a piece lies on it
	Scorched = { color = Color3.fromRGB(112, 95, 89), material = Enum.Material.Slate },
	Ash = { color = Color3.fromRGB(160, 146, 130), material = Enum.Material.Sand },
} :: { [string]: Look }
