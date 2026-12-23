--!strict
-- Stance, breath, battery and footstep noise. The client asks for a stance; the server decides
-- the speed and publishes the results as Player attributes for the HUD and effects.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Noise = require(ReplicatedStorage.Shared.Noise)
local Characters = require(script.Parent.Characters)
local Remotes = (ReplicatedStorage :: any).Remotes

local Vitals = {}

type State = { wanted: string, stamina: number, spent: boolean, battery: number, light: boolean, toggledAt: number }
local states: { [Player]: State } = {}
local rules = Config.Player
local STANCES = { Walk = true, Sprint = true, Crouch = true }

local down = RaycastParams.new()
down.FilterType = Enum.RaycastFilterType.Include

function Vitals.setMap(map: Instance)
	down.FilterDescendantsInstances = { map }
end

local function round2(value: number): number
	return math.round(value * 100) / 100
end

function Vitals.reset(player: Player)
	states[player] = { wanted = "Walk", stamina = 1, spent = false, battery = 1, light = true, toggledAt = 0 }
	player:SetAttribute("Stance", "Walk")
	player:SetAttribute("Breath", 1)
	player:SetAttribute("Battery", 1)
	player:SetAttribute("LightOn", true)
	player:SetAttribute("Noise", 0)
	player:SetAttribute("Surface", "Floor")
end

function Vitals.addBattery(player: Player)
	local state = states[player]
	if state then
		state.battery = math.min(1, state.battery + rules.BatteryPickup)
	end
end

local function surfaceUnder(root: BasePart): string
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -6, 0), down)
	local surface = hit and hit.Instance:GetAttribute("Surface")
	return if type(surface) == "string" then surface else "Floor"
end

local function step(player: Player, state: State, dt: number)
	if state.light then
		state.battery = math.max(0, state.battery - rules.BatteryDrain * dt)
		if state.battery <= 0 then
			state.light = false
		end
	end
	player:SetAttribute("Battery", round2(state.battery))

	local _, root, humanoid = Characters.active(player)
	local hidden = player:GetAttribute("Hidden") ~= nil
	player:SetAttribute("LightOn", state.light and not hidden)
	if not root or not humanoid or hidden then
		player:SetAttribute("Noise", 0)
		state.stamina = math.min(1, state.stamina + rules.StaminaRegen * dt)
		player:SetAttribute("Breath", round2(state.stamina))
		return
	end

	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local stance = state.wanted
	if state.spent and state.stamina >= rules.StaminaToSprint then
		state.spent = false
	end
	if stance == "Sprint" and state.spent then
		stance = "Walk"
	end
	if stance == "Sprint" and speed > 1 then
		state.stamina = math.max(0, state.stamina - rules.StaminaDrain * dt)
		if state.stamina <= 0 then
			state.spent = true
		end
	else
		state.stamina = math.min(1, state.stamina + rules.StaminaRegen * dt)
	end
	humanoid.WalkSpeed = if stance == "Sprint" then rules.SprintSpeed elseif stance == "Crouch" then rules.CrouchSpeed else rules.WalkSpeed

	local surface = surfaceUnder(root)
	player:SetAttribute("Stance", stance)
	player:SetAttribute("Breath", round2(state.stamina))
	player:SetAttribute("Surface", surface)
	player:SetAttribute("Noise", math.round(Noise.radius(Config.Noise, speed, stance, surface)))
end

function Vitals.start()
	Remotes.SetStance.OnServerEvent:Connect(function(player: Player, stance: unknown)
		local state = states[player]
		if state and type(stance) == "string" and STANCES[stance] then
			state.wanted = stance
		end
	end)
	Remotes.ToggleLight.OnServerEvent:Connect(function(player: Player)
		local state = states[player]
		local now = os.clock()
		if not state or now - state.toggledAt < 0.15 then
			return
		end
		state.toggledAt = now
		state.light = not state.light and state.battery > 0
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	task.spawn(function()
		while true do
			local dt = task.wait(0.1)
			for player, state in states do
				step(player, state, dt)
			end
		end
	end)
end

return Vitals
