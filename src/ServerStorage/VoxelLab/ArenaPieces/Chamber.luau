-- What lies behind a gate of the Colosseum: dark, 17 wide, 20 high, 18 long behind a wall 7 deep. Origin: the threshold of the gate.
-- Origin on the ground, front to -Z, studs. solid: collides. shadow = false: too flat to cast one.
return {
	name = "Chamber",
	points = {
	},
	parts = {
		{ name = "Side", shape = "Block", size = { 1, 20, 18 }, cf = { -9, 10, 16, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 29, 32 }, material = "SmoothPlastic", solid = true },
		{ name = "Side", shape = "Block", size = { 1, 20, 18 }, cf = { 9, 10, 16, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 29, 32 }, material = "SmoothPlastic", solid = true },
		{ name = "Back", shape = "Block", size = { 19, 20, 1 }, cf = { 0, 10, 25.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 29, 32 }, material = "SmoothPlastic", solid = true },
		{ name = "Roof", shape = "Block", size = { 19, 1, 19 }, cf = { 0, 20.5, 16.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 29, 32 }, material = "SmoothPlastic" },
		{ name = "Ground", shape = "Block", size = { 17, 0.2, 25 }, cf = { 0, -0.06, 12.5, 1, 0, 0, 0, 1, 0, 0, 0, 1 }, color = { 34, 29, 32 }, material = "SmoothPlastic", shadow = false },
	},
}
