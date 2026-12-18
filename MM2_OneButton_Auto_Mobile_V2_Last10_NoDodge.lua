-- MM2 ONE BUTTON AUTO v2.1: v2 smooth aim + murderer attacks in last 10 seconds
-- Experimental mobile client script. Not a guaranteed server-side win.
-- One button: role-aware automation and ESP, tap again to stop.
-- Sheriff/Hero: smoothly aim at visible murderer every rendered frame. Never fires.
-- Designed for Murder Mystery 2; no external loaders or downloaded code.

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer
local Workspace = game:GetService("Workspace")

local env = (type(getgenv) == "function" and getgenv()) or _G
if env.MM2_ONE_BUTTON_STATE and type(env.MM2_ONE_BUTTON_STATE.shutdown) == "function" then
    pcall(env.MM2_ONE_BUTTON_STATE.shutdown)
end

local state = { running = true, enabled = false, roles = {}, lastRoleUpdate = 0,
    lastGrab = 0, hitAt = {}, busy = false, aiming = false }
env.MM2_ONE_BUTTON_STATE = state

local ROLE_COLORS = {
    Murderer = Color3.fromRGB(255, 58, 69),
    Sheriff = Color3.fromRGB(52, 150, 255),
    Hero = Color3.fromRGB(52, 150, 255),
    Innocent = Color3.fromRGB(60, 235, 113),
}
local ROLE_RU = {Murderer="УБИЙЦА",Sheriff="ШЕРИФ",Hero="ГЕРОЙ",Innocent="МИРНЫЙ",Unknown="НЕТ РОЛИ"}
local ROLE_SET = {Murderer=true, Sheriff=true, Hero=true, Innocent=true}

local function rootOf(player)
    local char = player and player.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not (char and hum and root and hum.Health > 0) then return nil end
    return root, hum, char
end

local function hasTool(player, name)
    if not player then return nil end
    local character = player.Character
    local bag = player:FindFirstChildOfClass("Backpack")
    local function scan(parent)
        if not parent then return nil end
        for _, obj in ipairs(parent:GetChildren()) do
            if obj:IsA("Tool") and obj.Name:lower():find(name:lower(), 1, true) then
                return obj
            end
        end
    end
    return scan(character) or scan(bag)
end

local function fallbackRole(player)
    if hasTool(player, "Knife") then return "Murderer" end
    if hasTool(player, "Gun") then return "Sheriff" end
    return "Unknown" -- no false assumption that a hidden knife means Innocent
end

local function roleOf(player)
    if not player then return "Unknown" end
    if os.clock() - state.lastRoleUpdate < 5 then
        local role = state.roles[player.Name]
        if ROLE_SET[role] then return role end
    end
    return fallbackRole(player)
end

local function findDrop()
    local obj = Workspace:FindFirstChild("GunDrop", true)
    if not obj then return nil end
    if obj:IsA("BasePart") then return obj end
    return obj:FindFirstChildWhichIsA("BasePart", true)
end

local function getRoleRemote()
    local remote = RS:FindFirstChild("GetPlayerData", true)
    if remote and remote:IsA("RemoteFunction") then return remote end
end

local gui = Instance.new("ScreenGui")
gui.Name = "MM2_OneButton_RU"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global

local parentGui
if type(gethui) == "function" then
    local ok, val = pcall(gethui)
    if ok and typeof(val) == "Instance" then parentGui = val end
end
if not parentGui then
    local ok, core = pcall(function() return game:GetService("CoreGui") end)
    if ok then parentGui = core end
end
if parentGui then
    local ok = pcall(function() gui.Parent = parentGui end)
    if not ok then parentGui = nil end
end
if not parentGui then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local btn = Instance.new("TextButton")
btn.Name = "OnlyButton"
btn.Size = UDim2.fromOffset(196, 66)
btn.Position = UDim2.fromScale(0.055, 0.21)
btn.BackgroundColor3 = Color3.fromRGB(85, 32, 45)
btn.BorderSizePixel = 0
btn.ZIndex = 99
btn.Font = Enum.Font.GothamBold
btn.TextColor3 = Color3.new(1, 1, 1)
btn.TextSize = 14
btn.TextWrapped = true
btn.AutoButtonColor = true
btn.Text = "MM2 AUTO: ВЫКЛ\nНАЖМИ, ЧТОБЫ ВКЛЮЧИТЬ"
btn.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 14)
corner.Parent = btn
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(220, 220, 235)
stroke.Transparency = 0.25
stroke.Thickness = 1.5
stroke.Parent = btn

-- Mobile drag: one and only one button, no extra menus.
local dragging, dragInput, dragStart, startPosition = false, nil, nil, nil
btn.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
        dragging = true
        dragStart = input.Position
        startPosition = btn.Position
    end
end)
btn.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseMovement then
        dragInput = input
    end
end)
btn.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
end)
local dragConn = UserInputService.InputChanged:Connect(function(input)
    if dragging and input == dragInput and dragStart and startPosition then
        local delta = input.Position - dragStart
        btn.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X,
                                  startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
    end
end)

local function clearEsp()
    for _, player in ipairs(Players:GetPlayers()) do
        local c = player.Character
        if c then
            local h = c:FindFirstChild("MM2_Auto_RoleHighlight")
            if h then h:Destroy() end
            local head = c:FindFirstChild("Head")
            local label = head and head:FindFirstChild("MM2_Auto_RoleLabel")
            if label then label:Destroy() end
        end
    end
end

function state.shutdown()
    state.enabled = false
    state.running = false
    if dragConn then dragConn:Disconnect() end
    pcall(function() RunService:UnbindFromRenderStep("MM2_SMOOTH_AIM_CAMERA") end)
    clearEsp()
    if gui then gui:Destroy() end
end

local statusText = ""
local function updateButton(extra)
    if not state.running or not btn.Parent then return end
    local role = roleOf(LocalPlayer)
    if state.enabled then
        btn.BackgroundColor3 = Color3.fromRGB(20, 109, 70)
        local status = extra or ((role == "Sheriff" or role == "Hero") and (state.aiming and "ПРИЦЕЛ НА УБИЙЦЕ" or "НАВЕДЕНИЕ: ОЖИДАНИЕ") or (ROLE_RU[role] or "НЕТ РОЛИ"))
        btn.Text = "MM2 AUTO: ВКЛ\n" .. status
    else
        btn.BackgroundColor3 = Color3.fromRGB(85, 32, 45)
        btn.Text = "MM2 AUTO: ВЫКЛ\nНАЖМИ, ЧТОБЫ ВКЛЮЧИТЬ"
    end
end

btn.Activated:Connect(function()
    state.enabled = not state.enabled
    state.busy = false
    state.hitAt = {}
    state.aiming = false
    if not state.enabled then clearEsp() end
    updateButton()
end)

local function refreshESP()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local root, _, char = rootOf(player)
            if root then
                local role = roleOf(player)
                local color = ROLE_COLORS[role] or Color3.fromRGB(160,160,160)
                local highlight = char:FindFirstChild("MM2_Auto_RoleHighlight")
                if not highlight then
                    highlight = Instance.new("Highlight")
                    highlight.Name = "MM2_Auto_RoleHighlight"
                    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    highlight.Adornee = char
                    highlight.FillTransparency = 0.72
                    highlight.OutlineTransparency = 0
                    highlight.Parent = char
                end
                highlight.FillColor = color
                highlight.OutlineColor = color
                local head = char:FindFirstChild("Head")
                if head then
                    local bill = head:FindFirstChild("MM2_Auto_RoleLabel")
                    if not bill then
                        bill = Instance.new("BillboardGui")
                        bill.Name = "MM2_Auto_RoleLabel"
                        bill.AlwaysOnTop = true
                        bill.Size = UDim2.fromOffset(160,30)
                        bill.StudsOffset = Vector3.new(0, 2.7, 0)
                        bill.MaxDistance = 250
                        bill.Parent = head
                        local text = Instance.new("TextLabel")
                        text.Name = "Role"
                        text.Size = UDim2.fromScale(1, 1)
                        text.BackgroundTransparency = 1
                        text.Font = Enum.Font.GothamBlack
                        text.TextSize = 14
                        text.TextStrokeTransparency = 0.25
                        text.Parent = bill
                    end
                    local label = bill:FindFirstChild("Role")
                    if label then
                        label.Text = player.DisplayName .. " | " .. (ROLE_RU[role] or "НЕИЗВЕСТНО")
                        label.TextColor3 = color
                    end
                end
            end
        end
    end
end

-- Server-provided role table; cached so the remote is NOT called every frame.
task.spawn(function()
    while state.running do
        if state.enabled then
            local remote = getRoleRemote()
            if remote then
                local ok, data = pcall(function() return remote:InvokeServer() end)
                if ok and type(data) == "table" then
                    local nextRoles = {}
                    for username, info in pairs(data) do
                        if type(info) == "table" then
                            local r = info.Role or info.role
                            if ROLE_SET[r] then nextRoles[tostring(username)] = r end
                        end
                    end
                    state.roles = nextRoles
                    state.lastRoleUpdate = os.clock()
                end
            end
        end
        task.wait(1.2)
    end
end)

-- Innocent: take dropped gun, then return to the exact original CFrame.
local function collectGun()
    local root = rootOf(LocalPlayer)
    local drop = findDrop()
    if not (root and drop and drop.Parent) then return end
    if os.clock() - state.lastGrab < 2.3 then return end
    state.lastGrab = os.clock()
    local initialRoot = root
    local oldCFrame = root.CFrame
    local currentChar = LocalPlayer.Character
    state.busy = true
    updateButton("МИРНЫЙ | ПОДБИРАЮ ПИСТОЛЕТ")
    pcall(function()
        root.CFrame = CFrame.new(drop.Position + Vector3.new(0, 1.7, 0))
        if type(firetouchinterest) == "function" then
            firetouchinterest(root, drop, 0)
            firetouchinterest(root, drop, 1)
        end
    end)
    task.wait(0.23)
    if rootOf(LocalPlayer) == initialRoot and LocalPlayer.Character == currentChar then
        pcall(function() root.CFrame = oldCFrame end)
    end
    state.busy = false
end

-- Sheriff/Hero: NO auto-shot. Camera is smoothly steered on every rendered frame.
-- To avoid dragging the camera around while walking, aim only with a gun in hand.
-- The murderer's tool may be hidden; their role comes from GetPlayerData.
local AIM_RESPONSE = 19       -- larger = faster, still interpolation every frame
local AIM_MAX_LEAD = 0.07    -- predict a small amount of target movement
local AIM_RADIUS_RATIO = 0.82 -- screen-space aim region (relative to smaller screen axis)
local AIM_DEADZONE = math.rad(0.10)

local function equippedGun()
    local char = LocalPlayer.Character
    if not char then return nil end
    for _, item in ipairs(char:GetChildren()) do
        if item:IsA("Tool") and item.Name:lower():find("gun", 1, true) then
            return item
        end
    end
    return nil
end

local function canSeeFromCamera(camera, target, targetPoint, myCharacter)
    local character = target.Character
    if not character then return false end
    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.FilterDescendantsInstances = {myCharacter, camera}
    rayParams.IgnoreWater = true
    local origin = camera.CFrame.Position
    local direction = targetPoint - origin
    if direction.Magnitude < 0.01 then return true end
    local result = Workspace:Raycast(origin, direction, rayParams)
    return (not result) or result.Instance:IsDescendantOf(character)
end

local function murdererInView(camera, myCharacter)
    local view = camera.ViewportSize
    local center = Vector2.new(view.X / 2, view.Y / 2)
    local limit = math.clamp(math.min(view.X, view.Y) * AIM_RADIUS_RATIO, 175, 450)
    local bestPoint, bestDistance = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and roleOf(player) == "Murderer" then
            local root, _, char = rootOf(player)
            if root then
                local head = char:FindFirstChild("Head")
                local point = head and head.Position or (root.Position + Vector3.new(0, 1.2, 0))
                local screenPos, onScreen = camera:WorldToViewportPoint(point)
                if onScreen and screenPos.Z > 0 then
                    local distance = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
                    if distance < limit and distance < bestDistance and canSeeFromCamera(camera, player, point, myCharacter) then
                        bestPoint, bestDistance = root, distance
                    end
                end
            end
        end
    end
    return bestPoint
end

-- Bind AFTER the default camera update, so the aim follows each frame, not once per second.
-- This never invokes gun remotes, equips a weapon, or fires the tool.
pcall(function() RunService:UnbindFromRenderStep("MM2_SMOOTH_AIM_CAMERA") end)
RunService:BindToRenderStep("MM2_SMOOTH_AIM_CAMERA", Enum.RenderPriority.Camera.Value + 1, function(deltaTime)
    state.aiming = false
    if not (state.running and state.enabled) then return end
    local myRole = roleOf(LocalPlayer)
    if myRole ~= "Sheriff" and myRole ~= "Hero" then return end
    local _, _, myChar = rootOf(LocalPlayer)
    if not myChar or not equippedGun() then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local targetRoot = murdererInView(camera, myChar)
    if not targetRoot or not targetRoot.Parent then return end

    local targetPoint = targetRoot.Position + Vector3.new(0, 1.2, 0)
        + targetRoot.AssemblyLinearVelocity * AIM_MAX_LEAD
    -- Keep LOS check strict even when predicting moving target motion.
    if (targetPoint - camera.CFrame.Position).Magnitude < 0.1 then return end
    local desired = CFrame.lookAt(camera.CFrame.Position, targetPoint)
    local current = camera.CFrame
    local dot = math.clamp(current.LookVector:Dot(desired.LookVector), -1, 1)
    if math.acos(dot) > AIM_DEADZONE then
        local alpha = 1 - math.exp(-AIM_RESPONSE * math.clamp(deltaTime, 0, 0.08))
        camera.CFrame = current:Lerp(desired, alpha)
    end
    state.aiming = true
end)

-- Only change from V2: murderer auto-attack is allowed during final 10 seconds.
-- Read the displayed in-round timer, never infer it from elapsed wall-clock time.
local function lastTenSeconds()
    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
    if not pg then return false, nil end
    local main = pg:FindFirstChild("MainGUI") or pg:FindFirstChild("MainGui")
    local gameFrame = main and main:FindFirstChild("Game")
    local timer = gameFrame and gameFrame:FindFirstChild("Timer")
    if not (timer and timer:IsA("GuiObject") and timer.Visible) then return false, nil end
    local label = timer:FindFirstChild("XPText", true)
    if not (label and label:IsA("TextLabel") and label.Visible) then return false, nil end
    local raw = label.Text:lower()
    local m, sec = raw:match("(%d+)%s*:%s*(%d%d)")
    local remain
    if m then
        remain = tonumber(m) * 60 + tonumber(sec)
    else
        m, sec = raw:match("(%d+)%s*m%s*(%d+)%s*s")
        if m then
            remain = tonumber(m) * 60 + tonumber(sec)
        else
            sec = raw:match("^%s*(%d+)%s*s?%s*$")
            remain = sec and tonumber(sec) or nil
        end
    end
    if not remain or remain <= 0 or remain > 600 then return false, nil end
    return remain <= 10, remain
end

-- Keep the original knife-equipping behavior for the murderer role.
local function equip(name)
    local root, hum, char = rootOf(LocalPlayer)
    if not root then return nil end
    local tool = hasTool(LocalPlayer, name)
    if tool and tool.Parent ~= char then pcall(function() hum:EquipTool(tool) end) end
    return tool
end

-- Murderer: approach each currently living target and attempt to stab.
local function approachAndStab(target)
    local myRoot, myHum, myChar = rootOf(LocalPlayer)
    local targetRoot = rootOf(target)
    if not myRoot or not targetRoot then return end
    local knife = equip("Knife")
    if not knife then return end
    state.busy = true
    updateButton("УБИЙЦА | " .. target.Name:sub(1,12))
    local targetPosition = targetRoot.Position - targetRoot.CFrame.LookVector * 2
    -- Short flight rather than an instant snap; every step is cancelable.
    local steps = math.clamp(math.floor((myRoot.Position - targetPosition).Magnitude / 9), 4, 12)
    for i = 1, steps do
        if not (state.enabled and state.running and roleOf(LocalPlayer) == "Murderer"
            and lastTenSeconds() and rootOf(LocalPlayer) == myRoot and rootOf(target) and knife.Parent) then break end
        targetRoot = rootOf(target)
        local goal = targetRoot.Position - targetRoot.CFrame.LookVector * 2
        local newPos = myRoot.Position:Lerp(goal, 1 / (steps - i + 1))
        pcall(function() myRoot.CFrame = CFrame.lookAt(newPos, targetRoot.Position) end)
        task.wait(0.025)
    end
    if state.enabled and roleOf(LocalPlayer) == "Murderer" and rootOf(target)
        and lastTenSeconds() and rootOf(LocalPlayer) == myRoot then
        for _ = 1, 3 do
            if not (state.enabled and lastTenSeconds() and rootOf(LocalPlayer) == myRoot) then break end
            pcall(function() knife:Activate() end)
            local handle = knife:FindFirstChild("Handle") or knife:FindFirstChild("Blade")
            local hitPart = target.Character and (target.Character:FindFirstChild("HumanoidRootPart") or target.Character:FindFirstChild("UpperTorso"))
            if handle and hitPart and type(firetouchinterest) == "function" then
                pcall(function()
                    firetouchinterest(handle, hitPart, 0)
                    firetouchinterest(handle, hitPart, 1)
                end)
            end
            task.wait(0.08)
        end
    end
    state.hitAt[target.UserId] = os.clock()
    state.busy = false
end

local function chooseTarget()
    local myRoot = rootOf(LocalPlayer)
    if not myRoot then return nil end
    local closest, dist = nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and rootOf(p) then
            local last = state.hitAt[p.UserId] or -math.huge
            if os.clock() - last >= 2.6 then
                local tRoot = rootOf(p)
                local d = (tRoot.Position - myRoot.Position).Magnitude
                if d < dist then closest, dist = p, d end
            end
        end
    end
    return closest
end

-- Unified controller. Never continue a previous attempt after death / role change.
task.spawn(function()
    while state.running do
        if state.enabled and not state.busy then
            local root = rootOf(LocalPlayer)
            local role = roleOf(LocalPlayer)
            if root then
                if role == "Innocent" then
                    if not hasTool(LocalPlayer, "Gun") then collectGun() end
                elseif role == "Murderer" then
                    -- No auto-attack before 00:10. Unknown timer = no attack.
                    if lastTenSeconds() then
                        local target = chooseTarget()
                        if target then approachAndStab(target) end
                    end
                end
            end
        end
        task.wait(0.18)
    end
end)

task.spawn(function()
    while state.running do
        if state.enabled then
            pcall(refreshESP)
            if not state.busy then updateButton() end
        end
        task.wait(0.85)
    end
end)

print("MM2 AUTO V2.1: smooth Sheriff/Hero aim preserved, murderer only in final 10s. No dodge.")
