-- Builds assets/Map.rbxm.  Run from the project root:  lune run tools/build_map
local roblox = require("@lune/roblox")
local kit = require("./kit")
local layout = require("./layout")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local ColorSequence, NumberSequence, NumberSequenceKeypoint = roblox.ColorSequence, roblox.NumberSequence, roblox.NumberSequenceKeypoint
local part, decor, post, rgb, random, pick = kit.part, kit.decor, kit.post, kit.rgb, kit.random, kit.pick
local V, rad = Vector3.new, math.rad
local H = layout.HEIGHT

local PLASTER, WAINSCOT, TRIM = rgb(112, 130, 112), rgb(38, 56, 47), rgb(28, 38, 33)
local FLOOR, CEILING, BRICK = rgb(66, 72, 66), rgb(52, 58, 52), rgb(58, 60, 54)
local RUST, IRON, WOOD, CLOTH = rgb(84, 58, 42), rgb(48, 52, 50), rgb(58, 44, 33), rgb(28, 84, 72)
local SHEET, BONE = rgb(142, 146, 130), rgb(170, 166, 146)
local MOSSES = { rgb(44, 60, 30), rgb(34, 50, 28), rgb(56, 70, 36), rgb(38, 54, 36), rgb(48, 54, 32) }

local map = roblox.Instance.new("Folder")
map.Name = "Map"
local structure = kit.folder("Structure", map)
local doors = kit.folder("Doors", map)
local props = kit.folder("Props", map)
local moss = kit.folder("Moss", map)
local surfaces = kit.folder("Surfaces", map)
local lights = kit.folder("Lights", map)
local hiding = kit.folder("HidingSpots", map)
local spots = kit.folder("ItemSpots", map)
local notes = kit.folder("Notes", map)
local objectives = kit.folder("Objectives", map)
local patrol = kit.folder("PatrolPoints", map)
local spawns = kit.folder("Spawns", map)
local forest = kit.folder("Forest", map)

---------------------------------------------------------------- walls
local function insideAnyRoom(x, z)
	for _, room in layout.rooms do
		if x >= room.x0 and x <= room.x1 and z >= room.z0 and z <= room.z1 then
			return true
		end
	end
	return false
end

local wallLines = {}
local function addEdge(axis, line, from, to)
	local key = axis .. line
	wallLines[key] = wallLines[key] or { axis = axis, line = line, spans = {} }
	table.insert(wallLines[key].spans, { from, to })
end
for _, room in layout.rooms do
	addEdge("z", room.z0, room.x0, room.x1)
	addEdge("z", room.z1, room.x0, room.x1)
	addEdge("x", room.x0, room.z0, room.z1)
	addEdge("x", room.x1, room.z0, room.z1)
end

-- A box on a wall line: `at` along the wall, `offset` away from it.
local function onWall(axis, line, at, y, offset)
	return if axis == "z" then V(at, y, line + offset) else V(line + offset, y, at)
end
local function wallBox(parent, name, axis, line, from, to, y0, y1, thick, offset, opts, make)
	if to - from < 0.05 then
		return
	end
	local size = if axis == "z" then V(to - from, y1 - y0, thick) else V(thick, y1 - y0, to - from)
	return (make or part)(parent, name, size, onWall(axis, line, (from + to) / 2, (y0 + y1) / 2, offset), opts)
end

local function solidWall(axis, line, from, to, y0, y1)
	local mid = (from + to) / 2
	if y0 < 4.5 then
		wallBox(structure, "Wainscot", axis, line, from, to, y0, math.min(4.5, y1), 1.16, 0, { color = WAINSCOT, material = "CeramicTiles" })
	end
	if y1 > 4.5 then
		wallBox(structure, "Wall", axis, line, from, to, math.max(4.5, y0), y1, 1, 0, { color = PLASTER, material = "Plaster" })
		if y0 <= 4.5 then
			wallBox(structure, "Rail", axis, line, from, to, 4.4, 4.75, 1.3, 0, { color = TRIM, material = "WoodPlanks" }, decor)
		end
	end
	-- Brick skin where one side faces outdoors.
	for _, side in { -1, 1 } do
		local x, z = if axis == "z" then mid else line + side, if axis == "z" then line + side else mid
		if not insideAnyRoom(x, z) then
			wallBox(structure, "Brick", axis, line, from - 0.8, to + 0.8, y0, y1, 0.4, side * 0.75, { color = BRICK, material = "Brick" })
		end
	end
end

local function onLine(opening, axis, line)
	return opening.axis == axis and opening.line == line
end

for _, wall in wallLines do
	table.sort(wall.spans, function(a, b)
		return a[1] < b[1]
	end)
	local merged = {}
	for _, span in wall.spans do
		local last = merged[#merged]
		if last and span[1] <= last[2] then
			last[2] = math.max(last[2], span[2])
		else
			table.insert(merged, { span[1], span[2] })
		end
	end
	for _, span in merged do
		local cuts = {}
		for _, opening in layout.openings do
			if onLine(opening, wall.axis, wall.line) and opening.at > span[1] and opening.at < span[2] then
				table.insert(cuts, opening)
			end
		end
		table.sort(cuts, function(a, b)
			return a.at < b.at
		end)
		local cursor = span[1]
		for _, cut in cuts do
			local left, right = cut.at - cut.width / 2, cut.at + cut.width / 2
			solidWall(wall.axis, wall.line, cursor, left, 0, H)
			solidWall(wall.axis, wall.line, left, right, cut.height, H)
			if cut.sill then
				solidWall(wall.axis, wall.line, left, right, 0, cut.sill)
			end
			cursor = right
		end
		solidWall(wall.axis, wall.line, cursor, span[2], 0, H)
	end
end

---------------------------------------------------------------- floors and ceilings
for _, room in layout.rooms do
	local w, d = room.x1 - room.x0, room.z1 - room.z0
	local cx, cz = (room.x0 + room.x1) / 2, (room.z0 + room.z1) / 2
	local tiled = room.name == "Showers" or room.name == "Treatment"
	local wooden = room.name == "Chapel" or room.name == "Office"
	part(structure, room.name .. "Floor", V(w, 1, d), V(cx, -0.5, cz), {
		color = if wooden then rgb(52, 42, 33) else FLOOR,
		material = if tiled then "CeramicTiles" elseif wooden then "WoodPlanks" else "Concrete",
		attrs = { Surface = "Floor", Room = room.name },
	})
	part(structure, room.name .. "Ceiling", V(w, 1, d), V(cx, H + 0.5, cz), { color = CEILING, material = "Plaster" })
	-- Drop-ceiling grid with a few panels missing or hanging.
	for x = room.x0 + 6, room.x1 - 1, 6 do
		decor(structure, "CeilingGrid", V(0.2, 0.15, d), V(x, H - 0.05, cz), { color = TRIM, material = "Metal", shadow = false })
	end
	for z = room.z0 + 6, room.z1 - 1, 6 do
		decor(structure, "CeilingGrid", V(w, 0.15, 0.2), V(cx, H - 0.05, z), { color = TRIM, material = "Metal", shadow = false })
	end
	for _ = 1, math.max(1, math.floor(w * d / 420)) do
		local x = room.x0 + 3 + 6 * math.floor(random(0, w / 6 - 0.01))
		local z = room.z0 + 3 + 6 * math.floor(random(0, d / 6 - 0.01))
		decor(structure, "MissingPanel", V(5.7, 0.1, 5.7), V(x, H - 0.04, z), { color = rgb(8, 10, 9), material = "Slate", shadow = false })
		if random() < 0.5 then
			decor(props, "HangingPanel", V(5.4, 0.2, 5.4), CFrame.new(x + 0.6, H - 2.2, z) * CFrame.Angles(0, 0, rad(random(38, 55))), { color = CEILING, material = "Plaster" })
		end
	end
end

-- Painted damage over the built-in materials: peeling plaster above the rail, grime below and underfoot.
local function overlay(target, face, image, scale)
	local texture = kit.new("Texture", image, target, { Face = Enum.NormalId[face], StudsPerTileU = scale, StudsPerTileV = scale, OffsetStudsU = random(0, scale), OffsetStudsV = random(0, scale) })
	texture:AddTag("Overlay")
	texture:SetAttribute("Image", image)
end
for _, piece in structure:GetChildren() do
	local alongX = piece.Size.X > piece.Size.Z
	local faces = if alongX then { "Front", "Back" } else { "Left", "Right" }
	if piece.Name == "Wall" or piece.Name == "Wainscot" then
		for _, face in faces do
			overlay(piece, face, if piece.Name == "Wall" then "Peeling" else "Grime", if piece.Name == "Wall" then 17 else 11)
		end
	elseif piece.Name:match("Floor$") then
		overlay(piece, "Top", "Grime", 23)
	elseif piece.Name:match("Ceiling$") then
		overlay(piece, "Bottom", "Peeling", 29)
	end
end

---------------------------------------------------------------- doors and windows
local function makeDoor(opening, at, width, hingeSide, swing)
	local model = kit.new("Model", opening.name or "Door", doors)
	local yaw = if opening.axis == "z" then 0 else math.pi / 2
	local center = onWall(opening.axis, opening.line, at, opening.height / 2, 0)
	local panel = part(model, "Panel", V(width - 0.1, opening.height - 0.1, 0.45), CFrame.new(center) * CFrame.Angles(0, yaw, 0), {
		color = if opening.lock == "Power" then rgb(70, 78, 74) elseif opening.lock == "Front" then rgb(46, 36, 28) else rgb(64, 78, 68),
		material = if opening.lock == "Power" then "DiamondPlate" else "Wood",
	})
	kit.new("PathfindingModifier", "Walkthrough", panel, { PassThrough = opening.lock == nil })
	local trims = {
		{ "Kick", V(width - 0.5, 1.4, 0.55), V(0, -opening.height / 2 + 1, 0), IRON, "CorrodedMetal" },
		{ "HandleFront", V(0.25, 1.1, 1), V(-hingeSide * (width / 2 - 0.7), -0.6, 0), RUST, "Metal" },
		{ "Pane", V(1.6, 2, 0.52), V(0, 1.8, 0), rgb(18, 26, 22), "Glass" },
	}
	for _, t in trims do
		local piece = decor(model, t[1], t[2], panel.CFrame * CFrame.new(t[3]), { color = t[4], material = t[5] })
		piece.Anchored = false
		piece.Massless = true
		kit.new("Weld", "Weld", piece, { Part0 = panel, Part1 = piece, C0 = CFrame.new(t[3]) })
	end
	model.PrimaryPart = panel
	model:AddTag("Door")
	model:SetAttribute("Lock", opening.lock or "")
	model:SetAttribute("Open", opening.lock == "Front")
	model:SetAttribute("HingeSide", hingeSide)
	model:SetAttribute("Swing", swing)
	kit.prompt(panel, "Open", opening.name, 0, 8)
	return model
end

for _, o in layout.openings do
	if o.kind == "door" then
		makeDoor(o, o.at, o.width, -1, if random() < 0.5 then 1 else -1)
	elseif o.kind == "double" then
		makeDoor(o, o.at - o.width / 4, o.width / 2, -1, -1)
		makeDoor(o, o.at + o.width / 4, o.width / 2, 1, 1)
	elseif o.kind == "window" then
		local left, right = o.at - o.width / 2, o.at + o.width / 2
		local outward = if insideAnyRoom(if o.axis == "z" then o.at else o.line + 1, if o.axis == "z" then o.line + 1 else o.at) then -1 else 1
		wallBox(structure, "Glass", o.axis, o.line, left, right, o.sill, o.height, 0.15, outward * 0.3, { color = rgb(120, 160, 145), material = "Glass", transparency = 0.72, shadow = false })
		for i = 0, 4 do
			local at = left + 0.3 + i * (o.width - 0.6) / 4
			wallBox(structure, "Bar", o.axis, o.line, at - 0.11, at + 0.11, o.sill, o.height, 0.22, 0, { color = IRON, material = "CorrodedMetal" }, decor)
		end
		for _, y in { o.sill, (o.sill + o.height) / 2, o.height } do
			wallBox(structure, "Frame", o.axis, o.line, left, right, y - 0.2, y + 0.2, 1.3, 0, { color = TRIM, material = "Wood" }, decor)
		end
		-- Cold moonlight falling in through the bars.
		local source = decor(lights, "Moonlight", V(0.2, 0.2, 0.2), CFrame.lookAt(onWall(o.axis, o.line, o.at, 15, outward * 7), onWall(o.axis, o.line, o.at, 0, -outward * 9)), { transparency = 1, shadow = false })
		kit.new("SpotLight", "Light", source, { Face = Enum.NormalId.Front, Angle = 52, Range = 42, Brightness = 2.2, Color = rgb(150, 205, 190), Shadows = true })
		local top = kit.new("Attachment", "ShaftTop", source, { CFrame = source.CFrame:Inverse() * CFrame.new(onWall(o.axis, o.line, o.at, 9.5, -outward * 0.4)) })
		local bottom = kit.new("Attachment", "ShaftBottom", source, { CFrame = source.CFrame:Inverse() * CFrame.new(onWall(o.axis, o.line, o.at, 0.2, -outward * 9)) })
		kit.new("Beam", "Shaft", source, {
			Attachment0 = top, Attachment1 = bottom, Width0 = 5, Width1 = 7.5, FaceCamera = true, Segments = 1,
			LightEmission = 0.6, LightInfluence = 0, Color = ColorSequence.new(rgb(120, 170, 150)),
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.86), NumberSequenceKeypoint.new(1, 1) }),
		})
	end
end

---------------------------------------------------------------- moss, vines, stains
-- Stand-ins for sculpted models: the client swaps each for the mesh named in its Model attribute.
local function skinned(parent, name, model, size, cf, opts)
	opts = opts or {}
	opts.tags, opts.attrs = { "Skin" }, { Model = model }
	opts.mesh = opts.mesh or "Sphere"
	return decor(parent, name, size, cf, opts)
end
-- `cf` looks away from the surface the moss grows on.
local function growth(position, normal, w, h, depth)
	local cf = CFrame.lookAt(position, position + normal, if math.abs(normal.Y) > 0.9 then V(0, 0, 1) else V(0, 1, 0))
	return skinned(moss, "Moss", pick({ "MossA", "MossB", "MossC" }), V(w, h, depth), cf * CFrame.Angles(0, 0, random(-0.5, 0.5)), { color = pick(MOSSES), material = "Grass", shadow = false })
end
local function wallGrowth(axis, line, at, y, w, h, side, face)
	local normal = if axis == "z" then V(0, 0, side) else V(side, 0, 0)
	local depth = random(0.5, 1.1)
	return growth(onWall(axis, line, at, y, side * (face + depth * 0.32)), normal, w, h, depth)
end
-- One dense heart with smaller pads thinning out around it.
local function colony(axis, line, at, y, reach, side, face, count, allowed)
	for i = 1, count do
		local spread, angle = (i - 1) / count * reach, random(0, math.pi * 2)
		local a, h = at + math.cos(angle) * spread, y + math.sin(angle) * spread * 0.8
		local size = reach * (1.35 - 0.85 * i / count) * random(0.8, 1.15)
		if allowed(a, h, size / 2) then
			wallGrowth(axis, line, a, h, size * random(0.9, 1.4), size * random(0.8, 1.2), side, face)
		end
	end
end
local function ivy(axis, line, at, top, width, length, side, face)
	local normal = if axis == "z" then V(0, 0, side) else V(side, 0, 0)
	local position = onWall(axis, line, at, top - length / 2, side * (face + 0.22))
	skinned(moss, "Ivy", "Ivy", V(width, length, 0.7), CFrame.lookAt(position, position + normal), { color = pick(MOSSES), material = "Grass", shadow = false, transparency = 0.6, mesh = "Brick" })
end

-- Loose clump on top of something, whatever its shape.
local function mossClump(position, size)
	return growth(position, V(0, 1, 0), size.X, size.Z, size.Y)
end

local function clearOfOpenings(axis, line, at, y, reach)
	for _, o in layout.openings do
		if onLine(o, axis, line) and math.abs(at - o.at) < o.width / 2 + reach and y < o.height + reach and y > (o.sill or 0) - reach then
			return false
		end
	end
	return true
end

for _, room in layout.rooms do
	local edges = {
		{ "z", room.z0, room.x0, room.x1, 1 }, { "z", room.z1, room.x0, room.x1, -1 },
		{ "x", room.x0, room.z0, room.z1, 1 }, { "x", room.x1, room.z0, room.z1, -1 },
	}
	for _, e in edges do
		local axis, line, from, to, inward = e[1], e[2], e[3], e[4], e[5]
		for _ = 1, math.floor((to - from) / 8) do
			-- Growth climbs from the floor or bleeds down from the ceiling.
			local at, low = random(from + 2, to - 2), random() < 0.55
			local cy = if low then random(0, 2) else random(11.5, 14)
			colony(axis, line, at, cy, random(2.2, 4.2), inward, 0.58, 4, function(a, y, half)
				return a - half > from + 0.4 and a + half < to - 0.4 and y < H and clearOfOpenings(axis, line, a, y, half * 0.8)
			end)
			if not low and clearOfOpenings(axis, line, at, 8, 2.5) and at - 2.5 > from and at + 2.5 < to then
				ivy(axis, line, at, H, random(3.5, 6), random(4, 9), inward, 0.55)
			end
		end
		if random() < 0.7 then
			local at = random(from + 3, to - 3)
			if clearOfOpenings(axis, line, at, 8, 2) then
				wallBox(moss, "Damp", axis, line, at - 1.6, at + 1.6, 4.8, random(9, 14), 0.04, inward * 0.52, { color = rgb(24, 32, 27), material = "Slate", transparency = 0.35, shadow = false }, decor)
			end
		end
	end
end

-- Gameplay surfaces: moss is silent, glass and water are loud.
local function patch(surface, x, z, radius)
	local look = {
		Moss = { color = rgb(50, 72, 34), material = "Grass", h = 0.06 },
		Water = { color = rgb(26, 40, 36), material = "Glass", h = 0.05, transparency = 0.25 },
	}
	local s = look[surface]
	if s then
		-- Uneven overlapping discs, so the edge is not a perfect circle.
		for i = 1, 4 do
			local a, r = i * math.pi / 2 + random(0, 1), radius * random(0.55, 0.8)
			post(surfaces, surface, r * 2, s.h + i * 0.012, V(x + math.cos(a) * radius * 0.4, s.h / 2, z + math.sin(a) * radius * 0.4), {
				color = if surface == "Moss" then rgb(34, 42, 26) else s.color, material = s.material, transparency = s.transparency, collide = false, shadow = false, attrs = { Surface = surface },
			})
		end
		if surface == "Moss" then
			for i = 1, 6 do
				local a, d = i * 1.257 + random(-0.4, 0.4), if i == 1 then 0 else radius * random(0.35, 0.62)
				local size = radius * random(0.95, 1.35)
				growth(V(x + math.cos(a) * d, 0.16, z + math.sin(a) * d), V(0, 1, 0), size, size, random(0.35, 0.6))
			end
		end
	else
		post(surfaces, "Glass", radius * 2, 0.04, V(x, 0.02, z), { color = rgb(80, 96, 88), material = "Slate", transparency = 0.6, collide = false, shadow = false, attrs = { Surface = "Glass" } })
		for _ = 1, math.floor(radius * 7) do
			local a, d = random(0, math.pi * 2), radius * math.sqrt(random())
			decor(surfaces, "Shard", V(random(0.2, 0.7), 0.05, random(0.15, 0.5)), CFrame.new(x + math.cos(a) * d, 0.07, z + math.sin(a) * d) * CFrame.Angles(rad(random(-14, 14)), random(0, 6), 0), { color = rgb(150, 190, 175), material = "Glass", transparency = 0.25, shadow = false })
		end
	end
end
for _, p in {
	{ "Moss", -56, 6, 6 }, { "Moss", -22, 4, 5 }, { "Moss", 14, 8, 5 }, { "Moss", 54, 6, 6 },
	{ "Moss", -66, -20, 5 }, { "Moss", 66, -12, 5 }, { "Moss", -26, -42, 6 }, { "Moss", 18, -42, 5 }, { "Moss", 62, -42, 5 },
	{ "Moss", -46, 32, 8 }, { "Moss", 2, 44, 6 }, { "Moss", 62, 32, 7 }, { "Moss", -40, -14, 6 }, { "Moss", 8, -12, 6 },
	{ "Moss", 40, -20, 5 }, { "Moss", -48, -62, 6 }, { "Moss", 2, -58, 6 }, { "Moss", 30, -58, 5 }, { "Moss", 58, -58, 6 },
	{ "Glass", -38, 6, 3.2 }, { "Glass", 34, 5, 3.2 }, { "Glass", -66, -32, 3 }, { "Glass", 66, -27, 3 }, { "Glass", -8, -43, 3 },
	{ "Glass", -33, 41, 3.5 }, { "Glass", 33, 40, 3 }, { "Glass", 40, -42, 3 }, { "Glass", -8, -28, 3 },
	{ "Water", -60, -58, 5 }, { "Water", -38, -72, 5 }, { "Water", -48, -42, 4 }, { "Water", -14, -60, 4 }, { "Water", 60, -6, 4 },
} do
	patch(p[1], p[2], p[3], p[4])
end

---------------------------------------------------------------- lights
local function ceilingLight(x, z, circuit, length, alongX)
	local model = kit.new("Model", "Fixture", lights)
	local size = if alongX then V(length, 0.35, 1.2) else V(1.2, 0.35, length)
	decor(model, "Housing", size, V(x, H - 0.25, z), { color = rgb(70, 76, 70), material = "CorrodedMetal" })
	local tube = decor(model, "Tube", if alongX then V(length - 0.6, 0.14, 0.7) else V(0.7, 0.14, length - 0.6), V(x, H - 0.5, z), { color = rgb(66, 74, 66), material = "SmoothPlastic", shadow = false })
	kit.new("PointLight", "Light", tube, { Range = 26, Brightness = 1.1, Color = rgb(196, 224, 176), Shadows = false, Enabled = false })
	model:AddTag("Fixture")
	model:SetAttribute("Circuit", circuit)
end
local function emergencyLight(x, y, z)
	local model = kit.new("Model", "Emergency", lights)
	local lamp = decor(model, "Tube", V(1, 0.6, 1), V(x, y, z), { color = rgb(120, 190, 120), material = "Neon", shadow = false })
	kit.new("PointLight", "Light", lamp, { Range = 20, Brightness = 0.55, Color = rgb(110, 190, 130), Shadows = false })
	model:AddTag("Fixture")
	model:SetAttribute("Circuit", "Emergency")
end
for _, x in { -54, -30, -12, 12, 30, 54 } do
	ceilingLight(x, 6, "Main", 6, true)
	ceilingLight(x, -42, "Main", 6, true)
end
for _, l in { { -66, -18 }, { 66, -18 }, { -40, -18 }, { 0, -18 }, { 40, -18 }, { -46, 32 }, { 0, 32 }, { 46, 32 }, { -50, -66 }, { -6, -66 }, { 30, -58 }, { 58, -66 } } do
	ceilingLight(l[1], l[2], "Main", 6, false)
end
for _, e in { { -66, 13, 6 }, { 66, 13, 6 }, { 0, 13, 1.2 }, { 0, 13, -46.8 }, { -66, 13, -42 }, { 66, 13, -42 }, { 0, 13, 50.8 }, { -6, 13, -49.2 } } do
	emergencyLight(e[1], e[2], e[3])
end

---------------------------------------------------------------- hiding spots
local function hideSpot(kind, root, inside, exit)
	root.Parent:AddTag("HideSpot")
	root.Parent:SetAttribute("Kind", kind)
	kit.new("Attachment", "Inside", root, { CFrame = root.CFrame:Inverse() * inside })
	kit.new("Attachment", "Exit", root, { CFrame = root.CFrame:Inverse() * exit })
	kit.prompt(root, "Hide", kind, 0.25, 7)
end

-- facing: the direction the locker doors look (yaw 0 = toward -Z)
local function locker(x, z, yawDegrees)
	local model = kit.new("Model", "Locker", hiding)
	local base = CFrame.new(x, 0, z) * CFrame.Angles(0, rad(yawDegrees), 0)
	local color = pick({ rgb(62, 80, 72), rgb(70, 78, 66), rgb(54, 68, 62) })
	local function box(name, size, offset, tint)
		return part(model, name, size, base * CFrame.new(offset), { color = tint or color, material = "CorrodedMetal" })
	end
	local back = box("Back", V(4, 8.6, 0.2), V(0, 4.3, 1.4))
	box("Left", V(0.2, 8.6, 3), V(-1.9, 4.3, 0))
	box("Right", V(0.2, 8.6, 3), V(1.9, 4.3, 0))
	box("Top", V(4, 0.2, 3), V(0, 8.5, 0))
	box("DoorLow", V(3.6, 4, 0.2), V(0, 2, -1.4))
	box("DoorHigh", V(3.6, 2, 0.2), V(0, 7.4, -1.4))
	for i = 0, 4 do -- slats at eye height to peer through
		decor(model, "Slat", V(3.6, 0.22, 0.2), base * CFrame.new(0, 4.25 + i * 0.5, -1.4), { color = color, material = "CorrodedMetal" })
	end
	for _, s in { -1, 1 } do
		decor(model, "Handle", V(0.15, 0.9, 0.3), base * CFrame.new(s * 0.3, 3.4, -1.6), { color = RUST, material = "Metal" })
	end
	model.PrimaryPart = back
	hideSpot("Locker", back, base * CFrame.new(0, 3, 0), base * CFrame.new(0, 3, -4))
end

local function bed(x, z, yawDegrees, hideable, parent)
	local model = kit.new("Model", "Bed", if hideable then hiding else parent or props)
	local base = CFrame.new(x, 0, z) * CFrame.Angles(0, rad(yawDegrees), 0)
	local mattress = part(model, "Mattress", V(4.2, 0.8, 8.2), base * CFrame.new(0, 3.1, 0), { color = SHEET, material = "Fabric" })
	skinned(model, "Sheet", "Sheet", V(4.9, 1.7, 6.2), base * CFrame.new(0, 3, -0.9) * CFrame.Angles(0, rad(random(-4, 4)), 0), { color = rgb(122, 130, 116), material = "Fabric", mesh = "Brick", transparency = 0.2 })
	decor(model, "Pillow", V(3, 0.7, 1.7), base * CFrame.new(0, 3.8, 3) * CFrame.Angles(rad(8), rad(random(-14, 14)), 0), { color = BONE, material = "Fabric", mesh = "Sphere" })
	for _, zEnd in { -4.1, 4.1 } do
		local top = if zEnd > 0 then 6 else 4.8
		for _, s in { -2.1, 2.1 } do
			decor(model, "Leg", V(0.25, top, 0.25), base * CFrame.new(s, top / 2, zEnd), { color = IRON, material = "CorrodedMetal" })
		end
		decor(model, "RailTop", V(4.4, 0.25, 0.25), base * CFrame.new(0, top, zEnd), { color = IRON, material = "CorrodedMetal" })
		for i = -2, 2 do
			decor(model, "Rail", V(0.14, top - 2.8, 0.14), base * CFrame.new(i * 0.7, (top + 2.8) / 2, zEnd), { color = IRON, material = "CorrodedMetal" })
		end
	end
	model.PrimaryPart = mattress
	if hideable then
		hideSpot("Bed", mattress, base * CFrame.new(0, 1.1, 0) * CFrame.Angles(rad(-88), 0, 0), base * CFrame.new(4.6, 3, 0))
	end
	return base
end

---------------------------------------------------------------- props
local function table_(x, z, w, d, h, color, material)
	local model = kit.new("Model", "Table", props)
	part(model, "Top", V(w, 0.3, d), V(x, h - 0.15, z), { color = color or WOOD, material = material or "WoodPlanks" })
	part(model, "Body", V(w - 0.5, h - 0.4, d - 0.5), V(x, (h - 0.4) / 2, z), { color = color or WOOD, material = material or "WoodPlanks" })
	return model
end
-- Dropped surgical cloth: the bed-sheet sculpt, dyed.
local function linen(parent, size, cf)
	local cloth = skinned(parent, "Cloth", "Sheet", size, cf, { color = CLOTH, material = "Fabric" })
	cloth:SetAttribute("Dye", rgb(66, 176, 150))
	return cloth
end
local function trolley(x, z, yaw)
	local model = kit.new("Model", "Trolley", props)
	local base = CFrame.new(x, 0, z) * CFrame.Angles(0, rad(yaw), 0)
	part(model, "Tray", V(2.6, 0.2, 4), base * CFrame.new(0, 3.2, 0), { color = IRON, material = "Metal" })
	decor(model, "Shelf", V(2.4, 0.2, 3.8), base * CFrame.new(0, 1.2, 0), { color = IRON, material = "CorrodedMetal" })
	for _, sx in { -1.2, 1.2 } do
		for _, sz in { -1.9, 1.9 } do
			decor(model, "Leg", V(0.15, 3.2, 0.15), base * CFrame.new(sx, 1.7, sz), { color = IRON, material = "CorrodedMetal" })
			decor(model, "Wheel", V(0.2, 0.5, 0.5), base * CFrame.new(sx, 0.25, sz), { color = rgb(18, 18, 18), material = "SmoothPlastic", shape = "Cylinder" })
		end
	end
	linen(model, V(2.9, 1.3, 2.1), base * CFrame.new(0.1, 3.15, -0.8) * CFrame.Angles(0, random(0, 6), 0))
	decor(model, "Bowl", V(0.4, 1.2, 1.2), base * CFrame.new(0, 3.5, 1) * CFrame.Angles(0, 0, math.pi / 2), { color = rgb(150, 160, 146), material = "Metal", shape = "Cylinder" })
end
local function clothPile(x, z)
	for _ = 1, 4 do
		linen(props, V(random(2, 3.6), random(0.7, 1.3), random(1.6, 3)), CFrame.new(x + random(-1.2, 1.2), 0.3, z + random(-1.2, 1.2)) * CFrame.Angles(random(-0.15, 0.15), random(0, 6), random(-0.15, 0.15)))
	end
end
local function wheelchair(x, z, yaw)
	local model = kit.new("Model", "Wheelchair", props)
	local base = CFrame.new(x, 0, z) * CFrame.Angles(0, rad(yaw), 0)
	part(model, "Seat", V(2.4, 0.3, 2.4), base * CFrame.new(0, 2.2, 0), { color = rgb(38, 30, 26), material = "Leather" })
	decor(model, "Back", V(2.4, 2.8, 0.25), base * CFrame.new(0, 3.7, 1.2) * CFrame.Angles(rad(8), 0, 0), { color = rgb(38, 30, 26), material = "Leather" })
	for _, s in { -1.4, 1.4 } do
		local axle = base * CFrame.new(s, 1.6, 0.5)
		for i = 1, 16 do
			decor(model, "Rim", V(0.16, 0.18, 0.66), axle * CFrame.Angles(i * math.pi / 8, 0, 0) * CFrame.new(0, 1.5, 0), { color = rgb(26, 27, 26), material = "CorrodedMetal", shadow = false })
		end
		for i = 1, 5 do
			decor(model, "Spoke", V(0.05, 2.9, 0.05), axle * CFrame.Angles(i * math.pi / 5, 0, 0), { color = RUST, material = "CorrodedMetal", shadow = false })
		end
		decor(model, "Hub", V(0.3, 0.4, 0.4), axle, { color = IRON, material = "Metal", shape = "Cylinder" })
		decor(model, "Arm", V(0.25, 0.2, 2.2), base * CFrame.new(s, 3.4, 0), { color = RUST, material = "Metal" })
		decor(model, "Caster", V(0.15, 0.8, 0.8), base * CFrame.new(s * 0.8, 0.4, -1.5), { color = rgb(30, 32, 30), material = "Metal", shape = "Cylinder" })
	end
end
local function cabinet(x, z, w, h, d, color)
	local model = kit.new("Model", "Cabinet", props)
	part(model, "Body", V(w, h, d), V(x, h / 2, z), { color = color or rgb(74, 84, 76), material = "CorrodedMetal" })
	return model
end
local function shelf(x, z, length)
	local model = kit.new("Model", "Shelf", props)
	part(model, "Frame", V(0.3, 9, length), V(x, 4.5, z), { color = IRON, material = "CorrodedMetal" })
	for level = 0, 3 do
		local y = 1 + level * 2.3
		part(model, "Board", V(2.2, 0.2, length), V(x, y, z), { color = WOOD, material = "WoodPlanks" })
		local at = -length / 2 + 0.6
		while at < length / 2 - 1.5 do -- files, with gaps where some were taken
			local w = random(0.8, 2.6)
			if random() < 0.75 then
				decor(model, "Files", V(1.7, random(1.1, 1.8), w), V(x + pick({ -0.1, 0.1 }), y + 0.85, z + at + w / 2), { color = pick({ rgb(104, 92, 66), rgb(84, 80, 62), rgb(62, 72, 58), rgb(92, 70, 52) }), material = "Cardboard", shadow = false })
			end
			at += w + random(0.1, 0.8)
		end
	end
end
local function chain(x, z, length)
	for i = 0, math.floor(length / 0.7) do
		decor(props, "Chain", V(0.35, 0.8, 0.12), CFrame.new(x, H - 0.4 - i * 0.7, z) * CFrame.Angles(0, if i % 2 == 0 then 0 else math.pi / 2, 0), { color = RUST, material = "CorrodedMetal", shadow = false })
	end
end
local function pipe(axis, x, y, z, length, diameter)
	decor(props, "Pipe", V(length, diameter, diameter), CFrame.new(x, y, z) * CFrame.Angles(0, if axis == "x" then 0 else math.pi / 2, 0), { color = RUST, material = "CorrodedMetal", shape = "Cylinder" })
end
local function debris(x, z, count, spread)
	for _ = 1, count do
		decor(props, "Debris", V(random(0.6, 3.2), random(0.12, 0.4), random(0.4, 1.8)), CFrame.new(x + random(-spread, spread), 0.18, z + random(-spread, spread)) * CFrame.Angles(rad(random(-6, 6)), random(0, 6), rad(random(-6, 6))), { color = pick({ WOOD, PLASTER, CEILING, rgb(70, 60, 48) }), material = pick({ "WoodPlanks", "Plaster", "Concrete" }), shadow = false })
	end
end

-- Ward
for _, b in { { -66, 47, 0, false }, { -53, 47, 0, true }, { -39.5, 47, 0, false }, { -27, 47, 0, true }, { -66, 17.5, 180, true }, { -57, 17.5, 180, false }, { -33, 17.5, 180, false } } do
	bed(b[1], b[2], b[3], b[4])
end
table_(-60, 49.5, 3, 3, 3)
table_(-29, 15, 3, 3, 3)
wheelchair(-46, 26, 200)
trolley(-38, 32, 35)
clothPile(-41, 35)
debris(-58, 32, 14, 6)
locker(-70, 28, -90)
for _, c in { { -52, 30, 7 }, { -40, 24, 6 }, { -62, 38, 5 } } do chain(c[1], c[2], c[3]) end
pipe("x", -46, 12.6, 28, 50, 0.5)

-- Lobby: the desk with the five candles is where players come back
local desk = kit.new("Model", "Reception", props)
part(desk, "Counter", V(3.6, 0.4, 13), V(-12, 4, 25), { color = WOOD, material = "WoodPlanks" })
part(desk, "Front", V(3, 3.8, 12.4), V(-12, 1.9, 25), { color = rgb(46, 36, 28), material = "Wood" })
for i = 1, 5 do
	local candle = kit.new("Model", "Candle", objectives)
	local z = 20 + (i - 1) * 2.4
	local h = 0.9 + (i * 7 % 5) * 0.18
	post(candle, "Wax", 0.55, h, V(-12, 4.2 + h / 2, z), { color = rgb(196, 186, 150), material = "SmoothPlastic", collide = false })
	local flame = decor(candle, "Flame", V(0.26, 0.6, 0.26), V(-12, 4.5 + h, z), { color = rgb(214, 66, 10), material = "Neon", mesh = "Sphere", shadow = false })
	kit.new("PointLight", "Light", flame, { Range = 15, Brightness = 0.75, Color = rgb(255, 164, 84), Shadows = i == 3 })
	candle:AddTag("Candle")
	candle:SetAttribute("Index", i)
end
for _, z in { 24, 31 } do
	table_(17.5, z, 3, 5, 2)
end
locker(18, 16, 90)
debris(8, 26, 10, 5)
cabinet(-17.5, 15.5, 3.5, 8, 4, WOOD)

-- Chapel
for _, x in { 34, 41, 48, 55 } do
	for _, z in { 24, 40.5 } do
		local pew = kit.new("Model", "Pew", props)
		part(pew, "Seat", V(2, 0.4, 9), V(x, 2, z), { color = WOOD, material = "WoodPlanks" })
		part(pew, "Back", V(0.4, 4.2, 9), V(x - 1, 2.1, z), { color = WOOD, material = "WoodPlanks" })
	end
end
table_(67, 32, 3.4, 9, 4, rgb(76, 80, 72), "Marble")
part(props, "CrossUp", V(0.5, 7, 0.8), V(71, 9.6, 32), { color = WOOD, material = "Wood" })
part(props, "CrossBar", V(0.5, 0.8, 4), CFrame.new(71, 11, 32) * CFrame.Angles(rad(9), 0, 0), { color = WOOD, material = "Wood" })
for _, z in { 28.5, 35.5 } do
	post(props, "Statue", 1.6, 6, V(69, 3, z), { color = rgb(92, 98, 88), material = "Marble" })
	decor(props, "StatueHead", V(1.3, 1.6, 1.3), V(69, 6.6, z), { color = rgb(92, 98, 88), material = "Marble", mesh = "Sphere" })
	mossClump(V(68.6, 6.9, z), V(1.5, 1.1, 1.6))
end
locker(28, 50.2, 0)
locker(66, 14, 180)
debris(28, 28, 10, 4)

-- Treatment
local slab = kit.new("Model", "Slab", props)
part(slab, "Bed", V(4, 0.6, 9), V(-50, 3.4, -18), { color = rgb(86, 92, 84), material = "Metal" })
part(slab, "Pedestal", V(2, 3.2, 4), V(-50, 1.6, -18), { color = IRON, material = "CorrodedMetal" })
for _, z in { -21, -18, -15 } do
	decor(slab, "Strap", V(4.2, 0.12, 0.5), V(-50, 3.76, z), { color = rgb(60, 40, 28), material = "Leather" })
end
decor(slab, "LampArm", V(0.3, 4, 0.3), V(-50, 12, -18), { color = IRON, material = "Metal" })
decor(slab, "LampHead", V(0.7, 3.6, 3.6), CFrame.new(-50, 9.8, -18) * CFrame.Angles(0, 0, math.pi / 2), { color = rgb(100, 108, 98), material = "Metal", shape = "Cylinder" })
for _, z in { -30, -26, -9, -5 } do
	cabinet(-58, z, 3, 7, 3.6)
end
trolley(-44, -12, 10)
trolley(-29, -26, 80)
table_(-24, -12, 3, 6, 3.2, rgb(80, 88, 80), "Metal")
clothPile(-46, -26)
locker(-22, -31, 90)
debris(-32, -8, 8, 4)

-- Dayroom
local sofa = kit.new("Model", "Sofa", props)
part(sofa, "Seat", V(8, 1.8, 3.4), V(-10, 0.9, -12), { color = rgb(58, 50, 36), material = "Fabric" })
part(sofa, "Back", V(8, 4, 1), V(-10, 2, -10), { color = rgb(58, 50, 36), material = "Fabric" })
mossClump(V(-12, 2, -12), V(4, 1, 3))
local piano = kit.new("Model", "Piano", props)
part(piano, "Body", V(2.4, 6, 7), V(-17.8, 3, -26), { color = rgb(28, 22, 18), material = "Wood" })
part(piano, "Keys", V(1.6, 0.5, 6.4), V(-16, 3.2, -26), { color = BONE, material = "SmoothPlastic" })
table_(10, -22, 5, 5, 3)
wheelchair(4, -25, 140)
wheelchair(14, -13, 20)
local tv = kit.new("Model", "Television", props)
part(tv, "Stand", V(4, 2.4, 3), V(-10, 1.2, -20), { color = WOOD, material = "WoodPlanks" })
part(tv, "Set", V(3.6, 3, 2.6), V(-10, 3.9, -20), { color = rgb(40, 32, 26), material = "Wood" })
decor(tv, "Screen", V(2.8, 2.2, 0.1), V(-10, 4, -18.68), { color = rgb(20, 28, 25), material = "Glass" })
locker(18, -31, 90)
debris(8, -8, 8, 4)

-- Records
for _, x in { 26, 33, 47, 54 } do
	shelf(x, -18, 20)
end
table_(56, -32.5, 5, 3, 3)
locker(22.2, -4, -90)
debris(40, -10, 8, 3)

-- Showers
for x = -66, -36, 6 do
	part(props, "Divider", V(0.4, 7, 7), V(x, 3.5, -80), { color = rgb(104, 122, 110), material = "CeramicTiles" })
end
for x = -63, -39, 6 do
	decor(props, "ShowerPipe", V(0.25, 6, 0.25), V(x, 9, -83), { color = RUST, material = "CorrodedMetal" })
	decor(props, "ShowerHead", V(0.8, 0.3, 0.8), V(x, 10.5, -82), { color = RUST, material = "Metal" })
end
part(props, "Curtain", V(5, 6.6, 0.15), V(-51, 3.8, -76.6), { color = rgb(116, 124, 100), material = "Fabric", transparency = 0.12 })
part(props, "Tub", V(4, 2.8, 8), V(-34, 1.4, -55), { color = rgb(122, 134, 122), material = "CeramicTiles" })
decor(props, "TubWater", V(3.2, 0.1, 7.2), V(-34, 2.82, -55), { color = rgb(18, 28, 22), material = "Glass" })
part(props, "Bench", V(12, 1.6, 2), V(-52, 0.8, -68), { color = WOOD, material = "WoodPlanks" })
locker(-70, -56, -90)

-- Generator room
local gen = kit.new("Model", "Generator", objectives)
gen:AddTag("Generator")
local block = part(gen, "Block", V(12, 5, 5), V(-6, 3, -77), { color = rgb(62, 74, 62), material = "CorrodedMetal" })
gen.PrimaryPart = block
part(gen, "Base", V(14, 0.6, 7), V(-6, 0.3, -77), { color = rgb(40, 44, 40), material = "Concrete" })
for i = 0, 5 do
	decor(gen, "Fin", V(0.3, 5.4, 5.4), V(-10.5 + i * 1.1, 3, -77), { color = rgb(48, 56, 48), material = "Metal" })
end
decor(gen, "Flywheel", V(0.8, 4.4, 4.4), V(0.6, 3.2, -77), { color = RUST, material = "Metal", shape = "Cylinder" })
decor(gen, "Exhaust", V(1, 8, 1), V(-9, 9.5, -77), { color = RUST, material = "CorrodedMetal" })
local fuseBox = kit.new("Model", "FuseBox", objectives)
fuseBox:AddTag("FuseBox")
local boxBack = part(fuseBox, "Back", V(0.8, 5, 5), V(15, 5, -60), { color = rgb(74, 78, 70), material = "CorrodedMetal" })
fuseBox.PrimaryPart = boxBack
for i = 1, 3 do
	decor(fuseBox, "Socket", V(0.3, 2.4, 0.9), V(14.55, 5, -63 + i * 1.5), { color = rgb(16, 18, 16), material = "Metal" })
	local fuse = decor(fuseBox, "Fuse" .. i, V(1.8, 0.6, 0.6), CFrame.new(14.35, 5, -63 + i * 1.5) * CFrame.Angles(0, 0, math.pi / 2), { color = rgb(196, 150, 70), material = "Glass", shape = "Cylinder", transparency = 1 })
	fuse:SetAttribute("Index", i)
end
kit.prompt(boxBack, "Insert fuses", "Fuse box", 1.2, 9)
for _, c in { { -24, -80, 4 }, { -23, -75, 3 }, { 12, -80, 4 } } do
	part(props, "Crate", V(c[3], c[3], c[3]), V(c[1], c[3] / 2, c[2]), { color = WOOD, material = "WoodPlanks" })
end
for _, y in { 11, 12.2 } do
	pipe("x", -6, y, -82, 42, 0.8)
end
pipe("z", 14, 12, -66, 34, 0.7)
locker(12, -50.2, 0)

-- Isolation
bed(20, -78, 0, false)
bed(40.5, -78, 0, true)
for _, w in { { 16.7, 0.3, 14, -76 }, { 43.3, 0.3, 14, -76 } } do
	decor(props, "Padding", V(w[2], 9, w[3]), V(w[1], 5, w[4]), { color = rgb(120, 116, 94), material = "Fabric" })
end
locker(18, -57, -90)
chain(26, -76, 6)
chain(27.5, -77, 7)
debris(34, -60, 8, 3)

-- Director's office
table_(58, -72, 9, 4, 3.4, rgb(50, 34, 24), "Wood")
part(props, "Chair", V(3, 5, 1), V(58, 2.5, -77), { color = rgb(44, 26, 22), material = "Leather" })
for _, z in { -62, -72 } do
	shelf(46, z, 8)
end
part(props, "Rug", V(14, 0.06, 10), V(58, 0.03, -66), { color = rgb(66, 30, 28), material = "Fabric", collide = false, attrs = { Surface = "Moss" } })
locker(70, -64, 90)
local keySpot = part(objectives, "KeySpot", V(0.4, 0.4, 0.4), V(59, 3.6, -71.4), { transparency = 1, collide = false, query = false, shadow = false })
keySpot:AddTag("KeySpot")

-- Halls
trolley(-29, 9, 5)
wheelchair(24, 3, 250)
trolley(52, -39, 85)
wheelchair(-16, -45, 30)
clothPile(-32, 9)
bed(-47, 9.6, 90, false)
debris(4, 7, 8, 5)
debris(-62, -10, 8, 4)
debris(66, -20, 8, 4)
pipe("x", 0, 13, 11, 140, 0.7)
pipe("x", 0, 13, -47, 140, 0.7)
for _, x in { -20, 36 } do
	chain(x, 5, 4)
end

---------------------------------------------------------------- notes, items, patrol points
local function note(id, cf)
	local paper = part(notes, id, V(1.5, 0.05, 2), cf, { color = rgb(188, 180, 146), material = "Cardboard", collide = false, query = false, shadow = false, tags = { "Note" } })
	paper:SetAttribute("NoteId", id)
	kit.prompt(paper, "Read", "Note", 0, 7)
end
note("Lobby", CFrame.new(-11.2, 4.24, 31) * CFrame.Angles(0, 0.3, 0))
note("Ward", CFrame.new(-60, 3.03, 49.2) * CFrame.Angles(0, -0.4, 0))
note("Treatment", CFrame.new(-24, 3.23, -12) * CFrame.Angles(0, 1.2, 0))
note("Chapel", CFrame.new(41.2, 2.23, 26) * CFrame.Angles(0, 0.2, 0))
note("Isolation", CFrame.new(23, 5.5, -83.45) * CFrame.Angles(rad(90), 0, 0))

local function spot(kind, x, y, z)
	part(spots, kind .. "Spot", V(0.4, 0.4, 0.4), V(x, y, z), { transparency = 1, collide = false, query = false, shadow = false, tags = { kind .. "Spot" }, attrs = { Zone = if x > 16 and x < 44 and z < -48 then "Isolation" else "Open" } })
end
for _, s in { { -29, 3, 15 }, { 67, 4, 34 }, { -24, 3.2, -10 }, { 10, 3, -22 }, { 56, 3, -32.5 }, { -34, 0.2, -61 }, { -52, 1.6, -68 }, { 17.5, 2, 24 } } do
	spot("Fuse", s[1], s[2], s[3])
end
for _, s in { { 20, 3.7, -76 }, { 34, 0.2, -80 }, { 41, 2.2, 38 }, { -58, 7, -26 }, { -15.8, 3.5, -27 }, { -57, 3.7, 16 }, { -23, 3, -75 } } do
	spot("Page", s[1], s[2], s[3])
end
for _, s in { { -12, 4.2, 21 }, { 67, 4, 30 }, { -60, 3, 50 }, { -44, 3.3, -13 }, { 11, 3, -20 }, { 57.5, 3, -33 }, { -46, 1.6, -68 }, { 12, 4, -80 }, { 17.5, 2, 31 }, { 33, 0.2, -52 } } do
	spot("Battery", s[1], s[2], s[3])
end

for _, p in {
	{ -66, 6 }, { -46, 5 }, { -18, 6 }, { 18, 6 }, { 46, 6 }, { 66, 6 }, { -66, -18 }, { 66, -18 }, { -66, -42 }, { -36, -42 }, { 0, -40 }, { 32, -42 }, { 66, -42 },
	{ -46, 38 }, { 0, 30 }, { 46, 32 }, { -38, -20 }, { 2, -18 }, { 40, -20 }, { -50, -58 }, { -6, -60 }, { 30, -60 },
} do
	part(patrol, "PatrolPoint", V(1, 1, 1), V(p[1], 1, p[2]), { transparency = 1, collide = false, query = false, shadow = false, tags = { "PatrolPoint" } })
end

---------------------------------------------------------------- facade: a dead upper storey over the playable floor
local top0, top1 = H + 1, H + 17
local function facade(axis, line, from, to, side)
	wallBox(structure, "UpperWall", axis, line, from, to, top0, top1, 1, 0, { color = BRICK, material = "Brick" })
	wallBox(structure, "Cornice", axis, line, from - 1, to + 1, top0 - 0.6, top0 + 0.4, 2.6, 0, { color = rgb(66, 70, 62), material = "Concrete" }, decor)
	wallBox(structure, "Parapet", axis, line, from - 1, to + 1, top1, top1 + 1.6, 2, 0, { color = rgb(66, 70, 62), material = "Concrete" }, decor)
	local count = math.floor((to - from) / 13)
	for i = 1, count do
		local at = from + (i - 0.5) * (to - from) / count
		wallBox(structure, "DeadWindow", axis, line, at - 2.6, at + 2.6, top0 + 4, top0 + 12, 0.2, side * 0.6, { color = rgb(10, 14, 13), material = "Glass" }, decor)
		wallBox(structure, "Mullion", axis, line, at - 0.15, at + 0.15, top0 + 4, top0 + 12, 0.3, side * 0.7, { color = TRIM, material = "Wood" }, decor)
		wallBox(structure, "Mullion", axis, line, at - 2.6, at + 2.6, top0 + 8, top0 + 8.3, 0.3, side * 0.7, { color = TRIM, material = "Wood" }, decor)
		wallBox(structure, "Sill", axis, line, at - 3.2, at + 3.2, top0 + 3.3, top0 + 4, 0.9, side * 0.8, { color = rgb(66, 70, 62), material = "Concrete" }, decor)
	end
	-- Moss and hanging growth down the whole face.
	for _ = 1, math.floor((to - from) / 5) do
		colony(axis, line, random(from + 2, to - 2), random(0, top1 + 1), random(4, 8), side, 1, 4, function(a, y, half)
			return clearOfOpenings(axis, line, a, y, half * 0.8)
		end)
	end
	for _ = 1, math.floor((to - from) / 7) do
		local at = random(from + 4, to - 4)
		if clearOfOpenings(axis, line, at, 9, 3) then
			ivy(axis, line, at, top1 + 1, random(6, 11), random(10, 24), side, 1)
		end
	end
end
facade("z", 52, -72, 72, 1)
facade("z", -84, -72, 72, -1)
facade("x", -72, -84, 52, -1)
facade("x", 72, -84, 52, 1)
part(structure, "Roof", V(146, 1, 138), V(0, top1 - 0.5, -16), { color = rgb(30, 34, 32), material = "Slate" })
-- Porch and sign over the front doors
part(structure, "PorchRoof", V(20, 1, 9), V(0, 13, 57), { color = rgb(60, 64, 56), material = "Concrete" })
for _, x in { -8.5, 8.5 } do
	post(structure, "Column", 1.8, 12.6, V(x, 6.2, 60), { color = rgb(84, 90, 78), material = "Concrete" })
	wallGrowth("z", 60, x, 2.4, 3, 5.5, 1, 0.8)
	wallGrowth("z", 60, x, 10.5, 2.6, 4, 1, 0.8)
	mossClump(V(x, 2, 60), V(2.6, 5, 2.6))
end
for _ = 1, 9 do
	mossClump(V(random(-9, 9), 13.5, random(53, 61)), V(random(3, 6), 1.4, random(3, 6)))
	if random() < 0.6 then
		ivy("z", 60.4, random(-8, 8), 13, random(3, 5), random(2.5, 5), 1, 0.7)
	end
end
local sign = decor(structure, "Sign", V(18, 3, 0.4), V(0, 15.4, 61.2), { color = rgb(34, 40, 34), material = "CorrodedMetal" })
local signGui = kit.new("SurfaceGui", "Lettering", sign, { Face = Enum.NormalId.Back, SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = roblox.Vector2.new(900, 150), LightInfluence = 1 })
kit.new("TextLabel", "Name", signGui, { Size = roblox.UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "HUSHWOOD  ASYLUM", TextSize = 92, TextColor3 = rgb(168, 172, 146), FontFace = roblox.Font.new("rbxasset://fonts/families/SpecialElite.json") })
-- One upstairs window is lit. Somebody is standing in it.
local lit = decor(structure, "LitWindow", V(5.2, 8, 0.2), V(-16.6, top0 + 8, 52.75), { color = rgb(122, 74, 32), material = "Neon", transparency = 0.45, shadow = false })
-- It is her: the sculpted head, hair and shroud pressed almost flat against the glass, facing out.
for _, piece in {
	{ "HushShroud", V(2.7, 4.7, 0.16), 6.45, 0 },
	{ "HushHair", V(1.5, 3.5, 0.16), 9.0, 0.02 },
	{ "HushHead", V(1.15, 1.8, 0.2), 9.35, 0.08 },
} do
	skinned(structure, "Figure", piece[1], piece[2], CFrame.new(-16.2, top0 + piece[3], 52.96 + piece[4]) * CFrame.Angles(0.0, math.pi, 0.09), { color = rgb(6, 7, 6), material = "SmoothPlastic", shadow = false })
end
kit.new("PointLight", "Light", lit, { Range = 14, Brightness = 0.6, Color = rgb(226, 160, 84), Shadows = false })

---------------------------------------------------------------- forest
part(forest, "Ground", V(520, 2, 520), V(0, -1.35, 60), { color = rgb(34, 44, 26), material = "Grass", attrs = { Surface = "Moss" } })
for z = 64, 196, 6 do -- a winding dirt path
	local x = math.sin(z / 19) * 5 * math.clamp((z - 60) / 20, 0, 1) * math.clamp((192 - z) / 24, 0, 1)
	post(forest, "Path", random(12, 15), 0.16, V(x, -0.3 + random(0, 0.03), z), { color = pick({ rgb(48, 42, 32), rgb(42, 38, 30) }), material = "Ground", collide = false, shadow = false, attrs = { Surface = "Floor" } })
end
part(forest, "Doorstep", V(20, 0.5, 11), V(0, -0.26, 57.6), { color = rgb(66, 70, 62), material = "Concrete", attrs = { Surface = "Floor" } })

local function pine(x, z)
	local tree = kit.new("Model", "Pine", forest)
	local near = math.abs(x) < 32 and z > 60 and z < 212
	local height = random(46, 78)
	local width = height * random(0.40, 0.48)
	local trunk = post(tree, "Trunk", height * 0.045, height, V(x, height / 2 - 1, z), { color = rgb(40, 33, 27), material = "Wood" })
	trunk:SetAttribute("StandInFor", "Tree")
	skinned(tree, "Tree", if near then pick({ "PineA", "PineB" }) else "PineFar", V(width, height, width), CFrame.new(x, height / 2 - 1, z) * CFrame.Angles(0, random(0, 6), 0), { color = rgb(20, 32, 20), material = "LeafyGrass", shadow = near, transparency = 0.1 })
	if near then
		growth(V(x, 0, z), V(0, 1, 0), 7, 7, 2.2)
	end
end
local planted = {}
local function tryPlant(x, z, gap)
	if x > -86 and x < 86 and z > -98 and z < 58 then
		return false
	end
	for _, other in planted do
		if (other[1] - x) ^ 2 + (other[2] - z) ^ 2 < gap * gap then
			return false
		end
	end
	table.insert(planted, { x, z })
	pine(x, z)
	return true
end
for z = 72, 216, 9 do -- close rows that frame the path
	for _, side in { -1, 1 } do
		tryPlant(side * random(15, 21), z + random(-3, 3), 7)
		tryPlant(side * random(27, 40), z + random(-3, 3), 8)
	end
end
for _ = 1, 170 do
	local x, z = random(-135, 135), random(-130, 235)
	if math.abs(x) > 24 or z > 212 or z < -98 then
		tryPlant(x, z, 13)
	end
end
for _ = 1, 210 do -- undergrowth
	local x, z = random(-56, 56), random(56, 205)
	if math.abs(x) > 10 then
		local size = random(3, 6.5)
		skinned(forest, "Fern", "Fern", V(size, size * 0.45, size), CFrame.new(x, size * 0.2 - 0.4, z) * CFrame.Angles(0, random(0, 6), 0), { color = pick(MOSSES), material = "LeafyGrass", shadow = false })
	end
end

-- Gate: grown shut until the escape
for _, x in { -9, 9 } do
	part(forest, "GatePost", V(3, 13, 3), V(x, 6, 180), { color = BRICK, material = "Brick" })
	mossClump(V(x, 11.5, 180), V(4.2, 4, 4.2))
end
for i = 0, 11 do
	for _, side in { -1, 1 } do -- open leaves, folded back
		if i < 6 then
			decor(forest, "GateBar", V(0.22, 10, 0.22), V(side * 7.4, 5, 181.5 + i * 1.3), { color = IRON, material = "CorrodedMetal" })
		end
	end
end
for _, side in { -1, 1 } do
	part(forest, "Fence", V(48, 9, 0.6), V(side * 34.5, 4, 180), { color = IRON, material = "CorrodedMetal", transparency = 1, shadow = false })
	for x = 11.5, 57, 1.8 do
		decor(forest, "FenceBar", V(0.2, 9, 0.2), V(side * x, 4, 180), { color = IRON, material = "CorrodedMetal", shadow = false })
	end
	decor(forest, "FenceRail", V(48, 0.3, 0.4), V(side * 34.5, 7.6, 180), { color = IRON, material = "CorrodedMetal", shadow = false })
	-- Invisible walls keep the approach to the yard and the path.
	part(forest, "Bound", V(1, 40, 130), V(side * 58, 18, 117), { transparency = 1, query = false, shadow = false })
end
part(forest, "Bound", V(118, 40, 1), V(0, 18, 200), { transparency = 1, query = false, shadow = false })
local grown = kit.new("Model", "GateGrowth", forest)
grown:AddTag("GateGrowth")
part(grown, "Block", V(15, 14, 1), V(0, 7, 180), { transparency = 1, shadow = false })
for _ = 1, 34 do
	decor(grown, "Bramble", V(random(0.4, 0.9), random(7, 15), random(0.4, 0.9)), CFrame.new(random(-6.5, 6.5), random(2, 7), 180 + random(-0.7, 0.7)) * CFrame.Angles(0, 0, rad(random(-75, 75))), { color = pick({ rgb(38, 32, 22), rgb(44, 58, 30), rgb(34, 46, 26) }), material = "Wood" })
end

-- Arrival: a small car with its headlights still on, inside the gate
local car = kit.new("Model", "Car", forest)
local cb = CFrame.new(13, 0, 170) * CFrame.Angles(0, rad(28), 0)
part(car, "Body", V(6, 2.6, 13), cb * CFrame.new(0, 2.2, 0), { color = rgb(44, 58, 62), material = "Metal" })
part(car, "Cabin", V(5.4, 2.2, 6.4), cb * CFrame.new(0, 4.5, 0.8), { color = rgb(14, 20, 20), material = "Glass" })
for _, x in { -2.8, 2.8 } do
	for _, z in { -4, 4 } do
		decor(car, "Wheel", V(1, 2.6, 2.6), cb * CFrame.new(x, 1.2, z), { color = rgb(14, 14, 14), material = "SmoothPlastic", shape = "Cylinder" })
	end
	local lamp = decor(car, "Headlight", V(1.1, 0.8, 0.2), cb * CFrame.new(x * 0.75, 2.5, -6.55), { color = rgb(150, 122, 78), material = "Neon", shadow = false })
	kit.new("SpotLight", "Light", lamp, { Face = Enum.NormalId.Front, Range = 60, Angle = 55, Brightness = 2.4, Color = rgb(255, 226, 172), Shadows = x > 0 })
end
note("Gate", CFrame.new(-7.35, 5, 178.4) * CFrame.Angles(rad(90), 0, 0))

---------------------------------------------------------------- spawns
local function spawnAt(name, x, z)
	kit.new("SpawnLocation", name, spawns, {
		Anchored = true, Size = V(6, 0.2, 6), CFrame = CFrame.new(x, 0.1, z), Transparency = 1,
		CanCollide = false, CanQuery = false, CanTouch = false, Neutral = true, Enabled = true, Duration = 0,
	})
end
spawnAt("Arrival", 0, 172) -- facing -Z, up the path
spawnAt("Inside", -4, 38)

local count = 0
for _, d in map:GetDescendants() do
	if d:IsA("BasePart") then
		count += 1
	end
end
kit.save("assets/Map.rbxm", { map })
print(("map parts: %d"):format(count))
