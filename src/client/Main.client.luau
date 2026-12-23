--!strict
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

-- Authored switched off so it does not cover the editor. On first, so the title card hides loading.
local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("HushwoodGui") :: ScreenGui
gui.Enabled = true

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
end)

for _, name in { "Skins", "Sfx", "Hud", "Screens", "Controls", "View", "Torch", "Lights", "HunterFx" } do
	local controller = require(script.Parent:WaitForChild(name)) :: any
	controller.start()
end
