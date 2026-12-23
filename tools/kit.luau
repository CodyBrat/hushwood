-- Small helpers shared by the asset builders. Runs in Lune, not in Roblox.
local roblox = require("@lune/roblox")
local Instance, Vector3, CFrame, Color3, Enum = roblox.Instance, roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.Enum

local kit = {}

-- Seeded so the map is identical every time it is built.
local seed = 90210
function kit.random(low: number?, high: number?): number
	seed = (seed * 16807) % 2147483647
	local unit = seed / 2147483647
	if low and high then
		return low + (high - low) * unit
	end
	return unit
end

function kit.pick(list)
	return list[math.min(#list, 1 + math.floor(kit.random() * #list))]
end

function kit.rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

function kit.new(class, name, parent, props)
	local object = Instance.new(class)
	object.Name = name
	for key, value in props or {} do
		object[key] = value
	end
	object.Parent = parent
	return object
end

function kit.folder(name, parent)
	return kit.new("Folder", name, parent)
end

-- opts: color, material, transparency, collide, query, shadow, shape, mesh ("Sphere"), tags, attrs
function kit.part(parent, name, size, cf, opts)
	opts = opts or {}
	local part = Instance.new(opts.class or "Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = if typeof(cf) == "Vector3" then CFrame.new(cf) else cf
	part.Color = opts.color or kit.rgb(120, 120, 120)
	part.Material = Enum.Material[opts.material or "Concrete"]
	part.Transparency = opts.transparency or 0
	part.CanCollide = opts.collide ~= false
	part.CanTouch = false
	part.CanQuery = opts.query ~= false
	part.CastShadow = opts.shadow ~= false
	if not opts.class then
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		if opts.shape then
			part.Shape = Enum.PartType[opts.shape]
		end
	end
	if opts.mesh then
		kit.new("SpecialMesh", "Mesh", part, { MeshType = Enum.MeshType[opts.mesh] })
	end
	for _, tag in opts.tags or {} do
		part:AddTag(tag)
	end
	for key, value in opts.attrs or {} do
		part:SetAttribute(key, value)
	end
	part.Parent = parent
	return part
end

-- Decoration only: never blocks players, raycasts or pathfinding.
function kit.decor(parent, name, size, cf, opts)
	opts = opts or {}
	opts.collide = false
	opts.query = false
	return kit.part(parent, name, size, cf, opts)
end

-- A cylinder standing upright (Roblox cylinders lie along X).
function kit.post(parent, name, diameter, height, position, opts)
	opts = opts or {}
	opts.shape = "Cylinder"
	return kit.part(parent, name, Vector3.new(height, diameter, diameter), CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2), opts)
end

function kit.prompt(parent, action, object, hold, range)
	return kit.new("ProximityPrompt", "Prompt", parent, {
		ActionText = action,
		ObjectText = object or "",
		HoldDuration = hold or 0,
		MaxActivationDistance = range or 8,
		RequiresLineOfSight = false,
	})
end

function kit.save(path, objects)
	local fs = require("@lune/fs")
	fs.writeFile(path, roblox.serializeModel(objects))
	print(("wrote %s"):format(path))
end

return kit
