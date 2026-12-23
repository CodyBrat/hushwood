--!strict
-- Notes, the office keypad, and the full-screen cards (chapter title, blackouts, endings).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Story = require(ReplicatedStorage.Shared.Story)
local Sfx = require(script.Parent.Sfx)
local GameState = ReplicatedStorage:WaitForChild("GameState")
local Remotes = ReplicatedStorage:WaitForChild("Remotes") :: any
local player = Players.LocalPlayer

local Screens = {}
local gui: any = nil
local entered = ""

local function focus(button: GuiObject?)
	if button == nil or UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = button
	end
end

function Screens.closeAll()
	gui.Note.Visible = false
	gui.Keypad.Visible = false
	focus(nil)
end

local function showNote(id: string, body: string?)
	local note = (Story.Notes :: any)[id]
	gui.Keypad.Visible = false
	gui.Note.Paper.Title.Text = if note then note.Title else "Torn page"
	gui.Note.Paper.Body.Text = body or (note and note.Body) or ""
	gui.Note.Visible = true
	Sfx.play("Paper")
	focus(gui.Note.Paper.Close)
end

local function showEntered()
	local shown = {}
	for index = 1, Config.Round.PagesNeeded do
		local digit = entered:sub(index, index)
		shown[index] = if digit == "" then "_" else digit
	end
	gui.Keypad.Plate.Display.Text = table.concat(shown, " ")
end

local function openKeypad()
	entered = ""
	showEntered()
	gui.Note.Visible = false
	gui.Keypad.Visible = true
	focus(gui.Keypad.Plate.Keys.Key1)
end

local function press(key: string)
	Sfx.play("Beep")
	if key == "Leave" then
		Screens.closeAll()
	elseif key == "Clear" then
		entered = ""
		showEntered()
	elseif #entered < Config.Round.PagesNeeded then
		entered ..= key
		showEntered()
		if #entered == Config.Round.PagesNeeded then
			Remotes.SubmitCode:FireServer(entered)
		end
	end
end

-- Fades the black card to a given darkness, with optional text.
function Screens.card(alpha: number, seconds: number, title: string?, body: string?)
	local card, info = gui.Card, TweenInfo.new(seconds)
	card.Title.Text, card.Body.Text = title or card.Title.Text, body or card.Body.Text
	local text = if title then 0 else 1
	TweenService:Create(card, info, { BackgroundTransparency = 1 - alpha }):Play()
	TweenService:Create(card.Title, info, { TextTransparency = text }):Play()
	TweenService:Create(card.Body, info, { TextTransparency = text }):Play()
end

local function intro()
	Screens.card(1, 0)
	Screens.card(1, 1.5, Story.Title, Story.Subtitle)
	task.wait(4)
	if GameState:GetAttribute("Stage") ~= "Won" and GameState:GetAttribute("Stage") ~= "Lost" then
		Screens.card(0, 2.5)
	end
end

function Screens.start()
	gui = player:WaitForChild("PlayerGui"):WaitForChild("HushwoodGui")
	gui.Note.Paper.Close.Activated:Connect(Screens.closeAll)
	for _, button in gui.Keypad.Plate.Keys:GetChildren() do
		if button:IsA("TextButton") then
			button.Activated:Connect(function()
				press(button.Text)
			end)
		end
	end
	UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonB then
			Screens.closeAll()
		elseif gui.Keypad.Visible and input.UserInputType == Enum.UserInputType.Keyboard then
			local digit = input.KeyCode.Value - Enum.KeyCode.Zero.Value
			if digit >= 0 and digit <= 9 then
				press(tostring(digit))
			elseif input.KeyCode == Enum.KeyCode.Backspace then
				press("Clear")
			end
		end
	end)

	Remotes.ShowNote.OnClientEvent:Connect(showNote)
	Remotes.OpenKeypad.OnClientEvent:Connect(openKeypad)
	Remotes.KeypadResult.OnClientEvent:Connect(function(right: boolean)
		Sfx.play(if right then "Click" else "Alarm")
		entered = ""
		if right then
			Screens.closeAll()
		else
			gui.Keypad.Plate.Display.Text = "ERR"
			task.delay(0.8, showEntered)
		end
	end)

	GameState:GetAttributeChangedSignal("Stage"):Connect(function()
		local stage = GameState:GetAttribute("Stage")
		if stage == "Won" then
			Screens.closeAll()
			Screens.card(1, 3, Story.WonTitle, Story.WonBody)
		elseif stage == "Lost" then
			Screens.closeAll()
			Screens.card(1, 2.5, Story.LostTitle, Story.LostBody)
		elseif stage == "Arrive" then
			task.spawn(intro)
		end
	end)
	player.CharacterAdded:Connect(function()
		Screens.closeAll()
		local stage = GameState:GetAttribute("Stage")
		if stage ~= "Arrive" and stage ~= "Won" and stage ~= "Lost" then
			Screens.card(1, 0)
			task.wait(0.4)
			Screens.card(0, 1.6)
		end
	end)
	task.spawn(intro)
end

return Screens
