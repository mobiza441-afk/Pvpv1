if getgenv().TwoK then pcall(getgenv().TwoK.Stop) end
local Hub = { Running = true, Flags = { BoxESP = true, HealthBarESP = true, DistESP = true, XRay = false, XRayLevel = 0.5, MaxDist = 3000, BoxColor = Color3.fromRGB(0, 255, 200) }, Conns = {} }
getgenv().TwoK = Hub

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

if PlayerGui:FindFirstChild("R6BoxDisplay") then PlayerGui.R6BoxDisplay:Destroy() end

local ESPGui = Instance.new("ScreenGui")
ESPGui.Name = "R6BoxDisplay"
ESPGui.IgnoreGuiInset = true
ESPGui.ResetOnSpawn = false
ESPGui.Parent = PlayerGui

local Boxes = {}
local BODY_PARTS = {"Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg"}

local function CreateBox(player)
    if player == LocalPlayer then return end
    if Boxes[player] then return end

    local container = Instance.new("Frame")
    container.Name = player.Name .. "_Container"
    container.BackgroundTransparency = 1
    container.BorderSizePixel = 0
    container.Visible = false
    container.Parent = ESPGui

    local frame = Instance.new("Frame")
    frame.Name = "Box"
    frame.BackgroundTransparency = 1
    frame.BorderSizePixel = 0
    frame.Size = UDim2.new(1, 0, 1, 0)
    frame.Parent = container

    local stroke = Instance.new("UIStroke")
    stroke.Name = "Stroke"
    stroke.Color = Hub.Flags.BoxColor
    stroke.Thickness = 1
    stroke.Parent = frame

    local healthBarBg = Instance.new("Frame")
    healthBarBg.Name = "HealthBarBg"
    healthBarBg.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
    healthBarBg.BackgroundTransparency = 0.3
    healthBarBg.BorderSizePixel = 0
    healthBarBg.Position = UDim2.new(0, -5, 0, 0)
    healthBarBg.Size = UDim2.new(0, 2, 1, 0)
    healthBarBg.Parent = container

    local healthBar = Instance.new("Frame")
    healthBar.Name = "HealthBar"
    healthBar.BackgroundColor3 = Color3.fromRGB(0, 255, 0)
    healthBar.BorderSizePixel = 0
    healthBar.AnchorPoint = Vector2.new(0, 1)
    healthBar.Position = UDim2.new(0, 0, 1, 0)
    healthBar.Size = UDim2.new(1, 0, 1, 0)
    healthBar.Parent = healthBarBg

    local distText = Instance.new("TextLabel")
    distText.Name = "DistText"
    distText.BackgroundTransparency = 1
    distText.Position = UDim2.new(0, -50, 1, 1)
    distText.Size = UDim2.new(1, 100, 0, 14)
    distText.Font = Enum.Font.GothamBold
    distText.TextColor3 = Color3.fromRGB(255, 255, 255)
    distText.TextSize = 10
    distText.TextStrokeTransparency = 0.4
    distText.Text = "0m"
    distText.Parent = container

    Boxes[player] = { Container = container, Frame = frame, Stroke = stroke, HealthBarBg = healthBarBg, HealthBar = healthBar, DistText = distText, Position = nil, Size = nil }
end

local function RemoveBox(player)
    local data = Boxes[player]
    if data then
        pcall(function() data.Container:Destroy() end)
        Boxes[player] = nil
    end
end

for _, p in ipairs(Players:GetPlayers()) do CreateBox(p) end
table.insert(Hub.Conns, Players.PlayerAdded:Connect(CreateBox))
table.insert(Hub.Conns, Players.PlayerRemoving:Connect(RemoveBox))

local originalTransparency = {}
local cachedParts = {}
local isCached = false

local function CacheWorldParts()
    if isCached then return end
    cachedParts = {}
    for _, desc in ipairs(workspace:GetDescendants()) do
        if desc:IsA("BasePart") then
            local isChar = false
            for _, pl in ipairs(Players:GetPlayers()) do
                if pl.Character and desc:IsDescendantOf(pl.Character) then
                    isChar = true
                    break
                end
            end
            if not isChar then
                table.insert(cachedParts, desc)
            end
        end
    end
    isCached = true
end

local function SetXRay(enabled)
    if enabled then
        if not isCached then CacheWorldParts() end
        local targetTrans = Hub.Flags.XRayLevel or 0.5
        for _, desc in ipairs(cachedParts) do
            if desc and desc.Parent then
                if originalTransparency[desc] == nil then
                    originalTransparency[desc] = desc.Transparency
                end
                desc.Transparency = targetTrans
                desc.LocalTransparencyModifier = 0
            end
        end
    else
        for _, desc in ipairs(cachedParts) do
            if desc and desc.Parent and originalTransparency[desc] ~= nil then
                desc.Transparency = originalTransparency[desc]
            end
        end
        originalTransparency = {}
    end
end

local conn = RunService.RenderStepped:Connect(function(dt)
    if not Hub.Running then return end
    local camera = workspace.CurrentCamera
    if not camera then return end

    local alpha = 1 - math.exp(-35 * dt)
    local maxDist = Hub.Flags.MaxDist or 3000
    local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")

    if Hub.Flags.XRay then
        SetXRay(true)
    else
        SetXRay(false)
    end

    for player, data in pairs(Boxes) do
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local rootPart = character and character:FindFirstChild("HumanoidRootPart")

        local dist = 99999
        if myRoot and rootPart then
            dist = (myRoot.Position - rootPart.Position).Magnitude
        end

        if not humanoid or humanoid.Health <= 0 or dist > maxDist then
            data.Container.Visible = false
            data.Position = nil
            data.Size = nil
            continue
        end

        local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
        local found = false

        for _, name in ipairs(BODY_PARTS) do
            local part = character:FindFirstChild(name)
            if part and part:IsA("BasePart") then
                local half = part.Size / 2
                for x = -1, 1, 2 do
                    for y = -1, 1, 2 do
                        for z = -1, 1, 2 do
                            local worldPos = part.CFrame:PointToWorldSpace(Vector3.new(half.X * x, half.Y * y, half.Z * z))
                            local screenPos, onScreen = camera:WorldToViewportPoint(worldPos)
                            if screenPos.Z > 0 then
                                minX = math.min(minX, screenPos.X)
                                minY = math.min(minY, screenPos.Y)
                                maxX = math.max(maxX, screenPos.X)
                                maxY = math.max(maxY, screenPos.Y)
                                found = true
                            end
                        end
                    end
                end
            end
        end

        if not found then
            data.Container.Visible = false
            data.Position = nil
            data.Size = nil
            continue
        end

        local rawWidth = maxX - minX
        local rawHeight = maxY - minY
        local targetSize = Vector2.new(rawWidth * 0.85, rawHeight)
        local targetPos = Vector2.new((minX + maxX) / 2 - targetSize.X / 2, minY)

        if not data.Position then
            data.Position = targetPos
            data.Size = targetSize
        else
            data.Position = data.Position:Lerp(targetPos, alpha)
            data.Size = data.Size:Lerp(targetSize, alpha)
        end

        data.Container.Position = UDim2.fromOffset(data.Position.X, data.Position.Y)
        data.Container.Size = UDim2.fromOffset(data.Size.X, data.Size.Y)
        data.Container.Visible = true

        data.Frame.Visible = Hub.Flags.BoxESP
        data.HealthBarBg.Visible = Hub.Flags.HealthBarESP
        data.DistText.Visible = Hub.Flags.DistESP

        local healthPercent = math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1)
        data.HealthBar.Size = UDim2.new(1, 0, healthPercent, 0)
        data.HealthBar.BackgroundColor3 = Color3.fromHSV(healthPercent * 0.33, 1, 1)

        data.DistText.Text = math.floor(dist) .. "M"
        data.Stroke.Color = Hub.Flags.BoxColor
    end
end)
table.insert(Hub.Conns, conn)

function Hub.Stop()
    Hub.Running = false
    SetXRay(false)
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    pcall(function() ESPGui:Destroy() end)
    if Hub.UI then pcall(function() Hub.UI:Destroy() end) end
end

local UI = loadstring(game:HttpGet("https://ai.zeinstore.xyz/prism.luau"))()
Hub.UI = UI

UI:SetTitle("2K | WARZ 66Z ESP PRO (TH)")
local Main = UI:Tab("ตั้งค่า ESP")

local S = Main:Section("เปิด/ปิดระบบ ESP (แยกอิสระ)")
S:Toggle({ Name = "กรอบ ESP (บางพิเศษ)", Default = true, Callback = function(v) Hub.Flags.BoxESP = v end })
S:Toggle({ Name = "หลอดเลือด (ขนาดเล็ก)", Default = true, Callback = function(v) Hub.Flags.HealthBarESP = v end })
S:Toggle({ Name = "ระยะห่างใต้เท้า (ตัวเล็ก)", Default = true, Callback = function(v) Hub.Flags.DistESP = v end })
S:Toggle({ Name = "ระบบ X-Ray (ทะลุกำแพง/ตึก/ต้นไม้)", Default = false, Callback = function(v) Hub.Flags.XRay = v end })

local S2 = Main:Section("การตั้งค่าเพิ่มเติม")
S2:Slider({ Name = "ระดับความโปร่งใส X-Ray", Min = 0.1, Max = 1.0, Step = 0.05, Default = 0.5, Suffix = "", Callback = function(v) Hub.Flags.XRayLevel = v end })
S2:Slider({ Name = "ระยะมองสูงสุด", Min = 100, Max = 3000, Step = 50, Default = 3000, Suffix = "M", Callback = function(v) Hub.Flags.MaxDist = v end })
S2:Dropdown({ Name = "สีของกรอบ", Options = {"ฟ้า (Cyan)", "แดง (Red)", "เขียว (Green)", "ขาว (White)", "เหลือง (Yellow)"}, Default = "ฟ้า (Cyan)", Callback = function(v)
    if v:find("ฟ้า") then Hub.Flags.BoxColor = Color3.fromRGB(0, 255, 200)
    elseif v:find("แดง") then Hub.Flags.BoxColor = Color3.fromRGB(255, 50, 50)
    elseif v:find("เขียว") then Hub.Flags.BoxColor = Color3.fromRGB(50, 255, 50)
    elseif v:find("ขาว") then Hub.Flags.BoxColor = Color3.fromRGB(255, 255, 255)
    elseif v:find("เหลือง") then Hub.Flags.BoxColor = Color3.fromRGB(255, 255, 200) end
end })

S2:Button({ Name = "ปิดการทำงานสคริปต์", Callback = function() Hub.Stop() end })

UI:AddSettingsTab()
UI:Toggle(true)
UI:Notify({ Title = "2K โหลดสำเร็จ", Text = "X-Ray โลก (FPS นิ่งสนิท) + ESP ครบชุด", Duration = 3 })
return "OK"