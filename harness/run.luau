--!nocheck
--[[
	LuauCodes - test runner
	Author: Sar
	Started by `python luaucodes.py test <project>`. Runs every *.spec.luau in the project's tests folder.
]]

local RobloxMock = require("./RobloxMock")
local Project = require("./Project")
local generated = require("../generated/project")

local passed, failed = 0, 0

local t = {}

-- Fresh world with the project loaded and Play pressed.
-- options: { published = bool, echo = bool, beforePlay = function(world) }
function t.play(options)
	options = options or {}
	local world = RobloxMock.new({ published = options.published, echo = options.echo })
	if options.beforePlay then
		Project.load(world, generated.tree)
		options.beforePlay(world)
		-- run the server scripts that were loaded
		for _, d in ipairs(world.game:GetService("ServerScriptService"):GetDescendants()) do
			if d.ClassName == "Script" then world.runScript(d) end
		end
		world.advance(0)
	else
		Project.play(world, generated.tree)
	end
	world.find = function(path) return Project.find(world, path) end
	return world
end

-- Empty world with no project loaded, for testing small pieces by hand
function t.emptyWorld(options)
	return RobloxMock.new(options)
end

function t.test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("  PASS  " .. name)
	else
		failed += 1
		print("  FAIL  " .. name .. "\n        " .. tostring(err))
	end
end

function t.expect(cond, msg)
	if not cond then error(msg or "expectation failed", 2) end
end

function t.expectEq(actual, expected, msg)
	if actual ~= expected then
		error(string.format("%s: expected %s, got %s", msg or "value", tostring(expected), tostring(actual)), 2)
	end
end

function t.expectNoErrors(world)
	if #world.errors > 0 then
		error("script errors:\n" .. table.concat(world.errors, "\n---\n"), 2)
	end
end

for _, spec in ipairs(generated.specs) do
	print("\n" .. spec.name)
	spec.run(t)
end

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
	error("Some tests failed", 0)
end
