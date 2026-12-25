-- Same matchers as UnitTest.RunUnitTest, for tools/localtest.luau.
local expect = {}
function expect.equal(actual, expected, what)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
	end
end
function expect.truthy(value, what)
	if not value then error((what or "value") .. ": expected truthy, got " .. tostring(value), 2) end
end
function expect.near(actual, expected, tolerance, what)
	if math.abs(actual - expected) > tolerance then
		error(string.format("%s: expected %s within %s of %s", what or "value", tostring(actual), tostring(tolerance), tostring(expected)), 2)
	end
end
return expect
