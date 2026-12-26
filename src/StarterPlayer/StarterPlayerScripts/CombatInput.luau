--!strict
-- Controls, through the Input Action System: mouse and keyboard, gamepad, and touch buttons when touch is in use.
-- Reports intentions only; what they do is the server's decision.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

export type Handlers = {
	attack: (move: string) -> (), -- a name in Protocol.MOVES
	strike: (slot: string) -> (), -- Primary, Secondary or Heavy: what that is depends on the weapon
	draw: (place: number?) -> (), -- a weapon of the loadout; nil: the next one
	feint: () -> (),
	guard: (raised: boolean) -> (),
	pickup: () -> (),
	roll: () -> (), -- where the player is walking to
	ultimate: () -> (), -- of the weapon in hand
}

type Definition = {
	name: string, label: string?, keys: { Enum.KeyCode },
	together: { Enum.KeyCode }?, -- two buttons that mean this when both are down, whichever comes first
	press: (Handlers) -> (), release: ((Handlers) -> ())?,
}

-- Right mouse and the right stick stay with the camera. Space and ButtonA would jump, which nobody does here: they roll.
local ACTIONS: { Definition } = {
	{ name = "Attack1", label = "1", keys = { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR2 }, press = function(h) h.strike("Primary") end },
	{ name = "Attack2", label = "2", keys = { Enum.KeyCode.Q, Enum.KeyCode.ButtonR1 }, press = function(h) h.strike("Secondary") end },
	{ name = "Attack3", label = "3", keys = { Enum.KeyCode.E, Enum.KeyCode.ButtonX }, press = function(h) h.strike("Heavy") end },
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
}

local function touchButtons(bindings: { [string]: InputAction }, parent: Instance): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatTouch"
	gui.ResetOnSpawn = false
	for i, def in ACTIONS do
		local label = def.label
		if not label then
			continue -- keys only
		end
		local button = Instance.new("TextButton")
		button.Name = def.name
		button.Text = label
		button.Size = UDim2.fromOffset(64, 64)
		-- A column block above the jump button.
		button.AnchorPoint = Vector2.new(1, 1)
		button.Position = UDim2.new(1, -20 - ((i - 1) % 3) * 72, 1, -180 - ((i - 1) // 3) * 72)
		button.BackgroundTransparency = 0.4
		button.TextScaled = true
		button.Parent = gui
		local binding = Instance.new("InputBinding")
		binding.Name = "Touch"
		binding.UIButton = button
		binding.Parent = bindings[def.name]
	end
	gui.Parent = parent
	return gui
end

-- Returns the actions by name, so that others can say which key does what on the device in use.
return function(handlers: Handlers): { [string]: InputAction }
	local player = Players.LocalPlayer
	local context = Instance.new("InputContext")
	context.Name = "Combat"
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
		action.Pressed:Connect(function()
			def.press(handlers)
		end)
		local release = def.release
		if release then
			action.Released:Connect(function()
				release(handlers)
			end)
		end
		action.Parent = context
		actions[def.name] = action
	end
	context.Parent = player

	local gui: ScreenGui? = nil
	local function refresh()
		if not gui and UserInputService.PreferredInput == Enum.PreferredInput.Touch then
			gui = touchButtons(actions, player:WaitForChild("PlayerGui"))
		end
		if gui then
			gui.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		end
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	refresh()
	return actions
end
