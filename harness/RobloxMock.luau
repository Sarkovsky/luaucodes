--!nocheck
--[[
	RobloxMock - an offline stand-in for the Roblox engine, so server scripts
	can be run and tested without Studio. Part of LuauCodes.
	Author: Sar

	What it imitates: Instances (properties, children, attributes, Clone, Destroy),
	game:GetService, Players and characters, RemoteEvents, Humanoids, DataStores,
	TweenService, Debris, task.* with a virtual clock, Vector3/CFrame/Color3/UDim2/Enum.

	What it does NOT imitate: physics, rendering, real networking or replication,
	animations, sound. Passing here means the game logic is right; always do a
	final Play test in Studio.
]]

local RobloxMock = {}

local realPrint, realTypeof = print, typeof

---------------------------------------------------------------- Datatypes
local Vector3 = {}
local V3meta = {}
local function v3(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V3meta)
end
local function isV3(v) return getmetatable(v) == V3meta end
V3meta.__add = function(a, b) return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3meta.__sub = function(a, b) return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3meta.__unm = function(a) return v3(-a.X, -a.Y, -a.Z) end
V3meta.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	if type(b) == "number" then return v3(a.X * b, a.Y * b, a.Z * b) end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3meta.__div = function(a, b)
	if type(b) == "number" then return v3(a.X / b, a.Y / b, a.Z / b) end
	return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3meta.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3meta.__tostring = function(a) return string.format("%g, %g, %g", a.X, a.Y, a.Z) end
V3meta.__index = function(a, k)
	if k == "Magnitude" then
		return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
	elseif k == "Unit" then
		local m = math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
		return m > 0 and v3(a.X / m, a.Y / m, a.Z / m) or v3(0, 0, 0)
	end
	error(tostring(k) .. " is not a valid member of Vector3", 2)
end
Vector3.new = v3
Vector3.zero = v3(0, 0, 0)
Vector3.one = v3(1, 1, 1)

local CFrame = {}
function CFrame.new(pos, look)
	pos = pos or Vector3.zero
	return { Position = pos, LookVector = look and (look - pos).Unit or v3(0, 0, -1) }
end

local Color3 = {}
function Color3.new(r, g, b) return { R = r or 0, G = g or 0, B = b or 0 } end
function Color3.fromRGB(r, g, b) return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255) end

local UDim2 = {}
function UDim2.new(xs, xo, ys, yo) return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } } end

local TweenInfo = {}
function TweenInfo.new(t) return { Time = t or 1 } end

local enumCache = {}
local Enum = setmetatable({}, {
	__index = function(_, category)
		enumCache[category] = enumCache[category] or setmetatable({}, {
			__index = function(t, item)
				local e = { Name = item, EnumType = category }
				rawset(t, item, e)
				return e
			end,
		})
		return enumCache[category]
	end,
})

---------------------------------------------------------------- World
function RobloxMock.new(options)
	options = options or {}
	local world = {
		now = 0,
		log = {},          -- { kind = "print"|"warn"|"error", text }
		errors = {},       -- script errors (would be red in Studio Output)
		clientLog = {},    -- [player] = { {remote, args} }
		dataStores = {},   -- [name] = { [key] = value }
		published = options.published or false,
		randomOverride = nil,
	}

	------------------------------------------------------------ Scheduler
	local queue, seq = {}, 0

	local function reportError(err, co)
		local text = tostring(err)
		if co then text = text .. "\n" .. debug.traceback(co) end
		table.insert(world.errors, text)
		table.insert(world.log, { kind = "error", text = text })
	end

	local function resume(co, ...)
		local ok, err = coroutine.resume(co, ...)
		if not ok then reportError(err, co) end
	end

	local function push(item)
		seq += 1
		item.seq = seq
		table.insert(queue, item)
	end

	local task = {}
	function task.spawn(f, ...)
		local co = type(f) == "thread" and f or coroutine.create(f)
		resume(co, ...)
		return co
	end
	function task.defer(f, ...)
		local co = type(f) == "thread" and f or coroutine.create(f)
		push({ time = world.now, co = co, args = table.pack(...) })
		return co
	end
	function task.delay(t, f, ...)
		local co = type(f) == "thread" and f or coroutine.create(f)
		push({ time = world.now + (t or 0), co = co, args = table.pack(...) })
		return co
	end
	function task.wait(t)
		t = math.max(t or 0, 1 / 60)
		local co = coroutine.running()
		assert(co and coroutine.isyieldable(), "task.wait called outside a script thread")
		push({ time = world.now + t, co = co, start = world.now, isWait = true })
		return coroutine.yield()
	end

	-- Move the virtual clock forward, running everything that comes due
	-- Pause/resume, like Studio's Pause button: a paused world runs nothing and its clock stands still
	world.paused = false
	function world.pause() world.paused = true end
	function world.resume() world.paused = false end

	function world.advance(dt)
		if world.paused then return end
		local target = world.now + dt
		while true do
			local bestIndex, best
			for i, item in ipairs(queue) do
				if item.time <= target and (not best or item.time < best.time
					or (item.time == best.time and item.seq < best.seq)) then
					bestIndex, best = i, item
				end
			end
			if not best then break end
			table.remove(queue, bestIndex)
			world.now = math.max(world.now, best.time)
			if coroutine.status(best.co) == "suspended" then
				if best.isWait then
					resume(best.co, world.now - best.start)
				else
					resume(best.co, table.unpack(best.args, 1, best.args.n))
				end
			end
		end
		world.now = target
	end

	------------------------------------------------------------ Signals
	local function newSignal()
		local handlers = {}
		local signal = {}
		function signal:Connect(fn)
			local conn = { Connected = true }
			handlers[conn] = fn
			function conn:Disconnect()
				conn.Connected = false
				handlers[conn] = nil
			end
			return conn
		end
		function signal:Once(fn)
			local conn
			conn = signal:Connect(function(...)
				conn:Disconnect()
				fn(...)
			end)
			return conn
		end
		function signal:Wait()
			local co = coroutine.running()
			signal:Once(function(...) task.spawn(co, ...) end)
			return coroutine.yield()
		end
		function signal:Fire(...)
			local list = {}
			for _, fn in pairs(handlers) do table.insert(list, fn) end
			for _, fn in ipairs(list) do task.spawn(fn, ...) end
		end
		return signal
	end

	------------------------------------------------------------ Instances
	local NIL = {}
	local state = setmetatable({}, { __mode = "k" })

	-- Known properties per class, with defaults (NIL = property exists but is nil)
	local classProps = {
		Instance = { Archivable = true },
		Folder = {},
		Model = { PrimaryPart = NIL, WorldPivot = NIL },
		Part = { Size = v3(4, 1, 2), Position = v3(0, 0, 0), Color = Color3.new(0.6, 0.6, 0.6),
			Anchored = false, CanCollide = true, CanQuery = true, CanTouch = true,
			Material = Enum.Material.Plastic, Transparency = 0, Shape = Enum.PartType.Block,
			CFrame = NIL },
		Humanoid = { Health = 100, MaxHealth = 100, WalkSpeed = 16, JumpPower = 50 },
		ForceField = { Visible = true },
		RemoteEvent = {},
		ScreenGui = { ResetOnSpawn = true, Enabled = true },
		TextLabel = { Size = NIL, Position = NIL, BackgroundTransparency = 0, BackgroundColor3 = NIL,
			TextColor3 = NIL, TextSize = 14, TextWrapped = false, Text = "Label", TextScaled = false,
			Visible = true, ZIndex = 1, AnchorPoint = NIL },
		TextButton = { Size = NIL, Position = NIL, BackgroundTransparency = 0, BackgroundColor3 = NIL,
			TextColor3 = NIL, TextSize = 14, TextWrapped = false, Text = "Button", TextScaled = false,
			Visible = true, ZIndex = 1, AnchorPoint = NIL, AutoButtonColor = true },
		Frame = { Size = NIL, Position = NIL, BackgroundTransparency = 0, BackgroundColor3 = NIL,
			Visible = true, ZIndex = 1, AnchorPoint = NIL },
		Script = { Source = "", Disabled = false, Enabled = true },
		LocalScript = { Source = "", Disabled = false, Enabled = true },
		ModuleScript = { Source = "" },
		Player = { UserId = 0, DisplayName = "", Character = NIL },
		Players = { LocalPlayer = NIL },
		PlayerGui = {}, Backpack = {},
		DataModel = {}, Workspace = {}, ReplicatedStorage = {},
		ServerScriptService = {}, ServerStorage = {}, StarterGui = {}, StarterPlayer = {},
		TweenService = {}, Debris = {}, DataStoreService = {}, UserInputService = {},
		RunService = {}, MessagingService = {}, MemoryStoreService = {},
	}
	local classSignals = {
		Instance = { "AttributeChanged", "ChildAdded", "ChildRemoved", "Destroying" },
		Humanoid = { "Died", "HealthChanged" },
		RemoteEvent = { "OnServerEvent", "OnClientEvent" },
		Players = { "PlayerAdded", "PlayerRemoving" },
		TextButton = { "Activated", "MouseButton1Click" },
		UserInputService = { "InputBegan", "InputEnded" },
	}
	local classIsA = {
		Part = { "BasePart", "PVInstance" }, Model = { "PVInstance" },
		Script = { "BaseScript", "LuaSourceContainer" }, LocalScript = { "BaseScript", "LuaSourceContainer" },
		ModuleScript = { "LuaSourceContainer" }, ScreenGui = { "LayerCollector", "GuiBase" },
		TextLabel = { "GuiObject", "GuiBase" }, TextButton = { "GuiObject", "GuiBase", "GuiButton" },
		Frame = { "GuiObject", "GuiBase" },
	}

	local methods = {}
	local classMethods = {}
	local InstanceMeta = {}

	local function isInstance(v) return state[v] ~= nil end

	local function newInstance(className)
		local props = {}
		local defaults = classProps[className]
		if not defaults then
			error("Unable to create an Instance of type \"" .. tostring(className) .. "\"", 3)
		end
		for k, v in pairs(classProps.Instance) do props[k] = v end
		for k, v in pairs(defaults) do props[k] = v end
		local proxy = setmetatable({}, InstanceMeta)
		state[proxy] = {
			ClassName = className, Name = className, props = props, children = {},
			attributes = {}, signals = {}, parent = nil, destroyed = false,
		}
		return proxy
	end

	local function signalFor(s, name)
		local allowed = false
		for _, n in ipairs(classSignals.Instance) do if n == name then allowed = true end end
		for _, n in ipairs(classSignals[s.ClassName] or {}) do if n == name then allowed = true end end
		if not allowed then return nil end
		s.signals[name] = s.signals[name] or newSignal()
		return s.signals[name]
	end

	InstanceMeta.__index = function(self, key)
		local s = state[self]
		if key == "Name" then return s.Name end
		if key == "ClassName" then return s.ClassName end
		if key == "Parent" then return s.parent end
		local cm = classMethods[s.ClassName]
		if cm and cm[key] then return cm[key] end
		if methods[key] then return methods[key] end
		if s.ClassName == "Part" and key == "CFrame" then
			return CFrame.new(s.props.Position, s.props.Position + (s.look or v3(0, 0, -1)))
		end
		local p = s.props[key]
		if p ~= nil then
			if p == NIL then return nil end
			return p
		end
		local sig = signalFor(s, key)
		if sig then return sig end
		for _, child in ipairs(s.children) do
			if state[child].Name == key then return child end
		end
		error(tostring(key) .. " is not a valid member of " .. s.ClassName .. " \"" .. s.Name .. "\"", 2)
	end

	InstanceMeta.__newindex = function(self, key, value)
		local s = state[self]
		if key == "Name" then
			s.Name = tostring(value)
		elseif key == "Parent" then
			if s.destroyed then
				error("The Parent property of " .. s.Name .. " is locked, current parent: NULL, new parent " ..
					(value and state[value].Name or "nil"), 2)
			end
			if value ~= nil and not isInstance(value) then
				error("Parent must be an Instance or nil", 2)
			end
			local old = s.parent
			if old == value then return end
			if old then
				local list = state[old].children
				for i, c in ipairs(list) do if c == self then table.remove(list, i) break end end
				local sig = state[old].signals.ChildRemoved
				if sig then sig:Fire(self) end
			end
			s.parent = value
			if value then
				table.insert(state[value].children, self)
				local sig = state[value].signals.ChildAdded
				if sig then sig:Fire(self) end
			end
		elseif s.ClassName == "Part" and key == "CFrame" then
			s.props.Position = value.Position
			s.look = value.LookVector
		elseif s.props[key] ~= nil then
			if s.ClassName == "Humanoid" and key == "Health" then
				local wasAlive = s.props.Health > 0
				s.props.Health = math.clamp(value, 0, s.props.MaxHealth)
				local sig = s.signals.HealthChanged
				if sig then sig:Fire(s.props.Health) end
				if wasAlive and s.props.Health <= 0 then
					signalFor(s, "Died"):Fire()
				end
			else
				s.props[key] = value == nil and NIL or value
			end
		else
			error(tostring(key) .. " is not a valid member of " .. s.ClassName .. " \"" .. s.Name .. "\"", 2)
		end
	end

	InstanceMeta.__tostring = function(self) return state[self].Name end

	function methods:GetChildren()
		local copy = {}
		for i, c in ipairs(state[self].children) do copy[i] = c end
		return copy
	end
	function methods:GetDescendants()
		local out = {}
		local function walk(inst)
			for _, c in ipairs(state[inst].children) do
				table.insert(out, c)
				walk(c)
			end
		end
		walk(self)
		return out
	end
	function methods:FindFirstChild(name, recursive)
		for _, c in ipairs(state[self].children) do
			if state[c].Name == name then return c end
		end
		if recursive then
			for _, c in ipairs(state[self].children) do
				local found = c:FindFirstChild(name, true)
				if found then return found end
			end
		end
		return nil
	end
	function methods:IsA(className)
		local s = state[self]
		if s.ClassName == className or className == "Instance" then return true end
		for _, base in ipairs(classIsA[s.ClassName] or {}) do
			if base == className then return true end
		end
		return false
	end
	function methods:FindFirstChildOfClass(className)
		for _, c in ipairs(state[self].children) do
			if state[c].ClassName == className then return c end
		end
		return nil
	end
	function methods:FindFirstChildWhichIsA(className)
		for _, c in ipairs(state[self].children) do
			if c:IsA(className) then return c end
		end
		return nil
	end
	function methods:WaitForChild(name, timeout)
		local found = self:FindFirstChild(name)
		local waited = 0
		while not found do
			if timeout and waited >= timeout then return nil end
			waited += task.wait(0.1)
			found = self:FindFirstChild(name)
		end
		return found
	end
	function methods:IsDescendantOf(ancestor)
		local p = state[self].parent
		while p do
			if p == ancestor then return true end
			p = state[p].parent
		end
		return false
	end
	function methods:GetFullName()
		local parts = {}
		local inst = self
		while inst and state[inst].ClassName ~= "DataModel" do
			table.insert(parts, 1, state[inst].Name)
			inst = state[inst].parent
		end
		return table.concat(parts, ".")
	end
	function methods:SetAttribute(name, value)
		local s = state[self]
		if s.attributes[name] == value then return end
		s.attributes[name] = value
		local sig = s.signals.AttributeChanged
		if sig then sig:Fire(name) end
	end
	function methods:GetAttribute(name) return state[self].attributes[name] end
	function methods:GetAttributes()
		local copy = {}
		for k, v in pairs(state[self].attributes) do copy[k] = v end
		return copy
	end
	function methods:ClearAllChildren()
		for _, c in ipairs(self:GetChildren()) do c:Destroy() end
	end
	function methods:Destroy()
		local s = state[self]
		if s.destroyed then return end
		local sig = s.signals.Destroying
		if sig then sig:Fire() end
		for _, c in ipairs(self:GetChildren()) do c:Destroy() end
		self.Parent = nil
		s.destroyed = true
	end
	function methods:Clone()
		local s = state[self]
		local copy = newInstance(s.ClassName)
		local cs = state[copy]
		cs.Name = s.Name
		for k, v in pairs(s.props) do cs.props[k] = v end
		for k, v in pairs(s.attributes) do cs.attributes[k] = v end
		cs.look = s.look
		for _, c in ipairs(s.children) do c:Clone().Parent = copy end
		return copy
	end

	------------------------------------------------------------ Class behavior
	classMethods.Humanoid = {
		TakeDamage = function(self, amount)
			local char = state[self].parent
			if char and char:FindFirstChildOfClass("ForceField") then return end
			self.Health = self.Health - amount
		end,
	}

	classMethods.RemoteEvent = {
		FireClient = function(self, player, ...)
			assert(isInstance(player) and player.ClassName == "Player", "FireClient: player argument must be a Player")
			world.clientLog[player] = world.clientLog[player] or {}
			table.insert(world.clientLog[player], { remote = self.Name, args = table.pack(...) })
			if world.clientPlayer == player then self.OnClientEvent:Fire(...) end
		end,
		FireAllClients = function(self, ...)
			for _, p in ipairs(world.Players:GetPlayers()) do self:FireClient(p, ...) end
		end,
		FireServer = function(self, ...)
			if not world.clientPlayer then error("FireServer can only be called from the client") end
			self.OnServerEvent:Fire(world.clientPlayer, ...)
		end,
	}

	------------------------------------------------------------ DataModel + services
	local game = newInstance("DataModel")
	state[game].Name = "Game"
	local closeHandlers = {}

	local function makeService(className)
		local svc = newInstance(className)
		state[svc].Name = className
		svc.Parent = game
		return svc
	end

	local workspace = makeService("Workspace")
	local Players = makeService("Players")
	world.Players = Players
	for _, name in ipairs({ "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui",
		"StarterPlayer", "TweenService", "Debris", "DataStoreService", "UserInputService", "RunService",
		"MessagingService", "MemoryStoreService" }) do
		makeService(name)
	end

	classMethods.DataModel = {
		GetService = function(self, name)
			local svc = self:FindFirstChild(name)
			if not svc then error("'" .. tostring(name) .. "' is not a valid Service name", 2) end
			return svc
		end,
		BindToClose = function(self, fn) table.insert(closeHandlers, fn) end,
	}

	local nextUserId = 1000
	classMethods.Players = {
		GetPlayers = function(self)
			local list = {}
			for _, c in ipairs(self:GetChildren()) do
				if c.ClassName == "Player" then table.insert(list, c) end
			end
			return list
		end,
		GetPlayerByUserId = function(self, id)
			for _, p in ipairs(self:GetPlayers()) do
				if p.UserId == id then return p end
			end
			return nil
		end,
	}

	classMethods.TweenService = {
		Create = function(self, inst, info, goals)
			return {
				Play = function()
					task.delay(info.Time, function()
						if inst.Parent then
							for k, v in pairs(goals) do inst[k] = v end
						end
					end)
				end,
				Cancel = function() end,
			}
		end,
	}

	classMethods.Debris = {
		AddItem = function(self, inst, lifetime)
			task.delay(lifetime or 10, function() inst:Destroy() end)
		end,
	}

	classMethods.RunService = {
		IsStudio = function() return true end,
		IsServer = function() return true end,
		IsClient = function() return false end,
	}

	local function deepCopy(v)
		if type(v) ~= "table" then return v end
		local out = {}
		for k, x in pairs(v) do out[k] = deepCopy(x) end
		return out
	end

	classMethods.DataStoreService = {
		GetDataStore = function(self, name)
			if not world.published then
				error("You must publish this place to the web to access DataStore.", 2)
			end
			world.dataStores[name] = world.dataStores[name] or {}
			local data = world.dataStores[name]
			return {
				GetAsync = function(_, key) return deepCopy(data[key]) end,
				SetAsync = function(_, key, value) data[key] = deepCopy(value) end,
				UpdateAsync = function(_, key, fn)
					local result = fn(deepCopy(data[key]))
					if result ~= nil then data[key] = deepCopy(result) end
					return deepCopy(result)
				end,
				RemoveAsync = function(_, key) data[key] = nil end,
			}
		end,
	}

	------------------------------------------------------------ Script environment
	local function mockTypeof(v)
		if isInstance(v) then return "Instance" end
		if isV3(v) then return "Vector3" end
		return realTypeof(v)
	end

	local function out(kind, ...)
		local parts = table.pack(...)
		for i = 1, parts.n do parts[i] = tostring(parts[i]) end
		local text = table.concat(parts, " ", 1, parts.n)
		table.insert(world.log, { kind = kind, text = text })
		if options.echo then realPrint((kind == "warn" and "[WARN] " or "") .. text) end
	end

	local mockMath = setmetatable({
		random = function(...)
			if world.randomOverride then return world.randomOverride(...) end
			return math.random(...)
		end,
	}, { __index = math })

	local mockOs = setmetatable({
		clock = function() return world.now end,
		time = function() return world.now end,
	}, { __index = os })

	local moduleCache = {}
	local baseEnv = setmetatable({
		game = game, workspace = workspace, Workspace = workspace,
		Instance = { new = function(className, parent)
			local inst = newInstance(className)
			if parent then inst.Parent = parent end
			return inst
		end },
		Vector3 = Vector3, CFrame = CFrame, Vector2 = { new = function(x, y) return { X = x or 0, Y = y or 0 } end }, Color3 = Color3, UDim2 = UDim2,
		TweenInfo = TweenInfo, Enum = Enum, task = task,
		typeof = mockTypeof, math = mockMath, os = mockOs,
		print = function(...) out("print", ...) end,
		warn = function(...) out("warn", ...) end,
		tick = function() return world.now end,
		time = function() return world.now end,
		wait = task.wait, spawn = task.spawn, delay = task.delay,
	}, { __index = _G })

	local function compile(scriptInst)
		local fn, err = loadstring(scriptInst.Source, "=" .. scriptInst:GetFullName())
		if not fn then error("Syntax error in " .. scriptInst:GetFullName() .. ": " .. tostring(err), 0) end
		local env = setmetatable({ script = scriptInst }, { __index = baseEnv })
		env.require = function(target)
			if not isInstance(target) or target.ClassName ~= "ModuleScript" then
				error("Attempted to call require with invalid argument(s).", 2)
			end
			local cached = moduleCache[target]
			if cached then
				if cached.loading then error("Recursive require detected", 2) end
				if cached.failed then error("Requested module experienced an error while loading", 2) end
				return cached.value
			end
			cached = { loading = true }
			moduleCache[target] = cached
			local ok, result = pcall(compile(target))
			cached.loading = false
			if not ok then
				cached.failed = true
				reportError(result)
				error("Requested module experienced an error while loading", 2)
			end
			cached.value = result
			return result
		end
		setfenv(fn, env)
		return fn
	end

	------------------------------------------------------------ Harness helpers
	world.game = game
	world.workspace = workspace
	world.Instance = baseEnv.Instance
	world.Vector3 = Vector3
	world.CFrame = CFrame
	world.newInstance = newInstance

	-- Build a Script/ModuleScript/LocalScript with source text
	function world.makeScript(className, name, source, parent)
		local s = newInstance(className)
		s.Name = name
		s.Source = source
		if parent then s.Parent = parent end
		return s
	end

	-- Run a server Script the way Studio does when Play starts
	function world.runScript(scriptInst)
		local ok, fn = pcall(compile, scriptInst)
		if not ok then
			reportError(fn)
			return
		end
		task.spawn(fn)
	end

	-- require() a ModuleScript from test code (shares the same cache as scripts)
	function world.require(moduleInst)
		local probe = compile(world.makeScript("Script", "TestRequire", "return require(...)"))
		return probe(moduleInst)
	end

	-- Add a player with a character standing at `position`
	function world.addPlayer(name, position)
		nextUserId += 1
		local player = newInstance("Player")
		player.Name = name
		player.UserId = nextUserId
		player.DisplayName = name
		newInstance("PlayerGui").Parent = player
		newInstance("Backpack").Parent = player

		local char = newInstance("Model")
		char.Name = name
		local root = newInstance("Part")
		root.Name = "HumanoidRootPart"
		root.Position = position or v3(0, 3, 0)
		root.Parent = char
		local hum = newInstance("Humanoid")
		hum.Parent = char
		char.PrimaryPart = root
		char.Parent = workspace
		player.Character = char

		player.Parent = Players
		Players.PlayerAdded:Fire(player)
		return player
	end

	function world.removePlayer(player)
		Players.PlayerRemoving:Fire(player)
		player.Parent = nil
		if player.Character then player.Character:Destroy() end
	end

	-- Run a LocalScript as `player`'s client (one client at a time; FireServer comes from this player)
	function world.runLocalScript(scriptInst, player)
		world.clientPlayer = player
		world.Players.LocalPlayer = player
		world.runScript(scriptInst)
	end

	-- The client presses a key, e.g. world.pressKey("P")
	function world.pressKey(keyName, gameProcessed)
		local input = { KeyCode = Enum.KeyCode[keyName], UserInputType = Enum.UserInputType.Keyboard }
		world.game:GetService("UserInputService").InputBegan:Fire(input, gameProcessed or false)
	end

	-- The client clicks a TextButton
	function world.click(button)
		assert(button.ClassName == "TextButton", "world.click needs a TextButton")
		button.Activated:Fire()
		button.MouseButton1Click:Fire()
	end

	-- Print a GUI tree as lines a renderer can draw (used for screenshots)
	function world.dumpGui(gui)
		local function fmt(v)
			if v == nil then return "-" end
			if type(v) == "table" and v.X and type(v.X) == "table" then
				return string.format("%g,%g,%g,%g", v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset)
			end
			if type(v) == "table" and v.R then return string.format("%g,%g,%g", v.R, v.G, v.B) end
			if type(v) == "table" and v.X then return string.format("%g,%g", v.X, v.Y) end
			return (tostring(v):gsub("[\t\n]", " "))
		end
		local function walk(inst, depth)
			local c = inst.ClassName
			if c == "Frame" or c == "TextLabel" or c == "TextButton" then
				local text = (c ~= "Frame") and inst.Text or nil
				realPrint(table.concat({ "GUI", depth, c, inst.Name, tostring(inst.Visible), fmt(inst.Size),
					fmt(inst.Position), fmt(inst.AnchorPoint), fmt(inst.BackgroundColor3),
					fmt(inst.BackgroundTransparency), fmt(text), fmt(c ~= "Frame" and inst.TextColor3 or nil),
					fmt(c ~= "Frame" and inst.TextSize or nil), fmt(inst.ZIndex) }, "\t"))
			end
			for _, child in ipairs(inst:GetChildren()) do walk(child, depth + 1) end
		end
		walk(gui, 0)
	end

	-- Simulate a client calling RemoteEvent:FireServer(...)
	function world.fireServer(player, remote, ...)
		remote.OnServerEvent:Fire(player, ...)
	end

	-- Move/turn a player's character
	function world.place(player, position, lookAt)
		local root = player.Character.HumanoidRootPart
		root.CFrame = CFrame.new(position, lookAt or (position + v3(0, 0, -1)))
	end

	-- Messages a remote sent to one player (newest last)
	function world.messagesFor(player, remoteName)
		local list = {}
		for _, entry in ipairs(world.clientLog[player] or {}) do
			if not remoteName or entry.remote == remoteName then
				table.insert(list, entry.args[1])
			end
		end
		return list
	end

	function world.lastMessage(player, remoteName)
		local list = world.messagesFor(player, remoteName)
		return list[#list]
	end

	function world.logContains(kind, pattern)
		for _, entry in ipairs(world.log) do
			if (not kind or entry.kind == kind) and string.find(entry.text, pattern, 1, true) then
				return true
			end
		end
		return false
	end

	-- Run game:BindToClose handlers (server shutdown)
	function world.close()
		for _, fn in ipairs(closeHandlers) do task.spawn(fn) end
	end

	return world
end

return RobloxMock
