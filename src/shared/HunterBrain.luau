--!strict
-- The Hush decides what to do here, from plain facts. No raycasts, no pathfinding, no Instances:
-- Hunter.luau gathers the senses and moves the body, so this file can be tested outside Roblox.
local HunterBrain = {}
HunterBrain.__index = HunterBrain

export type Sighting = { id: number, position: Vector3, distance: number, range: number }
export type Sound = { position: Vector3, strength: number }
export type Senses = {
	sighting: Sighting?, -- the best player in view right now
	trackedPosition: Vector3?, -- where the current target really is, seen or not
	sound: Sound?, -- the loudest thing heard since the last step
	nearestPlayer: Sighting?, -- only used while enraged
	arrived: boolean, -- the body reached, or gave up on, the current goal
}
export type Intent = { state: string, goal: Vector3?, speed: number, targetId: number? }

function HunterBrain.new(rules: any, pickPatrol: (quiet: boolean) -> Vector3, pickSearch: (around: Vector3) -> Vector3)
	return setmetatable({
		rules = rules,
		pickPatrol = pickPatrol,
		pickSearch = pickSearch,
		state = "Dormant",
		timeInState = 0,
		awareness = 0,
		quietFor = 0,
		unseenFor = 0,
		lingering = 0,
		wakeIn = nil :: number?,
		enraged = false,
		goal = nil :: Vector3?,
		targetId = nil :: number?,
		lastKnown = nil :: Vector3?,
	}, HunterBrain)
end

export type Brain = typeof(HunterBrain.new(nil :: any, nil :: any, nil :: any))

function HunterBrain.enter(self: Brain, state: string)
	self.state = state
	self.timeInState = 0
	self.lingering = 0
	if state == "Patrol" or state == "Rest" then
		self.targetId = nil
		self.goal = self.pickPatrol(state == "Patrol" and self.quietFor > self.rules.QuietLimit)
	elseif state == "Search" then
		self.goal = self.lastKnown
	end
end

function HunterBrain.wake(self: Brain, delay: number)
	self.wakeIn = delay
end

function HunterBrain.enrage(self: Brain, delay: number)
	self.enraged = true
	self.awareness = 0
	self:enter("Dormant")
	self.wakeIn = delay
end

-- Call after a catch, so the next player gets room to breathe.
function HunterBrain.sated(self: Brain)
	self.awareness = 0
	self.quietFor = 0
	self:enter("Rest")
end

function HunterBrain.speed(self: Brain): number
	local rules = self.rules
	if self.state == "Dormant" then
		return 0
	elseif self.enraged and self.state == "Chase" then
		return rules.EnragedSpeed
	elseif self.state == "Chase" then
		return rules.ChaseSpeed
	elseif self.state == "Investigate" then
		return if self.lingering > 0 then 0 else rules.InvestigateSpeed
	elseif self.state == "Search" then
		return rules.SearchSpeed
	end
	return rules.PatrolSpeed
end

function HunterBrain.notice(self: Brain, dt: number, sighting: Sighting?)
	local rules = self.rules
	if sighting then
		local far = math.clamp(sighting.distance / sighting.range, 0, 1)
		local needed = rules.NoticeNear + (rules.NoticeFar - rules.NoticeNear) * far
		self.awareness = math.min(1, self.awareness + dt / needed)
	else
		self.awareness = math.max(0, self.awareness - dt / rules.ForgetTime)
	end
end

function HunterBrain.startChase(self: Brain, sighting: Sighting)
	self.targetId = sighting.id
	self.lastKnown = sighting.position
	self.goal = sighting.position
	self.unseenFor = 0
	self.awareness = 1
	self:enter("Chase")
end

function HunterBrain.step(self: Brain, dt: number, senses: Senses): Intent
	local rules = self.rules
	self.timeInState += dt
	local state = self.state

	if state == "Dormant" then
		if self.wakeIn then
			self.wakeIn -= dt
			if self.wakeIn <= 0 then
				self.wakeIn = nil
				self:enter("Patrol")
			end
		end
		return self:intent()
	end

	-- Finale: she always knows where the closest player is.
	if self.enraged and state ~= "Rest" then
		local prey = senses.nearestPlayer
		if prey then
			if state ~= "Chase" or self.targetId ~= prey.id then
				self:startChase(prey)
			end
			self.lastKnown = prey.position
			self.goal = prey.position
			return self:intent()
		end
	end

	if state == "Rest" then
		if senses.arrived then
			self.goal = self.pickPatrol(false)
		end
		if self.timeInState >= rules.RestTime then
			self:enter("Patrol")
		end
		return self:intent()
	end

	local sighting = senses.sighting
	self:notice(dt, sighting)
	if sighting or senses.sound then
		self.quietFor = 0
	else
		self.quietFor += dt
	end

	if state == "Chase" then
		if sighting then
			self.targetId = sighting.id
			self.lastKnown = sighting.position
			self.unseenFor = 0
		else
			self.unseenFor += dt
			-- Follow round the corner for a moment, then only the last place she saw them.
			if self.unseenFor <= rules.LinkTime and senses.trackedPosition then
				self.lastKnown = senses.trackedPosition
			end
		end
		self.goal = self.lastKnown
		if not sighting and self.timeInState >= rules.MinStateTime then
			local reached = senses.arrived and self.unseenFor > rules.LinkTime
			if reached or self.unseenFor >= rules.LoseTime then
				self.awareness = 0.5 -- still on edge: quicker to notice during the search
				self:enter("Search")
			end
		end
		return self:intent()
	end

	if sighting and self.awareness >= 1 then
		self:startChase(sighting)
		return self:intent()
	end

	local sound = senses.sound
	if sound and self.timeInState >= rules.MinStateTime then
		self:enter("Investigate")
		self.goal = sound.position
		return self:intent()
	end

	if state == "Patrol" then
		if senses.arrived then
			self.goal = self.pickPatrol(self.quietFor > rules.QuietLimit)
		end
	elseif state == "Investigate" then
		if senses.arrived or self.lingering > 0 then
			self.lingering += dt
			if self.lingering >= rules.LingerTime then
				self:enter("Patrol")
			end
		end
	elseif state == "Search" then
		if self.timeInState >= rules.SearchTime then
			self:enter("Patrol")
		elseif senses.arrived then
			self.goal = self.pickSearch(self.lastKnown :: Vector3)
		end
	end
	return self:intent()
end

function HunterBrain.intent(self: Brain): Intent
	return { state = self.state, goal = self.goal, speed = self:speed(), targetId = self.targetId }
end

return HunterBrain
