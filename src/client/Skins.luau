--!strict
-- Swaps stand-in parts for sculpted meshes. The map and the Hush carry only simple tagged parts:
--   tag "Skin",    attribute Model = "MossA"      the mesh is stretched to fill the part
--   tag "Overlay", attribute Image = "Peeling"    a Texture that receives a painted image
--   tag "Hunter"                                  body parts with a Model attribute, welded in place
local CollectionService = game:GetService("CollectionService")

local Sculpt = require(script.Parent.Sculpt)
local Skins = {}

local MATERIALS: { [string]: Enum.Material } = {
	MossA = Enum.Material.Grass,
	MossB = Enum.Material.LeafyGrass,
	MossC = Enum.Material.Grass,
	PineA = Enum.Material.Slate, -- rough enough to read as bark; plastic shines
	PineB = Enum.Material.Slate,
	PineFar = Enum.Material.Slate,
	Ivy = Enum.Material.LeafyGrass,
	Fern = Enum.Material.LeafyGrass,
	Sheet = Enum.Material.Fabric,
	HushShroud = Enum.Material.Fabric,
	HushSleeveRight = Enum.Material.Fabric,
	HushSleeveLeft = Enum.Material.Fabric,
}

local function dress(mesh: MeshPart, name: string)
	mesh.Material = MATERIALS[name] or Enum.Material.SmoothPlastic
	if name == "HushHead" then
		local face = Sculpt.image("HushFace")
		if face then
			mesh.TextureContent = face
		end
	end
end

local function hideStandIn(part: BasePart)
	part.LocalTransparencyModifier = 1
	part.Transparency = 1
	part.CastShadow = false
	for _, sibling in (part.Parent :: Instance):GetChildren() do
		if sibling:GetAttribute("StandInFor") == part.Name and sibling:IsA("BasePart") then
			sibling.Transparency = 1
			sibling.CastShadow = false
		end
	end
end

local function skin(part: Instance)
	local name = part:GetAttribute("Model")
	if not part:IsA("BasePart") or type(name) ~= "string" then
		return
	end
	local template = Sculpt.mesh(name)
	if not template or not part.Parent then
		return
	end
	local mesh = template:Clone()
	dress(mesh, name)
	mesh.Anchored = true
	mesh.CastShadow = part.CastShadow
	mesh.Size = part.Size
	local dye = part:GetAttribute("Dye")
	if typeof(dye) == "Color3" then
		mesh.Color = dye
	end
	mesh.CFrame = part.CFrame
	mesh.Parent = part
	hideStandIn(part)
end

local function overlay(texture: Instance)
	local name = texture:GetAttribute("Image")
	if texture:IsA("Texture") and type(name) == "string" then
		local content = Sculpt.image(name)
		if content then
			texture.ColorMapContent = content
		end
	end
end

local function skinHunter(model: Instance)
	for _, host in model:GetDescendants() do
		local name = host:GetAttribute("Model")
		if not host:IsA("BasePart") or type(name) ~= "string" then
			continue
		end
		local template = Sculpt.mesh(name)
		if not template or not host.Parent then
			continue
		end
		local mesh = template:Clone()
		dress(mesh, name)
		mesh.Anchored = false
		-- Meshes are sculpted in place on a figure standing at the origin; Rest is the host's spot there.
		local offset = CFrame.new((mesh:GetAttribute("Center") :: Vector3) - (host:GetAttribute("Rest") :: Vector3))
		mesh.CFrame = host.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = host, mesh, offset
		weld.Parent = mesh
		mesh.Parent = host
		hideStandIn(host)
	end
end

local function each(tag: string, apply: (Instance) -> ())
	local queue = CollectionService:GetTagged(tag)
	local running = false
	local function drain()
		if running then
			return
		end
		running = true
		while #queue > 0 do
			for _ = 1, 40 do
				local instance = table.remove(queue)
				if instance and instance:IsDescendantOf(workspace) then
					apply(instance)
				end
			end
			task.wait()
		end
		running = false
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(instance)
		table.insert(queue, instance)
		task.defer(drain)
	end)
	task.spawn(drain)
end

function Skins.start()
	-- Build her first: she must never be seen half-dressed.
	task.spawn(function()
		for _, name in { "HushHead", "HushHair", "HushShroud", "HushArmRight", "HushArmLeft", "HushSleeveRight", "HushSleeveLeft" } do
			Sculpt.mesh(name)
		end
		Sculpt.image("HushFace")
	end)
	each("Hunter", skinHunter)
	each("Overlay", overlay)
	each("Skin", skin)
end

return Skins
