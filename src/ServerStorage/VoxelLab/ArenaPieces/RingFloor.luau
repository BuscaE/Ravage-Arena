-- The ground of the Old Ring: sand inside a kerb, paved ways from the four gates to a ring round the middle. Looks only; the floor itself is a slab.
-- Origin on the ground, front to -Z, studs. solid: collides. shadow = false: too flat to cast one.
return {
	name = "RingFloor",
	points = {
	},
	parts = {
		{ name = "Kerb", shape = "Cylinder", size = { 0.2, 87, 87 }, cf = { 0, -0.08, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "Sand", shape = "Cylinder", size = { 0.2, 85, 85 }, cf = { 0, -0.06, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 172, 148, 114 }, material = "Sand", shadow = false },
		{ name = "Way", shape = "Block", size = { 14, 0.2, 41.27339 }, cf = { 0, -0.04, 29.6367, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 132, 120, 108 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { -7.35, -0.03, 29.6367, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { 7.35, -0.03, 29.6367, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "Way", shape = "Block", size = { 14, 0.2, 41.27339 }, cf = { 29.6367, -0.04, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 132, 120, 108 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { 29.6367, -0.03, 7.35, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { 29.6367, -0.03, -7.35, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "Way", shape = "Block", size = { 14, 0.2, 41.27339 }, cf = { 0, -0.04, -29.6367, -1, 0, 0, 0, 1, 0, 0, 0, -1 }, color = { 132, 120, 108 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { 7.35, -0.03, -29.6367, -1, 0, 0, 0, 1, 0, 0, 0, -1 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { -7.35, -0.03, -29.6367, -1, 0, 0, 0, 1, 0, 0, 0, -1 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "Way", shape = "Block", size = { 14, 0.2, 41.27339 }, cf = { -29.6367, -0.04, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 132, 120, 108 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { -29.6367, -0.03, -7.35, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "WayKerb", shape = "Block", size = { 0.7, 0.2, 41.27339 }, cf = { -29.6367, -0.03, 7.35, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "Ring", shape = "Cylinder", size = { 0.2, 24, 24 }, cf = { 0, -0.02, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 80, 72, 70 }, material = "SmoothPlastic", shadow = false },
		{ name = "Middle", shape = "Cylinder", size = { 0.2, 22.4, 22.4 }, cf = { 0, 0, 0, 0, -1, 0, 1, 0, 0, 0, 0, 1 }, color = { 132, 120, 108 }, material = "SmoothPlastic", shadow = false },
	},
}
