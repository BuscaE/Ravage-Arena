--!strict
-- What of a set piece bodies and blades meet, as boxes seen from its origin: its one plain `body`, or else its parts that are marked solid.
-- Parts of a group are left out of those, because a group moves or breaks away (a gate's Grille). Pure: read from the data, nothing is built.

export type Box = { at: CFrame, size: Vector3 } -- at: its middle

local Footprint = {}

local pieces = script.Parent.Parent.ArenaPieces

-- For pieces whose data does not say it yet: size, and the middle seen from the piece.
local BODY: { [string]: Box } = {
	Barricade = { size = Vector3.new(9.6, 5, 1.6), at = CFrame.new(0, 2.5, 0.1) },
	Brazier = { size = Vector3.new(2.4, 4.8, 2.4), at = CFrame.new(0, 2.4, 0) },
}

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

-- The box that stands for the piece, and whether ArenaPiece makes it itself.
function Footprint.body(piece: string): (Box?, boolean)
	local own = data(piece).body
	if own then
		return { size = vector(own.size), at = CFrame.new(vector(own.offset)) }, true
	end
	return BODY[piece], false
end

-- The groups of the piece that move, by name (its data's `moves`, or Grille).
function Footprint.moves(piece: string): { string }
	local out = {}
	for group in data(piece).moves or { Grille = true } do
		table.insert(out, group)
	end
	return out
end

function Footprint.of(piece: string): { Box }
	local boxes = known[piece]
	if not boxes then
		boxes = {}
		local body = Footprint.body(piece)
		if body then
			table.insert(boxes, body)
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
