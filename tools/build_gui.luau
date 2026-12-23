-- Builds assets/HushwoodGui.rbxm: every screen as named, editable Instances.  lune run tools/build_gui
local roblox = require("@lune/roblox")
local kit = require("./kit")
local UDim2, UDim, Vector2, Enum, Font = roblox.UDim2, roblox.UDim, roblox.Vector2, roblox.Enum, roblox.Font
local rgb, new = kit.rgb, kit.new

local TYPE = Font.new("rbxasset://fonts/families/SpecialElite.json")
local BONE, DIM, INK, PAPER = rgb(214, 214, 190), rgb(140, 150, 134), rgb(34, 30, 24), rgb(190, 182, 148)

local gui = roblox.Instance.new("ScreenGui")
gui.Name = "HushwoodGui"
gui.ResetOnSpawn = false
gui.Enabled = false -- keeps the black title card off Studio's editor view; Main.client turns it on
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function frame(name, parent, props)
	local f = new("Frame", name, parent, { BackgroundTransparency = 1, BorderSizePixel = 0 })
	for k, v in props do f[k] = v end
	return f
end
local function label(name, parent, size, props)
	local l = new("TextLabel", name, parent, { BackgroundTransparency = 1, BorderSizePixel = 0, FontFace = TYPE, TextSize = size, TextColor3 = BONE, Text = "", TextWrapped = true })
	for k, v in props do l[k] = v end
	return l
end
local function button(name, parent, text, props)
	local b = new("TextButton", name, parent, { BackgroundColor3 = rgb(40, 46, 40), BorderSizePixel = 0, FontFace = TYPE, TextSize = 24, TextColor3 = BONE, Text = text, AutoButtonColor = true })
	for k, v in props do b[k] = v end
	return b
end
local center = Vector2.new(0.5, 0.5)

-- HUD
local hud = frame("Hud", gui, { Size = UDim2.fromScale(1, 1) })
local objective = label("Objective", hud, 22, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.new(0.8, 0, 0, 30), TextTransparency = 0.15 })
new("UIStroke", "Edge", objective, { Color = rgb(0, 0, 0), Thickness = 1.5, Transparency = 0.4 })
local toast = label("Toast", hud, 22, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.8, 0), Size = UDim2.new(0.8, 0, 0, 60), TextTransparency = 1 })
new("UIStroke", "Edge", toast, { Color = rgb(0, 0, 0), Thickness = 1.5, Transparency = 1 })
frame("Dot", hud, { AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(4, 4), BackgroundTransparency = 0.5, BackgroundColor3 = BONE })
local vitals = frame("Vitals", hud, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -26), Size = UDim2.fromOffset(320, 48) })
local function bar(name, title, x, color)
	local group = frame(name, vitals, { Position = UDim2.fromOffset(x, 0), Size = UDim2.fromOffset(96, 40) })
	label("Title", group, 15, { Size = UDim2.new(1, 0, 0, 18), Text = title, TextColor3 = DIM })
	local track = frame("Track", group, { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 4), BackgroundTransparency = 0.5, BackgroundColor3 = rgb(12, 16, 13) })
	frame("Fill", track, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = color })
end
bar("Breath", "breath", 0, rgb(160, 176, 150))
bar("Noise", "noise", 112, rgb(186, 96, 70))
bar("Light", "light", 224, rgb(206, 186, 120))
label("HidingHint", hud, 20, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -90), Size = UDim2.new(0.8, 0, 0, 28), Visible = false })

-- Edges close in as she gets near
local vignette = frame("Vignette", gui, { Size = UDim2.fromScale(1, 1), ZIndex = 2 })
for _, edge in { { "Left", 0, 0, 0 }, { "Right", 1, 0, 180 }, { "Top", 0, 0, 90 }, { "Bottom", 0, 1, 270 } } do
	local upright = edge[1] == "Left" or edge[1] == "Right"
	local f = frame(edge[1], vignette, {
		AnchorPoint = Vector2.new(edge[2], edge[3]), Position = UDim2.fromScale(edge[2], edge[3]),
		Size = if upright then UDim2.fromScale(0.32, 1) else UDim2.fromScale(1, 0.32), BackgroundColor3 = rgb(0, 0, 0), BackgroundTransparency = 1,
	})
	new("UIGradient", "Fade", f, { Rotation = edge[4], Transparency = roblox.NumberSequence.new(0, 1) })
end

-- Note reader
local noteScreen = frame("Note", gui, { Size = UDim2.fromScale(1, 1), Visible = false, BackgroundTransparency = 0.35, BackgroundColor3 = rgb(0, 0, 0), ZIndex = 3 })
local paper = frame("Paper", noteScreen, { AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.76), BackgroundTransparency = 0, BackgroundColor3 = PAPER, Rotation = -0.8 })
new("UISizeConstraint", "Bounds", paper, { MaxSize = Vector2.new(500, 560) })
new("UIPadding", "Margin", paper, { PaddingLeft = UDim.new(0, 34), PaddingRight = UDim.new(0, 34), PaddingTop = UDim.new(0, 30), PaddingBottom = UDim.new(0, 24) })
label("Title", paper, 27, { Size = UDim2.new(1, 0, 0, 34), TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left })
local body = label("Body", paper, 21, { Position = UDim2.fromOffset(0, 50), Size = UDim2.new(1, 0, 1, -112), TextColor3 = INK, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextScaled = true })
new("UITextSizeConstraint", "Bounds", body, { MaxTextSize = 21, MinTextSize = 12 })
button("Close", paper, "Put it back", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(180, 44), Modal = true })

-- Keypad
local keypad = frame("Keypad", gui, { Size = UDim2.fromScale(1, 1), Visible = false, BackgroundTransparency = 0.35, BackgroundColor3 = rgb(0, 0, 0), ZIndex = 3 })
local plate = frame("Plate", keypad, { AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(246, 350), BackgroundTransparency = 0, BackgroundColor3 = rgb(58, 64, 58) })
label("Display", plate, 38, { Position = UDim2.fromOffset(15, 14), Size = UDim2.new(1, -30, 0, 54), BackgroundTransparency = 0, BackgroundColor3 = rgb(12, 20, 14), TextColor3 = rgb(140, 200, 120), Text = "_ _ _" })
local keys = frame("Keys", plate, { Position = UDim2.fromOffset(15, 80), Size = UDim2.new(1, -30, 0, 256) })
new("UIGridLayout", "Grid", keys, { CellSize = UDim2.fromOffset(66, 57), CellPadding = UDim2.fromOffset(9, 9), SortOrder = Enum.SortOrder.LayoutOrder })
for i, key in { "1", "2", "3", "4", "5", "6", "7", "8", "9", "Leave", "0", "Clear" } do
	button("Key" .. key, keys, key, { LayoutOrder = i, TextSize = if #key > 1 then 18 else 28, Modal = i == 1 })
end

-- Full-screen card: chapter title, fade to black, endings
local card = frame("Card", gui, { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = rgb(0, 0, 0), ZIndex = 5 })
local title = label("Title", card, 68, { AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.new(0.9, 0, 0, 90), TextScaled = true, TextTransparency = 1 })
new("UITextSizeConstraint", "Bounds", title, { MaxTextSize = 72 })
label("Body", card, 24, { AnchorPoint = center, Position = UDim2.fromScale(0.5, 0.56), Size = UDim2.new(0.9, 0, 0, 60), TextColor3 = DIM, TextTransparency = 1 })

kit.save("assets/HushwoodGui.rbxm", { gui })
