--!strict
-- Every tuning number in one place. Distances are studs, times are seconds.
local Config = {
	Round = {
		Candles = 5, -- shared lives for the whole group
		FusesNeeded = 3,
		PagesNeeded = 3,
		BatteriesPlaced = 5,
		StragglerTime = 20, -- the doors slam this long after the first player walks in
		RespawnDelay = 5,
		EndScreenTime = 14,
		EscapeZ = 184, -- past the forest gate
	},

	Player = {
		WalkSpeed = 13,
		SprintSpeed = 21,
		CrouchSpeed = 6.5,
		StaminaDrain = 1 / 7, -- a full bar lasts 7 s
		StaminaRegen = 1 / 9,
		StaminaToSprint = 0.25, -- must recover this much after running dry
		BatteryDrain = 1 / 240, -- a full battery lasts 4 min
		BatteryPickup = 0.5,
	},

	-- How far a footstep carries: base radius for the stance x the surface underfoot.
	Noise = {
		Stance = { Crouch = 6, Walk = 22, Sprint = 48 },
		Surface = { Moss = 0.25, Floor = 1, Water = 1.4, Glass = 2.2 },
		DoorRadius = 26,
		WrongCodeRadius = 90,
	},

	Hunter = {
		PatrolSpeed = 9,
		InvestigateSpeed = 13,
		ChaseSpeed = 19,
		SearchSpeed = 12,
		EnragedSpeed = 17.5,

		SightRange = 60,
		SightRangeDark = 34, -- target's flashlight is off
		SightHalfAngle = 60, -- degrees
		TouchRange = 7, -- noticed at this distance even from behind

		NoticeNear = 0.35, -- seconds to be spotted at point-blank
		NoticeFar = 1.1, -- seconds to be spotted at the edge of sight
		ForgetTime = 3,

		LoseTime = 3.5, -- chase continues this long without sight
		LinkTime = 1.2, -- keeps tracking the real position this long round a corner
		SearchTime = 14,
		LingerTime = 2.5,
		RestTime = 12, -- after a catch
		WakeTime = 6,
		MinStateTime = 0.4,
		RageDelay = 3,

		KillRange = 9, -- about 2.5 m: closer than this in a chase and she has you
		DragRange = 7, -- pulls a player out of a hiding spot they were seen entering
		QuietLimit = 15, -- after this long with no contact, patrols drift toward players
	},
}

return table.freeze(Config)
