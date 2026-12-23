-- Turns the finished map into JSON for the browser. Reads the Roblox project next door, never writes to it.
-- From this folder, with hushwood-roblox cloned beside it: lune run tools/export_map
local fs = require("@lune/fs")
local net = require("@lune/serde")
local roblox = require("@lune/roblox")

local function near(n) return math.round(n * 1000) / 1000 end
local function vec(v) return { near(v.X), near(v.Y), near(v.Z) } end
local function color(c) return { near(c.R), near(c.G), near(c.B) } end
local function enum(e) return (tostring(e):gsub("^Enum%.%w+%.", "")) end
local function frame(cf)
	local x, y, z, a, b, c, d, e, f, g, h, i = cf:GetComponents()
	local rot = { a, b, c, d, e, f, g, h, i }
	for k, v in rot do rot[k] = math.round(v * 100000) / 100000 end
	return { near(x), near(y), near(z) }, rot
end
local function plain(attributes)
	local out, any = {}, false
	for key, value in attributes do
		any = true
		out[key] = if typeof(value) == "Color3" then color(value) elseif typeof(value) == "Vector3" then vec(value) else value
	end
	return if any then out else nil
end

local function export(root)
	local parts, groups, groupOf = {}, {}, {}
	for _, object in root:GetDescendants() do
		if object:IsA("Model") then
			table.insert(groups, { name = object.Name, tags = object:GetTags(), attrs = plain(object:GetAttributes()), zone = object.Parent.Name })
			groupOf[object] = #groups - 1
		end
	end
	for _, part in root:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		local position, rotation = frame(part.CFrame)
		local entry: any = {
			n = part.Name, p = position, r = rotation, s = vec(part.Size), c = color(part.Color), m = enum(part.Material),
			t = if part.Transparency > 0 then near(part.Transparency) else nil,
			solid = if part.CanCollide then 1 else nil,
			noshadow = if not part.CastShadow then 1 else nil,
			k = if part.ClassName == "Part" and enum(part.Shape) == "Cylinder" then "cylinder" else nil,
			a = plain(part:GetAttributes()),
			g = groupOf[part.Parent],
			f = part.Parent.Name,
		}
		if #part:GetTags() > 0 then entry.tags = part:GetTags() end
		for _, child in part:GetChildren() do
			local class = child.ClassName
			if class == "SpecialMesh" then
				if enum(child.MeshType) == "Sphere" then entry.k = "sphere" end
			elseif class == "PointLight" or class == "SpotLight" then
				entry.light = { range = near(child.Range), power = near(child.Brightness), color = color(child.Color),
					angle = if class == "SpotLight" then child.Angle else nil }
			elseif class == "Texture" then
				entry.over = entry.over or {}
				table.insert(entry.over, { image = child:GetAttribute("Image"), face = enum(child.Face), tile = near(child.StudsPerTileU),
					u = near(child.OffsetStudsU), v = near(child.OffsetStudsV) })
			elseif class == "ProximityPrompt" then
				entry.prompt = { action = child.ActionText, object = child.ObjectText, hold = child.HoldDuration, range = child.MaxActivationDistance }
			elseif class == "Attachment" then
				local ap, ar = frame(part.CFrame * child.CFrame)
				entry.at = entry.at or {}
				entry.at[child.Name] = { p = ap, r = ar }
			elseif class == "SurfaceGui" then
				local label = child:FindFirstChildWhichIsA("TextLabel", true)
				entry.sign = { face = enum(child.Face), text = label.Text, color = color(label.TextColor3) }
			end
		end
		table.insert(parts, entry)
	end
	return { parts = parts, groups = groups }
end

local map = roblox.deserializeModel(fs.readFile("../hushwood-roblox/assets/Map.rbxm"))[1]
fs.writeFile("public/data/map.json", net.encode("json", export(map)))
local items = roblox.deserializeModel(fs.readFile("../hushwood-roblox/assets/Items.rbxm"))[1]
fs.writeFile("public/data/items.json", net.encode("json", export(items)))
local layout = require("../../hushwood-roblox/tools/layout")
local openings = {}
for _, o in layout.openings do -- windows are not on the paper map
	if o.kind ~= "window" then
		table.insert(openings, { axis = o.axis, line = o.line, at = o.at, width = o.width, kind = o.kind, lock = o.lock, name = o.name })
	end
end
fs.writeFile("public/data/rooms.json", net.encode("json", { rooms = layout.rooms, height = layout.HEIGHT, openings = openings }))
print("map exported")
