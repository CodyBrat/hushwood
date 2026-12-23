--!strict
-- All player-facing story text. Notes in the map point here through their NoteId attribute.
local Story = {
	Title = "HUSHWOOD",
	Subtitle = "Chapter One: The Quiet Cure",

	Objectives = {
		Arrive = "Follow the path to the asylum",
		Fuses = "Find fuses for the generator  %d / %d",
		Insert = "Take the fuses to the generator room",
		Pages = "Find the patient's pages  %d / %d",
		Code = "Open the director's office  [ %s ]",
		Key = "Search the director's office",
		Escape = "RUN. Unlock the front doors",
		Outside = "Get to the gate",
		Won = "",
		Lost = "",
	},

	Notes = {
		Gate = {
			Title = "Nailed to the gate",
			Body = "HUSHWOOD ASYLUM\nClosed by order of the county, 1961.\n\nThe woods have taken it back. Let them keep it.\n\nIf you hear someone humming, she has not heard you yet.\nBe grateful, and be quiet.",
		},
		Lobby = {
			Title = "Night staff notice",
			Body = "1. Walk on the moss. It swallows your steps.\n2. Mind the broken glass. She will hear it from the far wing.\n3. If the lights stutter, stop talking and find a locker.\n4. Do NOT hide while she is looking at you. She remembers doors.\n\nFive candles on the desk. Please do not let them all go out.",
		},
		Ward = {
			Title = "Nurse's diary",
			Body = "Dr. Voss calls it the Quiet Cure. Wet moss, packed in the ears, until the patient stops hearing what upsets them.\n\nBed nine has been humming since Tuesday. She does not stop to breathe.",
		},
		Treatment = {
			Title = "Treatment record: O. Marrow",
			Body = "Odile Marrow, 26. Complaint: sings at night.\n\nDay 4: moss applied.\nDay 11: moss has rooted. Patient smiling.\nDay 12: we closed the smile with thread. She is still smiling.",
		},
		Chapel = {
			Title = "Scratched into a pew",
			Body = "we prayed for quiet\nand quiet came\nand it had such long hands",
		},
		Isolation = {
			Title = "Written on the cell wall",
			Body = "HE KEEPS THE FRONT KEY IN HIS OFFICE\nHE LOCKED IT WITH MY NUMBERS\n\nI let him keep the key.\nI kept everything else.",
		},
	},

	PageOrdinals = { "first", "second", "third" },
	PageBody = "The paper is damp and covered in one number, written hundreds of times.\n\nThe %s number is  %d",

	Toasts = {
		Slam = "The doors slam shut behind you.",
		NoPower = "An electric lock. There is no power.",
		FrontLocked = "Chained from the inside. The director had the key.",
		Fuse = "Picked up a fuse.",
		Battery = "Flashlight battery.",
		NeedFuses = "Three empty sockets.",
		Power = "The generator coughs awake. Something else does too.",
		CodeRight = "The lock clicks open.",
		CodeWrong = "The lock SHRIEKS. She heard that.",
		Key = "The humming has stopped.",
		Unlocked = "The doors are open. Go.",
		Candle = "A candle goes out.  %d left.",
		Wake = "Somewhere in the building, someone starts to hum.",
		Dragged = "She saw you hide.",
	},

	WonTitle = "YOU GOT OUT",
	WonBody = "Behind you, the humming starts again.",
	LostTitle = "HUSH NOW",
	LostBody = "The last candle is out.",
}

return Story
