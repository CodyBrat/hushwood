--!strict
-- Entry point. Keeps an untouched copy of the map and plays rounds on fresh clones of it.
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Hiding = require(script.Parent.Hiding)
local Round = require(script.Parent.Round)
local Vitals = require(script.Parent.Vitals)

-- Players never body-block each other or the Hush.
PhysicsService:RegisterCollisionGroup("Players")
PhysicsService:RegisterCollisionGroup("Hunter")
PhysicsService:CollisionGroupSetCollidable("Players", "Players", false)
PhysicsService:CollisionGroupSetCollidable("Players", "Hunter", false)

local function assignGroup(root: Instance, group: string)
	local function apply(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = group
		end
	end
	for _, instance in root:GetDescendants() do
		apply(instance)
	end
	root.DescendantAdded:Connect(apply)
end
assignGroup((ServerStorage :: any).Hunter, "Hunter") -- clones inherit it

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		assignGroup(character, "Players")
	end)
end
Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	onPlayerAdded(player)
end

local pristine = Workspace:WaitForChild("Map")
pristine.Parent = ServerStorage

local current: Round.Round? = nil
Vitals.start()
Hiding.start(function(player)
	local hunter = current and current.hunter
	return hunter ~= nil and hunter:watched(player)
end)

while true do
	if #Players:GetPlayers() == 0 then
		Players.PlayerAdded:Wait()
	end
	local map = pristine:Clone()
	map.Parent = Workspace
	local round = Round.new(map)
	current = round
	round:run()
	current = nil
	map:Destroy()
end
