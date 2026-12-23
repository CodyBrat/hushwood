--!strict
-- Hinged doors. Locks are the "Lock" attribute: "", "Power", "Code" or "Front".
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local Doors = {}

type Door = { model: Model, panel: BasePart, prompt: ProximityPrompt?, closed: CFrame, width: number, open: boolean, busyUntil: number }
local doors: { Door } = {}
local SWING_TIME = 0.55

local function setOpen(door: Door, open: boolean, fast: boolean?)
	local hinge = (door.model:GetAttribute("HingeSide") :: number) * door.width / 2
	local angle = if open then math.rad(96) * (door.model:GetAttribute("Swing") :: number) else 0
	local goal = door.closed * CFrame.new(hinge, 0, 0) * CFrame.Angles(0, angle, 0) * CFrame.new(-hinge, 0, 0)
	local duration = if fast then 0.16 else SWING_TIME
	door.open = open
	door.busyUntil = os.clock() + duration
	door.model:SetAttribute("Open", open) -- clients play the creak or slam from this
	if door.prompt then
		door.prompt.ActionText = if open then "Close" else "Open"
	end
	-- Swinging and open panels never block, so nobody is wedged behind one.
	door.panel.CanCollide = false
	TweenService:Create(door.panel, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = goal }):Play()
	if not open then
		task.delay(duration, function()
			if not door.open then
				door.panel.CanCollide = true
			end
		end)
	end
end

local function lockOf(door: Door): string
	return door.model:GetAttribute("Lock") :: string? or ""
end

function Doors.bind(map: Instance, onLocked: (Player, string) -> (), onUsed: (Vector3) -> ())
	table.clear(doors)
	for _, model in CollectionService:GetTagged("Door") do
		local panel = model:FindFirstChild("Panel")
		if model:IsDescendantOf(map) and model:IsA("Model") and panel and panel:IsA("BasePart") then
			local door: Door = {
				model = model,
				panel = panel,
				prompt = panel:FindFirstChildOfClass("ProximityPrompt"),
				closed = panel.CFrame,
				width = panel.Size.X,
				open = false,
				busyUntil = 0,
			}
			table.insert(doors, door)
			if model:GetAttribute("Open") then
				setOpen(door, true, true)
			end
			if door.prompt then
				door.prompt.Triggered:Connect(function(player)
					local lock = lockOf(door)
					if lock ~= "" then
						onLocked(player, lock)
					elseif os.clock() >= door.busyUntil then
						setOpen(door, not door.open)
						onUsed(panel.Position)
					end
				end)
			end
		end
	end
end

function Doors.unlock(lock: string, open: boolean)
	for _, door in doors do
		if lockOf(door) == lock then
			door.model:SetAttribute("Lock", "")
			local modifier = door.panel:FindFirstChildOfClass("PathfindingModifier")
			if modifier then
				modifier.PassThrough = true
			end
			if open then
				setOpen(door, true)
			end
		end
	end
end

function Doors.slam(lock: string)
	for _, door in doors do
		if lockOf(door) == lock then
			setOpen(door, false, true)
		end
	end
end

-- She pushes through anything that is not locked.
function Doors.pushOpen(position: Vector3, reach: number)
	for _, door in doors do
		if not door.open and lockOf(door) == "" then
			local gap = door.closed.Position - position
			if Vector3.new(gap.X, 0, gap.Z).Magnitude < reach then
				setOpen(door, true, true)
			end
		end
	end
end

function Doors.positionOf(lock: string): Vector3?
	for _, door in doors do
		if lockOf(door) == lock then
			return door.closed.Position
		end
	end
	return nil
end

return Doors
