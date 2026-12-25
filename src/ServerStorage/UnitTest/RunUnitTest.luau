-- Runs every ModuleScript in UnitTest.Cases. Each returns function(t), using t.test(name, fn) and t.expect.
-- Usage (server, in Play): require(ServerStorage.UnitTest.RunUnitTest)(filter?, timeout?)
-- A case may return a string, which is reported next to its result.
local ServerStorage = game:GetService("ServerStorage")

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

return function(filter, timeout)
	timeout = timeout or 10
	local totals = { run = 0, passed = 0, failed = 0, lines = {} }
	local modules = ServerStorage.UnitTest.Cases:GetChildren()
	table.sort(modules, function(a, b) return a.Name < b.Name end)
	for _, module in modules do
		if filter == nil or string.find(module.Name, filter, 1, true) then
			local t = { expect = expect }
			function t.test(name, fn)
				local done, ok, result = false, false, nil
				task.spawn(function()
					ok, result = pcall(fn)
					done = true
				end)
				local waited = 0
				while not done and waited < timeout do waited += task.wait() end
				local status = if not done then "TIMEOUT" elseif ok then "PASS" else "FAIL"
				totals.run += 1
				if status == "PASS" then totals.passed += 1 else totals.failed += 1 end
				local line = string.format("[%s] %s > %s%s", status, module.Name, name, if result ~= nil then " | " .. tostring(result) else "")
				table.insert(totals.lines, line)
				if status == "PASS" then print(line) else warn(line) end
			end
			local okRequire, case = pcall(require, module)
			local okRun, err = okRequire, case
			if okRequire then okRun, err = pcall(case, t) end
			if not okRun then
				totals.run += 1; totals.failed += 1
				table.insert(totals.lines, "[FAIL] " .. module.Name .. " could not run: " .. tostring(err))
			end
		end
	end
	if totals.run == 0 then
		totals.run, totals.failed = 1, 1
		table.insert(totals.lines, `[FAIL] no test matched filter {tostring(filter)}`)
	end
	table.insert(totals.lines, string.format("[SUMMARY] %d run, %d passed, %d failed", totals.run, totals.passed, totals.failed))
	return table.concat(totals.lines, "\n")
end
