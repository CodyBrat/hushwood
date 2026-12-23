--!strict
-- Shift / L2 sprint, C or Ctrl / R3 crouch, F / X flashlight (or leave a hiding spot).
-- BindAction also gives touch players on-screen buttons.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sfx = require(script.Parent.Sfx)
local Remotes = ReplicatedStorage:WaitForChild("Remotes") :: any
local player = Players.LocalPlayer

local Controls = {}
local sprinting, crouching, sent = false, false, "Walk"

local function sync()
	local stance = if sprinting then "Sprint" elseif crouching then "Crouch" else "Walk"
	if stance ~= sent then
		sent = stance
		Remotes.SetStance:FireServer(stance)
	end
end

local function button(name: string, title: string, position: UDim2)
	ContextActionService:SetTitle(name, title)
	ContextActionService:SetPosition(name, position)
end

function Controls.start()
	ContextActionService:BindAction("Sprint", function(_, state)
		sprinting = state == Enum.UserInputState.Begin
		if sprinting then
			crouching = false
		end
		sync()
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL2)
	button("Sprint", "Run", UDim2.new(1, -90, 1, -150))

	ContextActionService:BindAction("Crouch", function(_, state)
		if state == Enum.UserInputState.Begin then
			crouching = not crouching
			sync()
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.C, Enum.KeyCode.LeftControl, Enum.KeyCode.ButtonR3)
	button("Crouch", "Crouch", UDim2.new(1, -165, 1, -85))

	ContextActionService:BindAction("Light", function(_, state)
		if state == Enum.UserInputState.Begin then
			if player:GetAttribute("Hidden") then
				Remotes.LeaveHiding:FireServer()
			else
				Sfx.play("Click")
				Remotes.ToggleLight:FireServer()
			end
		end
		return Enum.ContextActionResult.Pass
	end, true, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
	button("Light", "Light", UDim2.new(1, -165, 1, -160))
	player:GetAttributeChangedSignal("Hidden"):Connect(function()
		ContextActionService:SetTitle("Light", if player:GetAttribute("Hidden") then "Leave" else "Light")
	end)

	-- A fresh character starts standing.
	player.CharacterAdded:Connect(function()
		sprinting, crouching, sent = false, false, ""
		task.delay(0.5, sync)
	end)
end

return Controls
