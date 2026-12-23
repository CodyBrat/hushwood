--!strict
-- Flashlights. Yours hangs from the camera with a little lag; other players' shine from their heads.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local View = require(script.Parent.View)
local player = Players.LocalPlayer

local Torch = {}
local CORE, SPILL = 9, 2 -- the bright middle of the beam, and the soft light around it
local others: { [Player]: SpotLight } = {}

local function beam(range: number, angle: number, brightness: number, shadows: boolean): SpotLight
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Front
	light.Range, light.Angle, light.Brightness, light.Shadows = range, angle, brightness, shadows
	light.Color = Color3.fromRGB(255, 240, 208)
	return light
end

local function updateOthers()
	for _, other in Players:GetPlayers() do
		if other == player then
			continue
		end
		local head = other.Character and other.Character:FindFirstChild("Head")
		local light = others[other]
		if head and (not light or light.Parent ~= head) then
			if light then
				light:Destroy()
			end
			light = beam(50, 48, 5, false)
			light.Parent = head
			others[other] = light
		end
		if light then
			light.Enabled = other:GetAttribute("LightOn") == true
		end
	end
end

function Torch.start()
	local holder = Instance.new("Part")
	holder.Name = "Flashlight"
	holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
	holder.Transparency, holder.Size = 1, Vector3.new(0.1, 0.1, 0.1)
	local core, spill = beam(60, 40, CORE, true), beam(40, 95, SPILL, false)
	core.Parent, spill.Parent = holder, holder
	holder.Parent = Workspace

	local aim = CFrame.identity
	RunService:BindToRenderStep("HushwoodTorch", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		aim = aim:Lerp(camera.CFrame.Rotation, 1 - math.exp(-dt * 13))
		holder.CFrame = CFrame.new(camera.CFrame.Position) * aim * CFrame.new(0.5, -0.5, -0.2)
		local battery = player:GetAttribute("Battery") :: number? or 1
		local dying = if battery < 0.15 and math.noise(os.clock() * 9) > 0.12 then 0.25 else 1
		local lit = player:GetAttribute("LightOn") == true or View.isCaught()
		core.Enabled, spill.Enabled = lit, lit
		core.Brightness, spill.Brightness = CORE * dying, SPILL * dying
	end)
	Players.PlayerRemoving:Connect(function(other)
		others[other] = nil
	end)
	task.spawn(function()
		while true do
			updateOthers()
			task.wait(0.25)
		end
	end)
end

return Torch
