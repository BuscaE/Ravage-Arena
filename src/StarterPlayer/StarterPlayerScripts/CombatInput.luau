--!strict
-- Controls, through the Input Action System: mouse and keyboard, gamepad, and touch buttons when touch is in use.
-- Reports intentions only; what they do is the server's decision.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local HudModel = require(ReplicatedStorage:WaitForChild("VoxelNet").HudModel)

local BONE, EMBER, NIGHT = Color3.fromRGB(233, 225, 208), Color3.fromRGB(255, 122, 42), Color3.fromRGB(16, 15, 17)

export type Handlers = {
	attack: (move: string) -> (), -- a name in Protocol.MOVES
	strike: (slot: string) -> (), -- Primary, Secondary or Heavy: what that is depends on the weapon
	draw: (place: number?) -> (), -- a weapon of the loadout; nil: the next one
	feint: () -> (),
	guard: (raised: boolean) -> (),
	pickup: () -> (),
	roll: () -> (), -- where the player is walking to
	ultimate: () -> (), -- of the weapon in hand
	menu: () -> (), -- opens and shuts it
	back: () -> (), -- out of the shop
	watch: (turn: number) -> (), -- the next one or the one before of those who still fight
	ready: () -> (), -- for the next wave
}

type Definition = {
	name: string, label: string?, keys: { Enum.KeyCode },
	set: string?, -- when it counts: Combat (nil), Watch, Ready, Shop or Menu, see Controls.use
	together: { Enum.KeyCode }?, -- two buttons that mean this when both are down, whichever comes first
	onPad: string?, -- neither a gamepad nor two thumbs have a button left for it: the one that is shared with Feint, see CombatClient
	press: (Handlers) -> (), release: ((Handlers) -> ())?,
}

-- Right mouse and the right stick stay with the camera. Space and ButtonA would jump, which nobody does here: they roll.
local ACTIONS: { Definition } = {
	{ name = "Attack1", label = "Strike", keys = { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 }, press = function(h) h.strike("Primary") end },
	{ name = "Attack2", label = "Side", keys = { Enum.KeyCode.Q, Enum.KeyCode.ButtonR1 }, press = function(h) h.strike("Secondary") end },
	{ name = "Attack3", label = "Heavy", keys = { Enum.KeyCode.E, Enum.KeyCode.ButtonX }, press = function(h) h.strike("Heavy") end },
	{ name = "Kick", label = "Kick", keys = { Enum.KeyCode.C, Enum.KeyCode.ButtonB }, press = function(h) h.attack("Kick") end },
	{ name = "Guard", label = "Guard", keys = { Enum.KeyCode.F, Enum.KeyCode.ButtonL2 }, press = function(h) h.guard(true) end, release = function(h) h.guard(false) end },
	{ name = "Feint", label = "Feint", keys = { Enum.KeyCode.R, Enum.KeyCode.ButtonL1 }, press = function(h) h.feint() end },
	{ name = "Roll", label = "Roll", keys = { Enum.KeyCode.Space, Enum.KeyCode.ButtonA }, press = function(h) h.roll() end },
	{ name = "Ultimate", label = "Ult", keys = { Enum.KeyCode.T, Enum.KeyCode.V }, together = { Enum.KeyCode.ButtonL3, Enum.KeyCode.ButtonR3 }, press = function(h) h.ultimate() end },
	{ name = "Pickup", label = "Take", keys = { Enum.KeyCode.G, Enum.KeyCode.ButtonY }, press = function(h) h.pickup() end },
	{ name = "Swap", label = "Swap", keys = { Enum.KeyCode.X, Enum.KeyCode.DPadUp }, press = function(h) h.draw(nil) end },
	{ name = "Draw1", keys = { Enum.KeyCode.One, Enum.KeyCode.DPadLeft }, press = function(h) h.draw(1) end },
	{ name = "Draw2", keys = { Enum.KeyCode.Two, Enum.KeyCode.DPadRight }, press = function(h) h.draw(2) end },
	{ name = "Draw3", keys = { Enum.KeyCode.Three, Enum.KeyCode.DPadDown }, press = function(h) h.draw(3) end },
	{ name = "WatchNext", set = "Watch", keys = { Enum.KeyCode.E, Enum.KeyCode.ButtonR1 }, press = function(h) h.watch(1) end },
	{ name = "WatchBefore", set = "Watch", keys = { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 }, press = function(h) h.watch(-1) end },
	{ name = "Ready", set = "Ready", keys = { Enum.KeyCode.N }, onPad = "L1", press = function(h) h.ready() end },
	{ name = "Menu", set = "Menu", keys = { Enum.KeyCode.M, Enum.KeyCode.ButtonSelect }, press = function(h) h.menu() end },
	{ name = "Back", set = "Shop", keys = { Enum.KeyCode.ButtonB }, press = function(h) h.back() end },
}

type Button = { button: TextButton, edge: UIStroke, lent: boolean }

-- Round buttons under the right thumb, the most used ones nearest; where the thumb steers and looks stays free.
local function touchButtons(bindings: { [string]: InputAction }, parent: Instance): (ScreenGui, { [string]: Button })
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatTouch"
	gui.ResetOnSpawn = false
	local camera = workspace.CurrentCamera
	local scale = HudModel.touchScale(if camera then camera.ViewportSize else Vector2.new(844, 390))
	local buttons: { [string]: Button } = {}
	for _, def in ACTIONS do
		local place = HudModel.TOUCH[def.name]
		if not def.label or not place then
			continue -- keys only
		end
		local button = Instance.new("TextButton")
		button.Name = def.name
		button.Text = def.label
		button.Font, button.TextSize, button.TextColor3 = Enum.Font.Oswald, math.round(math.max(13, place.size * 0.24) * scale), BONE
		button.Size = UDim2.fromOffset(place.size * scale, place.size * scale)
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.new(1, -place.x * scale, 1, -place.y * scale)
		button.BackgroundColor3, button.BackgroundTransparency = NIGHT, 0.45
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = button
		local edge = Instance.new("UIStroke")
		edge.ApplyStrokeMode, edge.Color, edge.Thickness, edge.Transparency = Enum.ApplyStrokeMode.Border, BONE, 1.5, 0.5
		edge.Parent = button
		button.Parent = gui
		local binding = Instance.new("InputBinding")
		binding.Name = "Touch"
		binding.UIButton = button
		binding.Parent = bindings[def.name]
		buttons[def.name] = { button = button, edge = edge, lent = false }
	end
	gui.Parent = parent
	return gui, buttons
end

-- What to press for an action on the device in use; nil where a button on the screen says so itself.
local function keyOf(def: Definition): string?
	local device = UserInputService.PreferredInput
	if device == Enum.PreferredInput.Touch then
		return nil
	end
	local pad = device == Enum.PreferredInput.Gamepad
	if pad and def.together then
		return "L3 + R3"
	elseif pad and def.onPad then
		return def.onPad
	end
	for _, key in def.keys do
		local onPad = string.find(key.Name, "^Button") ~= nil or string.find(key.Name, "^DPad") ~= nil
		if onPad == pad then
			local name = UserInputService:GetStringForKeyCode(key)
			return (string.gsub(if name ~= "" then name else key.Name, "^Button", ""))
		end
	end
	return nil
end

export type Controls = {
	key: (action: string) -> string?, glow: (action: string, amount: number) -> (),
	use: (fights: boolean, watches: boolean, waits: boolean, shops: boolean) -> (), -- which keys count now; the menu's always do
	stick: () -> number, -- how far the right stick is pushed to the right, -1 to 1, as long as the shop is open
}

-- Returns what the HUD has to know about the controls.
return function(handlers: Handlers): Controls
	local player = Players.LocalPlayer
	local contexts: { [string]: InputContext } = {}
	for _, name in { "Combat", "Watch", "Ready", "Shop", "Menu" } do
		local context = Instance.new("InputContext")
		context.Name, context.Enabled = name, name == "Menu"
		contexts[name] = context
	end
	local down: { [string]: () -> () } = {} -- what is held, and what letting it go does
	local actions: { [string]: InputAction } = {}
	for _, def in ACTIONS do
		local action = Instance.new("InputAction")
		action.Name = def.name
		action.Type = Enum.InputActionType.Bool
		for _, key in def.keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = action
		end
		local together = def.together
		if together then
			for i, key in together do
				local binding = Instance.new("InputBinding")
				binding.KeyCode, binding.PrimaryModifier = key, together[3 - i]
				binding.Parent = action
			end
		end
		local release = def.release
		local function letGo()
			if release and down[def.name] then
				down[def.name] = nil
				release(handlers)
			end
		end
		action.Pressed:Connect(function()
			if release then
				down[def.name] = letGo
			end
			def.press(handlers)
		end)
		action.Released:Connect(letGo)
		action.Parent = contexts[def.set or "Combat"]
		actions[def.name] = action
	end
	local stick = Instance.new("InputAction")
	stick.Name, stick.Type = "Turn", Enum.InputActionType.Direction2D
	local thumb = Instance.new("InputBinding")
	thumb.KeyCode, thumb.Parent = Enum.KeyCode.Thumbstick2, stick
	stick.Parent = contexts.Shop
	for _, context in contexts do
		context.Parent = player
	end

	local gui: ScreenGui? = nil
	local buttons: { [string]: Button } = {}
	local function refresh()
		if not gui and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			gui, buttons = touchButtons(actions, player:WaitForChild("PlayerGui"))
		end
		if gui then
			gui.Enabled = contexts.Combat.Enabled and UserInputService.PreferredInput == Enum.PreferredInput.Touch
		end
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	refresh()
	local keys: { [string]: string } = {} -- asked for every frame, changes with the device only
	local function forget()
		table.clear(keys)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(forget)
	return {
		key = function(name: string): string?
			if not keys[name] then
				for _, def in ACTIONS do
					if def.name == name then
						keys[name] = keyOf(def) or ""
					end
				end
			end
			return keys[name]
		end,
		stick = function(): number
			local state = if contexts.Shop.Enabled then stick:GetState() else nil
			return if typeof(state) == "Vector2" then state.X else 0
		end,
		use = function(fights: boolean, watches: boolean, waits: boolean, shops: boolean)
			contexts.Watch.Enabled, contexts.Ready.Enabled, contexts.Shop.Enabled = watches, waits, shops
			local shared = buttons.Feint
			if shared and waits ~= shared.lent then
				shared.lent = waits
				shared.button.Text, shared.button.TextColor3 = if waits then "READY" else "Feint", if waits then EMBER else BONE
				shared.edge.Color, shared.edge.Transparency, shared.edge.Thickness = if waits then EMBER else BONE, if waits then 0 else 0.5, if waits then 3 else 1.5
			end
			if contexts.Combat.Enabled ~= fights then
				contexts.Combat.Enabled = fights
				refresh()
				if not fights then
					for _, letGo in down do
						letGo()
					end
				end
			end
		end,
		glow = function(name: string, amount: number)
			local b = buttons[name]
			if b then
				b.edge.Color, b.edge.Transparency, b.edge.Thickness = BONE:Lerp(EMBER, amount), 0.5 - 0.5 * amount, 1.5 + 2 * amount
			end
		end,
	}
end
