--[[
  CAT FACTORY ESCAPE  v2  (fwllis)  - top-down cam, kitten player, auto-run
  A speed obby in a cursed cat food factory. The Big Cat chases you.
  Put this Script in ServerScriptService, press Play.
  Everything (map, monster, UI) is built by this script when the game starts.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")

------------------------------------------------------------------
-- SETTINGS (tweak these to make it easier / harder)
------------------------------------------------------------------
local RUN_SPEED = 24          -- player run speed (default Roblox = 16)
local CAT_SPEED = 16          -- normal chase speed
local CAT_FINAL_SPEED = 22    -- chase speed in the final sprint
local CAT_CATCHUP_SPEED = 40  -- when the cat is far behind it rushes
local CAT_FAR = 70            -- "far behind" distance
local CAT_KILL_RANGE = 7      -- how close to its MOUTH = caught
local CAT_WARN_RANGE = 30     -- shows "it's right behind you"
local CAT_START_DELAY = 3     -- seconds before the cat starts chasing

Players.RespawnTime = 1

------------------------------------------------------------------
-- LOOK: dark, foggy, purple + red
------------------------------------------------------------------
Lighting.ClockTime = 0
Lighting.Brightness = 1
Lighting.Ambient = Color3.fromRGB(45, 32, 60)
Lighting.OutdoorAmbient = Color3.fromRGB(40, 28, 55)
Lighting.FogColor = Color3.fromRGB(18, 10, 26)
Lighting.FogStart = 25
Lighting.FogEnd = 170
Lighting.GlobalShadows = true
Lighting.EnvironmentDiffuseScale = 0.4
Lighting.EnvironmentSpecularScale = 0.6
for _, c in ipairs(Lighting:GetChildren()) do
	if c:IsA("PostEffect") or c:IsA("Atmosphere") or c:IsA("Sky") then c:Destroy() end
end
local atmo = Instance.new("Atmosphere")
atmo.Density = 0.42
atmo.Offset = 0.1
atmo.Color = Color3.fromRGB(70, 45, 95)
atmo.Decay = Color3.fromRGB(30, 15, 45)
atmo.Glare = 0
atmo.Haze = 2
atmo.Parent = Lighting
local bloom = Instance.new("BloomEffect")
bloom.Intensity = 0.7
bloom.Size = 30
bloom.Threshold = 1.4
bloom.Parent = Lighting
local cc = Instance.new("ColorCorrectionEffect")
cc.Contrast = 0.12
cc.Saturation = 0.08
cc.TintColor = Color3.fromRGB(240, 230, 255)
cc.Parent = Lighting

local C = {
	floor = Color3.fromRGB(48, 38, 66),
	wall = Color3.fromRGB(30, 22, 44),
	belt = Color3.fromRGB(70, 55, 95),
	crusher = Color3.fromRGB(150, 45, 40),
	can = Color3.fromRGB(200, 170, 230),
	yarn = Color3.fromRGB(190, 120, 255),
	tile = Color3.fromRGB(120, 200, 190),
	milk = Color3.fromRGB(150, 255, 120),
	cp = Color3.fromRGB(170, 110, 255),
	exit = Color3.fromRGB(90, 255, 150),
}

local old = workspace:FindFirstChild("CatFactory")
if old then old:Destroy() end
local map = Instance.new("Folder")
map.Name = "CatFactory"
map.Parent = workspace

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = props.Parent or map
	return p
end

local function floor(z1, z2)
	return part({
		Name = "Floor",
		Size = Vector3.new(26, 2, z2 - z1),
		CFrame = CFrame.new(0, -1, (z1 + z2) / 2),
		Color = C.floor,
		Material = Enum.Material.Concrete,
	})
end

local function sign(text, z, side, color)
	-- side = -1 left wall, 1 right wall
	local p = part({
		Name = "Sign",
		Size = Vector3.new(0.4, 6, 18),
		CFrame = CFrame.new(side * 12.8, 9, z),
		Color = Color3.fromRGB(15, 10, 20),
		CanCollide = false,
	})
	local sg = Instance.new("SurfaceGui")
	sg.Face = side < 0 and Enum.NormalId.Right or Enum.NormalId.Left
	sg.LightInfluence = 0
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = color or Color3.fromRGB(230, 200, 255)
	t.Text = text
	t.Parent = sg
	return p
end

------------------------------------------------------------------
-- KILL + HAZARDS
------------------------------------------------------------------
local function kill(model)
	local hum = model and model:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum.Health = 0
	end
end

local hazards = {}
local function hazard(p)
	table.insert(hazards, p)
	p.Touched:Connect(function(hit)
		kill(hit.Parent)
	end)
	return p
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.FilterDescendantsInstances = { map }

task.spawn(function()
	while true do
		task.wait(0.1)
		for _, h in ipairs(hazards) do
			if h.Parent then
				for _, hit in ipairs(workspace:GetPartsInPart(h, overlap)) do
					kill(hit.Parent)
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- FACTORY SHELL: walls, cursed milk below, lamps
------------------------------------------------------------------
local Z_START, Z_END = -60, 562
local LEN = Z_END - Z_START
local MID = (Z_START + Z_END) / 2

for _, side in ipairs({ -1, 1 }) do
	part({ Name = "Wall", Size = Vector3.new(2, 50, LEN), CFrame = CFrame.new(side * 14, 10, MID), Color = C.wall })
end
part({ Name = "BackWall", Size = Vector3.new(30, 50, 2), CFrame = CFrame.new(0, 10, Z_START - 1), Color = C.wall })

local milk = hazard(part({
	Name = "CursedMilk",
	Size = Vector3.new(30, 1, LEN + 10),
	CFrame = CFrame.new(0, -14, MID),
	Color = C.milk,
	Material = Enum.Material.Neon,
	Transparency = 0.15,
}))
milk.CanCollide = false

local lamps = {}
local i = 0
for z = Z_START + 20, Z_END, 36 do
	i += 1
	local side = (i % 2 == 0) and 1 or -1
	local red = (i % 3 == 0)
	local lamp = part({
		Name = "Lamp",
		Size = Vector3.new(1, 1.2, 5),
		CFrame = CFrame.new(side * 12.6, 16, z),
		Material = Enum.Material.Neon,
		Color = red and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(190, 130, 255),
		CanCollide = false,
	})
	local light = Instance.new("PointLight")
	light.Range = 34
	light.Brightness = 1.6
	light.Color = lamp.Color
	light.Shadows = true
	light.Parent = lamp
	table.insert(lamps, { part = lamp, light = light, color = lamp.Color })
end

task.spawn(function() -- creepy flicker
	while true do
		task.wait(math.random(3, 12) / 10)
		local l = lamps[math.random(1, #lamps)]
		for _ = 1, math.random(2, 5) do
			l.light.Enabled = false
			l.part.Color = Color3.fromRGB(30, 20, 40)
			task.wait(math.random(3, 12) / 100)
			l.light.Enabled = true
			l.part.Color = l.color
			task.wait(math.random(3, 15) / 100)
		end
	end
end)

------------------------------------------------------------------
-- CHECKPOINTS
------------------------------------------------------------------
local CHECKPOINTS = { 10, 137, 232, 325, 422, 497 }
local state = {} -- [player] = { cp, running, start, won, best }

local function cpCFrame(plr)
	local st = state[plr]
	local z = CHECKPOINTS[st and st.cp or 1]
	return CFrame.new(0, 4, z + 2)
end

local flash -- defined in UI section

for idx, z in ipairs(CHECKPOINTS) do
	local pad = part({
		Name = "Checkpoint" .. idx,
		Size = Vector3.new(22, 0.3, 4),
		CFrame = CFrame.new(0, 0.15, z),
		Color = C.cp,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	pad.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		local st = plr and state[plr]
		if st and idx > st.cp then
			st.cp = idx
			flash(plr, "✅ checkpoint " .. idx - 1 .. "/" .. #CHECKPOINTS - 1, 1.2)
		end
	end)
end

local spawn = Instance.new("SpawnLocation")
spawn.Anchored = true
spawn.Size = Vector3.new(8, 1, 8)
spawn.CFrame = CFrame.new(0, 0.5, 20)
spawn.Transparency = 1
spawn.CanCollide = false
spawn.Neutral = true
spawn.Parent = map
local decal = spawn:FindFirstChildOfClass("Decal")
if decal then decal:Destroy() end

------------------------------------------------------------------
-- 0. START ROOM
------------------------------------------------------------------
floor(Z_START, 40)
do
	local p = part({
		Name = "StartSign",
		Size = Vector3.new(24, 12, 0.4),
		CFrame = CFrame.new(0, 12, Z_START + 0.3),
		Color = Color3.fromRGB(15, 10, 20),
		CanCollide = false,
	})
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.LightInfluence = 0
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(230, 200, 255)
	t.Text = "PURRFECT KIBBLE CO. 🐟\n(closed forever)\n\nsomething big still lives here..."
	t.Parent = sg
end
sign("RUN ➜", 30, 1, Color3.fromRGB(255, 120, 120))

------------------------------------------------------------------
-- 1. CONVEYOR BELTS (they push you back!)  z 40 → 124
------------------------------------------------------------------
sign("🐟 CONVEYOR BELTS", 50, -1)
for b = 0, 4 do
	local zs = 40 + b * 18
	local belt = part({
		Name = "Belt",
		Size = Vector3.new(26, 2, 12),
		CFrame = CFrame.new(0, -1, zs + 6),
		Color = C.belt,
		Material = Enum.Material.Fabric,
	})
	belt.AssemblyLinearVelocity = Vector3.new(0, 0, -8)
	-- stripes so you can see it is a belt
	for s = 0, 2 do
		part({
			Name = "Stripe",
			Size = Vector3.new(26, 0.1, 1),
			CFrame = CFrame.new(0, 0.05, zs + 2 + s * 4),
			Color = Color3.fromRGB(255, 200, 90),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Transparency = 0.4,
		})
	end
end
floor(130, 145) -- pad A (checkpoint 2)

------------------------------------------------------------------
-- 2. KIBBLE CRUSHERS  z 145 → 225
------------------------------------------------------------------
floor(145, 240)
sign("⚠️ KIBBLE CRUSHERS", 150, 1, Color3.fromRGB(255, 140, 120))
for k, z in ipairs({ 162, 179, 196, 213 }) do
	local up = CFrame.new(0, 13, z)
	local down = CFrame.new(0, 4, z)
	local crusher = hazard(part({
		Name = "Crusher",
		Size = Vector3.new(26, 8, 8),
		CFrame = up,
		Color = C.crusher,
		Material = Enum.Material.Metal,
	}))
	task.spawn(function()
		task.wait(k * 0.55)
		while true do
			TweenService:Create(crusher, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = down }):Play()
			task.wait(0.6)
			TweenService:Create(crusher, TweenInfo.new(1.0, Enum.EasingStyle.Sine), { CFrame = up }):Play()
			task.wait(2.1)
		end
	end)
end

------------------------------------------------------------------
-- 3. CAT FOOD CANS over CURSED MILK  z 240 → 316
------------------------------------------------------------------
sign("🥫 DON'T TOUCH THE MILK", 236, -1, C.milk)
local cans = {
	{ z = 248, x = -4, y = 0, move = false },
	{ z = 260, x = 4, y = 1, move = false },
	{ z = 272, x = 0, y = 0, move = true },
	{ z = 284, x = -5, y = 1.5, move = false },
	{ z = 296, x = 0, y = 0.5, move = true },
	{ z = 308, x = 5, y = 0, move = false },
}
for _, c in ipairs(cans) do
	local cf = CFrame.new(c.x, -1 + c.y, c.z) * CFrame.Angles(0, 0, math.rad(90))
	local can = part({
		Name = "Can",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, 10, 10),
		CFrame = cf,
		Color = C.can,
	})
	if c.move then
		can.CFrame = cf - Vector3.new(5, 0, 0)
		TweenService:Create(
			can,
			TweenInfo.new(2.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ CFrame = cf + Vector3.new(5, 0, 0) }
		):Play()
	end
end

------------------------------------------------------------------
-- 4. YARN SWEEPERS (jump over the spinning bars)  z 316 → 430
------------------------------------------------------------------
floor(316, 430)
sign("🧶 YARN SWEEPERS", 340, 1, C.yarn)
local spinners = {}
for _, s in ipairs({ { z = 358, speed = 1.6 }, { z = 393, speed = -2.1 } }) do
	part({
		Name = "YarnPillar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(5, 4, 4),
		CFrame = CFrame.new(0, 2.5, s.z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = C.yarn,
		Material = Enum.Material.Fabric,
	})
	local bar = hazard(part({
		Name = "YarnBar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(24, 1.4, 1.4),
		CFrame = CFrame.new(0, 1.4, s.z),
		Color = C.yarn,
		Material = Enum.Material.Neon,
	}))
	table.insert(spinners, { bar = bar, z = s.z, speed = s.speed })
end
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, s in ipairs(spinners) do
		s.bar.CFrame = CFrame.new(0, 1.4, s.z) * CFrame.Angles(0, t * s.speed, 0)
	end
end)

------------------------------------------------------------------
-- 5. VANISHING TILES (keep moving!)  z 430 → 490
------------------------------------------------------------------
sign("💨 TILES VANISH", 432, -1, C.tile)
for row = 0, 7 do
	for _, x in ipairs({ -8, 0, 8 }) do
		local tile = part({
			Name = "Tile",
			Size = Vector3.new(7, 1, 6),
			CFrame = CFrame.new(x, -0.5, 434 + row * 7),
			Color = C.tile,
			Material = Enum.Material.Glass,
		})
		local busy = false
		tile.Touched:Connect(function(hit)
			if busy or not hit.Parent:FindFirstChildOfClass("Humanoid") then return end
			busy = true
			tile.Color = Color3.fromRGB(255, 90, 90)
			task.wait(0.6)
			tile.Transparency = 1
			tile.CanCollide = false
			task.wait(2.5)
			tile.Transparency = 0
			tile.CanCollide = true
			tile.Color = C.tile
			busy = false
		end)
	end
end

------------------------------------------------------------------
-- 6. FINAL SPRINT + EXIT  z 490 → 562
------------------------------------------------------------------
floor(490, Z_END)
sign("🏃 FINAL SPRINT!!", 505, 1, Color3.fromRGB(255, 120, 120))
local exit = part({
	Name = "Exit",
	Size = Vector3.new(26, 22, 2),
	CFrame = CFrame.new(0, 11, Z_END - 1),
	Color = C.exit,
	Material = Enum.Material.Neon,
})
do
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.Parent = exit
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(20, 60, 30)
	t.Text = "EXIT"
	t.Parent = sg
end

------------------------------------------------------------------
-- THE BIG CAT (monster) v2: smooth fluffy shape, walking legs, swaying tail
------------------------------------------------------------------
local cat = Instance.new("Model")
cat.Name = "TheBigCat"
local FUR = Color3.fromRGB(22, 15, 30)
local catBits = {} -- { part, offset, kind, phase }
local function bit(kind, props, offset, phase)
	props.Parent = cat
	props.CanCollide = false
	props.CanQuery = false
	props.CastShadow = true
	props.Material = props.Material or Enum.Material.SmoothPlastic
	props.Color = props.Color or FUR
	props.CFrame = offset
	local p = part(props)
	table.insert(catBits, { part = p, offset = offset, kind = kind, phase = phase or 0 })
	return p
end
local BALL = Enum.PartType.Ball
-- body (3 overlapping balls = smooth long body). Forward = -Z, ground = y 0
bit("body", { Shape = BALL, Size = Vector3.new(12, 12, 12) }, CFrame.new(0, 9, -3))
bit("body", { Shape = BALL, Size = Vector3.new(13, 12, 13) }, CFrame.new(0, 8.5, 3))
bit("body", { Shape = BALL, Size = Vector3.new(11, 11, 11) }, CFrame.new(0, 9, 8))
-- legs + paws
for i, l in ipairs({ { -3.8, -5 }, { 3.8, -5 }, { -3.8, 8 }, { 3.8, 8 } }) do
	local ph = (i == 1 or i == 4) and 0 or math.pi
	bit("leg", { Shape = Enum.PartType.Cylinder, Size = Vector3.new(7, 3, 3) },
		CFrame.new(l[1], 4, l[2]) * CFrame.Angles(0, 0, math.rad(90)), ph)
	bit("leg", { Shape = BALL, Size = Vector3.new(3.8, 3.8, 3.8) }, CFrame.new(l[1], 1.2, l[2] - 0.6), ph)
end
-- head
bit("head", { Shape = BALL, Size = Vector3.new(10, 10, 10) }, CFrame.new(0, 15, -9))
for _, sx in ipairs({ -1, 1 }) do
	bit("head", { Shape = BALL, Size = Vector3.new(5.5, 5.5, 5.5) }, CFrame.new(sx * 2.6, 13, -11.6)) -- fluffy cheeks
	bit("head", { Size = Vector3.new(3.4, 4.4, 1.2) },
		CFrame.new(sx * 3.2, 20.2, -9) * CFrame.Angles(0, 0, math.rad(-sx * 18)) * CFrame.Angles(0, 0, math.rad(45)))
	bit("head", { Size = Vector3.new(2, 2.6, 0.3), Color = Color3.fromRGB(90, 40, 110) },
		CFrame.new(sx * 3.2, 20, -9.65) * CFrame.Angles(0, 0, math.rad(-sx * 18)) * CFrame.Angles(0, 0, math.rad(45)))
	local eye = bit("head", { Shape = BALL, Size = Vector3.new(3.2, 3.2, 3.2), Color = Color3.fromRGB(255, 190, 40), Material = Enum.Material.Neon },
		CFrame.new(sx * 2.3, 16.2, -13.1))
	bit("head", { Size = Vector3.new(0.5, 2.6, 0.3), Color = Color3.fromRGB(0, 0, 0) }, CFrame.new(sx * 2.3, 16.2, -14.65)) -- slit pupil
	if sx == 1 then
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 160, 40)
		glow.Range = 26
		glow.Brightness = 2.5
		glow.Parent = eye
	end
	for w = -1, 1 do
		bit("head", { Size = Vector3.new(6, 0.15, 0.15), Color = Color3.fromRGB(200, 195, 215) },
			CFrame.new(sx * 6, 13 + w * 0.6, -13.4) * CFrame.Angles(0, 0, math.rad(sx * w * 12)))
	end
end
-- open mouth + teeth
bit("head", { Size = Vector3.new(4.2, 1.8, 0.6), Color = Color3.fromRGB(60, 5, 15) }, CFrame.new(0, 11.6, -13.9))
for t = -2, 2 do
	bit("head", { Size = Vector3.new(0.55, 0.9, 0.3), Color = Color3.fromRGB(245, 240, 235) },
		CFrame.new(t * 0.8, 12.3, -14.25) * CFrame.Angles(0, 0, math.rad(45)))
end
-- tail (5 balls that sway)
for k = 1, 6 do
	bit("tail", { Shape = BALL, Size = Vector3.new(2.6, 2.6, 2.6) }, CFrame.new(0, 9 + k * 1.7, 12 + k * 1.1), k * 0.45)
end
cat.Parent = map

local CAT_Y = 0
local catPos = Vector3.new(0, CAT_Y, -45)
local catDir = Vector3.new(0, 0, 1)
local catPause = 0
local catMoving = false

local function drawCat()
	local t = os.clock()
	local bob = catMoving and math.abs(math.sin(t * 9)) * 0.8 or math.sin(t * 2) * 0.3
	local root = CFrame.lookAt(catPos, catPos + catDir) + Vector3.new(0, bob, 0)
	for _, b in ipairs(catBits) do
		local extra = CFrame.identity
		if b.kind == "leg" and catMoving then
			extra = CFrame.new(0, math.max(0, math.sin(t * 9 + b.phase)) * 1.6, -math.cos(t * 9 + b.phase) * 1.2)
		elseif b.kind == "head" then
			extra = CFrame.new(0, math.sin(t * 4.5) * 0.35, 0)
		elseif b.kind == "tail" then
			extra = CFrame.new(math.sin(t * 3 + b.phase) * b.phase * 1.4, 0, 0)
		end
		b.part.CFrame = root * extra * b.offset
	end
end
drawCat()

------------------------------------------------------------------
-- UI (top message, timer, warning)
------------------------------------------------------------------
do
	local gui = Instance.new("ScreenGui")
	gui.Name = "FactoryGui"
	gui.ResetOnSpawn = false
	local function label(name, pos, size, color)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Position = pos
		t.Size = size
		t.BackgroundTransparency = 1
		t.Font = Enum.Font.FredokaOne
		t.TextScaled = true
		t.TextColor3 = color
		t.TextStrokeTransparency = 0.3
		t.Text = ""
		t.Parent = gui
	end
	label("Msg", UDim2.fromScale(0.5, 0.2), UDim2.fromScale(0.8, 0.09), Color3.fromRGB(240, 215, 255))
	label("Timer", UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.3, 0.05), Color3.fromRGB(255, 255, 255))
	label("Warn", UDim2.fromScale(0.5, 0.82), UDim2.fromScale(0.7, 0.07), Color3.fromRGB(255, 60, 60))
	gui.Parent = StarterGui
end

local function setText(plr, name, text)
	local pg = plr:FindFirstChild("PlayerGui")
	local gui = pg and pg:FindFirstChild("FactoryGui")
	local l = gui and gui:FindFirstChild(name)
	if l then l.Text = text end
end

local flashId = {}
flash = function(plr, text, secs)
	flashId[plr] = (flashId[plr] or 0) + 1
	local id = flashId[plr]
	setText(plr, "Msg", text)
	task.delay(secs, function()
		if flashId[plr] == id then setText(plr, "Msg", "") end
	end)
end

local function fmt(t)
	return string.format("%d:%04.1f", math.floor(t / 60), t % 60)
end

------------------------------------------------------------------
-- PLAYERS
------------------------------------------------------------------
local KITTEN = Color3.fromRGB(205, 185, 240)
local function addKitten(char)
	local hrp = char:WaitForChild("HumanoidRootPart")
	local S = 1.5
	local base = Vector3.new(0, -3, 0) -- ground under the root part
	local function k(props, pos, rot)
		local p = Instance.new("Part")
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = Enum.Material.SmoothPlastic
		p.Color = KITTEN
		p.Shape = props.Shape or Enum.PartType.Block
		p.Size = props.Size * S
		if props.Color then p.Color = props.Color end
		if props.Material then p.Material = props.Material end
		p.Name = "Kitten"
		local scaled = (pos - base) * S + base
		p.CFrame = hrp.CFrame * CFrame.new(scaled) * (rot or CFrame.identity)
		local w = Instance.new("WeldConstraint")
		w.Part0 = hrp
		w.Part1 = p
		w.Parent = p
		p.Parent = char
	end
	local BALL = Enum.PartType.Ball
	k({ Shape = BALL, Size = Vector3.new(2.4, 2.4, 2.4) }, Vector3.new(0, -1.6, 0.5))
	k({ Shape = BALL, Size = Vector3.new(2.3, 2.3, 2.3) }, Vector3.new(0, -0.5, -0.9))
	for _, sx in ipairs({ -1, 1 }) do
		k({ Size = Vector3.new(0.75, 0.75, 0.25) }, Vector3.new(sx * 0.6, 0.55, -0.9), CFrame.Angles(0, 0, math.rad(45)))
		k({ Shape = BALL, Size = Vector3.new(0.42, 0.42, 0.42), Color = Color3.fromRGB(25, 20, 35) }, Vector3.new(sx * 0.45, -0.35, -1.95))
		k({ Shape = BALL, Size = Vector3.new(0.4, 0.4, 0.4), Color = Color3.fromRGB(255, 160, 190) }, Vector3.new(sx * 0.78, -0.75, -1.8)) -- blush
		for _, pz in ipairs({ -0.4, 1.2 }) do
			k({ Shape = BALL, Size = Vector3.new(0.75, 0.75, 0.75), Color = Color3.fromRGB(240, 235, 250) }, Vector3.new(sx * 0.65, -2.62, pz))
		end
	end
	k({ Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.8, 0.45, 0.45) }, Vector3.new(0, -0.9, 2.1), CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(-50)))
end

local function hideRobloxBody(char)
	local function hide(d)
		if d:IsA("Accessory") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			task.defer(function() d:Destroy() end)
		elseif d:IsA("BasePart") and d.Name ~= "Kitten" then
			d.Transparency = 1
		elseif d:IsA("Decal") then
			d.Transparency = 1
		end
	end
	for _, d in ipairs(char:GetDescendants()) do hide(d) end
	char.DescendantAdded:Connect(hide)
end

local function onCharacter(plr, char)
	local hum = char:WaitForChild("Humanoid")
	hum.WalkSpeed = RUN_SPEED
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hideRobloxBody(char)
	addKitten(char)
	local hrp = char:WaitForChild("HumanoidRootPart")
	task.wait()
	if hrp.Parent then char:PivotTo(cpCFrame(plr)) end
	local st = state[plr]
	if st and st.cp == 1 and not st.start then
		flash(plr, "🐾 A / D = steer   ·   SPACE = jump   ·   S = stop", 4)
	end
end

local function onPlayer(plr)
	state[plr] = { cp = 1, running = false, start = nil, won = false, best = nil }
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local best = Instance.new("StringValue")
	best.Name = "Best"
	best.Value = "-"
	best.Parent = ls
	ls.Parent = plr
	plr.CharacterAdded:Connect(function(char) onCharacter(plr, char) end)
	if plr.Character then task.spawn(onCharacter, plr, plr.Character) end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do onPlayer(p) end
Players.PlayerRemoving:Connect(function(p) state[p] = nil end)

exit.Touched:Connect(function(hit)
	local plr = Players:GetPlayerFromCharacter(hit.Parent)
	local st = plr and state[plr]
	if not st or st.won or not st.start then return end
	st.won = true
	st.running = false
	local t = os.clock() - st.start
	local newBest = (not st.best) or t < st.best
	if newBest then
		st.best = t
		plr.leaderstats.Best.Value = fmt(t)
	end
	flash(plr, "🏆 YOU ESCAPED!  " .. fmt(t) .. (newBest and "  (new best!)" or ""), 4.5)
	task.delay(5, function()
		if not state[plr] then return end
		st.cp, st.start, st.won = 1, nil, false
		catPos = Vector3.new(0, CAT_Y, -45)
		catDir = Vector3.new(0, 0, 1)
		if plr.Character then plr.Character:PivotTo(cpCFrame(plr)) end
	end)
end)

------------------------------------------------------------------
-- GAME LOOP: who is running, timer, warnings
------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(0.1)
		for plr, st in pairs(state) do
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and not st.won then
				if hrp.Position.Z > 40 then
					if not st.running then
						st.running = true
						if not st.start then
							st.start = os.clock()
							flash(plr, "🐱 THE BIG CAT WOKE UP... RUN!!", 2.5)
						end
					end
				else
					st.running = false
				end
				local flat = Vector3.new(hrp.Position.X - catPos.X, 0, hrp.Position.Z - catPos.Z).Magnitude
				setText(plr, "Warn", (st.running and flat < CAT_WARN_RANGE) and "⚠️ IT'S RIGHT BEHIND YOU ⚠️" or "")
			end
			setText(plr, "Timer", st.start and ("⏱ " .. fmt(os.clock() - st.start)) or "⏱ 0:00.0")
		end
	end
end)

------------------------------------------------------------------
-- CAT AI: chase the closest runner, catch = respawn at checkpoint
------------------------------------------------------------------
RunService.Heartbeat:Connect(function(dt)
	if catPause > 0 then
		catPause -= dt
		catMoving = false
		drawCat()
		return
	end

	local target, targetPlr, best
	for plr, st in pairs(state) do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if st.running and st.start and os.clock() - st.start > CAT_START_DELAY and hrp and hum and hum.Health > 0 then
			local d = (hrp.Position - catPos).Magnitude
			if not best or d < best then
				target, targetPlr, best = hrp, plr, d
			end
		end
	end

	local goal, speed
	if target then
		goal = Vector3.new(target.Position.X, CAT_Y, target.Position.Z)
		local flat = (goal - catPos).Magnitude
		if flat > CAT_FAR then
			speed = CAT_CATCHUP_SPEED
		elseif target.Position.Z > 490 then
			speed = CAT_FINAL_SPEED
		else
			speed = CAT_SPEED
		end
		local mouth = catPos + catDir * 13
		local toMouth = Vector3.new(target.Position.X - mouth.X, 0, target.Position.Z - mouth.Z).Magnitude
		if (toMouth < CAT_KILL_RANGE or flat < CAT_KILL_RANGE) and target.Position.Y > -6 then
			kill(target.Parent)
			flash(targetPlr, "😾 THE BIG CAT GOT YOU", 2)
			catPause = 3
			local plr = targetPlr
			task.delay(1.2, function()
				local st = state[plr]
				local z = CHECKPOINTS[st and st.cp or 1]
				catPos = Vector3.new(0, CAT_Y, z - 55)
				catDir = Vector3.new(0, 0, 1)
			end)
			return
		end
		-- stop a bit behind so the mouth (not the body) reaches you
		goal = goal - (goal - catPos).Unit * 8
	else
		goal = Vector3.new(0, CAT_Y, -45)
		speed = 10
	end

	local delta = goal - catPos
	local dist = delta.Magnitude
	if dist > 0.5 then
		local dir = delta.Unit
		catPos += dir * math.min(speed * dt, dist)
		catDir = catDir:Lerp(dir, math.min(1, dt * 6)).Unit
		catMoving = true
	else
		catMoving = false
	end
	drawCat()
end)

print("🐱 Cat Factory Escape v2 loaded. Run!")
