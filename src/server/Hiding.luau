--!strict
-- Lockers and beds. The server holds the character still inside; anyone she watched climb in
-- is "compromised" and will be dragged out.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Characters = require(script.Parent.Characters)
local Remotes = (ReplicatedStorage :: any).Remotes

local Hiding = {}

type Stay = { prompt: ProximityPrompt, root: BasePart, exit: CFrame, compromised: boolean, since: number }
local stays: { [Player]: Stay } = {}
local wasWatched: (Player) -> boolean = function(_player)
	return false
end

function Hiding.isHidden(player: Player): boolean
	return stays[player] ~= nil
end

-- Where she should go to pull this player out, if she knows about them.
function Hiding.compromisedAt(player: Player): Vector3?
	local stay = stays[player]
	return if stay and stay.compromised then stay.exit.Position else nil
end

function Hiding.leave(player: Player)
	local stay = stays[player]
	if not stay then
		return
	end
	stays[player] = nil
	player:SetAttribute("Hidden", nil)
	if stay.prompt.Parent then
		stay.prompt.Enabled = true
	end
	if stay.root.Parent then
		(stay.root.Parent :: Model):PivotTo(stay.exit)
		stay.root.Anchored = false
	end
end

local function enter(player: Player, spot: Model, base: BasePart, prompt: ProximityPrompt)
	local character, root = Characters.active(player)
	local inside, exit = base:FindFirstChild("Inside"), base:FindFirstChild("Exit")
	if not character or not root or stays[player] or not prompt.Enabled then
		return
	end
	if not (inside and inside:IsA("Attachment") and exit and exit:IsA("Attachment")) then
		warn("Hiding spot is missing its Inside/Exit attachments: " .. spot:GetFullName())
		return
	end
	prompt.Enabled = false
	stays[player] = {
		prompt = prompt,
		root = root,
		exit = exit.WorldCFrame,
		compromised = wasWatched(player),
		since = os.clock(),
	}
	root.Anchored = true
	character:PivotTo(inside.WorldCFrame)
	player:SetAttribute("Hidden", spot:GetAttribute("Kind") or "Locker")
end

function Hiding.start(watched: (Player) -> boolean)
	wasWatched = watched
	Remotes.LeaveHiding.OnServerEvent:Connect(function(player: Player)
		local stay = stays[player]
		if stay and os.clock() - stay.since > 0.4 and not player:GetAttribute("Caught") then
			Hiding.leave(player)
		end
	end)
	Players.PlayerRemoving:Connect(Hiding.leave)
end

function Hiding.bind(map: Instance)
	for _, spot in CollectionService:GetTagged("HideSpot") do
		if spot:IsDescendantOf(map) and spot:IsA("Model") and spot.PrimaryPart then
			local base = spot.PrimaryPart :: BasePart
			local prompt = base:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Triggered:Connect(function(player)
					enter(player, spot, base, prompt)
				end)
			end
		end
	end
end

return Hiding
