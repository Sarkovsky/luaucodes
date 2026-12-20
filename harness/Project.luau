--!nocheck
--[[
	LuauCodes - Project loader
	Author: Sar
	Builds a project's scripts into a mock world the way Studio lays them out,
	then starts its server Scripts like pressing Play.

	Folder layout (same naming idea as Rojo):
	  <project>/ServerScriptService/Foo.server.lua  -> Script "Foo"
	  <project>/StarterPlayer/StarterPlayerScripts/Bar.client.lua -> LocalScript "Bar"
	  <project>/ReplicatedStorage/Baz.lua (or .luau) -> ModuleScript "Baz"
	  any other folder -> Folder
	Top-level folder names must be Roblox service names.
]]

local Project = {}

local serviceAliases = {
	-- Folders under StarterPlayer are plain containers in this mock
	StarterPlayer = "StarterPlayer",
}

local function build(world, node, parent)
	local inst
	if node.class == "Folder" then
		inst = world.Instance.new("Folder")
		inst.Name = node.name
		inst.Parent = parent
	else
		inst = world.makeScript(node.class, node.name, node.source, parent)
	end
	for _, child in ipairs(node.children or {}) do
		build(world, child, inst)
	end
	return inst
end

-- Put every file of the project tree into the world. Returns a list of server Scripts.
function Project.load(world, tree)
	local scripts = {}
	for _, top in ipairs(tree) do
		local serviceName = serviceAliases[top.name] or top.name
		local ok, service = pcall(function()
			return world.game:GetService(serviceName)
		end)
		if not ok then
			error("Top-level folder '" .. top.name .. "' is not a Roblox service this tool knows", 0)
		end
		for _, child in ipairs(top.children or {}) do
			local inst = build(world, child, service)
			if inst.ClassName == "Script" then table.insert(scripts, inst) end
			for _, d in ipairs(inst:GetDescendants()) do
				if d.ClassName == "Script" then table.insert(scripts, d) end
			end
		end
	end
	return scripts
end

-- Load the project and press Play: run every server Script in a ServerScriptService or Workspace.
function Project.play(world, tree)
	local scripts = Project.load(world, tree)
	for _, s in ipairs(scripts) do
		local sss = world.game:GetService("ServerScriptService")
		if s:IsDescendantOf(sss) or s:IsDescendantOf(world.workspace) then
			world.runScript(s)
		end
	end
	world.advance(0)
	return world
end

-- Find an instance by a dotted path, e.g. "ReplicatedStorage.Config"
function Project.find(world, path)
	local current = world.game
	for part in string.gmatch(path, "[^%.]+") do
		local nextInst = current:FindFirstChild(part)
		if not nextInst then
			error("Could not find '" .. part .. "' in " .. current:GetFullName(), 2)
		end
		current = nextInst
	end
	return current
end

return Project
