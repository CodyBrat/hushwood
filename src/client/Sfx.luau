--!strict
-- Every sound goes through here. Entries without an id in Shared/Sounds are skipped.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sounds = require(ReplicatedStorage.Shared.Sounds)
local GameState = ReplicatedStorage:WaitForChild("GameState")
local player = Players.LocalPlayer

local Sfx = {}
local loops: { [string]: Sound } = {}

local function make(name: string, parent: Instance): Sound?
	local entry = Sounds[name]
	if not entry or entry.Id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = entry.Id
	sound.Volume = entry.Volume
	sound.Looped = entry.Looped == true
	if entry.Range then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 8
		sound.RollOffMaxDistance = entry.Range
	end
	if entry.Loop then
		sound.PlaybackRegionsEnabled = true
		sound.LoopRegion = entry.Loop
	end
	sound.Parent = parent
	return sound
end

function Sfx.play(name: string, parent: Instance?, pitch: number?)
	local sound = make(name, parent or SoundService)
	if sound then
		sound.PlaybackSpeed = pitch or 1
		sound.Ended:Once(function()
			sound:Destroy()
		end)
		sound:Play()
		sound.TimePosition = Sounds[name].Start or 0
	end
end

function Sfx.attach(name: string, parent: Instance): Sound?
	local sound = make(name, parent)
	if sound then
		sound:Play()
	end
	return sound
end

-- Fades a looping bed in or out.
function Sfx.bed(name: string, audible: boolean, seconds: number)
	local sound = loops[name]
	if not sound then
		if not audible then
			return
		end
		local created = make(name, SoundService)
		if not created then
			return
		end
		created.Volume = 0
		created:Play()
		loops[name], sound = created, created
	end
	if audible and sound.Volume < 0.02 then
		sound.TimePosition = Sounds[name].Start or 0 -- every chase opens on the same hit
	end
	TweenService:Create(sound, TweenInfo.new(seconds), { Volume = if audible then Sounds[name].Volume else 0 }):Play()
end

local function watchDoor(door: Instance)
	door:GetAttributeChangedSignal("Open"):Connect(function()
		local panel = door:FindFirstChild("Panel")
		if panel then
			local slam = door.Name == "Front doors" and not door:GetAttribute("Open")
			Sfx.play(if slam then "DoorSlam" else "DoorCreak", panel, math.random(90, 110) / 100)
		end
	end)
end

function Sfx.start()
	local function beds()
		local stage = GameState:GetAttribute("Stage")
		local outside = stage == "Arrive" or stage == "Outside"
		Sfx.bed("Forest", outside, 3)
		Sfx.bed("Drone", not outside and stage ~= "Won", 4)
	end
	GameState:GetAttributeChangedSignal("Stage"):Connect(beds)
	beds()

	GameState:GetAttributeChangedSignal("Power"):Connect(function()
		local generator = CollectionService:GetTagged("Generator")[1]
		if GameState:GetAttribute("Power") and generator and generator:IsA("Model") then
			Sfx.play("Generator", generator.PrimaryPart)
		end
	end)
	for _, door in CollectionService:GetTagged("Door") do
		watchDoor(door)
	end
	CollectionService:GetInstanceAddedSignal("Door"):Connect(watchDoor)

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.ActionText == "Take" and prompt.ObjectText ~= "Torn page" then -- pages rustle instead
			Sfx.play("Pickup")
		end
	end)

	-- Crunching over broken glass.
	task.spawn(function()
		while true do
			task.wait(0.38)
			if player:GetAttribute("Surface") == "Glass" and (player:GetAttribute("Noise") :: number? or 0) > 0 then
				Sfx.play("Glass", nil, math.random(85, 118) / 100)
			end
		end
	end)
end

return Sfx
