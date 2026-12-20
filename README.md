# LuauCodes

Run and test Roblox Luau scripts on your computer, without opening Roblox Studio. Author: Sar.

LuauCodes includes a stand-in for the parts of the Roblox engine that server scripts use. Your scripts run against it as if you'd pressed **Play**, and you can write tests that add players, fire RemoteEvents, move the clock forward and check the results.

## What it can do

- **test:** runs your project's `*.spec.luau` tests and prints PASS or FAIL for each one.
- **play:** starts your server scripts like pressing Play and prints what they'd show in Output.
- **check:** checks every script for syntax errors.

The fake engine covers:

- Instances: properties, children, attributes, `Clone`, `Destroy`, `FindFirstChild`, `WaitForChild`, `IsA`
- `game:GetService`, Players and player characters, RemoteEvents
- Humanoids: health, `TakeDamage`, `Died`, ForceFields
- DataStores: in memory, or failing like an unpublished place
- TweenService, Debris, and `task.wait`, `task.delay` and `task.spawn` with a virtual clock
- Vector3, CFrame (position and LookVector), Color3, UDim2, Enum

It does **not** cover physics, rendering, real networking, animation, sound or the client side (LocalScripts are loaded but not run). Passing tests mean your logic is right. Always do a final Play test in Studio.

## Setup (Windows)

1. Install [Python 3](https://www.python.org/downloads/).
2. Download the Luau runtime from the [Luau releases page](https://github.com/luau-lang/luau/releases). On Windows that's `luau-windows.zip`.
3. Unzip it and put `luau.exe` in this folder, next to `luaucodes.py`.

On Mac or Linux, put `luau` on your PATH or set `LUAU=/path/to/luau`.

## Try the example

```
python luaucodes.py test examples/coins
python luaucodes.py play examples/coins
python luaucodes.py check examples/coins
```

## Your own project

Lay out your scripts in folders named after Roblox services:

```
myproject/
  ServerScriptService/
    GameServer.server.lua      -> Script
  ReplicatedStorage/
    Config.lua                 -> ModuleScript
    Shared/                    -> Folder
      Util.lua                 -> ModuleScript
  StarterPlayer/StarterPlayerScripts/
    Input.client.lua           -> LocalScript
  tests/
    game.spec.luau             -> your tests
```

| File name | Becomes |
|---|---|
| `Name.server.lua` | Script |
| `Name.client.lua` | LocalScript |
| `Name.lua` or `Name.luau` | ModuleScript |
| any folder | Folder |

This is the same naming that Rojo uses, so a Rojo project usually works as-is.

## Writing tests

A spec file returns a function that receives `t`:

```lua
return function(t)
	t.test("collecting gives coins", function()
		local world = t.play()                          -- load the project and press Play
		local player = world.addPlayer("Player1")       -- a player joins
		local remote = world.find("ReplicatedStorage.CollectCoin")
		world.fireServer(player, remote)                -- the client fires the remote
		t.expectEq(player:GetAttribute("Coins"), 5, "coins")
		t.expectNoErrors(world)                         -- no red errors in Output
	end)
end
```

### The `t` helpers

| Helper | What it does |
|---|---|
| `t.play(options)` | New world with your project loaded and Play pressed. Options: `published = true` for working DataStores, `echo = true` to print Output, `beforePlay = function(world)` to change things before scripts start |
| `t.test(name, fn)` | Defines one test |
| `t.expect(cond, msg)` | Fails if `cond` is false |
| `t.expectEq(actual, expected, msg)` | Fails if the two values differ |
| `t.expectNoErrors(world)` | Fails if any script raised an error |

### The `world` helpers

| Helper | What it does |
|---|---|
| `world.addPlayer(name, position)` | A player joins with a character |
| `world.removePlayer(player)` | A player leaves |
| `world.place(player, position, lookAt)` | Moves and turns a character |
| `world.fireServer(player, remote, ...)` | A client fires a RemoteEvent |
| `world.advance(seconds)` | Moves the clock forward and runs anything that comes due |
| `world.find("Service.Child.Child")` | Gets an instance by path |
| `world.require(moduleScript)` | Requires a ModuleScript from a test |
| `world.messagesFor(player, remoteName)` | Everything the server sent that player with `FireClient` |
| `world.lastMessage(player, remoteName)` | The newest of those |
| `world.logContains(kind, text)` | Checks Output: kind is `"print"`, `"warn"` or `"error"` |
| `world.close()` | Shuts the server down (runs `game:BindToClose`) |
| `world.randomOverride = function(...)` | Controls `math.random` for predictable tests |
| `world.dataStores` | What's saved, by store name and key |
| `world.errors` | Every script error so far |
