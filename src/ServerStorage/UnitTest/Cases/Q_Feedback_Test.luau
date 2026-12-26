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

	t.test("feedback: heavier is deeper and longer, weaker is quieter, a repeated contact neither hangs nor jolts", function()
		local light, heavy, weak = Feedback.scaled("Flesh", 1, 0), Feedback.scaled("Flesh", 1, 1), Feedback.scaled("Flesh", 0, 0)
		expect.truthy(heavy.sounds[1].speed < light.sounds[1].speed); expect.truthy(heavy.hold > light.hold)
		expect.truthy(weak.sounds[1].volume < light.sounds[1].volume); expect.truthy(weak.sounds[1].volume > 0)
		local again = Feedback.scaled("Parried", 1, 0.5, true)
		expect.equal(again.hold, 0); expect.equal(again.push, 0); expect.truthy(again.sparks > 0 and again.flash > 0)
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
		expect.equal(seen:fact(517 % 256, 2, "Heavy"), "Known", "the same to eye and ear")
		expect.equal(seen:fact(517 % 256, 2, "Sever"), "Rest", "the limb is news")
		expect.equal(seen:fact(517 % 256, 2, "Parried"), "Rest", "a wrong guess is corrected")
		expect.equal(seen:fact(517 % 256, 3, "Shield"), "Known"); expect.equal(seen:fact(517 % 256, 4, "Flesh"), "New", "a body the guess missed")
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
