--!strict
-- Rebuilds the sculpted models and painted textures in Models/ with EditableMesh and EditableImage.
-- Nothing needs uploading to play in Studio. In a published game, switch on
-- Experience Settings > Security > Allow Mesh / Image APIs, or the plain stand-in parts are shown.
local AssetService = game:GetService("AssetService")

local Models = (script.Parent :: any).Models
local Sculpt = {}

local meshes: { [string]: MeshPart | false } = {}
local images: { [string]: Content | false } = {}
local building: { [string]: boolean } = {}

local DIGIT = table.create(128, 0)
for index = 1, 64 do
	DIGIT[string.byte("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", index)] = index - 1
end

local function read(folder: Instance, key: string, count: number): buffer
	local parts = table.create(count)
	for index = 1, count do
		parts[index] = require(folder:FindFirstChild(key .. index) :: any) :: string
	end
	return buffer.fromstring(table.concat(parts))
end

-- Hands the frame back regularly, so loading never freezes the game.
local function pacer()
	local started = os.clock()
	return function()
		if os.clock() - started > 0.006 then
			task.wait()
			started = os.clock()
		end
	end
end

-- Frozen copies cost far less of the client's editable-memory budget.
local function freeze(editable: any): Content
	local live = Content.fromObject(editable)
	local ok, result, frozen = pcall(function()
		return AssetService:CreateDataModelContentAsync(live)
	end)
	if ok and result == Enum.CreateContentResult.Success then
		editable:Destroy()
		return frozen
	end
	return live
end

local function buildImage(name: string): Content
	local folder = Models[name]
	local data = require(folder) :: any
	local breathe = pacer()
	local source = read(folder, "P", data.PParts)
	local pixels = buffer.create(data.Width * data.Height * 4)
	for index = 0, data.Width * data.Height - 1 do
		buffer.writeu32(pixels, index * 4, data.Palette[DIGIT[buffer.readu8(source, index)] + 1])
		if index % 4096 == 0 then
			breathe()
		end
	end
	local size = Vector2.new(data.Width, data.Height)
	local image = AssetService:CreateEditableImage({ Size = size })
	assert(image, "no editable image memory left")
	image:WritePixelsBuffer(Vector2.zero, size, pixels)
	return freeze(image)
end

local function buildMesh(name: string): MeshPart
	local folder = Models[name]
	local data = require(folder) :: any
	local breathe = pacer()
	local mesh = AssetService:CreateEditableMesh()
	assert(mesh, "no editable mesh memory left")

	local source = read(folder, "V", data.VParts)
	local stride = if data.Textured then 10 else 9
	local size: Vector3 = data.Size
	local vertices: { number }, looks: { number } = {}, {}
	local function pair(at: number): number
		return (DIGIT[buffer.readu8(source, at)] * 64 + DIGIT[buffer.readu8(source, at + 1)]) / 4095
	end
	for index = 1, data.Vertices do
		local at = (index - 1) * stride
		local unit = Vector3.new(pair(at) - 0.5, pair(at + 2) - 0.5, pair(at + 4) - 0.5)
		vertices[index] = mesh:AddVertex(unit * size)
		if data.Textured then
			looks[index] = mesh:AddUV(Vector2.new(pair(at + 6), pair(at + 8)))
		else
			local function channel(offset: number): number
				return (DIGIT[buffer.readu8(source, at + offset)] / 63) ^ 2
			end
			looks[index] = mesh:AddColor(Color3.new(channel(6), channel(7), channel(8)), 1)
		end
		if index % 64 == 0 then
			breathe()
		end
	end

	source = read(folder, "F", data.FParts)
	local function corner(at: number): number
		return DIGIT[buffer.readu8(source, at)] * 4096 + DIGIT[buffer.readu8(source, at + 1)] * 64 + DIGIT[buffer.readu8(source, at + 2)] + 1
	end
	for index = 0, data.Triangles - 1 do
		local a, b, c = corner(index * 9), corner(index * 9 + 3), corner(index * 9 + 6)
		if a ~= b and b ~= c and a ~= c then
			local face = mesh:AddTriangle(vertices[a], vertices[b], vertices[c]) -- normals are computed by the engine
			if data.Textured then
				mesh:SetFaceUVs(face, { looks[a], looks[b], looks[c] })
			else
				mesh:SetFaceColors(face, { looks[a], looks[b], looks[c] })
			end
		end
		if index % 64 == 0 then
			breathe()
		end
	end

	local part = AssetService:CreateMeshPartAsync(freeze(mesh), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Precise,
	})
	part.Name = name
	part.Size = size
	part.DoubleSided = data.DoubleSided
	part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, true
	part.Color = Color3.new(1, 1, 1)
	part:SetAttribute("Center", data.Center)
	return part
end

local warned = false
local function once(cache: { [string]: any }, name: string, build: (string) -> any): any
	while building[name] do
		task.wait()
	end
	if cache[name] == nil then
		building[name] = true
		local ok, result = pcall(build, name)
		if not ok and not warned then
			warned = true
			warn("Hushwood: sculpted models are off, using stand-in parts. " .. tostring(result))
		end
		cache[name] = if ok then result else false
		building[name] = nil
	end
	return cache[name] or nil
end

-- Yields. Returns a template to clone, or nil when the engine refuses.
function Sculpt.mesh(name: string): MeshPart?
	return once(meshes, name, buildMesh)
end

function Sculpt.image(name: string): Content?
	return once(images, name, buildImage)
end

return Sculpt
