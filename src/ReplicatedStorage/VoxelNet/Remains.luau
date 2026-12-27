--!strict
-- What a blow has taken off a body, or left of it, until the engine has brought the real pieces. The message about a cut is
-- here first; the parts of the pieces follow up to some tenths of a second later, and in between the limb, or the whole
-- body, would be gone. So the client keeps drawing it where it was struck, and takes it away in the frame in which the last
-- of its pieces is complete.

local VoxelView = require(script.Parent.Parent.VoxelCore.VoxelView)

export type Kind = "Piece" | "Weapon"
type Left = {
	of: number, stamp: number, kind: Kind, pieces: number, -- how many real ones take its place
	models: { Instance }, untilTime: number,
}
type Landed = { of: number, stamp: number, kind: Kind, at: number }
type Fields = { left: { Left }, landed: { Landed } }

local Remains = {}
Remains.__index = Remains
export type Remains = typeof(setmetatable({} :: Fields, Remains))

Remains.MOST = 0.8 -- seconds after which a piece that has not come is not waited for any longer
local KEPT = 2 -- seconds a piece is remembered that was here before the message

function Remains.new(): Remains
	return setmetatable({ left = {}, landed = {} } :: Fields, Remains)
end

-- These models stand for so many pieces that fighter `of` lost at `stamp`.
function Remains.keep(self: Remains, of: number, stamp: number, kind: Kind, pieces: number, models: { Instance }, now: number)
	table.insert(self.left, { of = of, stamp = stamp, kind = kind, pieces = pieces, models = models, untilTime = now + Remains.MOST })
end

-- The same for some cells of a body: a view of them alone, where the body has them now. Returns it.
function Remains.cells(self: Remains, of: number, stamp: number, pieces: number, body: { grid: any, corner: CFrame, poses: any }, cells: { number }, parent: Instance, now: number): VoxelView.VoxelView
	local view = VoxelView.new(`Remains_{of}`, body.corner, "Drawn", true, nil, body.poses)
	view:cover(body.grid, cells)
	for _, d in view.model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide, d.CanQuery = false, false
		end
	end
	view.model.Parent = parent
	self:keep(of, stamp, "Piece", pieces, { view.model }, now)
	return view
end

-- A real piece is complete and in sight.
function Remains.arrived(self: Remains, of: number?, stamp: number, kind: Kind, now: number)
	if of then
		table.insert(self.landed, { of = of, stamp = stamp, kind = kind, at = now })
	end
end

function Remains.frame(self: Remains, now: number)
	for i = #self.landed, 1, -1 do
		if now - self.landed[i].at > KEPT then
			table.remove(self.landed, i)
		end
	end
	for i = #self.left, 1, -1 do
		local left = self.left[i]
		local here = 0
		for _, piece in self.landed do
			if piece.of == left.of and piece.stamp == left.stamp and piece.kind == left.kind then
				here += 1
			end
		end
		if here >= left.pieces or now > left.untilTime then
			table.remove(self.left, i)
			for _, model in left.models do
				model:Destroy()
			end
		end
	end
end

function Remains.clear(self: Remains)
	for _, left in self.left do
		for _, model in left.models do
			model:Destroy()
		end
	end
	table.clear(self.left)
	table.clear(self.landed)
end

return Remains
