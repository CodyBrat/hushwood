--!strict
-- One play-through of the chapter, from the car to the gate. Main runs these back to back.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Story = require(ReplicatedStorage.Shared.Story)
local Characters = require(script.Parent.Characters)
local Doors = require(script.Parent.Doors)
local Hiding = require(script.Parent.Hiding)
local Hunter = require(script.Parent.Hunter)
local Objectives = require(script.Parent.Objectives)
local Vitals = require(script.Parent.Vitals)

local Remotes = (ReplicatedStorage :: any).Remotes
local GameState = (ReplicatedStorage :: any).GameState
local rules = Config.Round

local Round = {}
Round.__index = Round

local function tagged(map: Instance, tag: string): { Instance }
	local found = {}
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsDescendantOf(map) then
			table.insert(found, instance)
		end
	end
	return found
end

function Round.new(map: Instance)
	local rng = Random.new()
	local digits = {}
	for index = 1, rules.PagesNeeded do
		digits[index] = rng:NextInteger(0, 9)
	end
	return setmetatable({
		map = map,
		rng = rng,
		objectives = Objectives.new(rules.FusesNeeded, digits),
		candles = rules.Candles,
		hunter = nil :: Hunter.Hunter?,
		running = true,
		groupTimer = nil :: number?,
		lastCodeAt = {} :: { [Player]: number },
		connections = {} :: { RBXScriptConnection },
	}, Round)
end

export type Round = typeof(Round.new(nil :: any))

---------------------------------------------------------------- shared state
function Round.publish(self: Round)
	local o = self.objectives
	GameState:SetAttribute("Stage", o.stage)
	GameState:SetAttribute("Fuses", o.fuses)
	GameState:SetAttribute("Pages", o.pages)
	GameState:SetAttribute("Digits", o:known())
	GameState:SetAttribute("Power", o.power)
	GameState:SetAttribute("Candles", self.candles)
end

function Round.toastAll(_self: Round, text: string)
	Remotes.Toast:FireAllClients(text)
end

function Round.ended(self: Round): boolean
	return self.objectives.stage == "Won" or self.objectives.stage == "Lost"
end

---------------------------------------------------------------- players
function Round.spawnPlayer(self: Round, player: Player)
	player:SetAttribute("Caught", nil)
	player:SetAttribute("Escaped", nil)
	player:SetAttribute("Hidden", nil)
	player:LoadCharacterAsync()
	local character = player.Character
	if not self.running or not character or not player.Parent then
		return
	end
	local name = if self.objectives.stage == "Arrive" then "Arrival" else "Inside"
	local pad = (self.map :: any).Spawns:FindFirstChild(name) :: BasePart
	local offset = Vector3.new(self.rng:NextNumber(-2.5, 2.5), 3.2, self.rng:NextNumber(-2.5, 2.5))
	character:PivotTo(CFrame.new(pad.Position + offset)) -- identity rotation looks up the path
	Vitals.reset(player)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			self:onDied(player)
		end)
	end
end

function Round.onDied(self: Round, player: Player)
	Hiding.leave(player)
	if not self.running or self:ended() then
		return
	end
	if self.objectives.stage ~= "Arrive" then
		self.candles -= 1
		self:snuffCandles()
		self:publish()
		if self.candles <= 0 then
			self:finish(false)
			return
		end
		self:toastAll(Story.Toasts.Candle:format(self.candles))
	end
	task.delay(rules.RespawnDelay, function()
		if self.running and not self:ended() and player.Parent then
			self:spawnPlayer(player)
		end
	end)
end

function Round.onCaught(self: Round, player: Player)
	local hunter = self.hunter
	if player:GetAttribute("Caught") or not hunter then
		return
	end
	player:SetAttribute("Caught", true)
	if Hiding.isHidden(player) then
		Hiding.leave(player)
		Remotes.Toast:FireClient(player, Story.Toasts.Dragged)
	end
	local _, root, humanoid = Characters.get(player)
	if not root or not humanoid then
		return
	end
	root.Anchored = true
	hunter:face(root.Position)
	Remotes.Caught:FireClient(player, hunter.model)
	task.delay(2, function()
		if humanoid.Parent then
			humanoid.Health = 0
		end
	end)
end

function Round.snuffCandles(self: Round)
	for _, candle in tagged(self.map, "Candle") do
		if (candle:GetAttribute("Index") :: number) > self.candles then
			local flame = candle:FindFirstChild("Flame")
			if flame and flame:IsA("BasePart") then
				flame.Transparency = 1
				local light = flame:FindFirstChildOfClass("PointLight")
				if light then
					light.Enabled = false
				end
			end
		end
	end
end

---------------------------------------------------------------- items
-- Puts `count` copies of an item on random spots. `taken` returns true if the pickup counts.
function Round.scatter(self: Round, name: string, spots: { Instance }, count: number, taken: (Player, number) -> boolean)
	local pool = table.clone(spots)
	self.rng:Shuffle(pool)
	for index = 1, math.min(count, #pool) do
		self:place(name, pool[index] :: BasePart, function(player)
			return taken(player, index)
		end)
	end
end

function Round.place(self: Round, name: string, spot: BasePart, taken: (Player) -> boolean)
	local item = (ServerStorage :: any).Items[name]:Clone() :: Model
	item:PivotTo(CFrame.new(spot.Position) * CFrame.Angles(0, self.rng:NextNumber(0, math.pi * 2), 0))
	item.Parent = self.map
	local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		prompt.Triggered:Connect(function(player)
			if item.Parent and Characters.active(player) and taken(player) then
				item:Destroy()
			end
		end)
	end
end

function Round.scatterPages(self: Round)
	-- One page is always in the wing the power just opened.
	local isolation, open = {}, {}
	for _, spot in tagged(self.map, "PageSpot") do
		table.insert(if spot:GetAttribute("Zone") == "Isolation" then isolation else open, spot)
	end
	self.rng:Shuffle(isolation)
	self.rng:Shuffle(open)
	local chosen = { isolation[1] }
	for index = 1, rules.PagesNeeded - 1 do
		table.insert(chosen, open[index])
	end
	self.rng:Shuffle(chosen)
	for index, spot in chosen do
		self:place("Page", spot :: BasePart, function(player)
			if not self.objectives:takePage(index) then
				return false
			end
			self:publish()
			Remotes.ShowNote:FireClient(player, "Page", Story.PageBody:format(Story.PageOrdinals[index], self.objectives.digits[index]))
			return true
		end)
	end
end

---------------------------------------------------------------- story beats
function Round.lockIn(self: Round)
	if not self.objectives:lock() then
		return
	end
	-- Fuses found before the doors closed still count.
	if self.objectives.fuses >= rules.FusesNeeded then
		self.objectives.stage = "Insert"
	end
	Doors.slam("Front")
	self:toastAll(Story.Toasts.Slam)
	self:publish()
	local inside = (self.map :: any).Spawns.Inside :: BasePart
	for _, player in Players:GetPlayers() do -- nobody is left on the wrong side
		local character, root = Characters.active(player)
		if character and root and root.Position.Z > 51 then
			character:PivotTo(CFrame.new(inside.Position + Vector3.new(self.rng:NextNumber(-3, 3), 3.2, 0)))
		end
	end
end

function Round.wakeHunter(self: Round)
	if self.hunter then
		return
	end
	local points = {}
	for _, point in tagged(self.map, "PatrolPoint") do
		table.insert(points, (point :: BasePart).Position)
	end
	local hunter = Hunter.new(points, function(player)
		self:onCaught(player)
	end)
	self.hunter = hunter
	hunter:appear(hunter:farthestPoint(), Config.Hunter.WakeTime)
	self:toastAll(Story.Toasts.Wake)
end

function Round.noiseAt(self: Round, position: Vector3?, radius: number)
	if self.hunter and position then
		self.hunter:hear(position, radius)
	end
end

function Round.powerOn(self: Round)
	for _, box in tagged(self.map, "FuseBox") do
		for _, part in box:GetChildren() do
			if part:IsA("BasePart") and part:GetAttribute("Index") then
				part.Transparency = 0
			end
		end
	end
	Doors.unlock("Power", false)
	self:scatterPages()
	self:publish()
	self:toastAll(Story.Toasts.Power)
	self:wakeHunter() -- normally awake already
	for _, generator in tagged(self.map, "Generator") do
		self:noiseAt((generator :: Model):GetPivot().Position, 120) -- time to leave this room
	end
end

function Round.submitCode(self: Round, player: Player, code: unknown)
	local door = Doors.positionOf("Code")
	local _, root = Characters.active(player)
	local now = os.clock()
	if not door or not root or type(code) ~= "string" or #code ~= rules.PagesNeeded then
		return
	end
	if now - (self.lastCodeAt[player] or 0) < 1 or (root.Position - door).Magnitude > 16 then
		return
	end
	self.lastCodeAt[player] = now
	local right = self.objectives:tryCode(code)
	Remotes.KeypadResult:FireClient(player, right)
	if right then
		Doors.unlock("Code", true)
		self:publish()
		self:toastAll(Story.Toasts.CodeRight)
		self:placeKey()
	else
		Remotes.Toast:FireClient(player, Story.Toasts.CodeWrong)
		self:noiseAt(door, Config.Noise.WrongCodeRadius)
	end
end

function Round.placeKey(self: Round)
	self:place("Key", tagged(self.map, "KeySpot")[1] :: BasePart, function()
		if not self.objectives:takeKey() then
			return false
		end
		self:publish()
		self:toastAll(Story.Toasts.Key)
		if self.hunter then
			-- She starts in the isolation wing, behind them, with a head start for the players.
			self.hunter:enrage(Vector3.new(23, 0, -76))
		end
		return true
	end)
end

function Round.openFront(self: Round)
	if not self.objectives:unlockFront() then
		return
	end
	Doors.unlock("Front", true)
	for _, growth in tagged(self.map, "GateGrowth") do
		growth:Destroy()
	end
	self:publish()
	self:toastAll(Story.Toasts.Unlocked)
end

function Round.onLockedDoor(self: Round, player: Player, lock: string)
	if not Characters.active(player) then
		return
	end
	if lock == "Power" then
		Remotes.Toast:FireClient(player, Story.Toasts.NoPower)
	elseif lock == "Code" then
		if self.objectives.power then
			Remotes.OpenKeypad:FireClient(player)
		else
			Remotes.Toast:FireClient(player, Story.Toasts.NoPower)
		end
	elseif self.objectives.stage == "Escape" then
		self:openFront()
	elseif self.objectives.stage ~= "Arrive" then
		Remotes.Toast:FireClient(player, Story.Toasts.FrontLocked)
	end
end

function Round.finish(self: Round, won: boolean)
	if self.objectives:finish(won) then
		self:publish()
	end
end

---------------------------------------------------------------- main loop
function Round.bindMap(self: Round)
	Doors.bind(self.map, function(player, lock)
		self:onLockedDoor(player, lock)
	end, function(position)
		self:noiseAt(position, Config.Noise.DoorRadius)
	end)
	Hiding.bind(self.map)
	Vitals.setMap(self.map)

	self:scatter("Fuse", tagged(self.map, "FuseSpot"), rules.FusesNeeded, function(player)
		if not self.objectives:takeFuse() then
			return false
		end
		self:publish()
		Remotes.Toast:FireClient(player, Story.Toasts.Fuse)
		self:wakeHunter()
		return true
	end)
	self:scatter("Battery", tagged(self.map, "BatterySpot"), rules.BatteriesPlaced, function(player)
		Vitals.addBattery(player)
		Remotes.Toast:FireClient(player, Story.Toasts.Battery)
		return true
	end)

	for _, box in tagged(self.map, "FuseBox") do
		local prompt = box:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt then
			prompt.Triggered:Connect(function(player)
				if self.objectives:insertFuses() then
					prompt.Enabled = false
					self:powerOn()
				else
					Remotes.Toast:FireClient(player, Story.Toasts.NeedFuses)
				end
			end)
		end
	end
	for _, paper in tagged(self.map, "Note") do
		local prompt = paper:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Triggered:Connect(function(player)
				Remotes.ShowNote:FireClient(player, paper:GetAttribute("NoteId"))
			end)
		end
	end
	local submitted = Remotes.SubmitCode.OnServerEvent:Connect(function(player: Player, code: unknown)
		self:submitCode(player, code)
	end)
	table.insert(self.connections, submitted)
end

function Round.checkArrival(self: Round)
	local waiting, entered = 0, 0
	for _, player in Players:GetPlayers() do
		local _, root = Characters.active(player)
		if root then
			if root.Position.Z < 46 then
				entered += 1
			else
				waiting += 1
			end
		end
	end
	if entered == 0 then
		self.groupTimer = nil
		return
	end
	self.groupTimer = self.groupTimer or os.clock()
	if waiting == 0 or os.clock() - (self.groupTimer :: number) > rules.StragglerTime then
		self.groupTimer = nil
		self:lockIn()
	end
end

function Round.checkEscape(self: Round)
	local still, out = 0, 0
	for _, player in Players:GetPlayers() do
		local _, root = Characters.active(player)
		if root and root.Position.Z > rules.EscapeZ then
			player:SetAttribute("Escaped", true)
			root.Anchored = true
		end
		if player:GetAttribute("Escaped") then
			out += 1
		else
			still += 1
		end
	end
	if out > 0 then
		self.groupTimer = self.groupTimer or os.clock()
		if still == 0 or os.clock() - (self.groupTimer :: number) > 30 then
			self:finish(true)
		end
	end
end

-- Runs until the chapter is won or lost, then cleans up after itself.
function Round.run(self: Round)
	self:publish()
	GameState:SetAttribute("HunterState", "Dormant")
	self:bindMap()
	table.insert(self.connections, Players.PlayerAdded:Connect(function(player)
		self:spawnPlayer(player)
	end))
	for _, player in Players:GetPlayers() do
		task.spawn(self.spawnPlayer, self, player)
	end
	while not self:ended() do
		task.wait(0.25)
		if self.objectives.stage == "Arrive" then
			self:checkArrival()
		elseif self.objectives.stage == "Outside" then
			self:checkEscape()
		end
	end
	if self.hunter then
		self.hunter:destroy()
		self.hunter = nil
	end
	GameState:SetAttribute("HunterState", "Dormant")
	task.wait(rules.EndScreenTime)
	self.running = false
	for _, connection in self.connections do
		connection:Disconnect()
	end
	for _, player in Players:GetPlayers() do
		Hiding.leave(player)
	end
end

return Round
