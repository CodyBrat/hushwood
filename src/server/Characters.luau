--!strict
-- Safe lookups: a character can vanish between any two lines of server code.
local Characters = {}

function Characters.get(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character or not character.Parent then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return character, root, humanoid
	end
	return nil, nil, nil
end

-- Alive, in play, and not already in her hands.
function Characters.active(player: Player): (Model?, BasePart?, Humanoid?)
	if player:GetAttribute("Caught") or player:GetAttribute("Escaped") then
		return nil, nil, nil
	end
	return Characters.get(player)
end

return Characters
