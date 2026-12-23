--!strict
-- The Hush's body: gathers senses for HunterBrain, walks the paths it asks for, and reports catches.
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local HunterBrain = require(ReplicatedStorage.Shared.HunterBrain)
local Noise = require(ReplicatedStorage.Shared.Noise)
local Characters = require(script.Parent.Characters)
local Doors = require(script.Parent.Doors)
local Hiding = require(script.Parent.Hiding)

local GameState = (ReplicatedStorage :: any).GameState
local rules = Config.Hunter
local THINK_INTERVAL = 0.125
local REPATH_INTERVAL = 0.4
local STUCK_TIME = 1.2
local GOAL_NUDGES = { Vector3.zero, Vector3.new(3, 0, 0), Vector3.new(-3, 0, 0), Vector3.new(0, 0, 3), Vector3.new(0, 0, -3) }

local Hunter = {}
Hunter.__index = Hunter

type Sound = { position: Vector3, radius: number }

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Hunter.new(patrolPoints: { Vector3 }, onCaught: (Player) -> ())
	local model = (ServerStorage :: any).Hunter:Clone() :: Model
	local self = setmetatable({
		model = model,
		root = model.PrimaryPart :: BasePart,
		humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid,
		points = patrolPoints,
		onCaught = onCaught,
		rng = Random.new(),
		sounds = {} :: { Sound },
		lastSeen = {} :: { [Player]: number },
		waypoints = {} :: { Vector3 },
		waypointIndex = 1,
		pathGoal = nil :: Vector3?,
		pathing = false,
		nextPathAt = 0,
		arrived = false,
		stuckFor = 0,
		stuckCount = 0,
		lastPosition = Vector3.zero,
		busyUntil = 0,
		thinkIn = 0,
		speed = 0,
		alive = true,
		brain = nil :: any,
		connection = nil :: RBXScriptConnection?,
		sight = RaycastParams.new(),
	}, Hunter)
	self.sight.FilterType = Enum.RaycastFilterType.Exclude
	self.sight.RespectCanCollide = true
	self.brain = HunterBrain.new(rules, function(quiet)
		return self:pickPatrol(quiet)
	end, function(around)
		return self:pickNear(around, 45)
	end)
	return self
end

export type Hunter = typeof(Hunter.new({}, function() end))

---------------------------------------------------------------- where to go
function Hunter.pickNear(self: Hunter, around: Vector3, reach: number): Vector3
	local near = {}
	for _, point in self.points do
		local gap = flat(point - around).Magnitude
		if gap <= reach and flat(point - self.root.Position).Magnitude > 6 then
			table.insert(near, point)
		end
	end
	return if #near > 0 then near[self.rng:NextInteger(1, #near)] else self.points[self.rng:NextInteger(1, #self.points)]
end

function Hunter.pickPatrol(self: Hunter, quiet: boolean): Vector3
	if quiet then
		-- Nothing has happened for a while: wander toward someone, without knowing exactly where.
		local living = {}
		for _, player in Players:GetPlayers() do
			local _, root = Characters.active(player)
			if root then
				table.insert(living, root.Position)
			end
		end
		if #living > 0 then
			return self:pickNear(living[self.rng:NextInteger(1, #living)], 50)
		end
	end
	return self:pickNear(self.root.Position, 90)
end

-- The patrol point furthest from every player.
function Hunter.farthestPoint(self: Hunter): Vector3
	local best, bestGap = self.points[1], -1
	for _, point in self.points do
		local gap = math.huge
		for _, player in Players:GetPlayers() do
			local _, root = Characters.active(player)
			if root then
				gap = math.min(gap, flat(root.Position - point).Magnitude)
			end
		end
		if gap > bestGap and gap < math.huge then
			best, bestGap = point, gap
		end
	end
	return best
end

function Hunter.placeAt(self: Hunter, position: Vector3)
	self.model:PivotTo(CFrame.new(position.X, self.humanoid.HipHeight + self.root.Size.Y / 2 + 0.1, position.Z))
	self.waypoints, self.pathGoal, self.lastPosition = {}, nil, position
end

---------------------------------------------------------------- senses
function Hunter.hear(self: Hunter, position: Vector3, radius: number)
	table.insert(self.sounds, { position = position, radius = radius })
end

function Hunter.lineClear(self: Hunter, from: Vector3, to: Vector3): boolean
	return Workspace:Raycast(from, to - from, self.sight) == nil
end

function Hunter.canSee(self: Hunter, player: Player, character: Model, root: BasePart): (boolean, number, number)
	local eye = self.root.Position + Vector3.new(0, 3.2, 0)
	local gap = flat(root.Position - self.root.Position)
	local distance = gap.Magnitude
	local crouched = player:GetAttribute("Stance") == "Crouch"
	local range = if player:GetAttribute("LightOn") then rules.SightRange else rules.SightRangeDark
	if crouched then
		range *= 0.8
	end
	if distance > range then
		return false, distance, range
	end
	if distance > rules.TouchRange and distance > 0.1 then
		local facing = flat(self.root.CFrame.LookVector).Unit:Dot(gap.Unit)
		if facing < math.cos(math.rad(rules.SightHalfAngle)) then
			return false, distance, range
		end
	end
	-- Crouching drops the target points below desks and beds.
	if crouched then
		return self:lineClear(eye, root.Position - Vector3.new(0, 1, 0)), distance, range
	end
	local head = character:FindFirstChild("Head")
	local top = if head and head:IsA("BasePart") then head.Position else root.Position + Vector3.new(0, 1.5, 0)
	return self:lineClear(eye, top) or self:lineClear(eye, root.Position), distance, range
end

function Hunter.watched(self: Hunter, player: Player): boolean
	local seen = self.lastSeen[player]
	return self.brain.state == "Chase" and seen ~= nil and os.clock() - seen < 1.2
end

function Hunter.sense(self: Hunter)
	local ignore: { Instance } = { self.model }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	self.sight.FilterDescendantsInstances = ignore

	local here = self.root.Position
	local best, nearest, tracked = nil, nil, nil
	for _, player in Players:GetPlayers() do
		local character, root = Characters.active(player)
		if not character or not root then
			continue
		end
		local dragPoint = Hiding.compromisedAt(player)
		if Hiding.isHidden(player) and not dragPoint then
			continue
		end
		local position = dragPoint or root.Position
		local visible, distance, range = false, flat(position - here).Magnitude, rules.SightRange
		if dragPoint then
			visible = true
		else
			visible, distance, range = self:canSee(player, character, root)
			self:hear(position, (player:GetAttribute("Noise") :: number?) or 0)
		end
		local sighting = { id = player.UserId, position = position, distance = distance, range = range }
		if visible then
			self.lastSeen[player] = os.clock()
			if not best or distance < best.distance then
				best = sighting
			end
		end
		if not nearest or distance < nearest.distance then
			nearest = sighting
		end
		if player.UserId == self.brain.targetId then
			tracked = position
		end
	end

	local loudest, strength = nil, 0
	for _, sound in self.sounds do
		local s = Noise.strength(sound.radius, flat(sound.position - here).Magnitude)
		if s > strength then
			loudest, strength = sound.position, s
		end
	end
	table.clear(self.sounds)

	return {
		sighting = best,
		trackedPosition = tracked,
		nearestPlayer = nearest,
		sound = if loudest then { position = loudest, strength = strength } else nil,
		arrived = self.arrived,
	}
end

---------------------------------------------------------------- catching
function Hunter.tryCatch(self: Hunter)
	for _, player in Players:GetPlayers() do
		local character, root = Characters.active(player)
		if not character or not root then
			continue
		end
		local dragPoint = Hiding.compromisedAt(player)
		if Hiding.isHidden(player) and not dragPoint then
			continue
		end
		local gap = flat((dragPoint or root.Position) - self.root.Position).Magnitude
		local reach = if dragPoint then rules.DragRange else rules.KillRange
		if gap <= reach and (dragPoint or self:lineClear(self.root.Position, root.Position)) then
			self.brain:sated()
			self:hold(2.6)
			self.onCaught(player)
			return
		end
	end
end

-- Stand still, for a catch or a scripted moment.
function Hunter.hold(self: Hunter, seconds: number)
	self.busyUntil = os.clock() + seconds
	self.waypoints, self.pathGoal = {}, nil
	self.humanoid:Move(Vector3.zero)
end

function Hunter.face(self: Hunter, position: Vector3)
	local look = flat(position - self.root.Position)
	if look.Magnitude > 0.1 then
		self.model:PivotTo(CFrame.lookAt(self.root.Position, self.root.Position + look))
	end
end

---------------------------------------------------------------- moving
function Hunter.requestPath(self: Hunter, goal: Vector3)
	if self.pathing then
		return
	end
	self.pathing = true
	self.pathGoal = goal
	self.nextPathAt = os.clock() + REPATH_INTERVAL
	task.spawn(function()
		local points: { Vector3 } = {}
		for _, nudge in GOAL_NUDGES do
			local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 8, AgentCanJump = false, AgentCanClimb = false, WaypointSpacing = 5 })
			local start = Vector3.new(self.root.Position.X, 1, self.root.Position.Z)
			local ok = pcall(function()
				path:ComputeAsync(start, Vector3.new(goal.X, 1, goal.Z) + nudge)
			end)
			if not self.alive then
				return
			end
			if ok and path.Status == Enum.PathStatus.Success then
				for _, waypoint in path:GetWaypoints() do
					table.insert(points, waypoint.Position)
				end
				break
			end
		end
		self.pathing = false
		if #points == 0 then
			if self:lineClear(self.root.Position, Vector3.new(goal.X, self.root.Position.Y, goal.Z)) then
				points = { goal }
			else
				self.arrived = true -- unreachable: let the brain choose something else
			end
		end
		self.waypoints = points
		self.waypointIndex = if #points > 1 then 2 else 1
	end)
end

function Hunter.move(self: Hunter, dt: number)
	local here = self.root.Position
	local waypoint = self.waypoints[self.waypointIndex]
	while waypoint and flat(waypoint - here).Magnitude < math.max(1.5, self.speed * dt * 2) do
		self.waypointIndex += 1
		waypoint = self.waypoints[self.waypointIndex]
	end
	if not waypoint or self.speed <= 0 then
		self.humanoid:Move(Vector3.zero)
		self.stuckFor, self.lastPosition = 0, here
		return
	end
	self.humanoid.WalkSpeed = self.speed
	self.humanoid:Move(flat(waypoint - here).Unit)

	-- No progress: repath once, then give up on this goal.
	if flat(here - self.lastPosition).Magnitude > 1 then
		self.lastPosition, self.stuckFor, self.stuckCount = here, 0, 0
	else
		self.stuckFor += dt
		if self.stuckFor > STUCK_TIME then
			self.stuckFor = 0
			self.stuckCount += 1
			self.waypoints, self.pathGoal = {}, nil
			if self.stuckCount >= 2 then
				self.stuckCount = 0
				self.arrived = true
			end
		end
	end
end

function Hunter.think(self: Hunter, dt: number)
	local intent = self.brain:step(dt, self:sense())
	self.speed = intent.speed
	self.model:SetAttribute("State", intent.state)
	self.model:SetAttribute("TargetId", intent.targetId)
	GameState:SetAttribute("HunterState", intent.state)

	local goal = intent.goal
	self.arrived = false
	if goal then
		self.arrived = flat(goal - self.root.Position).Magnitude < 4
		local moved = self.pathGoal == nil or flat(goal - self.pathGoal).Magnitude > 3
		local finished = self.waypoints[self.waypointIndex] == nil and not self.arrived
		if (moved or finished) and not self.arrived and os.clock() >= self.nextPathAt then
			self:requestPath(goal)
		end
	end
	Doors.pushOpen(self.root.Position, 7)
	if intent.state == "Chase" then
		self:tryCatch()
	end
end

---------------------------------------------------------------- lifecycle
function Hunter.appear(self: Hunter, position: Vector3, wakeDelay: number)
	self:placeAt(position)
	self.model.Parent = Workspace
	self.root:SetNetworkOwner(nil)
	self.brain:wake(wakeDelay)
	self.connection = RunService.Heartbeat:Connect(function(dt)
		if os.clock() < self.busyUntil then
			return
		end
		self.thinkIn -= dt
		if self.thinkIn <= 0 then
			self.thinkIn = THINK_INTERVAL
			self:think(THINK_INTERVAL)
		end
		self:move(dt)
	end)
end

function Hunter.enrage(self: Hunter, position: Vector3)
	self:placeAt(position)
	self.brain:enrage(rules.RageDelay)
end

function Hunter.destroy(self: Hunter)
	self.alive = false
	if self.connection then
		self.connection:Disconnect()
	end
	self.model:Destroy()
end

return Hunter
