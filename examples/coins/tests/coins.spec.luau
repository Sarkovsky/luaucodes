--!nocheck
-- Example tests for LuauCodes. Author: Sar
return function(t)
	t.test("server starts and creates the remote", function()
		local world = t.play()
		t.expectNoErrors(world)
		t.expect(world.logContains("print", "Coin server ready"), "ready message missing")
		t.expect(world.find("ReplicatedStorage.CollectCoin"), "remote missing")
	end)

	t.test("new players start with 0 coins", function()
		local world = t.play()
		local player = world.addPlayer("Player1")
		t.expectEq(player:GetAttribute("Coins"), 0, "starting coins")
	end)

	t.test("collecting gives coins, with a 1 second limit", function()
		local world = t.play()
		local player = world.addPlayer("Player1")
		local remote = world.find("ReplicatedStorage.CollectCoin")
		world.fireServer(player, remote)
		world.fireServer(player, remote) -- too soon, ignored
		t.expectEq(player:GetAttribute("Coins"), 5, "after spam")
		world.advance(1)
		world.fireServer(player, remote)
		t.expectEq(player:GetAttribute("Coins"), 10, "after waiting")
		t.expectNoErrors(world)
	end)

	t.test("coins stop at the maximum", function()
		local world = t.play()
		local player = world.addPlayer("Player1")
		local remote = world.find("ReplicatedStorage.CollectCoin")
		for _ = 1, 30 do
			world.fireServer(player, remote)
			world.advance(1)
		end
		t.expectEq(player:GetAttribute("Coins"), 100, "capped coins")
	end)
end
