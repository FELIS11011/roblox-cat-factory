--[[
  Cat Factory Escape v2 - CLIENT (goes in StarterPlayer > StarterPlayerScripts)
  - Bird's-eye camera that follows you
  - Easy controls: you run forward by yourself
      A / D  or  ← / →  = steer
      SPACE or ↑       = jump
      S  or  ↓         = slow down / stop
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CAM_HEIGHT = 34   -- how high the camera is
local CAM_BACK = 22     -- how far behind you
local LOOK_AHEAD = 7    -- looks a bit in front of you

local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

-- turn off normal Roblox controls (we do our own easy ones)
task.spawn(function()
	local ok, controls = pcall(function()
		local pm = require(plr:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
		return pm:GetControls()
	end)
	if ok and controls then
		controls:Disable()
	end
end)

local function down(...)
	for _, key in ipairs({ ... }) do
		if UserInputService:IsKeyDown(key) then return true end
	end
	return false
end

local K = Enum.KeyCode
RunService:BindToRenderStep("CatFactoryCam", Enum.RenderPriority.Camera.Value + 1, function(dt)
	local char = plr.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum then return end

	-- camera
	cam.CameraType = Enum.CameraType.Scriptable
	local focus = hrp.Position + Vector3.new(0, 0, LOOK_AHEAD)
	local goal = CFrame.lookAt(focus + Vector3.new(0, CAM_HEIGHT, -CAM_BACK), focus)
	cam.CFrame = cam.CFrame:Lerp(goal, math.min(1, dt * 7))

	-- controls (track always goes +Z; camera looks +Z so screen-right = world -X)
	if hum.Health <= 0 then return end
	local x = 0
	if down(K.A, K.Left) then x += 1 end
	if down(K.D, K.Right) then x -= 1 end
	local forward = down(K.S, K.Down) and 0 or 1
	local dir = Vector3.new(x * 0.85, 0, forward)
	if dir.Magnitude > 0 then dir = dir.Unit end
	hum:Move(dir, false)
	if down(K.Space, K.Up) then
		hum.Jump = true
	end
end)
