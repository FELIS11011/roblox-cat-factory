--[[
  Cat Factory Escape v4 - CLIENT (goes in StarterPlayer > StarterPlayerScripts)
  - Bird's-eye camera that follows you (faces forward, so normal Roblox
    controls match the screen: W/↑ = up the screen, D = right)
  - Normal Roblox controls are ON again = phone joystick + jump button work
  - Better jumps: coyote time + jump buffer (0.12 s), soft blob shadow
  - Plush kitten squash-stretch (jump stretch, land squash, walk bob)
  - Chase: purr gets louder + red screen edges as the Big Cat gets near
  - Caught = 1 s button-eye jumpscare
  - 🎨 Cat picker with 🐟 prices + fish counter
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local CAM_HEIGHT = 19   -- how high the camera is (v4b: closer so the kitten is big + cute)
local CAM_BACK = 19     -- how far behind you
local LOOK_AHEAD = 6    -- looks a bit in front of you
local COYOTE = 0.12     -- you can still jump this long after running off an edge
local BUFFER = 0.12     -- a jump pressed this long before landing still counts
-- purr: swap in a real purr sound id later (rbxassetid://...). This built-in
-- sound slowed way down is just a low rumble placeholder.
-- v4c: real purr from the Creator Store ("Cat Purring (Loop without fade)", free, by DistrokidOfficial)
local PURR_SOUND_ID = "rbxassetid://129865370835231"
local PURR_SPEED = 0.85 -- a bit slower = a BIG cat

local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

-- 🔇 STUDIO MUTE: Workspace attribute "MuteInStudio" = true → every sound silent in Studio playtests.
-- Only in Studio, so the real game always has sound. Untick it in Workspace › Properties › Attributes to hear sounds.
if RunService:IsStudio() and workspace:GetAttribute("MuteInStudio") == true then
	local muteGroup = Instance.new("SoundGroup")
	muteGroup.Name = "StudioMute"
	muteGroup.Volume = 0
	muteGroup.Parent = SoundService
	local function mute(d)
		if d:IsA("Sound") then pcall(function() d.SoundGroup = muteGroup end) end
	end
	for _, d in ipairs(game:GetDescendants()) do pcall(mute, d) end
	game.DescendantAdded:Connect(function(d) pcall(mute, d) end)
end
local NAVY = Color3.fromRGB(34, 36, 58)
local CREAM = Color3.fromRGB(252, 244, 236)
local LAV = Color3.fromRGB(232, 216, 241)

------------------------------------------------------------------
-- small helpers
------------------------------------------------------------------
local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = r or UDim.new(0, 20)
	c.Parent = obj
	return c
end
local function stroke(obj, color, t)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = t
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = obj
	return s
end
local function sound(id, vol, speed, looped)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.PlaybackSpeed = speed or 1
	s.Looped = looped or false
	s.Parent = SoundService
	return s
end

------------------------------------------------------------------
-- 🐾 BLOB SHADOW (soft dark circle under the kitten, shows where you'll land)
------------------------------------------------------------------
local shadow = Instance.new("Part")
shadow.Name = "KittenShadow"
shadow.Anchored = true
shadow.CanCollide = false
shadow.CanQuery = false
shadow.CanTouch = false
shadow.CastShadow = false
shadow.Shape = Enum.PartType.Cylinder
shadow.Material = Enum.Material.SmoothPlastic
shadow.Color = NAVY
shadow.Size = Vector3.new(0.1, 4, 4)
shadow.Transparency = 1
shadow.Parent = workspace

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function updateShadow(char, hrp, hum)
	if hum.Health <= 0 then
		shadow.Transparency = 1
		return
	end
	rayParams.FilterDescendantsInstances = { char, shadow }
	local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -60, 0), rayParams)
	if not hit then
		shadow.Transparency = 1
		return
	end
	local height = math.max(0, (hrp.Position.Y - 3) - hit.Position.Y)
	local d = math.clamp(4.2 - height * 0.22, 1.4, 4.2)
	shadow.Size = Vector3.new(0.1, d, d)
	shadow.CFrame = CFrame.new(hit.Position + hit.Normal * 0.06) * CFrame.Angles(0, 0, math.rad(90))
	shadow.Transparency = 0.68 + math.min(0.25, height * 0.03) -- v4b: softer
end

------------------------------------------------------------------
-- 👀 see-through: anything between the camera and you fades
------------------------------------------------------------------
local faded = {}
local function fadeBlockers(char, hrp)
	local now = {}
	local ok, parts = pcall(function()
		return cam:GetPartsObscuringTarget({ hrp.Position, hrp.Position + Vector3.new(0, 2, 0) }, { char, shadow })
	end)
	if ok then
		for _, p in ipairs(parts) do
			if p.Transparency < 1 then
				p.LocalTransparencyModifier = 0.75
				now[p] = true
			end
		end
	end
	for p in pairs(faded) do
		if not now[p] then p.LocalTransparencyModifier = 0 end
	end
	faded = now
end

------------------------------------------------------------------
-- 🦘 JUMP: coyote time + jump buffer
------------------------------------------------------------------
local lastJumpRequest = -1
local lastGrounded = -1
local lastJumpTime = -1
local jumpedSinceGround = false
local landSquash = 0
UserInputService.JumpRequest:Connect(function() -- keyboard SPACE + phone jump button
	lastJumpRequest = os.clock()
end)

-- v4c juice: little fluff puff under the paws when you land
local function landPuff(hum)
	local hrp = hum.Parent and hum.Parent:FindFirstChild("HumanoidRootPart")
	if not hrp then return end
	local a = hrp:FindFirstChild("LandPuff")
	if not a then
		a = Instance.new("Attachment")
		a.Name = "LandPuff"
		a.Position = Vector3.new(0, -2.9, 0)
		a.Parent = hrp
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 250, 246))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1.4) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.3, 0.5)
		pe.Speed = NumberRange.new(3, 6)
		pe.SpreadAngle = Vector2.new(90, 10)
		pe.EmissionDirection = Enum.NormalId.Top
		pe.Rate = 0
		pe.Parent = a
	end
	a:FindFirstChildOfClass("ParticleEmitter"):Emit(8)
end

local function hookHumanoid(hum)
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			jumpedSinceGround = true
			lastJumpTime = os.clock()
		elseif new == Enum.HumanoidStateType.Landed then
			jumpedSinceGround = false
			landSquash = 1
			landPuff(hum)
		elseif new == Enum.HumanoidStateType.Running then
			jumpedSinceGround = false
		end
	end)
end

local function updateJump(hum)
	local now = os.clock()
	local state = hum:GetState()
	if state == Enum.HumanoidStateType.Dead or state == Enum.HumanoidStateType.Seated then return end
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if grounded and not jumpedSinceGround then
		lastGrounded = now
	end
	if now - lastJumpRequest > BUFFER or now - lastJumpTime < 0.2 then return end
	local coyote = (not grounded) and (not jumpedSinceGround) and (now - lastGrounded <= COYOTE)
	local buffered = grounded and (not jumpedSinceGround) and state ~= Enum.HumanoidStateType.Jumping
	if coyote or buffered then
		lastJumpRequest = -1
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end

------------------------------------------------------------------
-- 🧸 KITTEN SQUASH-STRETCH (moves the plush pieces closer/further apart)
------------------------------------------------------------------
local welds = {} -- [Weld] = base C0
local weldChar
local GROUND = Vector3.new(0, -3, 0)
local stretchY = 1
local function collectWelds(char)
	if weldChar ~= char then
		welds = {}
		weldChar = char
	end
	for _, p in ipairs(char:GetChildren()) do
		if p.Name == "Kitten" then
			local w = p:FindFirstChild("KittenWeld")
			if w and w:IsA("Weld") and not welds[w] then
				welds[w] = w.C0
			end
		end
	end
end
local weldScan = 0
local function updateSquash(char, hrp, hum, dt)
	weldScan -= dt
	if weldScan <= 0 or weldChar ~= char then
		weldScan = 0.5
		collectWelds(char)
	end
	local vy = hrp.AssemblyLinearVelocity.Y
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local target = grounded and 1 or (1 + math.clamp(vy / 220, -0.1, 0.14))
	landSquash = math.max(0, landSquash - dt * 6)
	target -= landSquash * 0.18
	stretchY += (target - stretchY) * math.min(1, dt * 18)
	local sxz = 1 - (stretchY - 1) * 0.5
	local moving = grounded and hum.MoveDirection.Magnitude > 0.1
	local bob = moving and math.abs(math.sin(os.clock() * 14)) * 0.18 or 0
	local scale = Vector3.new(sxz, stretchY, sxz)
	for w, base in pairs(welds) do
		local part1 = w.Part1
		if w.Parent and part1 and part1:GetAttribute("Role") == "plush" then
			-- v4c: the one-piece plush kitten really squishes (size), feet stay on the ground
			local baseSize = part1:GetAttribute("BaseSize")
			if not baseSize then
				baseSize = part1.Size
				part1:SetAttribute("BaseSize", baseSize)
			end
			local sz = baseSize * scale
			part1.Size = sz
			w.C0 = CFrame.new(GROUND + Vector3.new(0, sz.Y / 2 + bob, 0)) * base.Rotation
		elseif w.Parent then
			w.C0 = CFrame.new(GROUND + (base.Position - GROUND) * scale + Vector3.new(0, bob, 0)) * base.Rotation
		else
			welds[w] = nil
		end
	end
end

------------------------------------------------------------------
-- 😾 CHASE: purr + red screen edges
------------------------------------------------------------------
local purr = sound(PURR_SOUND_ID, 0, PURR_SPEED, true)
local edgeGui = Instance.new("ScreenGui")
edgeGui.Name = "ChaseEdges"
edgeGui.IgnoreGuiInset = true
edgeGui.ResetOnSpawn = false
edgeGui.DisplayOrder = 2
edgeGui.Parent = plr:WaitForChild("PlayerGui")
local edges = {}
for _, e in ipairs({
	{ size = UDim2.fromScale(0.2, 1), pos = UDim2.fromScale(0, 0), rot = 0 },
	{ size = UDim2.fromScale(0.2, 1), pos = UDim2.fromScale(0.8, 0), rot = 180 },
	{ size = UDim2.fromScale(1, 0.22), pos = UDim2.fromScale(0, 0), rot = 90 },
	{ size = UDim2.fromScale(1, 0.22), pos = UDim2.fromScale(0, 0.78), rot = -90 },
}) do
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = Color3.fromRGB(220, 0, 20)
	f.BackgroundTransparency = 1
	f.Size = e.size
	f.Position = e.pos
	f.Parent = edgeGui
	local g = Instance.new("UIGradient")
	g.Rotation = e.rot
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	table.insert(edges, f)
end

local catRoot
local function getCatRoot()
	if catRoot and catRoot.Parent then return catRoot end
	local m = workspace:FindFirstChild("CatFactory")
	local c = m and m:FindFirstChild("TheBigCat")
	catRoot = c and c:FindFirstChild("CatRoot")
	return catRoot
end

local danger = 0
local function updateChase(hrp, dt)
	local target = 0
	local root = getCatRoot()
	if root and plr:GetAttribute("Chased") then
		local dist = Vector3.new(hrp.Position.X - root.Position.X, 0, hrp.Position.Z - root.Position.Z).Magnitude
		target = math.clamp((48 - dist) / 34, 0, 1)
	end
	danger += (target - danger) * math.min(1, dt * 5)
	local pulse = 0.75 + 0.25 * math.sin(os.clock() * (6 + danger * 6))
	for _, f in ipairs(edges) do
		f.BackgroundTransparency = 1 - danger * 0.7 * pulse
	end
	purr.Volume = danger * 1.4
	if danger > 0.02 and not purr.IsPlaying then
		purr:Play()
	elseif danger <= 0.02 and purr.IsPlaying then
		purr:Stop()
	end
end

------------------------------------------------------------------
-- 🎥 MAIN LOOP (camera + everything above)
------------------------------------------------------------------
local hookedHum
------------------------------------------------------------------
-- 📱 v4b TOUCH ASSIST (iPad / touchscreen): ONE finger is enough.
-- Hold the joystick toward a gap or a yarn sweeper = the kitten hops by itself.
-- The jump button still works, and it's bigger.
------------------------------------------------------------------
local function isTouch()
	if plr:GetAttribute("TouchAssist") == true then return true end -- test switch (also lets keyboard players turn it on)
	local ok, pref = pcall(function() return UserInputService.PreferredInput end)
	if ok and pref ~= nil then return pref == Enum.PreferredInput.Touch end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end
local assistRay = RaycastParams.new()
assistRay.FilterType = Enum.RaycastFilterType.Exclude
local yarnBars
local barPrev = {} -- [bar] = { a = angle, t = time, w = spin speed }
-- true if a yarn sweeper will reach you in the next moment (time-to-hit, not just distance)
local function yarnThreat(p)
	if not yarnBars then
		local map = workspace:FindFirstChild("CatFactory")
		if not map then return false end
		yarnBars = {}
		for _, b in ipairs(map:GetChildren()) do
			if b.Name == "YarnBar" then table.insert(yarnBars, b) end
		end
	end
	local now = os.clock()
	local hit = false
	for _, b in ipairs(yarnBars) do
		if b.Parent then
			local c = b.Position
			local ax = b.CFrame.RightVector
			local ang = math.atan2(ax.Z, ax.X)
			local prev = barPrev[b]
			local w = prev and prev.w or 0
			if prev and now - prev.t > 0.005 then
				local d = (ang - prev.a + math.pi) % (2 * math.pi) - math.pi
				w = d / (now - prev.t)
			end
			barPrev[b] = { a = ang, t = now, w = w }
			local rel = Vector3.new(p.X - c.X, 0, p.Z - c.Z)
			local r = rel.Magnitude
			if r < b.Size.X / 2 + 1.5 and r > 3.4 and math.abs(w) > 0.1 then
				local phi = math.atan2(rel.Z, rel.X)
				local delta = ((phi - ang) * (w > 0 and 1 or -1)) % math.pi -- the bar covers both phi and phi+pi
				local tHit = delta / math.abs(w)
				local early = 1.8 / (math.abs(w) * r) -- my body is ~2 wide: the bar touches my edge first
				if tHit - early < 0.15 and tHit < math.pi / math.abs(w) - 0.15 then hit = true end
			end
		end
	end
	return hit
end

local function updateTouchAssist(char, hrp, hum)
	if not isTouch() then return end
	hum.AutoJumpEnabled = true
	local move = hum.MoveDirection
	if move.Magnitude < 0.3 then -- (tap-to-walk / MoveTo leaves MoveDirection at 0: use real speed instead)
		local v = hrp.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		if v.Magnitude > 9 then move = v.Unit end
	end
	local threat = yarnThreat(hrp.Position) -- runs every frame (tracks the spin speed)
	if hum.FloorMaterial == Enum.Material.Air then return end
	if move.Magnitude < 0.3 then -- standing still: only hop if a yarn sweeper is about to hit you
		if threat then lastJumpRequest = os.clock() end
		return
	end
	assistRay.FilterDescendantsInstances = { char, shadow }
	local p = hrp.Position
	-- never auto-hop with something right above you (stuffing presses!)
	if workspace:Raycast(p, Vector3.new(0, 12, 0), assistRay) then return end
	local ahead = workspace:Raycast(p + move.Unit * 3.2, Vector3.new(0, -9, 0), assistRay)
	local near = workspace:Raycast(p + move.Unit * 1.6, Vector3.new(0, -9, 0), assistRay)
	local jump = (not ahead) or ahead.Position.Y < p.Y - 5 or (not near) or near.Position.Y < p.Y - 5
	if not jump then -- low block in the way (like the yarn pillar): hop onto it
		local bump = workspace:Raycast(p - Vector3.new(0, 1.8, 0), move.Unit * 2.6, assistRay)
		if bump and bump.Instance.CanCollide and math.abs(bump.Normal.Y) < 0.5 then jump = true end
	end
	if threat then jump = true end
	if jump then lastJumpRequest = os.clock() end
end

local bigJumpTimer = 0
local function bigJumpButton(dt)
	bigJumpTimer -= dt
	if bigJumpTimer > 0 then return end
	bigJumpTimer = 1
	local pg = plr:FindFirstChild("PlayerGui")
	local tg = pg and pg:FindFirstChild("TouchGui")
	local jb = tg and tg:FindFirstChild("JumpButton", true)
	if jb and jb:IsA("GuiObject") and jb.AbsoluteSize.X < 150 then
		jb.AnchorPoint = Vector2.new(0, 0)
		jb.Size = UDim2.fromOffset(160, 160)
		jb.Position = UDim2.new(1, -200, 1, -200)
	end
end

------------------------------------------------------------------
-- 🕹️ v4e TOUCH CONTROLS: ALWAYS on screen on iPad / phone / touchscreen
-- Big felt joystick bottom-left (rests there, follows your thumb if you
-- touch anywhere on the left side, then goes back home).
-- Big JUMP button bottom-right (tap anywhere on the right side works too).
-- Works with a finger AND a mouse drag (Studio sends the finger as a mouse).
-- (StarterPlayer.DevTouchMovementMode = Scriptable turns Roblox's old stick off.)
------------------------------------------------------------------
local JOY_LEFT = 0.45 -- left 45% of the screen grabs the stick
local JOY_DEAD = 0.06 -- dead zone (part of the radius)
local JOY_FULL = 0.35 -- full speed at this much drag (part of the radius)
local CREAM = Color3.fromRGB(255, 246, 232)
local LAV = Color3.fromRGB(182, 174, 252)
local NAVY = Color3.fromRGB(70, 60, 110)

local joyGui = Instance.new("ScreenGui")
joyGui.Name = "OneFingerControls"
joyGui.ResetOnSpawn = false
joyGui.IgnoreGuiInset = false -- same coordinates as touch input
joyGui.DisplayOrder = 5
joyGui.Parent = plr:WaitForChild("PlayerGui")

local function roundFrame(parent, color, transp, strokeColor, strokeT)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transp
	f.BorderSizePixel = 0
	f.Active = false -- never swallow the touch
	f.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	if strokeColor then
		local s = Instance.new("UIStroke")
		s.Color = strokeColor
		s.Thickness = strokeT or 4
		s.Parent = f
	end
	return f
end
local function label(parent, text, size)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Text = text
	t.Font = Enum.Font.FredokaOne
	t.TextScaled = true
	t.TextColor3 = NAVY
	t.Size = size
	t.Parent = parent
	return t
end

-- joystick: cream felt ring + stitch ring + lavender paw thumb
local joyBase = roundFrame(joyGui, CREAM, 0.15, Color3.fromRGB(255, 255, 255), 5)
joyBase.Name = "Joystick"
local stitch = roundFrame(joyBase, CREAM, 1, LAV, 2)
stitch.Position = UDim2.fromScale(0.5, 0.5)
stitch.Size = UDim2.fromScale(0.86, 0.86)
local arrows = label(joyBase, "▲\n◀      ▶\n▼", UDim2.fromScale(0.8, 0.8))
arrows.AnchorPoint = Vector2.new(0.5, 0.5)
arrows.Position = UDim2.fromScale(0.5, 0.5)
arrows.TextColor3 = Color3.fromRGB(200, 190, 240)
arrows.TextTransparency = 0.2
local joyKnob = roundFrame(joyBase, LAV, 0.05, Color3.fromRGB(255, 255, 255), 4)
joyKnob.Name = "Paw"
joyKnob.Size = UDim2.fromScale(0.46, 0.46)
joyKnob.Position = UDim2.fromScale(0.5, 0.5)
local pad = roundFrame(joyKnob, Color3.fromRGB(255, 196, 214), 0)
pad.Size = UDim2.fromScale(0.42, 0.36)
pad.Position = UDim2.fromScale(0.5, 0.62)
for i, x in ipairs({ 0.26, 0.5, 0.74 }) do
	local toe = roundFrame(joyKnob, Color3.fromRGB(255, 196, 214), 0)
	toe.Size = UDim2.fromScale(0.17, 0.17)
	toe.Position = UDim2.fromScale(x, i == 2 and 0.24 or 0.32)
end

-- jump button (a picture: the whole right side jumps)
local jumpBtn = roundFrame(joyGui, Color3.fromRGB(255, 196, 214), 0.15, Color3.fromRGB(255, 255, 255), 5)
jumpBtn.Name = "JumpButton"
jumpBtn.AnchorPoint = Vector2.new(1, 1)
local jumpTxt = label(jumpBtn, "⬆\nJUMP", UDim2.fromScale(0.62, 0.62))
jumpTxt.AnchorPoint = Vector2.new(0.5, 0.5)
jumpTxt.Position = UDim2.fromScale(0.5, 0.5)
local jumpScale = Instance.new("UIScale")
jumpScale.Parent = jumpBtn

-- first-run hint (4 s): hand sliding on the stick + labels
local hintMove = label(joyGui, "Drag to move", UDim2.fromOffset(220, 40))
hintMove.AnchorPoint = Vector2.new(0.5, 1)
hintMove.TextStrokeColor3 = Color3.new(1, 1, 1)
hintMove.TextStrokeTransparency = 0
hintMove.Visible = false
local hintJump = hintMove:Clone()
hintJump.Text = "Tap to jump"
hintJump.Parent = joyGui
local hand = label(joyGui, "👆", UDim2.fromOffset(64, 64))
hand.AnchorPoint = Vector2.new(0.5, 0.2)
hand.Visible = false

local joyRadius, restPos = 90, Vector2.new(120, 600)
local function layout()
	local sz = joyGui.AbsoluteSize
	if sz.Y < 10 then return end
	joyRadius = math.clamp(sz.Y * 0.11, 55, 130) -- stick = ~22% of screen height
	local m = math.max(24, sz.Y * 0.04)
	restPos = Vector2.new(m + joyRadius + 8, sz.Y - m - joyRadius)
	joyBase.Size = UDim2.fromOffset(joyRadius * 2, joyRadius * 2)
	local jd = math.clamp(sz.Y * 0.22, 110, 260)
	jumpBtn.Size = UDim2.fromOffset(jd, jd)
	jumpBtn.Position = UDim2.new(1, -m - 8, 1, -m)
	hintMove.Position = UDim2.fromOffset(restPos.X, restPos.Y - joyRadius - 10)
	hintJump.Position = UDim2.new(1, -m - 8 - jd / 2, 1, -m - jd - 10)
end
layout()
joyGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

local joyKey, joyOrigin = nil, nil -- joyKey = the touch InputObject, or "mouse"
local joyVec = Vector3.zero -- camera-space move (x = right, z = back)
local jumpKeys = {}
local joyWasMoving = false
local lastTouchTime = -1

local function rest()
	joyBase.Position = UDim2.fromOffset(restPos.X, restPos.Y)
	joyKnob.Position = UDim2.fromScale(0.5, 0.5)
end

local function pickerOpen()
	local cp = plr.PlayerGui:FindFirstChild("CatPicker")
	if not cp or not cp.Enabled then return false end
	for _, d in ipairs(cp:GetChildren()) do
		if d:IsA("GuiObject") and d.Visible and d.AbsoluteSize.X > 300 then return true end
	end
	return false
end

local function showControls()
	if plr:GetAttribute("TouchAssist") == true then return true end
	if UserInputService.TouchEnabled then return true end -- iPad / phone / touchscreen / Studio iPad view
	local ok, pref = pcall(function() return UserInputService.PreferredInput end)
	return ok and pref == Enum.PreferredInput.Touch
end

local function joyMoved(pos)
	local d = pos - joyOrigin
	local len = d.Magnitude
	local dead, full = joyRadius * JOY_DEAD, joyRadius * JOY_FULL
	local knob = len > joyRadius and d.Unit * joyRadius or d
	joyKnob.Position = UDim2.new(0.5, knob.X, 0.5, knob.Y)
	if len <= dead then
		joyVec = Vector3.zero
	else
		local mag = math.clamp((len - dead) / (full - dead), 0, 1)
		joyVec = Vector3.new(d.X / len, 0, d.Y / len) * mag
	end
end

local function joyEnd()
	joyKey = nil
	joyVec = Vector3.zero
	rest()
end

local function pressStart(key, pos)
	if not joyGui.Enabled or pickerOpen() then return end
	local p = pos - joyGui.AbsolutePosition
	local sz = joyGui.AbsoluteSize
	if p.X < sz.X * JOY_LEFT then
		if joyKey then return end
		joyKey = key
		joyOrigin = p
		joyBase.Position = UDim2.fromOffset(p.X, p.Y) -- the stick jumps under your thumb
		joyKnob.Position = UDim2.fromScale(0.5, 0.5)
		joyVec = Vector3.zero
	else
		jumpKeys[key] = true
		lastJumpRequest = os.clock()
		jumpScale.Scale = 0.88
	end
end
local function pressMove(key, pos)
	if key == joyKey then joyMoved(pos - joyGui.AbsolutePosition) end
end
local function pressEnd(key)
	if key == joyKey then joyEnd() end
	if jumpKeys[key] then
		jumpKeys[key] = nil
		if not next(jumpKeys) then jumpScale.Scale = 1 end
	end
end

local function v2(input) return Vector2.new(input.Position.X, input.Position.Y) end
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.UserInputType == Enum.UserInputType.Touch then
		lastTouchTime = os.clock()
		pressStart(input, v2(input))
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if os.clock() - lastTouchTime < 0.3 or joyKey then return end -- same press already came in as a touch
		pressStart("mouse", v2(input))
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		pressMove(input, v2(input))
	elseif input.UserInputType == Enum.UserInputType.MouseMovement then
		pressMove("mouse", v2(input))
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		pressEnd(input)
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		pressEnd("mouse")
	end
end)

local hintDone = false
local pickerSeen = false
local hintStart = os.clock()
local function playHint()
	hintDone = true
	task.spawn(function()
		hintMove.Visible, hintJump.Visible, hand.Visible = true, true, true
		local t0 = os.clock()
		while os.clock() - t0 < 4 and not joyKey do
			local k = ((os.clock() - t0) % 1.3) / 1.3
			local y = math.sin(k * math.pi) * joyRadius * 0.55
			hand.Position = UDim2.fromOffset(restPos.X + 6, restPos.Y - y)
			RunService.RenderStepped:Wait()
		end
		hintMove.Visible, hintJump.Visible, hand.Visible = false, false, false
	end)
end

-- runs every frame, after Roblox's own controls, so the stick always wins
local function updateJoystick(hum)
	local show = showControls()
	joyGui.Enabled = show
	if not show then
		if joyKey then joyEnd() end
		return
	end
	if not joyKey then rest() end
	if typeof(joyKey) == "Instance" and (joyKey.UserInputState == Enum.UserInputState.End or joyKey.UserInputState == Enum.UserInputState.Cancel) then
		joyEnd()
	end
	if not hintDone then -- show the hint right after the cat picker closes
		if pickerOpen() then pickerSeen = true
		elseif pickerSeen or os.clock() - hintStart > 8 then playHint() end
	end
	if joyKey then
		hum:Move(joyVec, true)
		joyWasMoving = true
	elseif joyWasMoving then
		hum:Move(Vector3.zero, true) -- let go = stop right away
		joyWasMoving = false
	end
	if next(jumpKeys) then lastJumpRequest = os.clock() end -- hold = keep hopping
end

RunService:BindToRenderStep("CatFactoryCam", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end
	if hookedHum ~= hum then
		hookedHum = hum
		jumpedSinceGround = false
		hookHumanoid(hum)
	end

	-- camera looks toward +Z (forward), so default controls match the screen
	cam.CameraType = Enum.CameraType.Scriptable
	local focus = hrp.Position + Vector3.new(0, 0, LOOK_AHEAD)
	local goal = CFrame.lookAt(focus + Vector3.new(0, CAM_HEIGHT, -CAM_BACK), focus)
	cam.CFrame = cam.CFrame:Lerp(goal, math.min(1, dt * 7))
	fadeBlockers(char, hrp)

	updateShadow(char, hrp, hum)
	updateChase(hrp, dt)
	if hum.Health > 0 then
		updateJoystick(hum)
		updateTouchAssist(char, hrp, hum)
		updateJump(hum)
		updateSquash(char, hrp, hum, dt)
	end
end)

------------------------------------------------------------------
-- 😱 JUMPSCARE: giant red button eyes + stitched grin, 1 second
------------------------------------------------------------------
local scareGui = Instance.new("ScreenGui")
scareGui.Name = "BigCatScare"
scareGui.IgnoreGuiInset = true
scareGui.ResetOnSpawn = false
scareGui.DisplayOrder = 20
scareGui.Enabled = false
scareGui.Parent = plr.PlayerGui
local scareBg = Instance.new("Frame")
scareBg.Size = UDim2.fromScale(1, 1)
scareBg.BackgroundColor3 = NAVY
scareBg.BorderSizePixel = 0
scareBg.Parent = scareGui
local face = Instance.new("Frame") -- shakes
face.AnchorPoint = Vector2.new(0.5, 0.5)
face.Position = UDim2.fromScale(0.5, 0.5)
face.Size = UDim2.fromScale(1.1, 1.1)
face.BackgroundTransparency = 1
face.Parent = scareBg
local eyes = {}
for _, x in ipairs({ 0.3, 0.7 }) do
	local eye = Instance.new("Frame")
	eye.AnchorPoint = Vector2.new(0.5, 0.5)
	eye.Position = UDim2.fromScale(x, 0.4)
	eye.Size = UDim2.fromScale(0.34, 0.34)
	eye.BackgroundColor3 = Color3.fromRGB(255, 30, 30)
	eye.BorderSizePixel = 0
	eye.Parent = face
	corner(eye, UDim.new(0.5, 0))
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.AspectRatio = 1
	ar.Parent = eye
	stroke(eye, Color3.fromRGB(120, 0, 0), 6)
	for _, o in ipairs({ { 0.36, 0.36 }, { 0.64, 0.36 }, { 0.36, 0.64 }, { 0.64, 0.64 } }) do
		local hole = Instance.new("Frame")
		hole.AnchorPoint = Vector2.new(0.5, 0.5)
		hole.Position = UDim2.fromScale(o[1], o[2])
		hole.Size = UDim2.fromScale(0.15, 0.15)
		hole.BackgroundColor3 = Color3.fromRGB(40, 0, 0)
		hole.BorderSizePixel = 0
		hole.Parent = eye
		corner(hole, UDim.new(0.5, 0))
	end
	table.insert(eyes, eye)
end
for i = 0, 10 do -- stitched grin: curve of white dashes + cross ticks
	local x = 0.2 + i * 0.06
	local y = 0.72 + 0.35 * (x - 0.5) ^ 2 * -1 + 0.03
	local dash = Instance.new("Frame")
	dash.AnchorPoint = Vector2.new(0.5, 0.5)
	dash.Position = UDim2.fromScale(x, y)
	dash.Size = UDim2.fromScale(0.045, 0.012)
	dash.BackgroundColor3 = CREAM
	dash.BorderSizePixel = 0
	dash.Parent = face
	if i % 2 == 1 then
		local tick = Instance.new("Frame")
		tick.AnchorPoint = Vector2.new(0.5, 0.5)
		tick.Position = UDim2.fromScale(x, y)
		tick.Size = UDim2.fromScale(0.008, 0.07)
		tick.BackgroundColor3 = CREAM
		tick.BorderSizePixel = 0
		tick.Parent = face
	end
end
local scareSound = sound("rbxasset://sounds/impact_explosion_03.mp3", 0.5, 0.55)
local scaring = false
local function jumpscare()
	if scaring then return end
	scaring = true
	scareGui.Enabled = true
	scareBg.BackgroundTransparency = 0
	scareSound:Play()
	local t0 = os.clock()
	while os.clock() - t0 < 1 do
		local k = (os.clock() - t0)
		face.Position = UDim2.new(0.5, math.random(-14, 14), 0.5, math.random(-14, 14))
		for _, e in ipairs(eyes) do
			local s = 0.3 + k * 0.12 + math.random() * 0.02
			e.Size = UDim2.fromScale(s, s)
		end
		RunService.RenderStepped:Wait()
	end
	scareGui.Enabled = false
	scaring = false
end

------------------------------------------------------------------
-- 🐟 FISH counter (top-right) + hide fish you already grabbed
------------------------------------------------------------------
local hud = Instance.new("ScreenGui")
hud.Name = "FishHud"
hud.ResetOnSpawn = false
hud.Parent = plr.PlayerGui
local fishLabel = Instance.new("TextLabel")
fishLabel.AnchorPoint = Vector2.new(1, 0)
fishLabel.Position = UDim2.new(1, -16, 0, 64)
fishLabel.Size = UDim2.fromOffset(120, 46)
fishLabel.BackgroundColor3 = CREAM
fishLabel.Font = Enum.Font.FredokaOne
fishLabel.TextSize = 26
fishLabel.TextColor3 = NAVY
fishLabel.Text = "🐟 0"
fishLabel.Parent = hud
corner(fishLabel, UDim.new(0, 23))
stroke(fishLabel, LAV, 3)
local fishScale = Instance.new("UIScale")
fishScale.Parent = fishLabel
local popSound = sound("rbxasset://sounds/volume_slider.ogg", 0.7, 1.6)

local function fishModel(id)
	local m = workspace:FindFirstChild("CatFactory")
	local folder = m and m:FindFirstChild("Fish")
	return folder and folder:FindFirstChild("Fish" .. id)
end
local function showFish(root, visible)
	if not root then return end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = visible and 0 or 1
		elseif d:IsA("PointLight") then
			d.Enabled = visible
		end
	end
	local l = root:FindFirstChildOfClass("PointLight")
	if l then l.Enabled = visible end
end
local hiddenFish = {}

------------------------------------------------------------------
-- 🎨 CAT STYLE PICKER (styles + prices come from the server)
------------------------------------------------------------------
local pickRemote = ReplicatedStorage:WaitForChild("PickCatStyle")
local buyRemote = ReplicatedStorage:WaitForChild("BuyCatStyle")
local dataRemote = ReplicatedStorage:WaitForChild("CatData")

local myFish, unlocked, current, styles = 0, {}, "Lavender", {}

local gui = Instance.new("ScreenGui")
gui.Name = "CatPicker"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 5
gui.Parent = plr.PlayerGui

local PW, PH = 540, 540
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PW, PH)
panel.BackgroundColor3 = CREAM
panel.Visible = false
panel.Parent = gui
corner(panel, UDim.new(0, 30))
stroke(panel, LAV, 5)
local scale = Instance.new("UIScale") -- shrink on small screens (phones)
scale.Parent = panel
local function fit()
	local v = cam.ViewportSize
	scale.Scale = math.min(1, (v.X - 20) / PW, (v.Y - 20) / PH)
end
fit()
cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(0, 12)
title.Size = UDim2.new(1, 0, 0, 48)
title.Font = Enum.Font.FredokaOne
title.TextSize = 38
title.TextColor3 = NAVY
title.Text = "🎨 Pick your cat!"
title.Parent = panel
local sub = Instance.new("TextLabel")
sub.BackgroundTransparency = 1
sub.Position = UDim2.fromOffset(0, 58)
sub.Size = UDim2.new(1, 0, 0, 26)
sub.Font = Enum.Font.FredokaOne
sub.TextSize = 22
sub.TextColor3 = Color3.fromRGB(120, 110, 150)
sub.Text = "you have 🐟 0"
sub.Parent = panel

local grid = Instance.new("Frame")
grid.BackgroundTransparency = 1
grid.Position = UDim2.fromOffset(22, 94)
grid.Size = UDim2.new(1, -44, 0, 340)
grid.Parent = panel
local layout = Instance.new("UIGridLayout")
layout.CellSize = UDim2.fromOffset(152, 102)
layout.CellPadding = UDim2.fromOffset(12, 12)
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = grid

local buttons = {} -- [name] = { button, stroke, style }
local function isDark(c)
	return (c.R * 0.3 + c.G * 0.59 + c.B * 0.11) < 0.45
end
local function owned(st)
	return st.price == 0 or unlocked[st.name] == true
end
local function refresh()
	sub.Text = "you have 🐟 " .. myFish
	fishLabel.Text = "🐟 " .. myFish
	for i, st in ipairs(styles) do
		local entry = buttons[st.name]
		if not entry then
			local b = Instance.new("TextButton")
			b.Name = st.name
			b.LayoutOrder = i
			b.AutoButtonColor = true
			b.Font = Enum.Font.FredokaOne
			b.TextSize = 22
			b.TextWrapped = true
			b.Parent = grid
			corner(b, UDim.new(0, 22))
			local s = stroke(b, LAV, 2)
			entry = { button = b, stroke = s, style = st }
			buttons[st.name] = entry
			b.Activated:Connect(function()
				local style = entry.style
				if owned(style) then
					current = style.name
					pickRemote:FireServer(style.name) -- kitten recolours right away
				else
					buyRemote:FireServer(style.name) -- server checks your fish
				end
				refresh()
			end)
		end
		entry.style = st
		local b = entry.button
		b.BackgroundColor3 = st.body
		b.TextColor3 = isDark(st.body) and Color3.fromRGB(255, 235, 170) or NAVY
		if owned(st) then
			b.Text = "🐱\n" .. st.name
			b.BackgroundTransparency = 0
		else
			b.Text = "🔒 " .. st.price .. " 🐟\n" .. st.name
			b.BackgroundTransparency = 0.35
		end
		local sel = (st.name == current)
		entry.stroke.Thickness = sel and 6 or 2
		entry.stroke.Color = sel and NAVY or LAV
	end
end

local go = Instance.new("TextButton")
go.AnchorPoint = Vector2.new(0.5, 1)
go.Position = UDim2.new(0.5, 0, 1, -16)
go.Size = UDim2.fromOffset(220, 56)
go.BackgroundColor3 = Color3.fromRGB(252, 219, 199)
go.Font = Enum.Font.FredokaOne
go.TextSize = 30
go.TextColor3 = NAVY
go.Text = "Let's go 🐾"
go.Parent = panel
corner(go, UDim.new(0, 28))
stroke(go, NAVY, 2)
go.Activated:Connect(function() panel.Visible = false end)

-- small "🎨 Cat" button top-left to open it again anytime
local open = Instance.new("TextButton")
open.Position = UDim2.fromOffset(16, 64)
open.Size = UDim2.fromOffset(110, 46)
open.BackgroundColor3 = CREAM
open.Font = Enum.Font.FredokaOne
open.TextSize = 24
open.TextColor3 = NAVY
open.Text = "🎨 Cat"
open.Parent = gui
corner(open, UDim.new(0, 23))
stroke(open, LAV, 3)
open.Activated:Connect(function() panel.Visible = not panel.Visible end)

dataRemote.OnClientEvent:Connect(function(msg)
	if type(msg) ~= "table" then return end
	if msg.type == "data" then
		myFish = msg.fish or 0
		unlocked = msg.unlocked or {}
		current = msg.style or current
		styles = msg.styles or styles
		refresh()
	elseif msg.type == "fish" then
		myFish = msg.total or myFish
		hiddenFish[msg.id] = true
		showFish(fishModel(msg.id), false)
		popSound:Play()
		fishScale.Scale = 1.35
		TweenService:Create(fishScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		refresh()
	elseif msg.type == "fishReset" then
		for id in pairs(hiddenFish) do showFish(fishModel(id), true) end
		hiddenFish = {}
	elseif msg.type == "scare" then
		task.spawn(jumpscare)
	elseif msg.type == "show" then
		panel.Visible = true
	end
end)
panel.Visible = true -- show at the very start too
