--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Story = require(ReplicatedStorage.Shared.Story)
local GameState = ReplicatedStorage:WaitForChild("GameState")
local Remotes = ReplicatedStorage:WaitForChild("Remotes") :: any
local player = Players.LocalPlayer

local Hud = {}
local toastTween: Tween? = nil

local function objectiveText(): string
	local stage = GameState:GetAttribute("Stage") :: string
	local text: string = (Story.Objectives :: any)[stage] or ""
	if stage == "Fuses" then
		return text:format(GameState:GetAttribute("Fuses"), Config.Round.FusesNeeded)
	elseif stage == "Pages" then
		return text:format(GameState:GetAttribute("Pages"), Config.Round.PagesNeeded)
	elseif stage == "Code" then
		return text:format(GameState:GetAttribute("Digits") :: string)
	end
	return text
end

function Hud.start()
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("HushwoodGui")
	local hud = gui:WaitForChild("Hud") :: any
	local vitals = hud.Vitals

	local function refresh()
		hud.Objective.Text = objectiveText()
	end
	GameState.AttributeChanged:Connect(refresh)
	refresh()

	local function bind(attribute: string, bar: any, scale: number)
		local function update()
			local value = math.clamp((player:GetAttribute(attribute) :: number? or 0) / scale, 0, 1)
			TweenService:Create(bar.Track.Fill, TweenInfo.new(0.15), { Size = UDim2.fromScale(value, 1) }):Play()
		end
		player:GetAttributeChangedSignal(attribute):Connect(update)
		update()
	end
	bind("Breath", vitals.Breath, 1)
	bind("Noise", vitals.Noise, 60)
	bind("Battery", vitals.Light, 1)

	local function hidden()
		local touch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
		hud.HidingHint.Text = if touch then "Tap Leave to climb out" else "Press F to climb out"
		hud.HidingHint.Visible = player:GetAttribute("Hidden") ~= nil
	end
	player:GetAttributeChangedSignal("Hidden"):Connect(hidden)
	hidden()

	local toast = hud.Toast
	Remotes.Toast.OnClientEvent:Connect(function(text: string)
		if toastTween then
			toastTween:Cancel()
		end
		toast.Text = text
		toast.TextTransparency, toast.Edge.Transparency = 0, 0.4
		local fade = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 3.2)
		toastTween = TweenService:Create(toast, fade, { TextTransparency = 1 })
		;(toastTween :: Tween):Play()
		TweenService:Create(toast.Edge, fade, { Transparency = 1 }):Play()
	end)
end

return Hud
