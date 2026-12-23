-- Builds assets/Hunter.rbxm: the rig for Odile Marrow, "the Hush". Each body part names the sculpted
-- mesh that covers it (see src/client/Skins.luau); the plain parts only show if meshes are unavailable.
-- lune run tools/build_hunter
local roblox = require("@lune/roblox")
local kit = require("./kit")
local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local V, rgb = Vector3.new, kit.rgb

local BLACK, CHALK = rgb(9, 9, 9), rgb(176, 184, 176)

local model = roblox.Instance.new("Model")
model.Name = "Hunter"

-- Standing at the origin, feet on y = 0, facing -Z. `skin` is the covering mesh.
local function limb(name, size, position, color, skin)
	local part = kit.part(model, name, size, position, { color = color, material = "SmoothPlastic", collide = false, query = false, mesh = "Sphere" })
	part.Anchored = false
	part.Massless = true
	if skin then
		part:SetAttribute("Model", skin)
		part:SetAttribute("Rest", position)
	end
	return part
end
local function joint(name, part0, part1, pivot)
	local at = CFrame.new(pivot)
	kit.new("Motor6D", name, part0, { Part0 = part0, Part1 = part1, C0 = part0.CFrame:Inverse() * at, C1 = part1.CFrame:Inverse() * at })
end

local root = kit.part(model, "HumanoidRootPart", V(2, 2, 1.6), V(0, 4.6, 0), { transparency = 1, query = false, shadow = false })
root.Anchored = false
model.PrimaryPart = root

-- One long shroud hides the legs: she glides.
local body = limb("Body", V(2.6, 6.6, 2.2), V(0, 3.2, 0.1), BLACK, "HushShroud")
local skull = limb("Skull", V(1.15, 1.8, 1.3), V(0, 7.05, -0.12), CHALK, "HushHead")
local hair = limb("Hair", V(1.35, 3.4, 1.4), V(0, 6.6, 0.15), BLACK, "HushHair")
joint("Waist", root, body, V(0, 3.4, 0))
joint("Neck", body, skull, V(0, 6.2, 0.02))
kit.new("Weld", "HairWeld", hair, { Part0 = skull, Part1 = hair, C0 = skull.CFrame:Inverse() * hair.CFrame })

for _, side in { -1, 1 } do
	local tag = if side < 0 then "Left" else "Right"
	local upper = limb(tag .. "UpperArm", V(0.4, 1.9, 0.4), V(side * 1.0, 4.85, 0), BLACK, "HushSleeve" .. tag)
	local fore = limb(tag .. "Forearm", V(0.28, 3, 0.3), V(side * 1.05, 2.6, -0.15), CHALK, "HushArm" .. tag)
	joint(tag .. "Shoulder", body, upper, V(side * 0.92, 5.72, 0))
	joint(tag .. "Elbow", upper, fore, V(side * 1.10, 3.95, -0.05))
end

-- Pinpricks of light in the painted eyes, so they still show in the dark.
for _, side in { -1, 1 } do
	local eye = limb("Eye", V(0.05, 0.05, 0.03), V(side * 0.225, 7.106, -0.12 - 0.628), rgb(226, 236, 222))
	eye.Material = Enum.Material.Neon
	kit.new("Weld", "Weld", eye, { Part0 = skull, Part1 = eye, C0 = skull.CFrame:Inverse() * eye.CFrame })
end
kit.new("PointLight", "FaceGlow", skull, { Range = 4, Brightness = 0.25, Color = rgb(190, 220, 210), Shadows = false })

local humanoid = kit.new("Humanoid", "Humanoid", model, {
	RigType = Enum.HumanoidRigType.R15,
	HipHeight = 3.6, -- floor to the bottom of the root part
	WalkSpeed = 9, MaxHealth = 100, Health = 100,
	RequiresNeck = false, BreakJointsOnDeath = false, AutoRotate = true, AutoJumpEnabled = false,
	DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None,
	HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff,
})
model:AddTag("Hunter")
kit.save("assets/Hunter.rbxm", { model })

---------------------------------------------------------------- pickups
local items = roblox.Instance.new("Folder")
items.Name = "Items"
local function item(name, action, object, build)
	local m = kit.new("Model", name, items)
	local core = build(m)
	m.PrimaryPart = core
	kit.prompt(core, action, object, 0, 7)
	kit.new("PointLight", "Glint", core, { Range = 5, Brightness = 0.5, Color = core.Color, Shadows = false })
end
local loose = function(m, name, size, cf, color, material, shape)
	return kit.part(m, name, size, cf, { color = color, material = material, shape = shape, collide = false, query = false })
end
item("Fuse", "Take", "Fuse", function(m)
	for _, x in { -0.5, 0.5 } do
		loose(m, "Cap", V(0.3, 0.52, 0.52), V(x, 0.28, 0), rgb(120, 104, 70), "Metal", "Cylinder")
	end
	return loose(m, "Tube", V(1, 0.44, 0.44), V(0, 0.28, 0), rgb(214, 164, 82), "Glass", "Cylinder")
end)
item("Page", "Take", "Torn page", function(m)
	return loose(m, "Paper", V(1.2, 0.05, 1.6), V(0, 0.05, 0), rgb(196, 188, 150), "Cardboard")
end)
item("Battery", "Take", "Battery", function(m)
	loose(m, "Tip", V(0.12, 0.2, 0.2), V(0.56, 0.24, 0), rgb(170, 170, 160), "Metal", "Cylinder")
	return loose(m, "Cell", V(1, 0.46, 0.46), V(0, 0.24, 0), rgb(120, 160, 90), "SmoothPlastic", "Cylinder")
end)
item("Key", "Take", "Front door key", function(m)
	loose(m, "Bow", V(0.12, 0.6, 0.6), CFrame.new(-0.55, 0.08, 0) * CFrame.Angles(0, 0, math.pi / 2), rgb(150, 120, 60), "Metal", "Cylinder")
	loose(m, "Bit", V(0.12, 0.1, 0.35), V(0.5, 0.08, 0.18), rgb(150, 120, 60), "Metal")
	return loose(m, "Shaft", V(1.2, 0.12, 0.12), V(0, 0.08, 0), rgb(170, 138, 70), "Metal")
end)
kit.save("assets/Items.rbxm", { items })
