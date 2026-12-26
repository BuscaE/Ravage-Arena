--!nocheck
-- What a client shows of a blow: recipes for every kind, and nothing twice.
return function(t)
	local expect = t.expect
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Feedback = require(ReplicatedStorage.VoxelNet.Feedback)
	local Protocol = require(ReplicatedStorage.VoxelNet.Protocol)

	t.test("feedback: every kind of blow has a recipe of its own, within what the pools can give", function()
		local looks = {}
		for _, kind in Protocol.IMPACTS do
			local r = Feedback.KINDS[kind]
			expect.truthy(r, `{kind} has a recipe`)
			expect.truthy(#r.sounds > 0, `{kind} is heard`)
			for _, v in r.sounds do expect.truthy(Feedback.SOUNDS[v.name], `{kind}: sound {v.name} exists`) end
			expect.truthy(r.sparks + r.chips + r.dust <= 40, `{kind}: few particles`)
			expect.truthy(r.hold <= 0.15, `{kind}: a beat, not a pause`)
			local look = `{r.sounds[1].name}{r.sounds[1].speed}/{r.sparks}/{r.chips}/{r.dust}/{r.ring}/{r.flash}`
			expect.truthy(not looks[look], `{kind} is told apart from {looks[look]}`)
			looks[look] = kind
		end
		for kind in Feedback.KINDS do expect.truthy(table.find(Protocol.IMPACTS, kind), `{kind} is a kind`) end
		local K = Feedback.KINDS
		for kind, r in K do
			if kind ~= "Quake" then expect.truthy(K.Sever.chips >= r.chips and K.Sever.hold >= r.hold, `a limb is more than {kind}`) end
			expect.truthy(K.Parried.flash >= r.flash, `a parry is the brightest, not {kind}`)
		end
		expect.truthy(K.Parried.both, "a parry stops both")
	end)

	-- The blows a player has to tell apart without reading anything, each with a weapon it is typical for.
	local BLOWS = {
		{ "light sword", "Flesh", 0.3 }, { "heavy sword", "Heavy", 0.7 }, { "hammer", "Crush", 1 }, { "armour", "Armor", 0.5 },
		{ "shield", "Shield", 0.5 }, { "block", "Blocked", 0.5 }, { "parry", "Parried", 0.5 }, { "clash", "Clash", 0.5 },
		{ "limb", "Sever", 0.5 }, { "plate", "ArmorBreak", 0.5 }, { "stuck", "Stuck", 0.5 },
		{ "spikes", "Flesh", nil, "Spikes" }, { "falling stone", "Crush", nil, "FallingStone" }, { "fire", "Flesh", nil, "FireVent" },
	}
	-- In how many ways two of them differ: to the ear, to the eye, in the hand.
	local function apart(a, b)
		local heard, seen, felt = 0, 0, 0
		local function names(r) local out = {}; for _, v in r.sounds do table.insert(out, v.name) end; table.sort(out); return table.concat(out, "+") end
		if names(a) ~= names(b) then heard += 1 end
		local x, y = a.sounds[1], b.sounds[1]
		if x.name ~= y.name or math.max(x.speed / y.speed, y.speed / x.speed) >= 1.2 then heard += 1 end
		if math.abs(a.sparks - b.sparks) >= 5 then seen += 1 end
		if math.abs(a.chips + a.dust - b.chips - b.dust) >= 5 then seen += 1 end
		if math.abs(a.ring - b.ring) >= 0.8 or math.abs(a.flash - b.flash) >= 0.3 then seen += 1 end
		if math.max(a.hold / b.hold, b.hold / a.hold) >= 1.5 then felt += 1 end
		if (a.back or false) ~= (b.back or false) then felt += 1 end
		if math.max(a.push / b.push, b.push / a.push) >= 1.5 or math.abs(a.shake - b.shake) >= 0.1 then felt += 1 end
		return heard, seen, felt
	end

	t.test("feedback: any two kinds of blow are told apart by ear, and by eye or hand as well", function()
		local close, least = {}, math.huge
		for i, p in BLOWS do
			for j = i + 1, #BLOWS do
				local q = BLOWS[j]
				local function of(b) return if b[4] then Feedback.harmed(b[2], 0.7, b[4]) else Feedback.scaled(b[2], 0.7, b[3]) end
				local heard, seen, felt = apart(of(p), of(q))
				local n = heard + seen + felt
				if n < least then least, close = n, {} end
				if n == least then table.insert(close, `{p[1]}/{q[1]}`) end
				expect.truthy(heard > 0, `{p[1]} and {q[1]} sound alike`)
				expect.truthy(seen + felt > 0, `{p[1]} and {q[1]} look and feel alike`)
			end
		end
		expect.truthy(least >= 3, `too close: {table.concat(close, ", ")}`)
		return `closest ({least} of 8): {table.concat(close, ", ")}`
	end)

	t.test("feedback: what a danger does is heavier than its kind, has a thud of its own, and fire does not cut", function()
		for name in Feedback.DANGERS do
			expect.truthy(table.find(Protocol.WORDS, name), `{name} is a danger`)
			local r = Feedback.harmed("Flesh", 1, name)
			expect.truthy(#r.sounds > 0)
			for _, v in r.sounds do expect.truthy(Feedback.SOUNDS[v.name] and v.volume <= 1) end
			expect.truthy(r.sparks + r.chips + r.dust <= 40)
		end
		expect.equal(Feedback.harmed("Flesh", 1, "FireVent").chips, 0)
		expect.truthy(#Feedback.harmed("Crush", 1, "SomethingNew").sounds > 0, "a danger from a newer server")
	end)

	t.test("feedback: heavier is deeper and longer, weaker is quieter, and the truth after a guess adds only what was missing", function()
		local light, heavy, weak = Feedback.scaled("Flesh", 1, 0), Feedback.scaled("Flesh", 1, 1), Feedback.scaled("Flesh", 0, 0)
		expect.truthy(heavy.sounds[1].speed < light.sounds[1].speed); expect.truthy(heavy.hold > light.hold)
		expect.truthy(weak.sounds[1].volume < light.sounds[1].volume); expect.truthy(weak.sounds[1].volume > 0)
		-- guessed as a cut, and it was a parry: all of the parry is new, and it throws back
		local first, parry = Feedback.scaled("Heavy", 1, 0.5), Feedback.scaled("Parried", 1, 0.5)
		local rest = Feedback.scaled("Parried", 1, 0.5, "Heavy")
		expect.equal(#rest.sounds, #parry.sounds); expect.equal(rest.push, parry.push); expect.truthy(rest.flash > 0)
		expect.near(first.hold + rest.hold, parry.hold, 1e-6, "together they hang as long as one")
		-- a limb after the cut that took it off: the cut has been heard
		local limb = Feedback.scaled("Sever", 1, 0.5, "Heavy")
		for _, v in limb.sounds do expect.truthy(v.name == "snap", `{v.name} was heard already`) end
		expect.truthy(limb.push > 0 and limb.push < parry.push, "and jolts by the difference"); expect.equal(limb.chips, 30)
		for _, kind in Protocol.IMPACTS do
			local r = Feedback.scaled(kind, 1, 0.5, kind)
			expect.equal(#r.sounds + r.sparks + r.chips + r.dust, 0, `{kind} twice`); expect.equal(r.hold + r.push, 0)
		end
		for _, kind in Protocol.IMPACTS do
			for _, v in Feedback.scaled(kind, 7, 1).sounds do expect.truthy(v.volume <= 1, "never too loud") end
		end
		expect.truthy(Feedback.scaled("Unheard", 1, 0), "a kind from a newer server is a plain blow")
	end)

	t.test("feedback: your own contact is shown once, whatever order the server's words come in", function()
		local seen = Feedback.seen()
		expect.equal(seen:fact(1, 2, "Flesh"), "New", "nothing shown yet")
		expect.equal(seen:guess(2, "Flesh"), false, "no swing, no guess")
		-- the ordinary case: predicted (id 0), confirmed as 517, contact, answer
		seen:swing(10, 0); seen:swing(10, 517)
		expect.truthy(seen:guess(2, "Flesh")); expect.truthy(not seen:guess(2, "Flesh"), "once per body"); expect.truthy(seen:guess(3, "Armor"), "another body")
		local function told(kind, news, after, on)
			local a, b = seen:fact(517 % 256, on or 2, kind)
			expect.equal(a, news, kind); if after then expect.equal(b, after, `{kind} after`) end
		end
		told("Flesh", "Known"); told("Heavy", "Rest", "Flesh"); told("Heavy", "Known")
		told("Sever", "Rest", "Heavy"); told("Parried", "Rest", "Sever")
		told("Shield", "Rest", "Armor", 3); told("Armor", "Known", nil, 3); expect.equal(seen:fact(517 % 256, 4, "Flesh"), "New", "a body the guess missed")
		expect.equal(seen:fact(517 % 256, nil, "Wall"), "New")
		-- the answer about this swing arrives in the middle of the next one
		seen:swing(11, 518); seen:guess(2, "Flesh")
		expect.equal(seen:fact(517 % 256, 3, "Armor"), "Known"); expect.equal(seen:fact(518 % 256, 2, "Flesh"), "Known")
		expect.equal(seen:fact(519 % 256, 2, "Flesh"), "New", "a swing never seen")
		-- slower than the swing: the contact is on screen before the action has an id
		seen:swing(12, 0); seen:guess(2, "Crush")
		expect.equal(seen:fact(99, 2, "Crush"), "Known")
		-- faster than the eye: the answer is here before the weapon is seen to touch
		seen:swing(12.5, 520)
		expect.equal(seen:fact(520 % 256, 2, "Crush"), "New"); expect.equal(seen:guess(2, "Crush"), false, "not a second time")
		expect.equal(seen:fact(520 % 256, 2, "Sever"), "Rest")
		for i = 13, 40 do seen:swing(i, 600 + i) end
		expect.equal(#seen.swings, 3)
	end)

	t.test("feedback: the player's step is light, a giant's is not", function()
		local Kit = require(ReplicatedStorage.VoxelCore.Kit)
		local function weight(name)
			local grid = Kit.get(name).build(1, 0.3, 1)
			return Feedback.weight(grid.count * grid.voxelSize ^ 3), grid.count * grid.voxelSize ^ 3
		end
		local player, volume = weight("Player")
		local brute = weight("Brute")
		expect.truthy(player < 0.1, `player {player}, {volume}`); expect.truthy(brute > player + 0.05, `brute {brute}`)
		return string.format("player %.2f (%.1f cubic studs), brute %.2f", player, volume, brute)
	end)
end
