--!strict
-- The bodies that automated multiplayer tests bring instead of opponents: one stands, one walks a line, one swings. Their
-- behaviour is the same every time.

local AGAIN = 8 -- seconds after which a fallen one stands again

type Dummy = { fighter: any, make: () -> any, again: number? }

-- Returns what has to be called once per frame. center: the middle of the floor.
return function(arena: any, center: CFrame): (dt: number, now: number) -> ()
	local dummies: { Dummy } = {}
	local walked, waited = 0, 0
	local function dummy(offset: CFrame, weapon: string?, drive: ((dt: number) -> CFrame)?)
		local function make(): any
			local f = arena:spawn({ kitName = "Player", frame = center * offset, weapon = weapon })
			if drive then
				f.character.drive = drive
			end
			return f
		end
		table.insert(dummies, { fighter = make(), make = make, again = nil })
	end
	dummy(CFrame.new(-8, 0, -6), nil, nil)
	dummy(CFrame.new(0, 0, -12), nil, function(dt: number)
		walked += dt * 6
		local span = 16
		local u = walked % (2 * span)
		local outward = u < span
		local x = (if outward then u else 2 * span - u) - span / 2
		return center * CFrame.new(x, 0, -12) * CFrame.Angles(0, if outward then -math.pi / 2 else math.pi / 2, 0)
	end)
	dummy(CFrame.new(8, 0, -6) * CFrame.Angles(0, math.pi, 0), "Longsword", nil)

	return function(dt: number, now: number)
		waited += dt
		if waited >= 1.5 then
			waited = 0
			arena:request(dummies[3].fighter, { kind = "Attack", move = "Slash", pitch = 0 }, 0)
		end
		for _, d in dummies do
			if not d.fighter.status.alive then
				if not d.again then
					d.again = now + AGAIN
				elseif now >= d.again then
					arena:remove(d.fighter)
					d.fighter, d.again = d.make(), nil
				end
			end
		end
	end
end
