--!strict
-- How the Hush moves, sounds and presses on the edges of the screen. Purely cosmetic.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Sfx = require(script.Parent.Sfx)
local player = Players.LocalPlayer

local HunterFx = {}

type Pose = { waist: CFrame, neck: CFrame, shoulder: Vector3, elbow: number }
-- shoulder: x lifts the arm forward, z spreads it; elbow bends the forearm up. Radians.
local POSES: { [string]: Pose } = {
	Calm = { waist = CFrame.Angles(math.rad(-3), 0, 0), neck = CFrame.Angles(math.rad(-6), 0, math.rad(9)), shoulder = Vector3.new(0.06, 0, 0.03), elbow = 0.12 },
	Alert = { waist = CFrame.Angles(math.rad(-7), 0, 0), neck = CFrame.Angles(math.rad(4), 0, math.rad(27)), shoulder = Vector3.new(0.35, 0, 0.12), elbow = 0.7 },
	Chase = { waist = CFrame.Angles(math.rad(-15), 0, 0), neck = CFrame.Angles(math.rad(13), 0, math.rad(-7)), shoulder = Vector3.new(1.35, 0, 0.16), elbow = 0.35 },
}
local SIDES: { [string]: number } = { Left = -1, Right = 1 }
local POSE_FOR: { [string]: string } = { Investigate = "Alert", Search = "Alert", Chase = "Chase" }

type Rig = { model: Model, root: BasePart, joints: { [string]: Motor6D }, pose: Pose, hum: Sound?, twitchAt: number, twitch: number }
local rig: Rig? = nil

local function bind(model: Instance)
	if not model:IsA("Model") or not model:IsDescendantOf(Workspace) then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") then
		return
	end
	local joints: { [string]: Motor6D } = {}
	for _, joint in model:GetDescendants() do
		if joint:IsA("Motor6D") then
			joints[joint.Name] = joint
		end
	end
	rig = { model = model, root = root, joints = joints, pose = POSES.Calm, hum = Sfx.attach("Lullaby", root), twitchAt = 0, twitch = 0 }
end

local function setJoint(current: Rig, name: string, transform: CFrame)
	local joint = current.joints[name]
	if joint then
		joint.Transform = transform
	end
end

local function animate(current: Rig, dt: number)
	local state = current.model:GetAttribute("State") :: string? or "Dormant"
	local goal, k, now = POSES[POSE_FOR[state] or "Calm"], 1 - math.exp(-dt * 6), os.clock()
	local last = current.pose
	local pose: Pose = {
		waist = last.waist:Lerp(goal.waist, k),
		neck = last.neck:Lerp(goal.neck, k),
		shoulder = last.shoulder:Lerp(goal.shoulder, k),
		elbow = last.elbow + (goal.elbow - last.elbow) * k,
	}
	current.pose = pose

	-- Now and then the head snaps over, then settles.
	if now > current.twitchAt then
		current.twitchAt = now + math.random() * (if state == "Chase" then 1.1 else 4.5) + 0.4
		current.twitch = (math.random() - 0.5) * 1.1
	end
	current.twitch *= math.exp(-dt * 7)

	local speed = current.root.AssemblyLinearVelocity.Magnitude
	local glide = math.sin(now * (1.3 + speed * 0.14))
	setJoint(current, "Waist", CFrame.new(0, glide * 0.07, 0) * pose.waist * CFrame.Angles(0, glide * 0.05, math.sin(now * 0.9) * 0.025))
	setJoint(current, "Neck", pose.neck * CFrame.Angles(math.sin(now * 1.7) * 0.03, current.twitch * 0.6, current.twitch))
	for name, side in SIDES do
		local drift = math.sin(now * 1.6 + side) * 0.07
		local reach = if state == "Chase" then math.sin(now * 7 + side * 1.4) * 0.16 else 0
		setJoint(current, name .. "Shoulder", CFrame.Angles(pose.shoulder.X + drift + reach, 0, side * (pose.shoulder.Z + 0.02 * glide)))
		setJoint(current, name .. "Elbow", CFrame.Angles(pose.elbow + drift * 0.8, 0, 0))
	end
	if current.hum then
		current.hum.PlaybackSpeed = if state == "Chase" then 1.22 else 1
	end
end

function HunterFx.start()
	CollectionService:GetInstanceAddedSignal("Hunter"):Connect(bind)
	CollectionService:GetInstanceRemovedSignal("Hunter"):Connect(function(model)
		if rig and rig.model == model then
			rig = nil
		end
	end)
	for _, model in CollectionService:GetTagged("Hunter") do
		task.spawn(bind, model)
	end
	RunService.PreSimulation:Connect(function(dt)
		if rig then
			animate(rig, dt)
		end
	end)

	local vignette = player:WaitForChild("PlayerGui"):WaitForChild("HushwoodGui"):WaitForChild("Vignette")
	local dread, beatIn, wasHunted = 0, 0, false
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		local near, hunted = 0, false
		if rig and camera then
			near = math.clamp(1 - (rig.root.Position - camera.CFrame.Position).Magnitude / 60, 0, 1)
			hunted = rig.model:GetAttribute("State") == "Chase" and rig.model:GetAttribute("TargetId") == player.UserId
		end
		dread += ((if hunted then math.max(near, 0.7) else near) - dread) * math.min(1, dt * 3)
		beatIn -= dt
		local pulse = math.max(0, beatIn / 0.3) * 0.12 * dread
		for _, edge in vignette:GetChildren() do
			if edge:IsA("Frame") then
				edge.BackgroundTransparency = 1 - math.clamp(0.25 + dread * 0.55 + pulse, 0, 0.95)
			end
		end
		if dread > 0.18 and beatIn <= 0 then
			beatIn = 1.15 - dread * 0.75
			Sfx.play("Heartbeat", nil, 0.95 + dread * 0.2)
		end
		if hunted ~= wasHunted then
			wasHunted = hunted
			Sfx.bed("Chase", hunted, if hunted then 0.35 else 3.5)
			if hunted then
				Sfx.play("Spotted")
			end
		end
	end)
end

return HunterFx
