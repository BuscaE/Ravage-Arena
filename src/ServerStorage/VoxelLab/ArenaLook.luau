--!strict
-- What ground is made of, by name (Schema.Slab.look). A few large quiet shapes: feet, shadows and wounds are read on it, and a pattern
-- would flicker under a moving camera.

export type Look = { color: Color3, material: Enum.Material }

return {
	Paving = { color = Color3.fromRGB(132, 120, 108), material = Enum.Material.SmoothPlastic },
	Stone = { color = Color3.fromRGB(122, 113, 108), material = Enum.Material.SmoothPlastic }, -- platforms: darker than sand, so that their edge is seen
	Sand = { color = Color3.fromRGB(172, 148, 114), material = Enum.Material.Sand },
	Concrete = { color = Color3.fromRGB(132, 134, 136), material = Enum.Material.Concrete },
} :: { [string]: Look }
