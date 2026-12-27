--!nocheck
-- The shop page with the real client and the real server: every press is one of a button that is there to be seen. Outside
-- Studio only. What the page says and offers is V_Page_Test, whether it can be read and hit Q_Screens_Test.
return function(t)
	local expect, here = t.expect, t.here
	if not here then
		return
	end
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local UnitTest = game:GetService("ServerStorage").UnitTest
	local Scripts = game:GetService("StarterPlayer").StarterPlayerScripts
	local Game, Screen = require(UnitTest.Game), require(UnitTest.Screen)
	local Catalogue, SessionModel, MenuModel = require(ReplicatedStorage.VoxelNet.Catalogue), require(ReplicatedStorage.VoxelNet.SessionModel), require(ReplicatedStorage.VoxelNet.MenuModel)
	local ShopStage = require(Scripts.ShopStage)
	local Accounts = require(game:GetService("ServerStorage").VoxelLab.Shop.Accounts)
	local Sessions = require(UnitTest.Sessions)

	-- All that has a look can be bought here, and what the player has is kept in `data`.
	local function with(data, link, run)
		here.input.PreferredInput = Enum.PreferredInput.KeyboardAndMouse
		local item, open = Catalogue.item, Accounts.open
		local Looks, WeaponLooks = ReplicatedStorage.VoxelCore.Looks, ReplicatedStorage.VoxelCore.WeaponLooks
		Catalogue.item = function(id)
			local one = if type(id) == "string" then Catalogue.ITEMS[id] else nil
			if not one or one.ready or not (Looks:FindFirstChild(id) or WeaponLooks:FindFirstChild(id)) then return item(id) end
			one = table.clone(one); one.ready = true
			return one
		end
		Accounts.open = function()
			local A = open()
			A.io.store, A.io.doubtful, A.sure = { read = function(key) return data[key] end, update = function(key, change) local new = change(data[key]); if new ~= nil then data[key] = new end end }, false, true
			return A
		end
		local P
		local build = ShopStage.new
		local ok, why = pcall(function()
			local built = nil
			ShopStage.new = function(...) built = build(...); return built end
			P = Game.new(here, link or { up = 0.05, down = 0.05, jitter = 0.02, auto = "Menu" })
			function P.state() return SessionModel.read(P.game.net:GetAttributes()) end
			function P.gui(name) return P.client.gui:FindFirstChild(name) end
			local function shown(g)
				while g and g:IsA("GuiObject") do if not g.Visible then return false end; g = g.Parent end
				return g ~= nil and g:IsA("ScreenGui") and g.Enabled
			end
			function P.find(gui, words)
				for _, d in P.gui(gui):GetDescendants() do
					if d:IsA("TextButton") and shown(d) then
						for _, l in { d, unpack(d:GetDescendants()) } do
							if (l:IsA("TextLabel") or l:IsA("TextButton")) and string.find(string.upper(l.Text), string.upper(words), 1, true) == 1 then return d end
						end
					end
				end
				return nil
			end
			function P.press(gui, words, seconds)
				local button = P.find(gui, words)
				expect.truthy(button ~= nil, `a button "{words}" on {gui}`)
				here.touch(button, "Activated")
				P.run(seconds or 0.5)
			end
			function P.says(name) return (P.gui("CombatShop").Canvas:FindFirstChild(name) or P.gui("CombatShop").Canvas.Panel[name]).Text end
			function P.stage() return built end
			-- Where the cells of the body on the stage are, and the parts of a weapon: outside Studio nothing follows a weld.
			function P.cells()
				local f, out = built.world.fighters[1], {}
				for _, idx in f.grid:occupied() do table.insert(out, f.corner * f.poses[buffer.readu8(f.grid.bone, idx)] * f.grid:center(idx)) end
				return out
			end
			function P.parts(model)
				local out = {}
				for _, p in model:GetChildren() do
					local weld = p:FindFirstChildOfClass("Weld")
					if weld then for sx = -1, 1, 2 do for sy = -1, 1, 2 do for sz = -1, 1, 2 do table.insert(out, model.PrimaryPart.CFrame * weld.C0 * (p.Size * Vector3.new(sx, sy, sz) / 2)) end end end end
				end
				return out
			end
			-- The rectangle of the picture in which all of these points are.
			function P.seen(points)
				local camera, size = workspace.CurrentCamera, workspace.CurrentCamera.ViewportSize
				local k = size.Y / 2 / math.tan(math.rad(camera.FieldOfView) / 2)
				local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
				for _, point in points do
					local at = camera.CFrame:PointToObjectSpace(point)
					local x, y = size.X / 2 + at.X * k / -at.Z, size.Y / 2 - at.Y * k / -at.Z
					x0, y0, x1, y1 = math.min(x0, x), math.min(y0, y), math.max(x1, x), math.max(y1, y)
				end
				return x0, y0, x1, y1
			end
			P.run(2)
			return run(P)
		end)
		if P then P.stop() end
		Catalogue.item, Accounts.open, ShopStage.new = item, open, build
		here.resize(Vector2.new(1280, 720))
		if not ok then error(why, 0) end
		return why
	end
	local function stageOf() return workspace.CombatView:FindFirstChild("ShopStage") end

	t.test("shop page: out of the menu onto the stage; a skin is looked at, bought, worn, and the way leads back", function()
		local data = { User_1 = { version = 1, coins = { Arena = 1000 }, marks = { First = true } } }
		return with(data, nil, function(P)
			local camera = workspace.CurrentCamera
			expect.equal(P.state().stage, "Hall"); expect.equal(P.gui("CombatMenu").Enabled, true); expect.truthy(stageOf(), "it stands ready while the menu is open"); expect.equal(stageOf():FindFirstChild("Fighter_1"), nil, "nobody on it yet")
			local before, faced, standing = camera.CFrame, P.own() and P.own().state.frame, P.fighter()
			P.press("CombatMenu", "Shop")
			expect.equal(P.gui("CombatShop").Enabled, true); expect.equal(P.gui("CombatMenu").Enabled, false, "one page at a time")
			local stage = stageOf(); expect.truthy(stage and stage:FindFirstChild("Fighter_1"), "a body on the stage")
			expect.truthy((camera.CFrame.Position - ShopStage.AT.Position).Magnitude < 40); expect.equal(camera.CameraType, Enum.CameraType.Scriptable); expect.near(camera.FieldOfView, ShopStage.FIELD, 0.01)
			expect.equal(P.says("Title"), "RECRUIT"); expect.truthy(P.find("CombatShop", "Iron Vanguard"))
			-- looking costs nothing and dresses nobody
			P.press("CombatShop", "Iron Vanguard"); expect.equal(P.says("Title"), "IRON VANGUARD"); expect.equal(P.fighter().skin, nil)
			expect.truthy(#stage:GetDescendants() > 0 and stage:FindFirstChild("Fighter_1"):FindFirstChild("Ornament", true), "with its crest")
			P.press("CombatShop", "Buy for 900"); expect.equal(P.says("Title"), "Buy Iron Vanguard?"); expect.equal(data.User_1.coins.Arena, 1000)
			P.press("CombatShop", "Not now"); expect.equal(P.says("Title"), "IRON VANGUARD")
			P.press("CombatShop", "Buy for 900"); P.press("CombatShop", "Buy it", 1)
			expect.equal(data.User_1.coins.Arena, 100); expect.equal(P.says("Said"), "Iron Vanguard is yours."); expect.equal(P.says("Coins1"), "100")
			P.press("CombatShop", "Wear", 2)
			if standing then expect.truthy(P.run(6, function() return P.fighter() and P.fighter().skin == "IronVanguard" end), "and the body in the hall") end
			expect.truthy(P.find("CombatShop", "Take off")); expect.truthy(P.find("CombatShop", "Worn"), "the card says so")
			-- back
			P.press("CombatShop", "Back")
			expect.equal(P.gui("CombatShop").Enabled, false); expect.equal(P.gui("CombatMenu").Enabled, true); expect.truthy(stageOf(), "and it stands ready again")
			expect.equal(camera.CameraType, Enum.CameraType.Custom); expect.truthy(camera.CFrame.LookVector:Dot(before.LookVector) > 0.999 and (camera.CFrame.Position - before.Position).Magnitude < 1, "the camera is where it was")
			if faced and P.own() then expect.truthy(P.own().state.frame.LookVector:Dot(faced.LookVector) > 0.999, "and the body looks where it did") end
			return if standing then "with a body in the hall" else "without a body in the hall"
		end)
	end)

	t.test("shop page: the body stands between the cards and the panel, and has room, on every screen", function()
		return with({}, nil, function(P)
			local out = {}
			local camera = workspace.CurrentCamera
			P.press("CombatMenu", "Shop")
			local gui = P.gui("CombatShop")
			for _, size in { Vector2.new(1280, 720), Vector2.new(844, 390), Vector2.new(667, 375), Vector2.new(932, 430), Vector2.new(1024, 768), Vector2.new(2560, 1080), Vector2.new(820, 1180) } do
				here.resize(size)
				P.press("CombatShop", "Back"); P.client.device(if size.Y < 500 then Enum.PreferredInput.Touch else Enum.PreferredInput.KeyboardAndMouse)
				P.press("CombatMenu", "Shop"); P.run(0.3)
				-- the interface's points are told from the whole screen, like those of the picture
				local place = {}
				for _, item in Screen.lay(gui) do place[item.instance.Name] = place[item.instance.Name] or item end
				local g, name = place.Grip, `{size.X}x{size.Y}`
				expect.truthy(place.Panel.x1 <= size.X and place.Panel.y1 <= size.Y, `{name}: the page is laid out for this screen`)
				local x0, y0, x1, y1 = P.seen(P.cells())
				local up = (y1 - y0) / (g.y1 - g.y0)
				expect.truthy(x1 <= place.Panel.x0, `{name}: from {x0} to {x1}, the panel from {place.Panel.x0}`)
				expect.truthy(place.Notice.y0 >= y1 - 2, `{name}: the line at {place.Notice.y0} is below the feet at {y1}`)
				expect.truthy(y0 >= g.y0 - 4 and y1 <= g.y1 + 4, `{name}: from {y0} to {y1}, between {g.y0} and {g.y1}`)
				expect.truthy(up > 0.55, `{name}: {up} of the height`); expect.truthy((camera.CFrame.Position - ShopStage.AT.Position).Magnitude < 28, `{name}: in the niche`)
				local _, w0, _, w1 = P.seen(P.parts(stageOf():FindFirstChild("Weapon")))
				expect.truthy(w0 >= g.y0 - 20 and w1 <= size.Y, `{name}: the weapon from {w0} to {w1}`)
				-- all the way round, no weapon goes under the panel, nor under the cards by more than its very tip
				local far, trunk, first = -1e9, 1e9, 1e9
				for i = 1, 16 do
					local built = P.stage(); built.turned = i * math.pi / 8; built.idle = 0; P.run(1 / 60)
					local a, _, b = P.seen(P.parts(stageOf():FindFirstChild("Weapon"))); first, far = math.min(first, a), math.max(far, b)
					local f, points = built.world.fighters[1], {}
					for _, idx in f.grid:occupied() do if f.rig.bones[buffer.readu8(f.grid.bone, idx)].name == "Torso" then table.insert(points, f.corner * f.poses[buffer.readu8(f.grid.bone, idx)] * f.grid:center(idx)) end end
					trunk = math.min(trunk, (P.seen(points)))
				end
				expect.truthy(far <= place.Panel.x0, `{name}: the sword reaches {far}, the panel begins at {place.Panel.x0}`); expect.truthy(trunk >= g.x0, `{name}: the trunk from {trunk}, the cards until {g.x0}`)
				local scale = (place.Panel.x1 - place.Panel.x0) / 232
				expect.truthy(first >= g.x0 - 20 * scale, `{name}: the sword from {first}, the cards until {g.x0}`)
				table.insert(out, string.format("%s %d %% high, sword %d before the panel and %d beside the cards", name, up * 100, place.Panel.x0 - far, first - g.x0))
			end
			return table.concat(out, "; ")
		end)
	end)

	-- All of it is added up, whatever side it comes from: see LAMPS in ShopStage.
	t.test("shop page: what falls on the body is white, not too much of it, and there with the first picture", function()
		return with({}, nil, function(P)
			local Lighting, GuiService = game:GetService("Lighting"), game:GetService("GuiService")
			local day = Color3.fromRGB(38, 36, 48); Lighting.Ambient = day
			local said = {}
			local function check(name)
				local least, most, tint = 1e9, 0, 0
				for _, at in P.cells() do
					local sum = Vector3.zero
					for _, light in stageOf():GetDescendants() do
						if light:IsA("Light") and light.Enabled then
							local d = (light.Parent.CFrame.Position - at).Magnitude / light.Range
							if d < 1 then sum += Vector3.new(light.Color.R, light.Color.G, light.Color.B) * light.Brightness * (1 - d * d) ^ 2 end
						end
					end
					local high, low = math.max(sum.X, sum.Y, sum.Z), math.min(sum.X, sum.Y, sum.Z)
					least, most, tint = math.min(least, high), math.max(most, high), math.max(tint, (high - low) / high)
				end
				expect.truthy(tint < 0.08, `{name}: {tint} of it is a colour`); expect.truthy(least > 1.2 and most < 2.4, `{name}: from {least} to {most}`)
				table.insert(said, string.format("%s %.1f to %.1f, %.0f %% colour", name, least, most, tint * 100))
			end
			-- the lamps burn before anybody looks, and stay as they are; the arena keeps its own shade until then
			local function lamps() local out = {}; for i = 1, 4 do table.insert(out, stageOf():FindFirstChild(`Lamp{i}`):FindFirstChildWhichIsA("Light").Brightness) end; return table.concat(out, " ") end
			local ready = lamps(); expect.truthy(tonumber(ready:match("^%S+")) > 2.3, ready); expect.equal(Lighting.Ambient:ToHex(), day:ToHex(), "nobody looks yet")
			P.press("CombatMenu", "Shop", 1 / 60); expect.equal(Lighting.Ambient:ToHex(), ShopStage.AMBIENT:ToHex(), "with the first picture"); expect.equal(GuiService.TouchControlsEnabled, false, "no stick for walking")
			expect.equal(lamps(), ready, "with the first picture")
			local function fire(name) -- it flares up, and burns on
				local most, late, least = 0, 0, 1e9
				for i = 1, 150 do
					P.run(1 / 60); local now = stageOf().Glow:FindFirstChildWhichIsA("Light").Brightness
					expect.equal(lamps(), ready, `{name}: the lamps never change`)
					if i <= 54 then most = math.max(most, now) else late, least = math.max(late, now), math.min(least, now) end
				end
				expect.truthy(most > 5 and most < 7 and late < 5 and least > 3, `{name}: up to {most}, then {least} to {late}`)
			end
			fire("first")
			check("Basic"); P.press("CombatShop", "Weapon skins"); P.press("CombatShop", "Daybreak"); P.press("CombatShop", "In hand"); check("Epic")
			-- the server sets another light meanwhile: that is the one that is given back
			local night = Color3.fromRGB(56, 60, 66); Lighting.Ambient = night; P.run(0.1); expect.equal(Lighting.Ambient:ToHex(), ShopStage.AMBIENT:ToHex())
			P.press("CombatShop", "Back"); expect.equal(Lighting.Ambient:ToHex(), night:ToHex()); expect.equal(GuiService.TouchControlsEnabled, true)
			P.press("CombatMenu", "Shop", 1 / 60); fire("again")
			P.press("CombatShop", "Back"); expect.equal(Lighting.Ambient:ToHex(), night:ToHex(), "a second time")
			for name, light in require(game:GetService("ServerStorage").VoxelLab.ArenaLight).LIGHTS do expect.truthy(light.air.Ambient:ToHex() ~= ShopStage.AMBIENT:ToHex(), `{name} would not be told from it`) end
			return table.concat(said, "; ")
		end)
	end)

	t.test("shop page: the stage stands under every arena, near its middle, where nothing of it is and none of its lamps shine", function()
		local Lab = game:GetService("ServerStorage").VoxelLab
		local Configure = require(Lab.Arenas.Configure)
		local P = require(game:GetService("ServerStorage").UnitTest.Game).new(here, { up = 0.02, down = 0.02, arena = true })
		local ok, why = pcall(function()
			local walls = workspace:FindFirstChild("CombatView")
			local stage = ShopStage.new(walls, { play = function() end }); stage:wait(true)
			local low, high = Vector3.one * 1e9, Vector3.one * -1e9
			for _, w in stage.folder:GetChildren() do
				if w.Name == "Wall" then low, high = low:Min(w.CFrame.Position - w.Size / 2), high:Max(w.CFrame.Position + w.Size / 2) end
			end
			local far = (ShopStage.AT.Position - require(game:GetService("ServerStorage").UnitTest.Game).CENTRE).Magnitude
			expect.truthy(far < 80, `{far} studs from the middle of the arena`)
			local parts, lights, roof = 0, 0, 1e9
			for _, name in { "Colosseum", "Underground", "Nexus", "Wasteland" } do
				local arena = require(Lab.Arenas[name])
				for _, layout in arena.layouts do
					P.game.scene:build(Configure.of(arena, layout.name))
					for _, d in workspace:GetDescendants() do
						if d:IsA("Light") and not d:IsDescendantOf(stage.folder) then
							lights += 1
							local holder = d.Parent
							local at = if holder:IsA("Attachment") then (holder.Parent.CFrame * holder.CFrame).Position else holder.CFrame.Position
							expect.truthy((at - at:Max(low):Min(high)).Magnitude >= d.Range, `{name} {layout.name}: {holder.Name} shines in`)
						elseif d:IsA("BasePart") and not d:IsDescendantOf(stage.folder) and (d.CFrame.Position - ShopStage.AT.Position).Magnitude < 1000 then
							parts += 1
							local r, half = d.CFrame.Rotation, d.Size / 2
							local reach = Vector3.new(math.abs(r.XVector.X) * half.X + math.abs(r.YVector.X) * half.Y + math.abs(r.ZVector.X) * half.Z,
								math.abs(r.XVector.Y) * half.X + math.abs(r.YVector.Y) * half.Y + math.abs(r.ZVector.Y) * half.Z, math.abs(r.XVector.Z) * half.X + math.abs(r.YVector.Z) * half.Y + math.abs(r.ZVector.Z) * half.Z)
							local a, b = d.CFrame.Position - reach, d.CFrame.Position + reach
							local over = b.X > low.X and a.X < high.X and b.Z > low.Z and a.Z < high.Z
							expect.truthy(not (over and b.Y > low.Y and a.Y < high.Y), `{name} {layout.name}: {d.Name} stands in it`)
							if over then roof = math.min(roof, a.Y - high.Y) end
						end
					end
				end
			end
			expect.truthy(lights > 20 and parts > 1000, `{lights} lamps, {parts} parts`)
			stage:wait(false); expect.equal(stage.folder.Parent, nil)
			return string.format("%.0f studs from the middle, %.1f under the lowest thing, %d lamps and %d parts looked at", far, roof, lights, parts)
		end)
		P.stop()
		if not ok then error(why, 0) end
		return why
	end)

	t.test("shop page: it is turned by a finger, by a stick and by itself, and shows its strikes, of which the server hears nothing", function()
		return with({}, nil, function(P)
			P.press("CombatMenu", "Shop")
			local gui = P.gui("CombatShop")
			local function yaw() local l = stageOf():FindFirstChild("Fighter_1"):FindFirstChildWhichIsA("BasePart", true).CFrame.LookVector; return math.atan2(-l.X, -l.Z) end
			local function way(a, b) return (b - a + math.pi) % (2 * math.pi) - math.pi end
			local a = yaw(); P.run(1); expect.near(way(a, yaw()), 0, 0.01, "first it is seen from the front"); P.run(2.5); a = yaw(); P.run(1); local alone = way(a, yaw()); expect.truthy(alone > 0.2 and alone < 0.5, `{alone} a second by itself`)
			local finger = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(400, 200, 0) }
			here.touch(gui:FindFirstChild("Grip", true), "InputBegan", finger); P.run(0.05); a = yaw()
			finger.Position = Vector3.new(500, 200, 0); here.touch(here.input, "InputChanged", finger); P.run(0.05)
			local dragged = way(a, yaw()); expect.truthy(dragged > 0.9, `{dragged} for 100 points`)
			here.touch(here.input, "InputEnded", finger); finger.Position = Vector3.new(600, 200, 0); here.touch(here.input, "InputChanged", finger); a = yaw(); P.run(1); expect.truthy(math.abs(way(a, yaw())) < 0.05, "it stays where the hand has left it")
			here.sticks.Turn = Vector2.new(-1, 0); P.run(0.5); here.sticks.Turn = nil; expect.truthy(way(a, yaw()) < -0.5, "the stick")
			-- its blows
			local sent, fire = 0, P.game.fire
			local own = P.fighter()
			local weapon = stageOf():FindFirstChild("Weapon"); expect.truthy(weapon, "with its weapon")
			local function tip() return weapon.PrimaryPart.CFrame * Vector3.new(0, 0, -3) end
			local rests, far = tip(), 0
			P.press("CombatShop", "Strike", 0); for _ = 1, 40 do P.run(1 / 60); far = math.max(far, (tip() - rests).Magnitude) end
			expect.truthy(far > 2, `the blade goes {far} studs`); P.run(2); expect.truthy((tip() - rests).Magnitude < 0.6, "and comes back")
			if own then expect.equal(own.character.now.action, nil) end
			return string.format("%.2f rad/s by itself, the blade %.1f studs", alone, far)
		end)
	end)

	t.test("shop page: a weapon skin is seen from near and in the hand; Daybreak is another weapon to look at", function()
		return with({}, nil, function(P)
			P.press("CombatMenu", "Shop"); P.press("CombatShop", "Weapon skins")
			local function weapons() local list = {}; for _, m in stageOf():GetChildren() do if m.Name == "Weapon" then table.insert(list, m) end end; return list end
			P.press("CombatShop", "Daybreak")
			local near; for _, m in weapons() do if m:GetAttribute("Look") == "Daybreak" and m.PrimaryPart.CFrame.Position.Y > ShopStage.AT.Y - 10 then near = m end end
			expect.truthy(near, "by itself, on the stage"); expect.truthy(near.PrimaryPart.CFrame.LookVector.Y > 0.99, "upright")
			local _, top, _, foot = P.seen(P.parts(near))
			local grip; for _, item in Screen.lay(P.gui("CombatShop")) do grip = if item.instance.Name == "Grip" then item else grip end
			expect.truthy(top > grip.y0 and foot < grip.y1 and foot - top > 0.8 * (grip.y1 - grip.y0), `from {top} to {foot}`)
			P.press("CombatShop", "In hand"); expect.equal(#weapons(), 1); expect.truthy(weapons()[1].PrimaryPart.CFrame.Position.Y > ShopStage.AT.Y); expect.equal(weapons()[1]:GetAttribute("Look"), "Daybreak")
			-- its own trail is part of what one buys: the strike on the stage must show it
			local Styles = require(ReplicatedStorage.VoxelNet.Styles)
			local stripes = {}; for _, d in weapons()[1]:GetDescendants() do if d:IsA("Trail") then table.insert(stripes, d) end end
			expect.equal(#stripes, #Styles.all.Daybreak.trail, "a trail of its stripes"); for _, trail in stripes do expect.truthy(table.find(Styles.all.Daybreak.trail, trail.Color), "its own colours") end
			local drawn = false; P.press("CombatShop", "Strike", 0); for _ = 1, 60 do P.run(1 / 60); drawn = drawn or stripes[1].Enabled end; expect.truthy(drawn, "drawn in the strike")
			P.press("CombatShop", "Hammer"); expect.equal(weapons()[1]:GetAttribute("WeaponId"), "Hammer")
			return `{math.round(foot - top)} pixels high`
		end)
	end)

	t.test("shop page: it shuts when a match begins, and the key of the menu leads out of it", function()
		return with({}, nil, function(P)
			P.press("CombatMenu", "Shop"); P.client.press("Menu"); P.run(0.5); expect.equal(P.gui("CombatShop").Enabled, false); expect.equal(P.gui("CombatMenu").Enabled, true)
			-- a gamepad begins with what is chosen, has always something selected, and a press too many buys nothing
			local GuiService = game:GetService("GuiService")
			local function selected() local g = GuiService.SelectedObject; return if g and g:IsDescendantOf(P.gui("CombatShop")) then g.Name else "" end
			P.client.device(Enum.PreferredInput.Gamepad); P.press("CombatMenu", "Shop"); expect.equal(selected(), "Card1")
			GuiService.SelectedObject = nil; P.run(0.1); expect.equal(selected(), "Card1"); P.press("CombatShop", "Weapons"); expect.equal(selected(), "Card1")
			P.press("CombatShop", "Weapon skins"); P.press("CombatShop", "Daybreak"); expect.equal(P.gui("CombatShop").Canvas.Panel.Action1.Text, "BUY FOR 300")
			P.client.press("Back"); P.run(0.5); expect.equal(P.gui("CombatShop").Enabled, false, "ButtonB"); expect.equal(selected(), ""); P.client.device(Enum.PreferredInput.KeyboardAndMouse)
			P.press("CombatMenu", "Shop")
			P.game.fire(SessionModel.REMOTE, P.player, { kind = "open", mode = "Endless", difficulty = "Normal", open = false }); P.run(1.5)
			expect.truthy(P.state().stage ~= "Hall", P.state().stage); expect.equal(P.gui("CombatShop").Enabled, false); expect.equal(P.gui("CombatMenu").Enabled, false); expect.equal(stageOf(), nil)
			expect.equal(workspace.CurrentCamera.CameraType, Enum.CameraType.Custom)
			expect.truthy(P.run(30, function() return P.state().stage == "Match" and P.own() ~= nil end)); P.run(3); P.client.press("Menu"); P.run(0.5)
			expect.equal(P.gui("CombatMenu").Enabled, true); expect.equal(P.find("CombatMenu", "Shop"), nil, "not while somebody may come and strike")
		end)
	end)

	t.test("shop page: coins are said where they are earned: the gift in the menu, a wave in the fight, all of it on the results", function()
		return with({ User_1 = { version = 1, coins = { Arena = 0 } } }, nil, function(P)
			local CounterModel = require(ReplicatedStorage.VoxelNet.CounterModel)
			expect.truthy(P.find("CombatMenu", "Shop  +150"), "somebody new is given something"); P.press("CombatMenu", "Shop"); P.press("CombatShop", "Back"); expect.equal(P.find("CombatMenu", "Shop  +"), nil)
			P.press("CombatMenu", "Enter the arena")
			local function fights() local s = P.state(); return s.stage == "Match" and s.course and s.course.phase == "Fight" and P.own() ~= nil and P.own().view ~= nil end
			expect.truthy(P.run(40, fights), "the fight begins")
			P.client.receive(CounterModel.REMOTE, { reward = { kind = "Wave", coins = 9, lines = { { what = "wave", coins = 9 } } } }); P.run(0.3)
			local news = P.gui("CombatHud").News.Coins; expect.equal(news.Visible, true); expect.equal(news:FindFirstChildWhichIsA("TextLabel", true).Text, "+9  Wave cleared")
			-- whoever is alone and falls has lost the run
			local Harm = require(game:GetService("ServerStorage").VoxelLab.Harm)
			local own = P.fighter()
			P.arena:harm(own, { what = "Test", profile = { id = "Bite", kind = "Cut", damage = 900, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 }, inside = Harm.box(CFrame.new(own.character.now.frame.Position + Vector3.yAxis * 4.4), Vector3.new(4, 0.8, 4)) })
			expect.truthy(P.run(30, function() return P.state().stage == "Results" end), P.state().stage); P.run(1.5)
			local results = P.gui("CombatResults").Canvas
			expect.truthy(P.gui("CombatResults").Enabled); expect.equal(results.Coins.Text, "+9 Arena Coins"); expect.equal(results.For.Text, "Wave cleared")
			return P.says and results.For.Text
		end)
	end)

	t.test("shop page: when the match is over it says so, and makes room for the results of whoever was in it", function()
		return with({}, nil, function(P)
			local Harm = require(game:GetService("ServerStorage").VoxelLab.Harm)
			local shop, menu, results = P.gui("CombatShop"), P.gui("CombatMenu"), P.gui("CombatResults")
			local function shown() return `{shop.Canvas.Visible} {menu.Canvas.Visible and menu.Enabled} {results.Canvas.Visible}` end
			P.press("CombatMenu", "Enter the arena")
			expect.truthy(P.run(40, function() local s = P.state(); return s.stage == "Match" and s.course and s.course.phase == "Fight" and P.own() ~= nil and P.own().view ~= nil end), "the fight begins")
			local own = P.fighter()
			P.arena:harm(own, { what = "Test", profile = { id = "Bite", kind = "Cut", damage = 900, minSpeed = 0, mass = 1, impulse = 0, stagger = 0, shove = 0 }, inside = Harm.box(CFrame.new(own.character.now.frame.Position + Vector3.yAxis * 3), Vector3.one * 12), at = own.character.now.frame.Position, direction = Vector3.xAxis })
			-- fallen, they look into the shop while the run ends
			expect.truthy(P.run(3, function() local p = SessionModel.person(P.state(), 1); return p and not p.alive end), "fallen"); P.run(0.2)
			P.client.press("Menu"); P.run(0.3); P.press("CombatMenu", "Shop"); expect.equal(shown(), "true false false", "in the shop")
			P.press("CombatShop", "Weapon skins"); P.press("CombatShop", "Daybreak")
			expect.truthy(P.run(30, function() return P.state().stage == "Results" end), P.state().stage); P.run(0.5)
			expect.equal(shop.Canvas.Notice.Text, "The match is over"); expect.equal(shown(), "true false false", "nothing is torn away")
			P.run(3); expect.equal(shown(), "false false true", "and then the results stand there alone")
			P.client.press("Menu"); P.run(0.3); expect.equal(shown(), "false false true")
		end)
	end)

	t.test("shop page: a match of others neither shuts it nor hides that it is over; the way back leads to its results, not to the menu", function()
		return with({}, nil, function(P)
			local shop, menu, results = P.gui("CombatShop"), P.gui("CombatMenu"), P.gui("CombatResults")
			local function shown() return `{shop.Canvas.Visible} {menu.Canvas.Visible and menu.Enabled} {results.Canvas.Visible}` end
			local function say(state) for k, v in SessionModel.write(state) do P.game.net:SetAttribute(k, v) end; P.client.changed(); P.run(0.3) end
			local me = { role = "Hall" }
			P.press("CombatMenu", "Shop")
			for _, state in { Sessions.gather("FreeForAll", 5, { me = me }), Sessions.free(5, { me = me }) } do say(state); expect.equal(shown(), "true false false", state.stage) end
			expect.truthy(shop.Canvas.Notice.Text ~= "The match is over")
			say(Sessions.results("FreeForAll", 5, { me = me, winner = 2 })); expect.equal(shop.Canvas.Notice.Text, "The match is over"); expect.equal(shown(), "true false false")
			P.run(6); expect.equal(shown(), "true false false", "it stays"); expect.truthy(shop.Canvas.Notice.Text ~= "The match is over", "said once")
			P.press("CombatShop", "Back"); expect.equal(shown(), "false false true")
		end)
	end)

	t.test("shop page: who may go there, and when what one carries can be changed", function()
		local function both(state) return `{MenuModel.idle(state, 1)} {MenuModel.resting(state, 1)}` end
		expect.equal(both(Sessions.hall(2)), "true true"); expect.equal(both(Sessions.gather("Duel", 2)), "true true")
		expect.equal(both(Sessions.endless(2)), "false false"); expect.equal(both(Sessions.endless(2, { me = { role = "In", alive = false } })), "true false")
		expect.equal(both(Sessions.endless(2, { me = { role = "Hall" } })), "true true"); expect.equal(both(Sessions.endless(2, { me = { role = "Next" } })), "true true")
		expect.equal(both(Sessions.results("Duel", 2)), "true true"); expect.equal(both(Sessions.loading()), "false false")
	end)
end
