--!strict
-- Pure footstep loudness. The server uses it for the Hunter, the HUD shows the result.
local Noise = {}

export type Rules = { read Stance: any, read Surface: any }

function Noise.radius(rules: Rules, speed: number, stance: string, surface: string): number
	if speed < 1 then
		return 0
	end
	local base = rules.Stance[stance] or rules.Stance.Walk
	return base * (rules.Surface[surface] or 1)
end

-- 0 when out of earshot, rising to 1 on top of the listener.
function Noise.strength(radius: number, distance: number): number
	if radius <= 0 or distance >= radius then
		return 0
	end
	return 1 - distance / radius
end

return Noise
