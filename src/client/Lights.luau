--!strict
-- Ceiling lights. They wake with the generator, buzz and misfire, and die down as she passes.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameState = ReplicatedStorage:WaitForChild("GameState")
local Lights = {}

type Fixture = { tube: BasePart, light: PointLight, full: number, main: boolean, seed: number, faulty: boolean, level: number }
local fixtures: { [Instance]: Fixture } = {}
local GLOW, DEAD = Color3.fromRGB(206, 226, 186), Color3.fromRGB(58, 66, 58)
local DREAD_RANGE = 46

local function add(model: Instance)
	local tube = model:FindFirstChild("Tube")
	local light = tube and tube:FindFirstChildOfClass("PointLight")
	if tube and tube:IsA("BasePart") and light then
		local seed = math.random() * 100
		fixtures[model] = {
			tube = tube,
			light = light,
			full = light.Brightness,
			main = model:GetAttribute("Circuit") == "Main",
			seed = seed,
			faulty = math.random() < 0.35,
			level = -1,
		}
	end
end

local function levelOf(fixture: Fixture, now: number, hunter: Vector3?): number
	if fixture.main and not GameState:GetAttribute("Power") then
		return 0
	end
	local level = 1
	if fixture.faulty and math.noise(now * 5, fixture.seed) > 0.28 then
		level = 0.25
	end
	if hunter then
		local gap = (fixture.tube.Position - hunter).Magnitude
		if gap < DREAD_RANGE then
			-- Slow, uneven sagging rather than strobing.
			local near = 1 - gap / DREAD_RANGE
			level *= 1 - near * (0.55 + 0.45 * math.noise(now * 3.2, fixture.seed + 40) * 2)
		end
	end
	return math.clamp(level, 0.03, 1)
end

function Lights.start()
	for _, model in CollectionService:GetTagged("Fixture") do
		add(model)
	end
	CollectionService:GetInstanceAddedSignal("Fixture"):Connect(function(model)
		task.defer(add, model)
	end)
	CollectionService:GetInstanceRemovedSignal("Fixture"):Connect(function(model)
		fixtures[model] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.06)
			local now = os.clock()
			local hunter = CollectionService:GetTagged("Hunter")[1]
			local position = if hunter and hunter:IsA("Model") and hunter:IsDescendantOf(workspace) then hunter:GetPivot().Position else nil
			for _, fixture in fixtures do
				local level = levelOf(fixture, now, position)
				if math.abs(level - fixture.level) > 0.02 then
					fixture.level = level
					fixture.light.Enabled = level > 0
					fixture.light.Brightness = fixture.full * level
					fixture.tube.Material = if level > 0.2 then Enum.Material.Neon else Enum.Material.SmoothPlastic
					if fixture.main then
						fixture.tube.Color = DEAD:Lerp(GLOW, level)
					end
				end
			end
		end
	end)
end

return Lights
