--!strict
-- First-person camera feel: footstep bob, crouch height, breath sway, and the moment she gets you.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Screens = require(script.Parent.Screens)
local Sfx = require(script.Parent.Sfx)
local Remotes = ReplicatedStorage:WaitForChild("Remotes") :: any
local player = Players.LocalPlayer

local View = {}
local stride, bob, lower = 0, 0, 0
local caughtBy: Model? = nil
local caughtAt = 0

local function normalFrame(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera and not caughtBy and camera.CameraType ~= Enum.CameraType.Custom then
		camera.CameraType = Enum.CameraType.Custom -- never leave a living player with a frozen view
		camera.FieldOfView = 70
	end
	local velocity = root.AssemblyLinearVelocity
	local speed = if root.Anchored then 0 else Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	stride += dt * (2.2 + speed * 0.42) * (if speed > 1 then 1 else 0)
	bob += (math.min(speed / 21, 1) - bob) * math.min(1, dt * 8)
	lower += ((if player:GetAttribute("Stance") == "Crouch" then -2 else 0) - lower) * math.min(1, dt * 9)

	local breath = 1 - (player:GetAttribute("Breath") :: number? or 1)
	local sway = math.sin(os.clock() * (1.4 + breath * 3)) * (0.03 + breath * 0.09)
	local strength = if GuiService.ReducedMotionEnabled then 0 else bob
	humanoid.CameraOffset = Vector3.new(math.cos(stride) * 0.13 * strength, lower + math.abs(math.sin(stride)) * 0.26 * strength + sway, 0)
end

-- She fills the frame, closer than she should be able to get.
local function caughtFrame(model: Model)
	local camera = Workspace.CurrentCamera
	local skull = model:FindFirstChild("Skull")
	if not camera or not skull or not skull:IsA("BasePart") then
		return
	end
	local t = os.clock() - caughtAt
	local close = 1 - (1 - math.clamp(t / 0.28, 0, 1)) ^ 3
	local face = skull.Position
	local ahead = (model.PrimaryPart :: BasePart).CFrame.LookVector
	local target = CFrame.lookAt(face + ahead * (5.5 - 3.1 * close - 0.25 * t) - Vector3.new(0, 0.35, 0), face - Vector3.new(0, 0.12, 0))
	local shake = if GuiService.ReducedMotionEnabled then 0 else 0.05 * math.max(0, 1.1 - t * 0.5)
	camera.CFrame = camera.CFrame:Lerp(target, math.max(close, 0.35))
		* CFrame.Angles(math.noise(t * 24, 1) * shake, math.noise(t * 24, 7) * shake, math.noise(t * 17, 3) * shake * 1.6)
	camera.FieldOfView = 70 - 14 * close
end

function View.isCaught(): boolean
	return caughtBy ~= nil
end

function View.start()
	Remotes.Caught.OnClientEvent:Connect(function(model: Model?)
		local camera = Workspace.CurrentCamera
		if not model or not camera then
			return
		end
		Screens.closeAll()
		caughtBy, caughtAt = model, os.clock()
		camera.CameraType = Enum.CameraType.Scriptable
		Sfx.play("Jumpscare")
		task.wait(1.75)
		Screens.card(1, 0.12)
	end)
	player.CharacterAdded:Connect(function()
		caughtBy = nil
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = 70
		end
	end)
	RunService:BindToRenderStep("HushwoodView", Enum.RenderPriority.Camera.Value - 1, normalFrame)
	RunService:BindToRenderStep("HushwoodCaught", Enum.RenderPriority.Camera.Value + 1, function()
		if caughtBy then
			caughtFrame(caughtBy)
		end
	end)
end

return View
