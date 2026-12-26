-- Tests and bouts take a seed per run: 1, 2, 3 and so on. Then the first number drawn has to differ from run to run, or all of
-- them try the same thing.
return function(t)
	local expect = t.expect

	t.test("random: seeds that follow each other spread, from the first number on", function()
		for nth = 1, 3 do
			local tenths, last, apart = table.create(10, 0), nil, 0
			for seed = 1, 200 do
				local random = Random.new(seed)
				local x = 0
				for _ = 1, nth do x = random:NextNumber() end
				expect.truthy(x >= 0 and x < 1)
				tenths[math.floor(x * 10) + 1] += 1
				apart += if last then math.abs(x - last) else 0
				last = x
			end
			for i, n in tenths do expect.truthy(n >= 6 and n <= 40, `number {nth}: {n} of 200 between {(i - 1) / 10} and {i / 10}`) end
			expect.truthy(apart / 199 > 0.1, `number {nth}: neighbours are {apart / 199} apart`)
		end
	end)
end
