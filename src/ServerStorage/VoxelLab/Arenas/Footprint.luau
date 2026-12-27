--!strict
-- What of a set piece bodies and blades meet, as boxes seen from its origin: its one plain `body`, or else its parts that are marked solid.
-- Parts of a group are left out of those, because a group moves or breaks away (a gate's Grille). Pure: read from the data, nothing is built.

export type Box = { at: CFrame, size: Vector3 } -- at: its middle

local Footprint = {}

local pieces = script.Parent.Parent.ArenaPieces

local known: { [string]: { Box } } = {}

function Footprint.exists(piece: string): boolean
	return pieces:FindFirstChild(piece) ~= nil
end

local function data(piece: string): any
	return (require :: any)(pieces:FindFirstChild(piece) or error(`no set piece {piece}`))
end

local function vector(xyz: any): Vector3
	return if typeof(xyz) == "Vector3" then xyz else Vector3.new(xyz[1], xyz[2], xyz[3])
end

-- The groups of the piece that move, by name (its data's `moves`, or Grille).
function Footprint.moves(piece: string): { string }
	local out = {}
	for group in data(piece).moves or { Grille = true } do
		table.insert(out, group)
	end
	return out
end

-- Is it shut by bars, through which one sees what is behind? Everything else that moves is a solid leaf.
function Footprint.barred(piece: string): boolean
	return table.find(Footprint.moves(piece), "Grille") ~= nil
end

function Footprint.of(piece: string): { Box }
	local boxes = known[piece]
	if not boxes then
		boxes = {}
		local body = data(piece).body
		if body then
			table.insert(boxes, { size = vector(body.size), at = CFrame.new(vector(body.offset)) })
		else
			for _, part in data(piece).parts do
				if part.solid and not part.group then
					table.insert(boxes, { size = vector(part.size), at = (CFrame.new :: any)(table.unpack(part.cf)) })
				end
			end
		end
		known[piece] = boxes
	end
	return boxes
end

return Footprint
