-- The floor plan. The map builder draws it and the tests check it.
-- Studs; +Z is south, toward the front doors, the forest path and the gate.
local layout = {}

layout.HEIGHT = 14

-- name = { x0, x1, z0, z1, style }
layout.rooms = {
	{ name = "LongHall", x0 = -72, x1 = 72, z0 = 0, z1 = 12 },
	{ name = "NorthHall", x0 = -72, x1 = 72, z0 = -48, z1 = -36 },
	{ name = "WestHall", x0 = -72, x1 = -60, z0 = -36, z1 = 0 },
	{ name = "EastHall", x0 = 60, x1 = 72, z0 = -36, z1 = 0 },
	{ name = "Treatment", x0 = -60, x1 = -20, z0 = -36, z1 = 0 },
	{ name = "Dayroom", x0 = -20, x1 = 20, z0 = -36, z1 = 0 },
	{ name = "Records", x0 = 20, x1 = 60, z0 = -36, z1 = 0 },
	{ name = "Ward", x0 = -72, x1 = -20, z0 = 12, z1 = 52 },
	{ name = "Lobby", x0 = -20, x1 = 20, z0 = 12, z1 = 52 },
	{ name = "Chapel", x0 = 20, x1 = 72, z0 = 12, z1 = 52 },
	{ name = "Showers", x0 = -72, x1 = -28, z0 = -84, z1 = -48 },
	{ name = "Generator", x0 = -28, x1 = 16, z0 = -84, z1 = -48 },
	{ name = "Isolation", x0 = 16, x1 = 44, z0 = -68, z1 = -48 },
	{ name = "CellA", x0 = 16, x1 = 30, z0 = -84, z1 = -68 },
	{ name = "CellB", x0 = 30, x1 = 44, z0 = -84, z1 = -68 },
	{ name = "Office", x0 = 44, x1 = 72, z0 = -84, z1 = -48 },
}

-- Openings sit on a wall line. axis "z" = wall runs along X at z = line; "x" = runs along Z at x = line.
-- kind: arch (no door), door, window. lock: Power, Code or Front.
layout.openings = {
	{ axis = "z", line = 52, at = 0, width = 10, height = 10, kind = "double", lock = "Front", name = "Front doors" },
	{ axis = "z", line = 12, at = 0, width = 12, height = 11, kind = "arch" },
	{ axis = "z", line = 12, at = -46, width = 6, height = 9.5, kind = "door", name = "Ward" },
	{ axis = "x", line = -20, at = 40, width = 6, height = 9.5, kind = "door", name = "Ward" },
	{ axis = "z", line = 12, at = 46, width = 6, height = 9.5, kind = "door", name = "Chapel" },
	{ axis = "x", line = 20, at = 40, width = 6, height = 9.5, kind = "door", name = "Chapel" },
	{ axis = "z", line = 0, at = -66, width = 10, height = 11, kind = "arch" },
	{ axis = "z", line = 0, at = 66, width = 10, height = 11, kind = "arch" },
	{ axis = "z", line = -36, at = -66, width = 10, height = 11, kind = "arch" },
	{ axis = "z", line = -36, at = 66, width = 10, height = 11, kind = "arch" },
	{ axis = "z", line = 0, at = -40, width = 6, height = 9.5, kind = "door", name = "Treatment" },
	{ axis = "z", line = -36, at = -40, width = 6, height = 9.5, kind = "door", name = "Treatment" },
	{ axis = "z", line = 0, at = 0, width = 8, height = 11, kind = "arch" },
	{ axis = "z", line = -36, at = 0, width = 6, height = 9.5, kind = "door", name = "Dayroom" },
	{ axis = "z", line = 0, at = 40, width = 6, height = 9.5, kind = "door", name = "Records" },
	{ axis = "z", line = -36, at = 40, width = 6, height = 9.5, kind = "door", name = "Records" },
	{ axis = "z", line = -48, at = -50, width = 6, height = 9.5, kind = "door", name = "Showers" },
	{ axis = "x", line = -28, at = -66, width = 6, height = 9.5, kind = "door", name = "Generator" },
	{ axis = "z", line = -48, at = -6, width = 6, height = 9.5, kind = "door", name = "Generator" },
	{ axis = "z", line = -48, at = 30, width = 6, height = 9.5, kind = "door", lock = "Power", name = "Isolation" },
	{ axis = "z", line = -48, at = 58, width = 6, height = 9.5, kind = "door", lock = "Code", name = "Director's office" },
	{ axis = "z", line = -68, at = 23, width = 5.5, height = 9.5, kind = "arch" },
	{ axis = "z", line = -68, at = 37, width = 5.5, height = 9.5, kind = "arch" },
}

local function window(axis, line, at)
	table.insert(layout.openings, { axis = axis, line = line, at = at, width = 6, height = 11.5, sill = 4, kind = "window" })
end
for _, x in { -59, -46, -33, 33, 46, 59 } do
	window("z", 52, x)
end
for _, z in { 20, 36, -18 } do
	window("x", -72, z)
	window("x", 72, z)
end
window("x", -72, 6)
window("x", 72, 6)
for _, x in { -60, -40 } do
	window("z", -84, x)
end
window("z", -84, 58)

return layout
