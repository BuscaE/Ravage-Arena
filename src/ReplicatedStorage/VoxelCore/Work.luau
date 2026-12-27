--!strict
-- How much the judging of a cut has had to look at so far, in cells. Counts, because they are the same on every computer however busy it
-- is: the tests hold them against a limit, so that a blow does not become a stutter again unnoticed (docs/combat-architecture.md).

return {
	strike = 0, -- cells that the flood of a blunt blow has looked from
	searches = 0, flow = 0, -- ways looked for through a link, and the cells they were looked for in
	label = 0, -- cells sorted into pieces
	bridge = 0, -- cells followed to see what a thin spot holds
}
