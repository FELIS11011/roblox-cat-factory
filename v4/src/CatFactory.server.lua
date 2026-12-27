--[[
  CAT FACTORY ESCAPE  v4  (fwllis)
  Abandoned PLUSH TOY factory. Felt everywhere, pastel, but still creepy.
  The Big Cat (a giant plush with glowing red button eyes) chases you.
  Put this Script in ServerScriptService, press Play.
  Everything (map, monster, fish, UI, save data) is built by this script.

  v4 new:
  - plush look: Fabric (felt) material, pastel palette, button rivets,
    white running stitches on big pieces, torn seams with stuffing,
    abandoned half-sewn toys, red lamps
  - obstacles re-themed: fabric conveyors, stuffing presses, spools over
    a loose-stuffing pit (spools now CARRY you when they move), yarn
    sweepers, unravelling felt tiles
  - kitten + Big Cat = chubby plushies (felt balls + seams + button eyes)
  - chase: cat slows a bit after repeated deaths at one checkpoint,
    caught = 1 s button-eye jumpscare (client), purr + red edges (client)
  - 🐟 fish pickups, spend them in the cat picker, saved with DataStore
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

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
local CAT_TIRED_STEP = 0.1    -- cat gets 10% slower per extra death at one checkpoint
local CAT_TIRED_MAX = 0.3     -- ...but never more than 30% slower
local FISH_RANGE = 3.6        -- how close to grab a fish
local SAVE_KEY = "CatFactoryV4"

Players.RespawnTime = 1

------------------------------------------------------------------
-- PALETTE (mixed pastel felt + navy, never just purple)
------------------------------------------------------------------
local P = {
	cream = Color3.fromRGB(252, 244, 236),
	lav = Color3.fromRGB(232, 216, 241),
	blue = Color3.fromRGB(215, 228, 245),
	peach = Color3.fromRGB(252, 219, 199),
	butter = Color3.fromRGB(251, 234, 185),
	navy = Color3.fromRGB(34, 36, 58),
	stitch = Color3.fromRGB(255, 255, 255),
	stuffing = Color3.fromRGB(250, 248, 244),
	pink = Color3.fromRGB(255, 150, 200),
	red = Color3.fromRGB(255, 45, 45),
	mint = Color3.fromRGB(190, 236, 212),
}
local FELT = Enum.Material.Sand -- v4b: soft fine grain reads as felt (Roblox Fabric looked like grey carpet)

------------------------------------------------------------------
-- LOOK: dim, foggy, red lamps
------------------------------------------------------------------
-- v4b: soft, bright pastel light (v4 was too dark = "ugly")
Lighting.ClockTime = 13.5
Lighting.GeographicLatitude = 30
Lighting.Brightness = 2
Lighting.Ambient = Color3.fromRGB(176, 166, 190)
Lighting.OutdoorAmbient = Color3.fromRGB(196, 186, 206)
Lighting.ExposureCompensation = 0.2
Lighting.FogColor = Color3.fromRGB(236, 224, 240)
Lighting.FogStart = 90
Lighting.FogEnd = 320
Lighting.GlobalShadows = true
Lighting.EnvironmentDiffuseScale = 0.8
Lighting.EnvironmentSpecularScale = 0.2
for _, c in ipairs(Lighting:GetChildren()) do
	if c:IsA("PostEffect") or c:IsA("Atmosphere") or c:IsA("Sky") then c:Destroy() end
end
-- (no Atmosphere: it turned every floor black in the top-down cam; plain fog instead)
local bloom = Instance.new("BloomEffect")
bloom.Intensity = 0.25
bloom.Size = 24
bloom.Threshold = 1.6
bloom.Parent = Lighting
local cc = Instance.new("ColorCorrectionEffect")
cc.Contrast = 0.04
cc.Saturation = 0.08
cc.Brightness = 0.02
cc.TintColor = Color3.fromRGB(255, 248, 244)
cc.Parent = Lighting

local old = workspace:FindFirstChild("CatFactory")
if old then old:Destroy() end
local map = Instance.new("Folder")
map.Name = "CatFactory"
map.Parent = workspace
local decor = Instance.new("Folder") -- stitches, buttons, stuffing (no collisions)
decor.Name = "Decor"
decor.Parent = map

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = FELT
	for k, v in pairs(props) do
		if k ~= "Parent" then
			(p :: any)[k] = v
		end
	end
	p.Parent = props.Parent or map
	return p
end

-- decoration part: never collides, never blocks touches/raycasts
local function deco(props)
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = props.Parent or decor
	return part(props)
end

-- glue a decoration onto a moving part (it follows the part)
local function glue(p, to)
	p.Anchored = false
	p.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = p
	w.Parent = p
	return p
end

-- white running stitches from a to b (dash, gap, dash...)
local function stitchLine(a, b, step, thick, color, parent)
	step = step or 3
	thick = thick or 0.14
	local dir = b - a
	local len = dir.Magnitude
	if len < 0.01 then return {} end
	local n = math.max(1, math.floor(len / step))
	local unit = dir.Unit
	local up = math.abs(unit.Y) > 0.9 and Vector3.xAxis or Vector3.yAxis
	local made = {}
	for i = 0, n - 1 do
		local c = a + unit * ((i + 0.5) * len / n)
		table.insert(made, deco({
			Name = "Stitch",
			Size = Vector3.new(len / n * 0.55, thick, thick),
			CFrame = CFrame.lookAt(c, c + unit, up) * CFrame.Angles(0, math.rad(90), 0),
			Color = color or P.stitch,
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		}))
	end
	return made
end

-- CFrame whose X axis points along `normal` (for cylinders = buttons / discs)
local function faceCF(pos, normal)
	local up = math.abs(normal.Y) > 0.9 and Vector3.zAxis or Vector3.yAxis
	return CFrame.lookAt(pos, pos + normal, up) * CFrame.Angles(0, math.rad(90), 0)
end

-- sewing button: disc + 4 holes. Returns all parts.
local function button(pos, normal, d, color, parent)
	local cf = faceCF(pos, normal)
	local made = {}
	table.insert(made, deco({
		Name = "Button",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(d * 0.18, d, d),
		CFrame = cf,
		Color = color,
		Material = Enum.Material.SmoothPlastic,
		Parent = parent,
	}))
	local h = d * 0.16
	for _, o in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		table.insert(made, deco({
			Name = "ButtonHole",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(d * 0.14, d * 0.14, d * 0.14),
			CFrame = cf * CFrame.new(d * 0.07, o[1] * h, o[2] * h),
			Color = P.navy,
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		}))
	end
	return made
end

-- puff of loose stuffing (few white balls)
local function stuffing(pos, size, count, parent)
	local made = {}
	for i = 1, count do
		local r = size * (0.6 + ((i * 37) % 10) / 20)
		local off = Vector3.new(math.sin(i * 2.4) * size * 0.45, math.cos(i * 1.7) * size * 0.3, math.cos(i * 2.4) * size * 0.45)
		table.insert(made, deco({
			Name = "Stuffing",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(r, r, r),
			CFrame = CFrame.new(pos + off),
			Color = P.stuffing,
			Parent = parent,
		}))
	end
	return made
end

local function floor(z1, z2, color)
	local f = part({
		Name = "Floor",
		Size = Vector3.new(26, 2, z2 - z1),
		CFrame = CFrame.new(0, -1, (z1 + z2) / 2),
		Color = color or P.cream,
	})
	for _, x in ipairs({ -11.8, 11.8 }) do
		stitchLine(Vector3.new(x, 0.05, z1 + 0.5), Vector3.new(x, 0.05, z2 - 0.5), 3)
	end
	return f
end

local function sign(text, z, side, color)
	-- side = -1 left wall, 1 right wall
	local p = part({
		Name = "Sign",
		Size = Vector3.new(0.4, 6, 18),
		CFrame = CFrame.new(side * 12.8, 9, z),
		Color = color or P.cream, -- v4b: pastel felt sign, navy text
		CanCollide = false,
	})
	local inner = side * 12.55
	stitchLine(Vector3.new(inner, 11.6, z - 8.4), Vector3.new(inner, 11.6, z + 8.4), 1.5, 0.12)
	stitchLine(Vector3.new(inner, 6.4, z - 8.4), Vector3.new(inner, 6.4, z + 8.4), 1.5, 0.12)
	local sg = Instance.new("SurfaceGui")
	sg.Face = side < 0 and Enum.NormalId.Right or Enum.NormalId.Left
	sg.LightInfluence = 0
	sg.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = P.navy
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
-- FACTORY SHELL: felt walls, loose-stuffing pit below, lamps
------------------------------------------------------------------
local Z_START, Z_END = -60, 562
local LEN = Z_END - Z_START
local MID = (Z_START + Z_END) / 2

for _, side in ipairs({ -1, 1 }) do
	part({ Name = "Wall", Size = Vector3.new(2, 50, LEN), CFrame = CFrame.new(side * 14, 10, MID), Color = P.lav })
	-- peach felt skirting band + powder blue upper band
	part({ Name = "WallBand", Size = Vector3.new(0.3, 3, LEN), CFrame = CFrame.new(side * 12.9, 1.5, MID), Color = P.peach, CanCollide = false })
	part({ Name = "WallBand", Size = Vector3.new(0.3, 5, LEN), CFrame = CFrame.new(side * 12.9, 19, MID), Color = P.blue, CanCollide = false })
	-- running stitches on the big wall
	local x = side * 12.7
	stitchLine(Vector3.new(x, 3.3, Z_START + 1), Vector3.new(x, 3.3, Z_END - 1), 3)
	stitchLine(Vector3.new(x, 16.3, Z_START + 1), Vector3.new(x, 16.3, Z_END - 1), 3)
end
part({ Name = "BackWall", Size = Vector3.new(30, 50, 2), CFrame = CFrame.new(0, 10, Z_START - 1), Color = P.lav })

-- torn seams on the walls with stuffing bursting out (creepy)
for n, z in ipairs({ -20, 90, 150, 245, 350, 440, 520 }) do
	local side = (n % 2 == 0) and 1 or -1
	local x = side * 12.85
	deco({
		Name = "TornSeam",
		Size = Vector3.new(0.2, 5.5, 1.2),
		CFrame = CFrame.new(x, 8, z) * CFrame.Angles(math.rad(18 * side), 0, 0),
		Color = Color3.fromRGB(110, 92, 130), -- v4c: soft plum slit (pure black looked like a glitch)
	})
	stuffing(Vector3.new(x - side * 0.6, 8, z), 1.6, 5)
	-- dangling loose stitches
	stitchLine(Vector3.new(x - side * 0.1, 10.8, z - 1.2), Vector3.new(x - side * 0.1, 5.2, z + 1.2), 0.8, 0.12)
end

local pit = hazard(part({
	Name = "LooseStuffingPit",
	Size = Vector3.new(30, 1, LEN + 10),
	CFrame = CFrame.new(0, -14, MID),
	Color = P.stuffing,
	Transparency = 0,
}))
pit.CanCollide = false

-- fluffy stuffing clumps you can see in the pit (decor only, deadly pit is below)
local function pitClumps(z1, z2)
	local count = math.floor((z2 - z1) / 3)
	for i = 1, count do
		local r = 3 + ((i * 53) % 30) / 10
		local x = -11 + ((i * 71) % 220) / 10
		local z = z1 + (z2 - z1) * ((i * 37) % 100) / 100
		deco({
			Name = "StuffingClump",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(r, r, r),
			CFrame = CFrame.new(x, -12.5 + ((i * 13) % 10) / 10, z),
			Color = (i % 4 == 0) and Color3.fromRGB(238, 232, 226) or P.stuffing,
		})
	end
end

local lamps = {}
local li = 0
for z = Z_START + 20, Z_END, 36 do
	li += 1
	local side = (li % 2 == 0) and 1 or -1
	local red = (z > 470) and (li % 2 == 0) -- v4c: soft + warm everywhere, creepy red only in the final sprint (Big Cat zone)
	part({
		Name = "LampShade",
		Size = Vector3.new(1.6, 1.4, 6),
		CFrame = CFrame.new(side * 12.3, 16.9, z),
		Color = P.peach,
		CanCollide = false,
	})
	local lamp = part({
		Name = "Lamp",
		Size = Vector3.new(1, 1, 5),
		CFrame = CFrame.new(side * 12.0, 16, z),
		Material = Enum.Material.SmoothPlastic,
		Color = red and P.red or Color3.fromRGB(255, 226, 190),
		CanCollide = false,
	})
	local light = Instance.new("PointLight")
	light.Range = red and 30 or 26
	light.Brightness = red and 2 or 1.2
	light.Color = lamp.Color
	light.Shadows = true
	light.Parent = lamp
	table.insert(lamps, { part = lamp, light = light, color = lamp.Color })
end

task.spawn(function() -- gentle flicker, rare (v4b)
	while true do
		task.wait(math.random(40, 90) / 10)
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
-- ABANDONED HALF-SEWN TOYS (decor, sitting by the walls)
------------------------------------------------------------------
local PROPS = game:GetService("ServerStorage"):FindFirstChild("Plush")
-- v4c: place a generated plush prop (MeshPart) as decoration, facing the corridor/camera
local function plushProp(name, pos, scale, faceTo)
	local src = PROPS and PROPS:FindFirstChild(name)
	if not src then return nil end
	local m = src:Clone()
	m.Size = src.Size * scale
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CanTouch = false
	m.CastShadow = true
	local at = pos + Vector3.new(0, m.Size.Y / 2, 0)
	local look = faceTo or Vector3.new(0, at.Y, pos.Z - 14)
	m.CFrame = CFrame.lookAt(at, Vector3.new(look.X, at.Y, look.Z))
	m.Parent = decor
	return m
end

local function halfSewnToy(pos, color, rotY, missingEye)
	if plushProp("Bunny", pos, 1.15) then -- v4c: real abandoned plush bunny
		stuffing(pos + Vector3.new(pos.X > 0 and -1.6 or 1.6, 0.6, -1.2), 0.9, 3)
		return
	end
	local root = CFrame.new(pos) * CFrame.Angles(0, math.rad(rotY), math.rad(12))
	local function at(x, y, z) return root * CFrame.new(x, y, z) end
	deco({ Name = "Toy", Shape = Enum.PartType.Ball, Size = Vector3.new(3, 3, 3), CFrame = at(0, 1.4, 0), Color = color })
	deco({ Name = "Toy", Shape = Enum.PartType.Ball, Size = Vector3.new(2.6, 2.6, 2.6), CFrame = at(0, 3.6, -0.2), Color = color })
	deco({ Name = "Toy", Shape = Enum.PartType.Ball, Size = Vector3.new(1.1, 1.1, 1.1), CFrame = at(-0.7, 5, -0.2), Color = color }) -- one ear only
	stuffing(at(0.75, 4.9, -0.2).Position, 0.8, 3) -- other ear torn off
	button(at(-0.5, 3.8, -1.4).Position, (root.LookVector * 1), 0.6, P.navy) -- one button eye
	if not missingEye then
		button(at(0.5, 3.8, -1.4).Position, (root.LookVector * 1), 0.6, P.navy)
	end
	stuffing(at(0.9, 1.6, -1).Position, 0.9, 3) -- open belly seam
	stitchLine(at(-1.3, 2.5, -0.6).Position, at(1.3, 2.5, -0.6).Position, 0.5, 0.1)
end
halfSewnToy(Vector3.new(-10, 0, -40), P.peach, 25, true)
halfSewnToy(Vector3.new(10, 0, -30), P.blue, -30, false)
halfSewnToy(Vector3.new(-10.5, 0, 134), P.butter, 15, true)
halfSewnToy(Vector3.new(10.5, 0, 420), P.mint, -20, false)
halfSewnToy(Vector3.new(-10.5, 0, 548), P.lav, 35, true)
halfSewnToy(Vector3.new(10.5, 0, 228), P.peach, 0, true) -- v4c: more abandoned bunnies
halfSewnToy(Vector3.new(-10.5, 0, 322), P.peach, 0, false)
halfSewnToy(Vector3.new(10.5, 0, 500), P.peach, 0, true)
-- v4c: plush yarn balls lying around
for _, y in ipairs({ { -10, -52 }, { 10.2, 30 }, { -10.2, 140 }, { 10.2, 238 }, { -10.2, 410 }, { 10, 530 } }) do
	plushProp("Yarn", Vector3.new(y[1], 0, y[2]), 0.9 + (math.abs(y[2]) % 3) * 0.15)
end

------------------------------------------------------------------
-- CHECKPOINTS
------------------------------------------------------------------
local CHECKPOINTS = { 10, 137, 232, 325, 422, 497 }
local state = {} -- [player] = { cp, running, start, won, best, deaths, gotFish }

local function cpCFrame(plr)
	local st = state[plr]
	local z = CHECKPOINTS[st and st.cp or 1]
	return CFrame.new(0, 4, z + 2)
end

local flash -- defined in UI section
local resetCatFor -- defined in CAT section

local function reachCheckpoint(plr, st, idx)
	st.cp = idx
	st.deaths = 0 -- new checkpoint: the cat is full speed again
	flash(plr, "✅ checkpoint " .. idx - 1 .. "/" .. #CHECKPOINTS - 1, 1.2)
end

for idx, z in ipairs(CHECKPOINTS) do
	local pad = part({
		Name = "Checkpoint" .. idx,
		Size = Vector3.new(22, 0.3, 4),
		CFrame = CFrame.new(0, 0.15, z),
		Color = P.mint,
		CanCollide = false,
	})
	stitchLine(Vector3.new(-10.6, 0.35, z - 1.6), Vector3.new(10.6, 0.35, z - 1.6), 1.2, 0.12)
	stitchLine(Vector3.new(-10.6, 0.35, z + 1.6), Vector3.new(10.6, 0.35, z + 1.6), 1.2, 0.12)
	pad.Touched:Connect(function(hit)
		local plr = Players:GetPlayerFromCharacter(hit.Parent)
		local st = plr and state[plr]
		if st and idx > st.cp then
			reachCheckpoint(plr, st, idx)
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
spawn.Duration = 0 -- no blue Roblox forcefield bubble
spawn.Parent = map
local spawnDecal = spawn:FindFirstChildOfClass("Decal")
if spawnDecal then spawnDecal:Destroy() end

------------------------------------------------------------------
-- 0. START ROOM
------------------------------------------------------------------
floor(Z_START, 40, Color3.fromRGB(253, 238, 222))
do -- v4b: quilt patches on the start floor (pastel squares with white stitched edges)
	local cols = { P.lav, P.blue, P.peach, P.butter, P.mint }
	local n = 0
	for z = Z_START + 6, 34, 8 do
		for x = -8, 8, 8 do
			n += 1
			if (n % 3) ~= 0 then
				local c = cols[(n * 7) % #cols + 1]
				local r = math.rad(((n * 37) % 11) - 5)
				local cf = CFrame.new(x, 0.04, z) * CFrame.Angles(0, r, 0)
				deco({ Name = "Patch", Size = Vector3.new(6.4, 0.08, 6.4), CFrame = cf, Color = c })
				for _, e in ipairs({ { -1, -1, 1, -1 }, { 1, -1, 1, 1 }, { 1, 1, -1, 1 }, { -1, 1, -1, -1 } }) do
					stitchLine((cf * CFrame.new(e[1] * 2.8, 0.06, e[2] * 2.8)).Position, (cf * CFrame.new(e[3] * 2.8, 0.06, e[4] * 2.8)).Position, 0.9, 0.1)
				end
			end
		end
	end
end
do
	local p = part({
		Name = "StartSign",
		Size = Vector3.new(24, 12, 0.4),
		CFrame = CFrame.new(0, 12, Z_START + 0.3),
		Color = P.lav,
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
	t.TextColor3 = P.navy
	t.Text = "SNUGGLE & STITCH PLUSH CO. 🧸\n(closed forever)\n\nsomething big is still stuffed in here..."
	t.Parent = sg
	stitchLine(Vector3.new(-11.5, 17.6, Z_START + 0.6), Vector3.new(11.5, 17.6, Z_START + 0.6), 1.5)
	stitchLine(Vector3.new(-11.5, 6.4, Z_START + 0.6), Vector3.new(11.5, 6.4, Z_START + 0.6), 1.5)
end
sign("RUN ➜", 30, 1, Color3.fromRGB(255, 130, 130))

------------------------------------------------------------------
-- 1. FABRIC CONVEYORS (they push you back!)  z 40 → 124
------------------------------------------------------------------
sign("🧵 FABRIC CONVEYORS", 50, -1, P.blue)
for b = 0, 4 do
	local zs = 40 + b * 18
	local belt = part({
		Name = "FabricBelt",
		Size = Vector3.new(26, 2, 12),
		CFrame = CFrame.new(0, -1, zs + 6),
		Color = P.blue,
	})
	belt.AssemblyLinearVelocity = Vector3.new(0, 0, -8)
	-- butter felt stripes so you can see it is a belt
	for s = 0, 2 do
		deco({
			Name = "Stripe",
			Size = Vector3.new(26, 0.1, 1),
			CFrame = CFrame.new(0, 0.05, zs + 2 + s * 4),
			Color = P.butter,
		})
	end
	-- roller spools at both ends + stitched edges
	for _, rz in ipairs({ zs + 0.6, zs + 11.4 }) do
		deco({
			Name = "Roller",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(27, 2.4, 2.4),
			CFrame = CFrame.new(0, -1.4, rz),
			Color = P.peach,
		})
	end
	stitchLine(Vector3.new(-12.4, 0.08, zs + 1.5), Vector3.new(-12.4, 0.08, zs + 10.5), 1.5, 0.12)
	stitchLine(Vector3.new(12.4, 0.08, zs + 1.5), Vector3.new(12.4, 0.08, zs + 10.5), 1.5, 0.12)
	pitClumps(zs + 12, zs + 18)
end
floor(130, 145) -- pad A (checkpoint 2)

------------------------------------------------------------------
-- 2. STUFFING PRESSES  z 145 → 225
------------------------------------------------------------------
floor(145, 240)
sign("⚠️ STUFFING PRESSES", 150, 1, Color3.fromRGB(255, 150, 130))
for k, z in ipairs({ 162, 179, 196, 213 }) do
	local up = CFrame.new(0, 19, z) -- v4c: high when up, so a jump under it is safe
	local down = CFrame.new(0, 4, z)
	local press = hazard(part({
		Name = "StuffingPress",
		Size = Vector3.new(26, 8, 8),
		CFrame = up,
		Color = (k % 2 == 0) and P.peach or P.butter,
	}))
	-- puffy pad on the bottom, button rivets + stitches on top (they move with it)
	local pad = deco({ Name = "PressPad", Size = Vector3.new(25, 1, 7), CFrame = up * CFrame.new(0, -4.4, 0), Color = P.cream })
	glue(pad, press)
	-- v4c juice: puff of stuffing when it slams
	local puff = Instance.new("ParticleEmitter")
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Color = ColorSequence.new(P.stuffing)
	puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3) })
	puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	puff.Lifetime = NumberRange.new(0.5, 0.9)
	puff.Speed = NumberRange.new(6, 12)
	puff.SpreadAngle = Vector2.new(80, 80)
	puff.EmissionDirection = Enum.NormalId.Bottom
	puff.Rate = 0
	puff.LightInfluence = 0.6
	puff.Parent = pad
	for _, bx in ipairs({ -9, -3, 3, 9 }) do
		for _, b in ipairs(button(up.Position + Vector3.new(bx, 4.05, 0), Vector3.yAxis, 1.6, P.navy)) do glue(b, press) end
	end
	for _, s in ipairs(stitchLine(up.Position + Vector3.new(-12.4, 4.05, -3.4), up.Position + Vector3.new(12.4, 4.05, -3.4), 1.5, 0.14)) do glue(s, press) end
	for _, s in ipairs(stitchLine(up.Position + Vector3.new(-12.4, 4.05, 3.4), up.Position + Vector3.new(12.4, 4.05, 3.4), 1.5, 0.14)) do glue(s, press) end
	for _, s in ipairs(stuffing(up.Position + Vector3.new(-11, -4.6, 2.5), 1.2, 3)) do glue(s, press) end
	-- red warning stripe on the floor under each press
	local WARN_OFF = Color3.fromRGB(245, 205, 200)
	local WARN_ON = Color3.fromRGB(255, 110, 120)
	local warnStripe = deco({ Name = "Warn", Size = Vector3.new(26, 0.08, 8.6), CFrame = CFrame.new(0, 0.04, z), Color = WARN_OFF })
	task.spawn(function()
		task.wait(k * 0.55)
		while true do
			-- v4c: fair warning first: the press wiggles + the floor stripe turns red
			warnStripe.Color = WARN_ON
			TweenService:Create(press, TweenInfo.new(0.22, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1, true), { CFrame = up * CFrame.new(0, -0.9, 0) }):Play()
			task.wait(0.9)
			TweenService:Create(press, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = down }):Play()
			task.wait(0.35)
			puff:Emit(28)
			task.wait(0.4)
			TweenService:Create(press, TweenInfo.new(1.0, Enum.EasingStyle.Sine), { CFrame = up }):Play()
			task.wait(0.6)
			warnStripe.Color = WARN_OFF
			task.wait(1.6)
		end
	end)
end

------------------------------------------------------------------
-- 3. SPOOLS over the LOOSE-STUFFING PIT  z 240 → 316
------------------------------------------------------------------
sign("🧵 DON'T FALL IN THE STUFFING", 236, -1, P.cream)
pitClumps(240, 316)
local spools = {
	{ z = 248, x = -4, y = 0, move = false, color = P.peach },
	{ z = 260, x = 4, y = 1, move = false, color = P.butter },
	{ z = 272, x = 0, y = 0, move = true, color = P.blue },
	{ z = 284, x = -5, y = 1.5, move = false, color = P.peach },
	{ z = 296, x = 0, y = 0.5, move = true, color = P.butter },
	{ z = 308, x = 5, y = 0, move = false, color = P.blue },
}
local movers = {}
for _, c in ipairs(spools) do
	local cf = CFrame.new(c.x, -1 + c.y, c.z) * CFrame.Angles(0, 0, math.rad(90))
	local top = part({
		Name = "SpoolTop",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(2, 10, 10),
		CFrame = cf,
		Color = c.color,
	})
	-- wound thread + bottom flange (decor, hangs under the platform)
	local thread = deco({
		Name = "SpoolThread",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(6, 7, 7),
		CFrame = cf * CFrame.new(-4, 0, 0),
		Color = (c.color == P.blue) and P.pink or P.lav,
	})
	local bottom = deco({
		Name = "SpoolBottom",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1.4, 9, 9),
		CFrame = cf * CFrame.new(-7.6, 0, 0),
		Color = c.color,
	})
	local topY = -1 + c.y + 1
	local bits = { thread, bottom }
	for _, s in ipairs(stitchLine(Vector3.new(c.x - 3, topY + 0.05, c.z), Vector3.new(c.x + 3, topY + 0.05, c.z), 1.2, 0.14)) do
		table.insert(bits, s)
	end
	if c.move then
		for _, b in ipairs(bits) do glue(b, top) end
		table.insert(movers, { part = top, base = cf })
	end
end
-- moving spools: CFrame + matching velocity, so the kitten is carried along
-- (v3 bug: tweened cans slid out from under you)
local SPOOL_W = 2 * math.pi / 4.4
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, m in ipairs(movers) do
		m.part.CFrame = m.base + Vector3.new(4 * math.sin(t * SPOOL_W), 0, 0)
		m.part.AssemblyLinearVelocity = Vector3.new(4 * SPOOL_W * math.cos(t * SPOOL_W), 0, 0)
	end
end)

------------------------------------------------------------------
-- 4. YARN SWEEPERS (jump over the spinning yarn)  z 316 → 430
------------------------------------------------------------------
floor(316, 430)
sign("🧶 JUMP OVER THE YARN!", 340, 1, P.pink)
sign("🧶 JUMP OVER THE YARN!", 376, -1, P.pink)
local YARN = Color3.fromRGB(255, 120, 190) -- bright pink = danger yarn
local BAR_Y = 0.6 -- v4c: thinner + lower yarn (top ~1.2 studs) = easy hop
local spinners = {}
for _, s in ipairs({ { z = 358, speed = 1.2 }, { z = 393, speed = -1.35 } }) do
	part({
		Name = "YarnPillar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(4, 7, 7), -- v4c: wide "safe island" you can hop onto
		CFrame = CFrame.new(0, 2, s.z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.blue,
	})
	local ball = part({
		Name = "YarnBall",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(6, 6, 6),
		CFrame = CFrame.new(0, 6.5, s.z),
		Color = YARN,
	})
	local glow = Instance.new("PointLight")
	glow.Color = YARN
	glow.Range = 16
	glow.Brightness = 1.2
	glow.Parent = ball
	-- v4c: the pillar is now a low step you can hop ONTO (safe from the yarn). The ball on top
	-- used to block that (kitten got stuck at the pillar and swept), so it's gone; a plush yarn
	-- ball mesh sits by the wall instead.
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Transparency = 1
	glow.Enabled = false
	plushProp("Yarn", Vector3.new((s.speed > 0) and -10.2 or 10.2, 0, s.z + 6), 1.2)
	for r = 0, -1 do -- (old yarn threads around the ball: off)
		deco({
			Name = "YarnThread",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 6.2, 6.2),
			CFrame = CFrame.new(0, 6.5, s.z) * CFrame.Angles(math.rad(r * 60), math.rad(r * 35), math.rad(90)),
			Color = Color3.fromRGB(255, 205, 230),
		})
	end
	local bar = hazard(part({
		Name = "YarnBar",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(24, 1.2, 1.2),
		CFrame = CFrame.new(0, BAR_Y, s.z),
		Color = YARN,
		Material = Enum.Material.SmoothPlastic, -- v4c: no harsh neon; bright pink still reads as danger
	}))
	-- white thread twists on the bar (move with it)
	for tx = -10, 10, 4 do
		glue(deco({
			Name = "YarnTwist",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 1.35, 1.35),
			CFrame = CFrame.new(tx, BAR_Y, s.z) * CFrame.Angles(math.rad(30), 0, 0),
			Color = Color3.fromRGB(255, 225, 240),
		}), bar)
	end
	table.insert(spinners, { bar = bar, z = s.z, speed = s.speed })
end
RunService.Heartbeat:Connect(function()
	local t = os.clock()
	for _, s in ipairs(spinners) do
		s.bar.CFrame = CFrame.new(0, BAR_Y, s.z) * CFrame.Angles(0, t * s.speed, 0)
	end
end)

------------------------------------------------------------------
-- 5. UNRAVELLING FELT TILES (keep moving!)  z 430 → 490
------------------------------------------------------------------
sign("🪡 TILES UNRAVEL", 432, -1, P.butter)
for row = 0, 7 do
	for _, x in ipairs({ -8, 0, 8 }) do
		local cf = CFrame.new(x, -0.5, 434 + row * 7)
		local color = ((row + x / 8) % 2 == 0) and P.butter or P.peach
		local tile = part({
			Name = "FeltTile",
			Size = Vector3.new(7, 1, 6),
			CFrame = cf,
			Color = color,
		})
		local edge = {}
		for _, s in ipairs(stitchLine(cf.Position + Vector3.new(-3, 0.55, -2.4), cf.Position + Vector3.new(3, 0.55, -2.4), 1, 0.12)) do table.insert(edge, s) end
		for _, s in ipairs(stitchLine(cf.Position + Vector3.new(-3, 0.55, 2.4), cf.Position + Vector3.new(3, 0.55, 2.4), 1, 0.12)) do table.insert(edge, s) end
		local busy = false
		tile.Touched:Connect(function(hit)
			if busy or not hit.Parent:FindFirstChildOfClass("Humanoid") then return end
			busy = true
			tile.Color = Color3.fromRGB(250, 160, 150)
			for _, s in ipairs(edge) do s.Transparency = 1 end -- stitches pop first
			TweenService:Create(tile, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.new(5.6, 0.6, 4.8) }):Play()
			task.wait(0.6)
			tile.Transparency = 1
			tile.CanCollide = false
			task.wait(2.5)
			tile.Size = Vector3.new(7, 1, 6)
			tile.CFrame = cf
			tile.Transparency = 0
			tile.CanCollide = true
			tile.Color = color
			for _, s in ipairs(edge) do s.Transparency = 0 end
			busy = false
		end)
	end
end
pitClumps(430, 490)

------------------------------------------------------------------
-- 6. FINAL SPRINT + EXIT  z 490 → 562
------------------------------------------------------------------
floor(490, Z_END)
sign("🏃 FINAL SPRINT!!", 505, 1, Color3.fromRGB(255, 130, 130))
local exit = part({
	Name = "Exit",
	Size = Vector3.new(26, 22, 2),
	CFrame = CFrame.new(0, 11, Z_END - 1),
	Color = P.mint,
})
do
	local light = Instance.new("PointLight")
	light.Color = P.mint
	light.Range = 30
	light.Brightness = 2
	light.Parent = exit
	exit.Color = Color3.fromRGB(150, 228, 196) -- v4c: stronger mint so it pops through the fog
	for i, c in ipairs({ P.pink, P.butter, P.lav, P.blue, P.peach }) do -- bunting flags over the exit
		for _, sx in ipairs({ -1, 1 }) do
			local x = sx * (2 + (i - 1) * 2.3)
			deco({ Name = "Flag", Size = Vector3.new(1.6, 1.6, 0.15), CFrame = CFrame.new(x, 21.5 - (5 - i) * 0.25, Z_END - 2.4) * CFrame.Angles(0, 0, math.rad(45)), Color = c })
		end
	end
	stitchLine(Vector3.new(-11.5, 20.5, Z_END - 2.1), Vector3.new(11.5, 20.5, Z_END - 2.1), 1.5, 0.2)
	stitchLine(Vector3.new(-11.5, 1.5, Z_END - 2.1), Vector3.new(11.5, 1.5, Z_END - 2.1), 1.5, 0.2)
	for _, bx in ipairs({ -10, 10 }) do
		button(Vector3.new(bx, 11, Z_END - 2.1), -Vector3.zAxis, 2.4, P.peach)
	end
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.LightInfluence = 0
	sg.Parent = exit
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = P.navy
	t.Text = "EXIT 🐾\nfreedom!"
	t.Parent = sg
end

------------------------------------------------------------------
-- 🐟 FISH PICKUPS (felt fish, spin + bob; each one once per run)
------------------------------------------------------------------
local FISH_SPOTS = {
	Vector3.new(0, 2.5, 26),
	Vector3.new(-6, 2.5, 46), Vector3.new(6, 2.5, 64), Vector3.new(-6, 2.5, 82), Vector3.new(6, 2.5, 100), Vector3.new(0, 2.5, 118),
	Vector3.new(0, 2.5, 141),
	Vector3.new(-7, 2.5, 170), Vector3.new(7, 2.5, 187), Vector3.new(-7, 2.5, 204), Vector3.new(0, 2.5, 225),
	Vector3.new(-4, 2.5, 248), Vector3.new(4, 3.5, 260), Vector3.new(-5, 4, 284), Vector3.new(5, 2.5, 308),
	Vector3.new(-8, 2.5, 333), Vector3.new(8, 2.5, 346), Vector3.new(-8, 2.5, 376), Vector3.new(8, 2.5, 411),
	Vector3.new(0, 2.5, 448), Vector3.new(8, 2.5, 469), Vector3.new(-8, 2.5, 483),
	Vector3.new(-6, 2.5, 512), Vector3.new(6, 2.5, 528), Vector3.new(0, 2.5, 544),
}
local fishFolder = Instance.new("Folder")
fishFolder.Name = "Fish"
fishFolder.Parent = map
local fishList = {} -- { root, pos, phase }
for id, pos in ipairs(FISH_SPOTS) do
	local root = part({
		Name = "Fish" .. id,
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(pos),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = fishFolder,
	})
	root:SetAttribute("FishId", id)
	local col = (id % 2 == 0) and P.butter or P.peach
	local function f(props, off)
		props.Parent = root
		props.CFrame = root.CFrame * off
		glue(deco(props), root)
	end
	local plushFolder = game:GetService("ServerStorage"):FindFirstChild("Plush")
	local fishMesh = plushFolder and plushFolder:FindFirstChild("Fish")
	if fishMesh then -- v4b: real plush fish mesh
		local m = fishMesh:Clone()
		m.Name = "FishBody"
		m.Size = fishMesh.Size * (2.4 / fishMesh.Size.Y)
		m.CanCollide = false
		m.CanQuery = false
		m.CanTouch = false
		m.CastShadow = false
		m.CFrame = root.CFrame
		m.Parent = root
		glue(m, root)
	else
	f({ Name = "FishBody", Shape = Enum.PartType.Ball, Size = Vector3.new(1.9, 1.9, 1.9), Color = col }, CFrame.new(0.5, 0, 0))
	f({ Name = "FishBody", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), Color = col }, CFrame.new(-0.4, 0, 0))
	f({ Name = "FishTail", Size = Vector3.new(0.3, 1.6, 1.6), Color = P.blue }, CFrame.new(-1.45, 0, 0) * CFrame.Angles(math.rad(45), 0, 0))
	f({ Name = "FishStripe", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 1.95, 1.95), Color = P.navy }, CFrame.new(0.1, 0, 0))
	for _, sz in ipairs({ -1, 1 }) do
		f({ Name = "FishEye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.35, 0.35, 0.35), Color = P.navy, Material = Enum.Material.SmoothPlastic }, CFrame.new(1.05, 0.25, sz * 0.75))
	end
	end
	local glow = Instance.new("PointLight")
	glow.Color = P.butter
	glow.Range = 7
	glow.Brightness = 0.8
	glow.Parent = root
	table.insert(fishList, { root = root, pos = pos, phase = id * 0.7 })
end
do
	local roots, cfs = {}, {}
	for i, fsh in ipairs(fishList) do roots[i] = fsh.root end
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		for i, fsh in ipairs(fishList) do
			cfs[i] = CFrame.new(fsh.pos + Vector3.new(0, math.sin(t * 2 + fsh.phase) * 0.4, 0)) * CFrame.Angles(0, t * 1.8 + fsh.phase, 0)
		end
		workspace:BulkMoveTo(roots, cfs, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

------------------------------------------------------------------
-- THE BIG CAT (monster) v4: giant creepy PLUSH
--  navy felt, cream muzzle, lavender belly patch, glowing red button eyes,
--  stitched X grin, torn ear with stuffing, gear tail, squash-stretch walk
------------------------------------------------------------------
local cat = Instance.new("Model")
cat.Name = "TheBigCat"
local FUR = P.navy
local catBits = {} -- { part, offset, kind, phase, loc }
local function bit(kind, props, offset, phase, loc)
	props.Parent = cat
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = true
	props.Material = props.Material or FELT
	props.Color = props.Color or FUR
	props.CFrame = offset * (loc or CFrame.identity)
	local p = part(props)
	table.insert(catBits, { part = p, offset = offset, kind = kind, phase = phase or 0, loc = loc })
	return p
end
local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder
local SMOOTH = Enum.Material.SmoothPlastic

-- invisible root (the client reads this to know where the cat is)
local catRoot = bit("root", { Name = "CatRoot", Size = Vector3.new(1, 1, 1), Transparency = 1, CastShadow = false }, CFrame.identity)

-- body (3 overlapping felt balls). Forward = -Z, ground = y 0
bit("body", { Shape = BALL, Size = Vector3.new(12, 12, 12) }, CFrame.new(0, 9, -3))
bit("body", { Shape = BALL, Size = Vector3.new(12.5, 12.5, 12.5) }, CFrame.new(0, 8.5, 3))
bit("body", { Shape = BALL, Size = Vector3.new(11, 11, 11) }, CFrame.new(0, 9, 8))
bit("body", { Shape = BALL, Size = Vector3.new(8, 8, 8), Color = P.lav }, CFrame.new(0, 6.5, -5.5)) -- belly patch
-- seam along the back (white running stitches over each body ball)
for _, b in ipairs({ { 9, -3, 6.05 }, { 8.5, 3, 6.3 }, { 9, 8, 5.55 } }) do
	for a = -30, 30, 12 do
		local r = math.rad(a)
		local pos = Vector3.new(0, b[1] + math.cos(r) * b[3], b[2] - math.sin(r) * b[3])
		local tangent = Vector3.new(0, -math.sin(r), -math.cos(r))
		bit("body", { Size = Vector3.new(0.9, 0.25, 0.25), Color = P.stitch, Material = SMOOTH },
			CFrame.lookAt(pos, pos + tangent) * CFrame.Angles(0, math.rad(90), 0))
	end
end
-- X stitches holding the belly patch on
for _, o in ipairs({ { -2.6, 8.9 }, { 2.6, 8.9 }, { -3.2, 5.2 }, { 3.2, 5.2 } }) do
	for _, rot in ipairs({ 45, -45 }) do
		bit("body", { Size = Vector3.new(1.2, 0.25, 0.25), Color = P.stitch, Material = SMOOTH },
			CFrame.new(o[1], o[2], -8.9) * CFrame.Angles(0, 0, math.rad(rot)))
	end
end
-- side buttons (rivets)
for _, sx in ipairs({ -1, 1 }) do
	local cf = faceCF(Vector3.new(sx * 6.05, 10, 1.5), Vector3.new(sx, 0, 0))
	bit("body", { Shape = CYL, Size = Vector3.new(0.45, 2.6, 2.6), Color = P.peach, Material = SMOOTH }, cf)
	for _, o in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		bit("body", { Shape = BALL, Size = Vector3.new(0.38, 0.38, 0.38), Color = P.navy, Material = SMOOTH }, cf * CFrame.new(0.2, o[1] * 0.42, o[2] * 0.42))
	end
end
-- torn side seam with stuffing bursting out
bit("body", { Size = Vector3.new(0.3, 3.6, 0.9), Color = Color3.fromRGB(14, 14, 24) }, CFrame.new(-5.95, 9.5, 6.5) * CFrame.Angles(math.rad(20), 0, 0))
for i, o in ipairs({ { -6.4, 10.1, 6.2, 1.7 }, { -6.5, 9.1, 7.0, 1.3 }, { -6.2, 10.9, 5.6, 1.2 }, { -6.7, 9.8, 6.9, 1.0 } }) do
	bit("body", { Shape = BALL, Size = Vector3.new(o[4], o[4], o[4]), Color = P.stuffing }, CFrame.new(o[1], o[2], o[3]), i)
end

-- legs + cream paw pads
for i, l in ipairs({ { -3.8, -5 }, { 3.8, -5 }, { -3.8, 8 }, { 3.8, 8 } }) do
	local ph = (i == 1 or i == 4) and 0 or math.pi
	bit("leg", { Shape = CYL, Size = Vector3.new(7, 3.4, 3.4) },
		CFrame.new(l[1], 4, l[2]) * CFrame.Angles(0, 0, math.rad(90)), ph)
	bit("leg", { Shape = BALL, Size = Vector3.new(4, 4, 4), Color = P.cream }, CFrame.new(l[1], 1.3, l[2] - 0.6), ph)
end

-- head
local HEAD = Vector3.new(0, 15, -9)
bit("head", { Shape = BALL, Size = Vector3.new(10, 10, 10) }, CFrame.new(HEAD))
-- face seam ring (plush head seam, just behind the face)
for a = 0, 340, 20 do
	local r = math.rad(a)
	local pos = HEAD + Vector3.new(math.cos(r) * 4.75, math.sin(r) * 4.75, 1.6)
	local tangent = Vector3.new(-math.sin(r), math.cos(r), 0)
	bit("head", { Size = Vector3.new(0.9, 0.25, 0.25), Color = P.stitch, Material = SMOOTH },
		CFrame.lookAt(pos, pos + tangent, Vector3.zAxis) * CFrame.Angles(0, math.rad(90), 0))
end
-- cream muzzle cheeks + peach nose
for _, sx in ipairs({ -1, 1 }) do
	bit("head", { Shape = BALL, Size = Vector3.new(5.5, 5.5, 5.5), Color = P.cream }, CFrame.new(sx * 2.6, 13, -11.6))
end
bit("head", { Shape = BALL, Size = Vector3.new(1.6, 1.6, 1.6), Color = P.peach }, CFrame.new(0, 14.1, -14.15))

-- glowing red BUTTON eyes (4 holes each)
for _, sx in ipairs({ -1, 1 }) do
	local eyeCF = faceCF(Vector3.new(sx * 2.3, 16.3, -13.3), Vector3.new(sx * 0.25, 0.15, -1).Unit)
	local eye = bit("head", { Shape = CYL, Size = Vector3.new(0.6, 3.2, 3.2), Color = Color3.fromRGB(255, 40, 40), Material = Enum.Material.Neon }, eyeCF)
	for _, o in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
		bit("head", { Shape = BALL, Size = Vector3.new(0.55, 0.55, 0.55), Color = Color3.fromRGB(40, 0, 0), Material = SMOOTH }, eyeCF * CFrame.new(0.28, o[1] * 0.55, o[2] * 0.55))
	end
	if sx == 1 then
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 40, 40)
		glow.Range = 28
		glow.Brightness = 3
		glow.Parent = eye
	end
	-- whiskers (cream thread)
	for w = -1, 1 do
		bit("head", { Size = Vector3.new(6, 0.15, 0.15), Color = P.cream, Material = SMOOTH },
			CFrame.new(sx * 6, 13 + w * 0.6, -13.4) * CFrame.Angles(0, 0, math.rad(sx * w * 12)))
	end
end

-- stitched X grin across the muzzle (follows the face surface)
local function faceZ(x, y)
	local function ballZ(cx, cy, cz, r)
		local d2 = r * r - (x - cx) ^ 2 - (y - cy) ^ 2
		if d2 <= 0 then return math.huge end
		return cz - math.sqrt(d2)
	end
	return math.min(ballZ(HEAD.X, HEAD.Y, HEAD.Z, 5), ballZ(-2.6, 13, -11.6, 2.75), ballZ(2.6, 13, -11.6, 2.75))
end
do
	local pts = {}
	for i = 0, 10 do
		local x = -3.2 + i * 0.64
		local y = 12.0 + 0.09 * x * x
		table.insert(pts, Vector3.new(x, y, faceZ(x, y) - 0.12))
	end
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local mid = (a + b) / 2
		bit("head", { Size = Vector3.new((b - a).Magnitude * 0.9, 0.24, 0.24), Color = P.stitch, Material = SMOOTH },
			CFrame.lookAt(mid, b) * CFrame.Angles(0, math.rad(90), 0))
		if i % 2 == 0 then -- cross ticks
			bit("head", { Size = Vector3.new(0.22, 1.0, 0.22), Color = P.stitch, Material = SMOOTH }, CFrame.new(a))
		end
	end
end

-- ears: left = whole, right = TORN with stuffing
bit("head", { Size = Vector3.new(3.4, 4.4, 1.2) },
	CFrame.new(-3.2, 20.2, -9) * CFrame.Angles(0, 0, math.rad(18)) * CFrame.Angles(0, 0, math.rad(45)))
bit("head", { Size = Vector3.new(2, 2.6, 0.3), Color = P.lav },
	CFrame.new(-3.2, 20, -9.65) * CFrame.Angles(0, 0, math.rad(18)) * CFrame.Angles(0, 0, math.rad(45)))
bit("head", { Size = Vector3.new(3.4, 2.2, 1.2) }, CFrame.new(3.3, 19.2, -9) * CFrame.Angles(0, 0, math.rad(-12)))
for i, o in ipairs({ { 3.0, 20.5, -9, 1.3 }, { 4.0, 20.3, -8.8, 1.1 }, { 3.5, 21.1, -9.2, 0.9 } }) do
	bit("head", { Shape = BALL, Size = Vector3.new(o[4], o[4], o[4]), Color = P.stuffing }, CFrame.new(o[1], o[2], o[3]), i)
end
bit("head", { Size = Vector3.new(0.12, 1.8, 0.12), Color = P.stitch, Material = SMOOTH }, CFrame.new(4.6, 20.6, -9) * CFrame.Angles(0, 0, math.rad(-25))) -- loose thread

-- tail: 4 felt balls + a metal GEAR on the end (it spins)
for k = 1, 4 do
	bit("tail", { Shape = BALL, Size = Vector3.new(2.8, 2.8, 2.8) }, CFrame.new(0, 9 + k * 1.7, 12 + k * 1.1), k * 0.45)
end
do
	local gearCF = CFrame.new(0, 9 + 5 * 1.7 + 0.4, 12 + 5 * 1.1)
	local gearMat = Enum.Material.Metal
	local gearCol = Color3.fromRGB(170, 172, 188)
	bit("gear", { Shape = CYL, Size = Vector3.new(0.9, 4, 4), Color = gearCol, Material = gearMat }, gearCF, 5 * 0.45, CFrame.identity)
	bit("gear", { Shape = CYL, Size = Vector3.new(1.1, 1.2, 1.2), Color = P.navy, Material = gearMat }, gearCF, 5 * 0.45, CFrame.identity)
	for a = 0, 315, 45 do
		bit("gear", { Size = Vector3.new(0.9, 1.1, 1.1), Color = gearCol, Material = gearMat }, gearCF, 5 * 0.45,
			CFrame.Angles(math.rad(a), 0, 0) * CFrame.new(0, 2.25, 0))
	end
end
-- 🧸 v4b: real plush mesh (ServerStorage.Plush.BigCat, made with generate_mesh) replaces the ball cat
local PLUSH = game:GetService("ServerStorage"):FindFirstChild("Plush")
local bigMesh = PLUSH and PLUSH:FindFirstChild("BigCat")
if bigMesh then
	for i = #catBits, 1, -1 do
		if catBits[i].kind ~= "root" then
			catBits[i].part:Destroy()
			table.remove(catBits, i)
		end
	end
	local m = bigMesh:Clone()
	m.Name = "PlushBody"
	m.Size = bigMesh.Size * 2.2
	m.Anchored = true
	m.CanCollide = false
	m.CanQuery = false
	m.CanTouch = false
	m.CastShadow = true
	m.Parent = cat
	local a = Instance.new("Attachment")
	a.Position = Vector3.new(0, m.Size.Y * 0.13, -m.Size.Z * 0.5 - 1.5)
	a.Parent = m
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 50, 50)
	glow.Range = 14
	glow.Brightness = 1.2
	glow.Parent = a
	table.insert(catBits, { part = m, offset = CFrame.new(0, m.Size.Y / 2, 0), kind = "plush", phase = 0 })
end
cat.PrimaryPart = catRoot
cat.Parent = map

local CAT_Y = 0
local catPos = Vector3.new(0, CAT_Y, -45)
local catDir = Vector3.new(0, 0, 1)
local catPause = 0
local catMoving = false

resetCatFor = function(plr)
	local st = state[plr]
	local z = CHECKPOINTS[st and st.cp or 1]
	catPos = Vector3.new(0, CAT_Y, z - 55)
	catDir = Vector3.new(0, 0, 1)
end

local catParts, catCFs = {}, {}
for i, b in ipairs(catBits) do catParts[i] = b.part end
local function drawCat()
	local t = os.clock()
	local bob = catMoving and math.abs(math.sin(t * 9)) * 0.8 or math.sin(t * 2) * 0.3
	-- tiny squash-stretch (plush wobble): taller+thinner, then shorter+wider
	local s = catMoving and math.sin(t * 18) * 0.045 or math.sin(t * 2) * 0.02
	local scale = Vector3.new(1 - s * 0.5, 1 + s, 1 - s * 0.5)
	local root = CFrame.lookAt(catPos, catPos + catDir) + Vector3.new(0, bob, 0)
	for i, b in ipairs(catBits) do
		local extra = CFrame.identity
		if b.kind == "leg" and catMoving then
			extra = CFrame.new(0, math.max(0, math.sin(t * 9 + b.phase)) * 1.6, -math.cos(t * 9 + b.phase) * 1.2)
		elseif b.kind == "plush" then -- waddle side to side like a walking plush
			extra = catMoving and CFrame.Angles(0, 0, math.sin(t * 9) * 0.09) or CFrame.Angles(0, 0, math.sin(t * 2) * 0.03)
		elseif b.kind == "head" then
			extra = CFrame.new(0, math.sin(t * 4.5) * 0.35, 0)
		elseif b.kind == "tail" or b.kind == "gear" then
			extra = CFrame.new(math.sin(t * 3 + b.phase) * b.phase * 1.4, 0, 0)
		end
		local off = b.offset
		local cf = root * extra * (CFrame.new(off.Position * scale) * off.Rotation)
		if b.kind == "gear" then
			cf = cf * CFrame.Angles(t * 4, 0, 0) * b.loc
		elseif b.loc then
			cf = cf * b.loc
		end
		catCFs[i] = cf
	end
	workspace:BulkMoveTo(catParts, catCFs, Enum.BulkMoveMode.FireCFrameChanged)
end
drawCat()

------------------------------------------------------------------
-- UI (top message, timer, warning, fish counter)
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
		t.TextStrokeColor3 = P.navy
		t.Text = ""
		t.Parent = gui
	end
	label("Msg", UDim2.fromScale(0.5, 0.2), UDim2.fromScale(0.8, 0.09), P.cream)
	label("Timer", UDim2.fromScale(0.5, 0.05), UDim2.fromScale(0.3, 0.05), Color3.fromRGB(255, 255, 255))
	label("Warn", UDim2.fromScale(0.5, 0.78), UDim2.fromScale(0.7, 0.07), Color3.fromRGB(255, 70, 70))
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
-- REMOTES
------------------------------------------------------------------
local function remote(name)
	local r = ReplicatedStorage:FindFirstChild(name) or Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end
local pickRemote = remote("PickCatStyle") -- client → server: wear a style
local buyRemote = remote("BuyCatStyle")   -- client → server: buy a style with fish
local dataRemote = remote("CatData")      -- server → client: fish, unlocks, scare, show picker

------------------------------------------------------------------
-- 🎨 CAT STYLES. The 6 v3 colours stay free. Extra plush styles cost fish.
------------------------------------------------------------------
local STYLE_LIST = {
	{ name = "Lavender", plush = Color3.fromRGB(182, 174, 252), body = Color3.fromRGB(205, 185, 240), accent = Color3.fromRGB(180, 155, 225), price = 0 },
	{ name = "Mint", body = Color3.fromRGB(170, 230, 200), accent = Color3.fromRGB(135, 205, 175), price = 0 },
	{ name = "Black cat", plush = Color3.fromRGB(88, 80, 104), body = Color3.fromRGB(45, 40, 55), accent = Color3.fromRGB(35, 30, 45), eye = Color3.fromRGB(255, 205, 70), price = 0 },
	{ name = "Orange tabby", body = Color3.fromRGB(245, 170, 90), accent = Color3.fromRGB(215, 120, 50), price = 0 },
	{ name = "Cream", body = Color3.fromRGB(250, 236, 210), accent = Color3.fromRGB(225, 190, 150), seam = Color3.fromRGB(205, 165, 130), price = 0 },
	{ name = "Grey", body = Color3.fromRGB(170, 170, 185), accent = Color3.fromRGB(130, 130, 150), price = 0 },
	{ name = "Strawberry", body = Color3.fromRGB(252, 196, 210), accent = Color3.fromRGB(240, 140, 165), patch = P.cream, price = 10 },
	{ name = "Blueberry", body = P.blue, accent = P.navy, patch = P.cream, price = 20 },
	{ name = "Calico", body = P.cream, accent = Color3.fromRGB(245, 160, 90), patch = Color3.fromRGB(70, 62, 80), seam = Color3.fromRGB(205, 165, 130), price = 30 },
}
local STYLES = {}
for _, s in ipairs(STYLE_LIST) do STYLES[s.name] = s end

------------------------------------------------------------------
-- 💾 SAVE DATA (fish + unlocked styles + last style). pcall everywhere:
-- in Studio without "API Services" on, it just doesn't save.
------------------------------------------------------------------
local store
do
	local ok, res = pcall(function() return DataStoreService:GetDataStore(SAVE_KEY) end)
	if ok then store = res else warn("🐟 no DataStore (Studio API access off?): " .. tostring(res)) end
end
local data = {} -- [player] = { fish, unlocked = {name=true}, style, loaded, dirty }

local function loadData(plr)
	local d = { fish = 0, unlocked = {}, style = "Lavender", loaded = false, dirty = false }
	data[plr] = d
	if not store then return d end
	for attempt = 1, 3 do
		local ok, res = pcall(function() return store:GetAsync("u_" .. plr.UserId) end)
		if ok then
			if type(res) == "table" then
				d.fish = tonumber(res.fish) or 0
				if type(res.unlocked) == "table" then
					for _, name in ipairs(res.unlocked) do
						if STYLES[name] then d.unlocked[name] = true end
					end
				end
				if type(res.style) == "string" and STYLES[res.style] then d.style = res.style end
			end
			d.loaded = true -- only save if loading worked (never wipe real data)
			break
		end
		warn("🐟 load failed (try " .. attempt .. "): " .. tostring(res))
		task.wait(1)
	end
	return d
end

local function saveData(plr)
	local d = data[plr]
	if not store or not d or not d.loaded then return end
	local list = {}
	for name in pairs(d.unlocked) do table.insert(list, name) end
	local ok, err = pcall(function()
		store:SetAsync("u_" .. plr.UserId, { fish = d.fish, unlocked = list, style = d.style })
	end)
	if ok then d.dirty = false else warn("🐟 save failed: " .. tostring(err)) end
end

-- save every 60 s if something changed (fish / buys), plus on leave + shutdown
task.spawn(function()
	while true do
		task.wait(60)
		for plr, d in pairs(data) do
			if d.dirty then task.spawn(saveData, plr) end
		end
	end
end)
game:BindToClose(function()
	for plr in pairs(data) do saveData(plr) end
end)

local function owns(d, name)
	local s = STYLES[name]
	return s and (s.price == 0 or d.unlocked[name] == true)
end

local function sendData(plr)
	local d = data[plr]
	if not d then return end
	local unlocked = {}
	for name in pairs(d.unlocked) do unlocked[name] = true end
	dataRemote:FireClient(plr, { type = "data", fish = d.fish, unlocked = unlocked, style = d.style, styles = STYLE_LIST })
end

------------------------------------------------------------------
-- PLAYERS: plush kitten
------------------------------------------------------------------
local function paintKitten(char, styleName)
	local s = STYLES[styleName] or STYLES.Lavender
	for _, p in ipairs(char:GetChildren()) do
		if p:IsA("BasePart") and p.Name == "Kitten" then
			local role = p:GetAttribute("Role")
			if role == "body" then
				p.Color = s.body
			elseif role == "ear" or role == "tail" then
				p.Color = s.accent
			elseif role == "patch" then
				p.Color = s.patch or s.body
			elseif role == "eye" then
				p.Color = s.eye or Color3.fromRGB(25, 22, 38)
			elseif role == "seam" then
				p.Color = s.seam or P.stitch
			elseif role == "plush" then -- v4b mesh kitten: white texture tinted to the style
				local sa = p:FindFirstChildWhichIsA("SurfaceAppearance")
				if sa then sa.Color = s.plush or s.body end
			end
		end
	end
end

local function addKitten(char)
	local hrp = char:WaitForChild("HumanoidRootPart")
	local kMesh = PLUSH and PLUSH:FindFirstChild("Kitten")
	if kMesh then -- v4b: real plush mesh kitten (one piece)
		local p = kMesh:Clone()
		p.Name = "Kitten"
		p:SetAttribute("Role", "plush")
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.Size = kMesh.Size * 1.3
		local c0 = CFrame.new(0, -3 + p.Size.Y / 2, 0)
		p.CFrame = hrp.CFrame * c0
		local w = Instance.new("Weld")
		w.Name = "KittenWeld"
		w.Part0 = hrp
		w.Part1 = p
		w.C0 = c0
		w.Parent = p
		p.Parent = char
		return
	end
	local S = 1.5
	local base = Vector3.new(0, -3, 0) -- ground under the root part
	local function k(props, pos, rot)
		local p = Instance.new("Part")
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false -- the client draws a soft blob shadow instead
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Material = props.Material or FELT
		p.Color = props.Color or Color3.fromRGB(205, 185, 240)
		p.Shape = props.Shape or Enum.PartType.Block
		p.Size = props.Size * S
		p.Name = "Kitten"
		p:SetAttribute("Role", props.Role or "body")
		local scaled = (pos - base) * S + base
		local c0 = CFrame.new(scaled) * (rot or CFrame.identity)
		p.CFrame = hrp.CFrame * c0
		-- Weld (not WeldConstraint) so the client can squash-stretch via C0
		local w = Instance.new("Weld")
		w.Name = "KittenWeld"
		w.Part0 = hrp
		w.Part1 = p
		w.C0 = c0
		w.Parent = p
		p.Parent = char
	end
	local function ring(center, radius, n, fromDeg, toDeg, plane, size)
		-- dashes along a circle. plane "xz" = flat ring, "yz" = arc over the top
		for i = 0, n - 1 do
			local a = math.rad(fromDeg + (toDeg - fromDeg) * (i + 0.5) / n)
			local pos, tangent, normal
			if plane == "xz" then
				pos = center + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
				tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
				normal = Vector3.yAxis
			else
				pos = center + Vector3.new(0, math.cos(a) * radius, -math.sin(a) * radius)
				tangent = Vector3.new(0, -math.sin(a), -math.cos(a))
				normal = Vector3.new(0, math.cos(a), -math.sin(a))
			end
			k({ Role = "seam", Size = size or Vector3.new(0.24, 0.07, 0.07), Material = Enum.Material.SmoothPlastic },
				pos, CFrame.fromMatrix(Vector3.zero, tangent, normal))
		end
	end
	local B = Enum.PartType.Ball
	local CY = Enum.PartType.Cylinder
	-- chubby body + big plush head
	k({ Shape = B, Size = Vector3.new(2.5, 2.5, 2.5) }, Vector3.new(0, -1.75, 0.45))
	k({ Role = "patch", Shape = B, Size = Vector3.new(1.7, 1.7, 1.7) }, Vector3.new(0, -1.95, -0.25)) -- belly patch
	k({ Shape = B, Size = Vector3.new(2.7, 2.7, 2.7) }, Vector3.new(0, -0.3, -0.65))
	k({ Role = "patch", Shape = B, Size = Vector3.new(1.3, 1.3, 1.3) }, Vector3.new(0.35, 0.35, -1.45)) -- head spot
	k({ Role = "muzzle", Shape = B, Size = Vector3.new(1.0, 1.0, 1.0), Color = Color3.fromRGB(255, 249, 242) }, Vector3.new(0, -0.8, -1.75))
	k({ Role = "nose", Shape = B, Size = Vector3.new(0.28, 0.28, 0.28), Color = Color3.fromRGB(255, 150, 175) }, Vector3.new(0, -0.6, -2.25))
	for _, sx in ipairs({ -1, 1 }) do
		-- button eyes (+ tiny shine)
		k({ Role = "eye", Shape = CY, Size = Vector3.new(0.16, 0.55, 0.55), Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(25, 22, 38) },
			Vector3.new(sx * 0.55, -0.15, -1.88), CFrame.Angles(0, math.rad(90), 0))
		k({ Role = "shine", Shape = B, Size = Vector3.new(0.15, 0.15, 0.15), Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(255, 255, 255) },
			Vector3.new(sx * 0.55 + 0.1, -0.04, -1.97))
		k({ Role = "blush", Shape = B, Size = Vector3.new(0.42, 0.42, 0.42), Color = Color3.fromRGB(255, 170, 195) }, Vector3.new(sx * 0.9, -0.65, -1.65))
		-- ears + pink inner ear
		k({ Role = "ear", Size = Vector3.new(0.85, 0.85, 0.4) }, Vector3.new(sx * 0.7, 0.85, -0.55),
			CFrame.Angles(0, 0, math.rad(-sx * 15)) * CFrame.Angles(0, 0, math.rad(45)))
		k({ Role = "inner", Size = Vector3.new(0.5, 0.5, 0.1), Color = Color3.fromRGB(255, 185, 205) }, Vector3.new(sx * 0.7, 0.82, -0.77),
			CFrame.Angles(0, 0, math.rad(-sx * 15)) * CFrame.Angles(0, 0, math.rad(45)))
		-- stitched smile
		k({ Role = "mouth", Size = Vector3.new(0.2, 0.05, 0.05), Material = Enum.Material.SmoothPlastic, Color = Color3.fromRGB(34, 36, 58) },
			Vector3.new(sx * 0.11, -0.95, -2.22), CFrame.Angles(0, 0, math.rad(sx * 25)))
		-- 4 paws
		for _, pz in ipairs({ -0.25, 1.15 }) do
			k({ Role = "paw", Shape = B, Size = Vector3.new(0.85, 0.85, 0.85), Color = Color3.fromRGB(250, 246, 240) }, Vector3.new(sx * 0.7, -2.6, pz))
		end
	end
	-- chubby curled tail
	k({ Role = "tail", Shape = B, Size = Vector3.new(0.8, 0.8, 0.8) }, Vector3.new(0, -1.6, 1.75))
	k({ Role = "tail", Shape = B, Size = Vector3.new(0.75, 0.75, 0.75) }, Vector3.new(0, -1.1, 2.15))
	k({ Role = "tail", Shape = B, Size = Vector3.new(0.75, 0.75, 0.75) }, Vector3.new(0, -0.5, 2.3))
	k({ Role = "patch", Shape = B, Size = Vector3.new(0.7, 0.7, 0.7) }, Vector3.new(0, 0.05, 2.2))
	-- seams: neck ring, over the head, down the back
	ring(Vector3.new(0, -1.15, -0.15), 1.25, 14, 0, 360, "xz")
	ring(Vector3.new(0, -0.3, -0.65), 1.37, 9, -70, 50, "yz")
	ring(Vector3.new(0, -1.75, 0.45), 1.27, 5, -120, -35, "yz")
end

local function hideRobloxBody(char)
	local function hide(d)
		if d:IsA("Accessory") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			task.defer(function() d:Destroy() end)
		elseif d:IsA("BasePart") and d.Name ~= "Kitten" then
			d.Transparency = 1
			d.CastShadow = false
		elseif d:IsA("Decal") then
			d.Transparency = 1
		end
	end
	for _, d in ipairs(char:GetDescendants()) do hide(d) end
	char.DescendantAdded:Connect(hide)
end

pickRemote.OnServerEvent:Connect(function(plr, styleName)
	local d = data[plr]
	if not d or type(styleName) ~= "string" or not STYLES[styleName] then return end
	if not owns(d, styleName) then sendData(plr) return end
	d.style = styleName
	d.dirty = true
	if plr.Character then paintKitten(plr.Character, styleName) end
	sendData(plr)
end)

buyRemote.OnServerEvent:Connect(function(plr, styleName)
	local d = data[plr]
	if not d or type(styleName) ~= "string" then return end
	local s = STYLES[styleName]
	if not s then return end
	if owns(d, styleName) then
		-- already yours: just wear it
	elseif d.fish >= s.price then
		d.fish -= s.price
		d.unlocked[styleName] = true
		flash(plr, "🎉 unlocked " .. styleName .. "!", 2)
	else
		flash(plr, "🐟 need " .. (s.price - d.fish) .. " more fish", 2)
		sendData(plr)
		return
	end
	d.style = styleName
	d.dirty = true
	if plr.Character then paintKitten(plr.Character, styleName) end
	sendData(plr)
	task.spawn(saveData, plr)
end)

local function onCharacter(plr, char)
	local hum = char:WaitForChild("Humanoid")
	hum.WalkSpeed = RUN_SPEED
	hum.UseJumpPower = true
	hum.JumpPower = 58 -- v4c: a bit floatier = easier yarn + gaps
	hum.Died:Connect(function()
		-- any death (cat, press, stuffing pit...): put the cat back BEHIND your checkpoint
		local st = state[plr]
		if st and st.start then st.deaths += 1 end
		catPause = math.max(catPause, 2.5)
		task.delay(1.2, function() resetCatFor(plr) end)
	end)
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hideRobloxBody(char)
	addKitten(char)
	local d = data[plr]
	paintKitten(char, d and d.style or "Lavender")
	local hrp = char:WaitForChild("HumanoidRootPart")
	task.wait()
	if hrp.Parent then char:PivotTo(cpCFrame(plr)) end
	local st = state[plr]
	if st and st.cp == 1 and not st.start then
		flash(plr, "🐾 move + jump · grab 🐟 to unlock cats", 5)
		dataRemote:FireClient(plr, { type = "show" }) -- open the cat picker at the start
	elseif st and st.deaths >= 2 then
		flash(plr, "😼 the Big Cat is getting tired...", 2)
	end
end

local function onPlayer(plr)
	state[plr] = { cp = 1, running = false, start = nil, won = false, best = nil, deaths = 0, gotFish = {} }
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local best = Instance.new("StringValue")
	best.Name = "Best"
	best.Value = "-"
	best.Parent = ls
	local fishStat = Instance.new("IntValue")
	fishStat.Name = "🐟"
	fishStat.Value = 0
	fishStat.Parent = ls
	ls.Parent = plr
	plr.CharacterAdded:Connect(function(char) onCharacter(plr, char) end)
	task.spawn(function()
		local d = loadData(plr)
		if plr.Parent then
			fishStat.Value = d.fish
			if plr.Character then paintKitten(plr.Character, d.style) end
			sendData(plr)
		end
	end)
	if plr.Character then task.spawn(onCharacter, plr, plr.Character) end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in ipairs(Players:GetPlayers()) do task.spawn(onPlayer, p) end
Players.PlayerRemoving:Connect(function(p)
	saveData(p)
	state[p] = nil
	data[p] = nil
end)

local function setFishStat(plr, n)
	local ls = plr:FindFirstChild("leaderstats")
	local v = ls and ls:FindFirstChild("🐟")
	if v then v.Value = n end
end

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
	do -- v4c: pastel confetti burst at the exit
		local a = exit:FindFirstChild("Confetti")
		if not a then
			a = Instance.new("Attachment")
			a.Name = "Confetti"
			a.Position = Vector3.new(0, 4, -3)
			a.Parent = exit
			local pe = Instance.new("ParticleEmitter")
			pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			pe.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, P.pink), ColorSequenceKeypoint.new(0.33, P.butter), ColorSequenceKeypoint.new(0.66, P.mint), ColorSequenceKeypoint.new(1, P.lav) })
			pe.Size = NumberSequence.new(0.9, 0.4)
			pe.Lifetime = NumberRange.new(1.5, 2.5)
			pe.Speed = NumberRange.new(18, 30)
			pe.SpreadAngle = Vector2.new(60, 60)
			pe.EmissionDirection = Enum.NormalId.Front
			pe.Acceleration = Vector3.new(0, -25, 0)
			pe.Rotation = NumberRange.new(0, 360)
			pe.RotSpeed = NumberRange.new(-200, 200)
			pe.Rate = 0
			pe.LightInfluence = 0
			pe.Parent = a
		end
		a:FindFirstChildOfClass("ParticleEmitter"):Emit(160)
	end
	task.spawn(saveData, plr)
	task.delay(5, function()
		if not state[plr] then return end
		st.cp, st.start, st.won, st.deaths = 1, nil, false, 0
		st.gotFish = {} -- fish come back for the next run
		dataRemote:FireClient(plr, { type = "fishReset" })
		catPos = Vector3.new(0, CAT_Y, -45)
		catDir = Vector3.new(0, 0, 1)
		if plr.Character then plr.Character:PivotTo(cpCFrame(plr)) end
	end)
end)

------------------------------------------------------------------
-- GAME LOOP: who is running, timer, warnings, fish
------------------------------------------------------------------
task.spawn(function()
	while true do
		task.wait(0.1)
		for plr, st in pairs(state) do
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hrp and not st.won then
				local alive = hum and hum.Health > 0
				-- checkpoints by position too (jumping over the pad used to skip it)
				if alive then
					for idx = #CHECKPOINTS, st.cp + 1, -1 do
						if hrp.Position.Z >= CHECKPOINTS[idx] and hrp.Position.Y > -3 then
							reachCheckpoint(plr, st, idx)
							break
						end
					end
					-- 🐟 fish
					local d = data[plr]
					for id, fsh in ipairs(fishList) do
						if not st.gotFish[id] and (hrp.Position - fsh.pos).Magnitude < FISH_RANGE then
							st.gotFish[id] = true
							if d then
								d.fish += 1
								d.dirty = true
								setFishStat(plr, d.fish)
								dataRemote:FireClient(plr, { type = "fish", id = id, total = d.fish })
							end
						end
					end
				end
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
			-- the client uses this for purr volume + red screen edges
			plr:SetAttribute("Chased", st.running and st.start ~= nil and (os.clock() - st.start > CAT_START_DELAY) or false)
			setText(plr, "Timer", st.start and ("⏱ " .. fmt(os.clock() - st.start)) or "⏱ 0:00.0")
		end
	end
end)

------------------------------------------------------------------
-- CAT AI: chase the closest runner, catch = jumpscare + respawn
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
		else
			speed = (target.Position.Z > 490) and CAT_FINAL_SPEED or CAT_SPEED
			-- died 2+ times at this checkpoint? the cat gets a bit tired
			local st = state[targetPlr]
			local tired = math.min(CAT_TIRED_MAX, math.max(0, (st.deaths or 0) - 1) * CAT_TIRED_STEP)
			speed *= (1 - tired)
		end
		local mouth = catPos + catDir * 13
		local toMouth = Vector3.new(target.Position.X - mouth.X, 0, target.Position.Z - mouth.Z).Magnitude
		if (toMouth < CAT_KILL_RANGE or flat < CAT_KILL_RANGE) and target.Position.Y > -6 then
			dataRemote:FireClient(targetPlr, { type = "scare" }) -- 1 s button-eye jumpscare
			kill(target.Parent)
			flash(targetPlr, "😾 THE BIG CAT GOT YOU", 2)
			catPause = 3 -- Died handler moves the cat back behind the checkpoint
			return
		end
		-- stop a bit behind so the mouth (not the body) reaches you
		if flat > 0.1 then
			goal = goal - (goal - catPos).Unit * 8
		end
	else
		goal = Vector3.new(0, CAT_Y, -45)
		speed = 10
	end

	local delta = goal - catPos
	local dist = delta.Magnitude
	if dist > 0.5 then
		local dir = delta.Unit
		catPos += dir * math.min(speed * dt, dist)
		catDir = catDir:Lerp(dir, math.min(1, dt * 6))
		if catDir.Magnitude < 0.01 then catDir = dir end
		catDir = catDir.Unit
		catMoving = true
	else
		catMoving = false
	end
	drawCat()
end)

print("🧸 Cat Factory Escape v4 loaded. Run!")
