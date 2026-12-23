--!strict
-- The chapter's rules as plain data: which stage we are in and what may happen next.
-- Every mutator returns whether the action was legal, so callers cannot skip a step.
local Objectives = {}
Objectives.__index = Objectives

function Objectives.new(fusesNeeded: number, digits: { number })
	return setmetatable({
		stage = "Arrive",
		fuses = 0,
		fusesNeeded = fusesNeeded,
		digits = digits,
		found = {} :: { [number]: boolean },
		pages = 0,
		power = false,
	}, Objectives)
end

export type Objectives = typeof(Objectives.new(3, {}))

function Objectives.lock(self: Objectives): boolean
	if self.stage ~= "Arrive" then
		return false
	end
	self.stage = "Fuses"
	return true
end

function Objectives.takeFuse(self: Objectives): boolean
	if self.stage ~= "Arrive" and self.stage ~= "Fuses" then
		return false
	end
	self.fuses += 1
	if self.fuses >= self.fusesNeeded and self.stage == "Fuses" then
		self.stage = "Insert"
	end
	return true
end

function Objectives.insertFuses(self: Objectives): boolean
	if self.stage ~= "Insert" then
		return false
	end
	self.power = true
	self.stage = "Pages"
	return true
end

function Objectives.takePage(self: Objectives, index: number): boolean
	if self.found[index] or not self.digits[index] or not self.power then
		return false
	end
	self.found[index] = true
	self.pages += 1
	if self.pages >= #self.digits and self.stage == "Pages" then
		self.stage = "Code"
	end
	return true
end

-- What the group knows so far, e.g. "7 _ 3".
function Objectives.known(self: Objectives): string
	local shown = {}
	for index, digit in self.digits do
		shown[index] = if self.found[index] then tostring(digit) else "_"
	end
	return table.concat(shown, " ")
end

function Objectives.tryCode(self: Objectives, code: string): boolean
	if self.stage ~= "Pages" and self.stage ~= "Code" then
		return false
	end
	if code ~= table.concat(self.digits, "") then
		return false
	end
	self.stage = "Key"
	return true
end

function Objectives.takeKey(self: Objectives): boolean
	if self.stage ~= "Key" then
		return false
	end
	self.stage = "Escape"
	self.power = false
	return true
end

function Objectives.unlockFront(self: Objectives): boolean
	if self.stage ~= "Escape" then
		return false
	end
	self.stage = "Outside"
	return true
end

function Objectives.finish(self: Objectives, won: boolean): boolean
	if self.stage == "Won" or self.stage == "Lost" or (won and self.stage ~= "Outside") then
		return false
	end
	self.stage = if won then "Won" else "Lost"
	return true
end

return Objectives
