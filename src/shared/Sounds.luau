--!strict
-- Paste asset ids here after uploading the files in /audio (see README).
-- An empty id is skipped silently, so the game runs without any of them.
-- Start: seconds to skip at the front. Loop: the part that repeats. The file is named where it differs.
export type Entry = { Id: string, Volume: number, Looped: boolean?, Range: number?, Start: number?, Loop: NumberRange? }

local Sounds: { [string]: Entry } = {
	Forest = { Id = "rbxassetid://117997490846326", Volume = 0.45, Looped = true },
	Drone = { Id = "rbxassetid://94510866639256", Volume = 0.4, Looped = true }, -- drone1
	Chase = { Id = "rbxassetid://86957464030116", Volume = 0.5, Looped = true, Start = 90, Loop = NumberRange.new(90, 145) }, -- chase1, from where it gets intense
	Heartbeat = { Id = "rbxassetid://90471675628478", Volume = 0.8 },
	Lullaby = { Id = "rbxassetid://100155635219173", Volume = 4, Looped = true, Range = 110 }, -- lullaby1, hummed by the Hush; a quiet recording
	Jumpscare = { Id = "rbxassetid://76691055135468", Volume = 1, Start = 0.18 }, -- jumpscare; it opens with a moment of silence
	Spotted = { Id = "rbxassetid://123060704137304", Volume = 0.8, Start = 0.12 }, -- spotted1
	DoorCreak = { Id = "rbxassetid://71017957924619", Volume = 0.7, Range = 70 }, -- doorcreak1
	DoorSlam = { Id = "rbxassetid://110112537044073", Volume = 1, Range = 200 }, -- doorslam1
	Glass = { Id = "rbxassetid://105027647454450", Volume = 1, Range = 80 }, -- glass1
	Generator = { Id = "", Volume = 0.9, Range = 160 },
	Buzz = { Id = "", Volume = 0.25 },
	Pickup = { Id = "", Volume = 0.5 },
	Paper = { Id = "", Volume = 0.5 },
	Beep = { Id = "", Volume = 0.4 },
	Alarm = { Id = "", Volume = 0.9 },
	Click = { Id = "", Volume = 0.5 },
}

return Sounds
