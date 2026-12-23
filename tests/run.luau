-- Rules, monster decisions and map checks, outside Roblox.  lune run tests/run
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local layout = require("../tools/layout")

local function load(path: string): any
	return luau.load(fs.readFile(path), {
		debugName = path,
		environment = setmetatable({ Vector3 = roblox.Vector3 }, { __index = getfenv() }) :: any,
	})()
end
local Config, Noise = load("src/shared/Config.luau"), load("src/shared/Noise.luau")
local Brain, Objectives = load("src/shared/HunterBrain.luau"), load("src/server/Objectives.luau")
local V = roblox.Vector3.new
local passed, failed = 0, 0
local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
	else
		failed += 1
	end
	print(`{if ok then "  ok  " else " FAIL "} {name}{if detail then "  (" .. detail .. ")" else ""}`)
end

print("Objectives")
do
	local o = Objectives.new(3, { 7, 0, 3 })
	check("fuses cannot be inserted early", not o:insertFuses())
	check("pages are out of reach without power", not o:takePage(1))
	o:takeFuse()
	check("doors lock once", o:lock() and not o:lock())
	o:takeFuse(); o:takeFuse()
	check("third fuse moves to the generator", o.stage == "Insert")
	check("power opens the pages stage", o:insertFuses() and o.power and o.stage == "Pages")
	check("key cannot be taken before the code", not o:takeKey())
	check("a page counts once", o:takePage(1) and not o:takePage(1))
	check("known digits show gaps", o:known() == "7 _ _", o:known())
	check("wrong code is refused", not o:tryCode("111"))
	o:takePage(3); o:takePage(2)
	check("all pages lead to the code", o.stage == "Code" and o:known() == "7 0 3")
	check("cannot win from indoors", not o:finish(true))
	check("right code, key, doors, win", o:tryCode("703") and o:takeKey() and not o.power and o:unlockFront() and o:finish(true))
	check("a finished round stays finished", not o:finish(false))
end

print("Noise")
check("standing still is silent", Noise.radius(Config.Noise, 0, "Sprint", "Glass") == 0)
check("crouching on moss is the quietest step", Noise.radius(Config.Noise, 6, "Crouch", "Moss") < 2)
check("sprinting on glass carries across the building", Noise.radius(Config.Noise, 21, "Sprint", "Glass") > 100)
check("walking on moss is quieter than walking on floor", Noise.radius(Config.Noise, 13, "Walk", "Moss") < Noise.radius(Config.Noise, 13, "Walk", "Floor"))

print("The Hush")
do
	local R = Config.Hunter
	local home, search = V(50, 0, 0), V(5, 0, 5)
	local function brain()
		local b = Brain.new(R, function() return home end, function() return search end)
		b:wake(0.1)
		b:step(0.2, { arrived = false })
		return b
	end
	local function run(b, seconds, senses)
		local intent
		for _ = 1, math.ceil(seconds / 0.125) do
			intent = b:step(0.125, senses)
		end
		return intent
	end
	local function seen(distance) return { id = 1, position = V(distance, 0, 0), distance = distance, range = R.SightRange } end

	local sleeping = Brain.new(R, function() return home end, function() return search end)
	check("sleeps until woken", run(sleeping, 30, { arrived = false, sighting = seen(5) }).state == "Dormant")
	check("patrols once awake", brain().state == "Patrol")
	check("a glimpse at range is forgiven", run(brain(), 0.8, { arrived = false, sighting = seen(55) }).state == "Patrol")
	check("a long look is not", run(brain(), 2.2, { arrived = false, sighting = seen(55) }).state == "Chase")
	check("point-blank is spotted fast", run(brain(), 0.6, { arrived = false, sighting = seen(3) }).state == "Chase")
	check("a noise is investigated", run(brain(), 1, { arrived = false, sound = { position = V(9, 0, 9), strength = 0.5 } }).state == "Investigate")
	local b = brain()
	run(b, 0.6, { arrived = false, sighting = seen(3) })
	check("keeps chasing briefly out of sight", run(b, 1, { arrived = false, trackedPosition = V(8, 0, 0) }).state == "Chase")
	check("remembers where you turned the corner", b.lastKnown.X == 8)
	run(b, 0.5, { arrived = false, trackedPosition = V(8, 0, 0) })
	run(b, 1.5, { arrived = false, trackedPosition = V(40, 0, 0) })
	check("but does not track you through walls", b.lastKnown.X == 8)
	check("then searches", run(b, 1, { arrived = false }).state == "Search")
	check("then gives up", run(b, R.SearchTime + 1, { arrived = false }).state == "Patrol")
	b:sated()
	check("ignores players while resting", run(b, 5, { arrived = false, sighting = seen(3) }).state == "Rest")
	b:enrage(1)
	local hunted = run(b, 3, { arrived = false, nearestPlayer = seen(90) })
	check("enraged, she always comes", hunted.state == "Chase" and hunted.speed == R.EnragedSpeed)
	-- Flicker: a target blinking in and out of view must not flip states every tick.
	local f, changes, last = brain(), 0, "Patrol"
	for i = 1, 160 do
		local s = f:step(0.125, { arrived = false, sighting = if i % 3 == 0 then nil else seen(12) }).state
		if s ~= last then changes += 1; last = s end
	end
	check("no state flicker", changes / 20 < 2, `{changes} changes in 20 s`)
	check("a full sprint outruns her", Config.Player.SprintSpeed > R.ChaseSpeed)
	check("walking does not", Config.Player.WalkSpeed < R.ChaseSpeed)
end

print("Map")
local map = roblox.deserializeModel(fs.readFile("assets/Map.rbxm"))[1]
do
	-- One-stud walk grid, blocked wherever something solid is within body radius: 1 for players, 2 for her.
	local X0, X1, Z0, Z1 = -76, 76, -88, 196
	local W = X1 - X0 + 1
	local forPlayers: { [number]: boolean }, forHer: { [number]: boolean } = {}, {}
	local function id(x, z) return (z - Z0) * W + (x - X0) end
	local function stamp(part, into, value, r)
		local cf, half = part.CFrame, part.Size / 2
		local reach = half.Magnitude + r
		for x = math.max(X0, math.floor(cf.X - reach)), math.min(X1, math.ceil(cf.X + reach)) do
			for z = math.max(Z0, math.floor(cf.Z - reach)), math.min(Z1, math.ceil(cf.Z + reach)) do
				local p = cf:PointToObjectSpace(V(x, math.clamp(3, cf.Y - half.Y, cf.Y + half.Y), z))
				if math.max(math.abs(p.X) - half.X, 0) ^ 2 + math.max(math.abs(p.Z) - half.Z, 0) ^ 2 < r * r then
					into[id(x, z)] = value
				end
			end
		end
	end
	local locks: { [number]: string } = {}
	local tags: { [string]: { any } } = {}
	for _, d in map:GetDescendants() do
		for _, tag in d:GetTags() do
			tags[tag] = tags[tag] or {}
			table.insert(tags[tag], d)
		end
		if d:IsA("BasePart") and d.CanCollide then
			local low, high = d.CFrame.Y - d.Size.Y / 2, d.CFrame.Y + d.Size.Y / 2
			if d.Name == "Panel" then
				local lock = d.Parent:GetAttribute("Lock")
				if lock ~= "" then stamp(d, locks, lock, 0.6) end
			elseif d.Parent.Name == "GateGrowth" then
				stamp(d, locks, "Front", 0.6)
			elseif high > 0.6 and low < 8 then
				stamp(d, forPlayers, true, 1)
				stamp(d, forHer, true, 2)
			end
		end
	end
	local function flood(sx, sz, open: { [string]: boolean }, grid: any?)
		local blocked = grid or forPlayers
		local distance = { [id(sx, sz)] = 0 }
		local queue, head = { { sx, sz } }, 1
		while queue[head] do
			local x, z = queue[head][1], queue[head][2]
			head += 1
			for _, s in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local nx, nz = x + s[1], z + s[2]
				if nx >= X0 and nx <= X1 and nz >= Z0 and nz <= Z1 then
					local n = id(nx, nz)
					if distance[n] == nil and not blocked[n] and (not locks[n] or open[locks[n]]) then
						distance[n] = distance[id(x, z)] + 1
						table.insert(queue, { nx, nz })
					end
				end
			end
		end
		return distance
	end
	-- Can anyone stand close enough to use something at this position?
	local function near(distance, position, reach)
		local best = nil
		for x = math.floor(position.X - reach), math.ceil(position.X + reach) do
			for z = math.floor(position.Z - reach), math.ceil(position.Z + reach) do
				local d = distance[id(x, z)]
				if d and (x - position.X) ^ 2 + (z - position.Z) ^ 2 <= reach * reach then
					best = math.min(best or d, d)
				end
			end
		end
		return best
	end
	local function all(tag, distance, reach, filter)
		local missing = {}
		for _, spot in tags[tag] do
			local position = (if spot:IsA("BasePart") then spot.CFrame else spot.PrimaryPart.CFrame).Position
			if (not filter or filter(spot)) and not near(distance, position, reach) then
				table.insert(missing, `{math.round(position.X)},{math.round(position.Z)}`)
			end
		end
		return #missing == 0, if #missing > 0 then "unreachable: " .. table.concat(missing, "  ") else nil
	end

	local start = flood(0, 172, {})
	check("the front doors block the way in until opened", near(start, V(0, 0, 40), 2) == nil)
	local early = flood(0, 38, {})
	check("every fuse spot is reachable before the power", all("FuseSpot", early, 6))
	check("the fuse box is reachable before the power", all("FuseBox", early, 8))
	check("the isolation wing is shut before the power", near(early, V(30, 0, -58), 3) == nil)
	check("the office is shut before the code", near(flood(0, 38, { Power = true }), V(58, 0, -60), 3) == nil)
	check("every page spot is reachable with power", all("PageSpot", flood(0, 38, { Power = true }), 6))
	check("every battery is reachable with power", all("BatterySpot", flood(0, 38, { Power = true }), 6))
	local full = flood(0, 38, { Power = true, Code = true, Front = true })
	check("the key is reachable with the code", all("KeySpot", full, 6))
	check("every hiding spot can be used", all("HideSpot", full, 6))
	check("every note can be read", all("Note", full, 7))
	local hersToWalk = flood(0, 38, { Power = true, Code = true, Front = true }, forHer)
	check("she can walk to every patrol point", all("PatrolPoint", hersToWalk, 0.9))
	check("she can reach every hiding spot", all("HideSpot", hersToWalk, Config.Hunter.DragRange + 1))
	check("she can follow players to the gate", near(hersToWalk, V(0, 0, 190), 2) ~= nil)
	check("the gate is reachable once unlocked", near(full, V(0, 0, 190), 2) ~= nil)
	for _, room in layout.rooms do
		local centre = V((room.x0 + room.x1) / 2, 0, (room.z0 + room.z1) / 2)
		if not near(full, centre, 7) then check(room.name .. " is reachable", false) end
	end

	-- The finale: key to gate against her, both on the shortest path.
	local fromOffice = flood(58, -66, { Power = true, Code = true, Front = true })
	local toDoor = (near(fromOffice, V(0, 0, 49), 2) :: number) * 0.82 -- grid steps overstate diagonals
	local hers = (near(flood(23, -73, { Power = true, Code = true, Front = true }, forHer), V(0, 0, 49), 2) :: number) * 0.82
	local P = Config.Player
	local average = P.WalkSpeed + (P.SprintSpeed - P.WalkSpeed) * (1 / P.StaminaDrain) / (1 / P.StaminaDrain + P.StaminaToSprint / P.StaminaRegen + 4)
	local lead = (hers / Config.Hunter.EnragedSpeed + Config.Hunter.RageDelay) - toDoor / average
	check("the last run is tight but winnable", lead > 1 and lead < 14, `{math.round(lead * 10) / 10} s ahead at the front doors`)
	check("five candles, fuse box, generator, two spawns", #tags.Candle == 5 and #tags.FuseBox == 1 and #tags.Generator == 1 and #map.Spawns:GetChildren() == 2)
end

print("Sculpted models")
do
	-- Runs the real loader, src/client/Sculpt.luau, against a fake AssetService that records what it is given.
	local made: { [string]: any } = {}
	local function moduleNode(path: string, name: string): any
		local node = { path = path }
		function node.FindFirstChild(_, child: string)
			return if fs.isFile(`{path}/{child}.luau`) then { path = `{path}/{child}.luau` } else nil
		end
		return node
	end
	local environment: any
	local function run(path: string): any
		return luau.load(fs.readFile(path), { debugName = path, environment = environment })()
	end
	local current: any = nil
	local assets = {}
	function assets.CreateEditableMesh()
		current = { vertices = 0, faces = 0, bad = 0, looks = 0 }
		return {
			AddVertex = function(_, v) current.vertices += 1; if v ~= v then current.bad += 1 end; return current.vertices end,
			AddUV = function() current.looks += 1; return current.looks end,
			AddColor = function() current.looks += 1; return current.looks end,
			AddTriangle = function(_, a, b, c)
				current.faces += 1
				if not (a and b and c) then current.bad += 1 end
				return current.faces
			end,
			SetFaceUVs = function() end, SetFaceColors = function() end, Destroy = function() end,
		}
	end
	function assets.CreateEditableImage(_, options)
		current = { size = options.Size }
		return { WritePixelsBuffer = function(_, _, size, pixels) current.right = buffer.len(pixels) == size.X * size.Y * 4 end, Destroy = function() end }
	end
	function assets.CreateDataModelContentAsync(_, content) return "Success", content end
	function assets.CreateMeshPartAsync() return { SetAttribute = function() end } end
	local any = setmetatable({}, { __index = function(_, k) return setmetatable({ Success = "Success" }, { __index = function(_, n) return n end }) end })
	local models = setmetatable({}, { __index = function(_, name) return moduleNode(`src/client/Models/{name}`, name) end })
	environment = setmetatable({
		game = { GetService = function() return assets end }, script = { Parent = { Models = models } }, Enum = any,
		Content = { fromObject = function(o) return o end }, Vector3 = roblox.Vector3, Vector2 = roblox.Vector2, Color3 = roblox.Color3,
		task = { wait = function() end }, warn = function(...) print("   ", ...) end,
		require = function(node) return run(if node.path:sub(-5) == ".luau" then node.path else node.path .. "/init.luau") end,
	}, { __index = getfenv() })
	local Sculpt = run("src/client/Sculpt.luau")
	local total, broken = 0, {}
	for _, name in fs.readDir("src/client/Models") do
		if not fs.isDir("src/client/Models/" .. name) then continue end
		local isImage = fs.isFile(`src/client/Models/{name}/P1.luau`)
		local result = if isImage then Sculpt.image(name) else Sculpt.mesh(name)
		total += 1
		if not result or (isImage and not current.right) or (not isImage and (current.bad > 0 or current.faces == 0 or current.faces > 20000 or current.vertices ~= current.looks)) then
			table.insert(broken, name)
		end
		made[name] = true
		for _, file in fs.readDir("src/client/Models/" .. name) do
			if #fs.readFile(`src/client/Models/{name}/{file}`) >= 200000 then table.insert(broken, name .. " is too long for Studio") end
		end
	end
	check("every model decodes within engine limits", #broken == 0, if #broken > 0 then table.concat(broken, ", ") else `{total} models`)
	local missing = {}
	for _, file in { "assets/Map.rbxm", "assets/Hunter.rbxm" } do
		for _, d in roblox.deserializeModel(fs.readFile(file))[1]:GetDescendants() do
			local wanted = d:GetAttribute("Model") or d:GetAttribute("Image")
			if wanted and not made[wanted] then missing[wanted] = true end
		end
	end
	check("every model the map asks for exists", next(missing) == nil, next(missing) :: any)
end

print(`\n{passed} passed, {failed} failed`)
if failed > 0 then process.exit(1) end
