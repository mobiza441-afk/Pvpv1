--[[ =========================================================
      WARZ SIAM  |  ESP (Box / HP / Name / Distance 100-3000m)
      + No Spread / No Recoil  |  GUI hidden in gethui()
      วิธีใช้: ก๊อปทั้งไฟล์ไปวางใน executor แล้วรัน (Delta / Synapse)
      ซ่อนเมนู: กดปุ่มซ่อน แล้วแตะมุมจอ 2 ครั้งติดกันเพื่อเรียกคืน
                (หรือกด RightShift / RightCtrl)
      ========================================================= ]]

if getgenv().WZHub then pcall(function() getgenv().WZHub.Stop() end) end
task.wait(0.1)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local LP = Players.LocalPlayer
local cam = workspace.CurrentCamera

local STUD = 3.571 -- studs per metre (measured in this game)

local Hub = {
    Running = true,
    Flags = {
        ESP = true, Players = true, Zombies = true, Items = false,
        Box = true, Health = true, Names = true, Dist = true,
        Range = 1000,
        NoSpread = true, NoRecoil = true,
        AntiAFK = true,
    },
    Pool = {},
    Conns = {},
    Patched = {},
    Hooks = { spread = {}, recoil = {} },
}
getgenv().WZHub = Hub

local function addConn(c)
    Hub.Conns[#Hub.Conns + 1] = c
    return c
end

-- ================= COMBAT: no spread / no recoil =================
local SPREAD_HOOK = function() return 0, false end
local RECOIL_HOOK = function() return end

local function hookNamed(fname, store, replacement)
    local n = 0
    for _, f in pairs(getgc(true)) do
        if type(f) == "function" then
            local ok, name = pcall(debug.info, f, "n")
            if ok and name == fname then
                local dup = false
                for _, h in ipairs(store) do if h.fn == f then dup = true break end end
                if not dup then
                    local okh = pcall(function() hookfunction(f, replacement) end)
                    if okh then store[#store + 1] = { fn = f }; n += 1 end
                end
            end
        end
    end
    return n
end

local function restoreHooks(store)
    for _, h in ipairs(store) do pcall(function() restorefunction(h.fn) end) end
    table.clear(store)
end

local function refreshHooks()
    local a, b = 0, 0
    if Hub.Flags.NoSpread then a = hookNamed("shotSpread", Hub.Hooks.spread, SPREAD_HOOK) end
    if Hub.Flags.NoRecoil then b = hookNamed("addRecoil", Hub.Hooks.recoil, RECOIL_HOOK) end
    return a, b
end

local function patchNumbers(enable)
    if not enable then
        for _, p in ipairs(Hub.Patched) do pcall(function() p.t[p.k] = p.v end) end
        table.clear(Hub.Patched)
        return 0
    end
    local seen = {}
    local function walk(t, depth)
        if type(t) ~= "table" or depth > 5 or seen[t] then return end
        seen[t] = true
        pcall(function() if isreadonly(t) then setreadonly(t, false) end end)
        for k, v in pairs(t) do
            if type(v) == "table" then
                walk(v, depth + 1)
            elseif type(v) == "number" and type(k) == "string" then
                local lk = string.lower(k)
                if string.find(lk, "recoil") or string.find(lk, "spread") then
                    Hub.Patched[#Hub.Patched + 1] = { t = t, k = k, v = v }
                    pcall(function() t[k] = 0 end)
                end
            end
        end
    end
    local cfg = RS:FindFirstChild("Config")
    if cfg then
        for _, mod in ipairs(cfg:GetDescendants()) do
            if mod:IsA("ModuleScript") and (mod.Name == "Weapons" or mod.Name == "GameplayParams") then
                local ok, res = pcall(require, mod)
                if ok and type(res) == "table" then walk(res, 0) end
            end
        end
    end
    return #Hub.Patched
end

local statusLbl

local function applyCombat()
    if not Hub.Flags.NoSpread then restoreHooks(Hub.Hooks.spread) end
    if not Hub.Flags.NoRecoil then restoreHooks(Hub.Hooks.recoil) end
    local on = Hub.Flags.NoSpread or Hub.Flags.NoRecoil
    if on then
        refreshHooks()
        if #Hub.Patched == 0 then patchNumbers(true) end
    elseif #Hub.Patched > 0 then
        patchNumbers(false)
    end
    if statusLbl then
        statusLbl.Text = string.format("hook spread %d | recoil %d | patch ค่าปืน %d",
            #Hub.Hooks.spread, #Hub.Hooks.recoil, #Hub.Patched)
    end
end

-- ================= ESP =================
local hasDrawing = type(Drawing) == "table" or type(Drawing) == "userdata"
local COL = {
    player = Color3.fromRGB(120, 210, 255),
    zombie = Color3.fromRGB(255, 90, 90),
    boss = Color3.fromRGB(205, 130, 255),
    item = Color3.fromRGB(255, 215, 90),
}

local function healthColor(f)
    if f > 0.6 then return Color3.fromRGB(90, 230, 130) end
    if f > 0.3 then return Color3.fromRGB(255, 210, 80) end
    return Color3.fromRGB(255, 80, 80)
end

local function projectBounds(obj)
    if not cam then return nil end
    local cf, size
    if obj:IsA("Model") then
        local ok, a, b = pcall(function() return obj:GetBoundingBox() end)
        if not ok or not a then return nil end
        cf, size = a, b
    elseif obj:IsA("BasePart") then
        cf, size = obj.CFrame, obj.Size
    else
        return nil
    end
    local minX, minY, maxX, maxY = 1e9, 1e9, -1e9, -1e9
    local found = false
    for _, sx in ipairs({ -0.5, 0.5 }) do
        for _, sy in ipairs({ -0.5, 0.5 }) do
            for _, sz in ipairs({ -0.5, 0.5 }) do
                local wp = cf:PointToWorldSpace(Vector3.new(size.X * sx, size.Y * sy, size.Z * sz))
                local sp = cam:WorldToViewportPoint(wp)
                if sp.Z > 0 then
                    found = true
                    if sp.X < minX then minX = sp.X end
                    if sp.Y < minY then minY = sp.Y end
                    if sp.X > maxX then maxX = sp.X end
                    if sp.Y > maxY then maxY = sp.Y end
                end
            end
        end
    end
    if not found then return nil end
    return minX, minY, maxX - minX, maxY - minY
end

local function gatherTargets()
    local out = {}
    if Hub.Flags.Players then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP then
                local ch = plr.Character
                local hum = ch and ch:FindFirstChildOfClass("Humanoid")
                local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
                if hum and root and hum.Health > 0 then
                    out[#out + 1] = { obj = ch, root = root, hum = hum, kind = "player", label = plr.DisplayName }
                end
            end
        end
    end
    if Hub.Flags.Zombies then
        local zf = workspace:FindFirstChild("Zombies")
        if zf then
            for _, mdl in ipairs(zf:GetChildren()) do
                if mdl:IsA("Model") then
                    local hum = mdl:FindFirstChildOfClass("Humanoid")
                    local root = mdl:FindFirstChild("HumanoidRootPart") or mdl.PrimaryPart
                    if hum and root and hum.Health > 0 then
                        local boss = hum.MaxHealth > 500 or mdl:GetAttribute("SuperRig") == true
                        out[#out + 1] = {
                            obj = mdl, root = root, hum = hum,
                            kind = boss and "boss" or "zombie",
                            label = boss and ("[BOSS] " .. mdl.Name) or mdl.Name,
                        }
                    end
                end
            end
        end
    end
    if Hub.Flags.Items then
        local df = workspace:FindFirstChild("DroppedItems")
        if df then
            for _, it in ipairs(df:GetChildren()) do
                local pr = nil
                if it:IsA("Model") then
                    pr = it.PrimaryPart or it:FindFirstChildWhichIsA("BasePart")
                elseif it:IsA("BasePart") then
                    pr = it
                end
                if pr then out[#out + 1] = { obj = it, root = pr, kind = "item", label = it.Name } end
            end
        end
    end
    return out
end

local function newEntry()
    local e = {
        box = Drawing.new("Square"),
        hpBg = Drawing.new("Square"),
        hpFg = Drawing.new("Square"),
        name = Drawing.new("Text"),
        dist = Drawing.new("Text"),
    }
    e.box.Thickness = 1
    e.box.Filled = false
    e.hpBg.Filled = true
    e.hpFg.Filled = true
    e.name.Center = true
    e.name.Outline = true
    e.name.OutlineColor = Color3.new(0, 0, 0)
    e.dist.Center = true
    e.dist.Outline = true
    e.dist.OutlineColor = Color3.new(0, 0, 0)
    return e
end

function Hub.CleanESP()
    for k, e in pairs(Hub.Pool) do
        for _, d in pairs(e) do
            pcall(function() d.Visible = false end)
            pcall(function() d:Remove() end)
        end
        Hub.Pool[k] = nil
    end
end

local function stepESP()
    if not hasDrawing or not cam then return end
    local shown = {}
    if Hub.Flags.ESP then
        local maxD = Hub.Flags.Range * STUD
        local eye = cam.CFrame.Position
        for _, t in ipairs(gatherTargets()) do
            local root = t.root
            if root and root.Parent then
                local dist = (root.Position - eye).Magnitude
                if dist <= maxD then
                    local x, y, w, h = projectBounds(t.obj)
                    if x and w and w > 2 and h > 3 then
                        local e = Hub.Pool[t.obj]
                        if not e then
                            local okE, ne = pcall(newEntry)
                            if okE and ne then
                                e = ne
                                Hub.Pool[t.obj] = e
                            end
                        end
                        if e then
                            shown[t.obj] = true
                            local col = COL[t.kind] or COL.zombie
                            if Hub.Flags.Box then
                                e.box.Visible = true
                                e.box.Color = col
                                e.box.Transparency = 0.9
                                e.box.Position = Vector2.new(x, y)
                                e.box.Size = Vector2.new(w, h)
                            else
                                e.box.Visible = false
                            end
                            if Hub.Flags.Health and t.hum then
                                local frac = math.clamp(t.hum.Health / math.max(t.hum.MaxHealth, 1), 0, 1)
                                local bx = x - 6
                                e.hpBg.Visible = true
                                e.hpBg.Color = Color3.fromRGB(0, 0, 0)
                                e.hpBg.Transparency = 0.5
                                e.hpBg.Position = Vector2.new(bx, y)
                                e.hpBg.Size = Vector2.new(3, h)
                                e.hpFg.Visible = true
                                e.hpFg.Color = healthColor(frac)
                                e.hpFg.Transparency = 0.05
                                e.hpFg.Size = Vector2.new(3, math.max(h * frac, 1))
                                e.hpFg.Position = Vector2.new(bx, y + h * (1 - frac))
                            else
                                e.hpBg.Visible = false
                                e.hpFg.Visible = false
                            end
                            if Hub.Flags.Names then
                                e.name.Visible = true
                                e.name.Text = t.label or ""
                                e.name.Size = 14
                                e.name.Color = col
                                e.name.Position = Vector2.new(x + w / 2, y - 17)
                            else
                                e.name.Visible = false
                            end
                            if Hub.Flags.Dist then
                                e.dist.Visible = true
                                e.dist.Text = string.format("%dm", math.floor(dist / STUD))
                                e.dist.Size = 12
                                e.dist.Color = Color3.fromRGB(225, 228, 238)
                                e.dist.Position = Vector2.new(x + w / 2, y + h + 2)
                            else
                                e.dist.Visible = false
                            end
                        end
                    end
                end
            end
        end
    end
    for k, e in pairs(Hub.Pool) do
        if not shown[k] then
            for _, d in pairs(e) do
                pcall(function() d.Visible = false end)
                pcall(function() d:Remove() end)
            end
            Hub.Pool[k] = nil
        end
    end
end

-- ================= UI =================
local C = {
    bg = Color3.fromRGB(16, 17, 23),
    bg2 = Color3.fromRGB(26, 28, 37),
    row = Color3.fromRGB(32, 35, 46),
    bar = Color3.fromRGB(48, 52, 68),
    text = Color3.fromRGB(232, 234, 242),
    dim = Color3.fromRGB(148, 153, 168),
    accent = Color3.fromRGB(120, 200, 255),
    on = Color3.fromRGB(90, 220, 160),
    off = Color3.fromRGB(115, 120, 135),
    danger = Color3.fromRGB(255, 100, 100),
}

local gui = Instance.new("ScreenGui")
gui.Name = "wz_" .. tostring(math.random(100000, 999999))
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.DisplayOrder = 9999
pcall(function()
    gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
end)
if not gui.Parent then gui.Parent = LP:WaitForChild("PlayerGui") end
pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
pcall(function() if protect_gui then protect_gui(gui) end end)
pcall(function() if protectgui then protectgui(gui) end end)

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.new(0, 274, 0, 430)
main.Position = UDim2.new(0.5, 0, 0.5, 0)
main.AnchorPoint = Vector2.new(0.5, 0.5)
main.BackgroundColor3 = C.bg
main.BorderSizePixel = 0
main.ClipsDescendants = true
main.Parent = gui
local mc = Instance.new("UICorner"); mc.CornerRadius = UDim.new(0, 12); mc.Parent = main
local stroke = Instance.new("UIStroke")
stroke.Color = C.accent
stroke.Transparency = 0.6
stroke.Thickness = 1.2
stroke.Parent = main
local grad = Instance.new("UIGradient")
grad.Color = ColorSequence.new(Color3.fromRGB(24, 26, 35), Color3.fromRGB(13, 14, 19))
grad.Rotation = 90
grad.Parent = main

local title = Instance.new("Frame")
title.Size = UDim2.new(1, 0, 0, 34)
title.BackgroundColor3 = C.bg2
title.BorderSizePixel = 0
title.Parent = main

local titleTxt = Instance.new("TextLabel")
titleTxt.BackgroundTransparency = 1
titleTxt.Position = UDim2.new(0, 12, 0, 0)
titleTxt.Size = UDim2.new(1, -90, 1, 0)
titleTxt.Font = Enum.Font.GothamBold
titleTxt.TextSize = 13
titleTxt.TextColor3 = C.accent
titleTxt.TextXAlignment = Enum.TextXAlignment.Left
titleTxt.Text = "WARZ SIAM | ESP"
titleTxt.Parent = title

local hidden = false
local function setHidden(state)
    hidden = state
    main.Visible = not state
end

local hideBtn = Instance.new("TextButton")
hideBtn.AnchorPoint = Vector2.new(1, 0.5)
hideBtn.Position = UDim2.new(1, -38, 0.5, 0)
hideBtn.Size = UDim2.new(0, 26, 0, 26)
hideBtn.BackgroundColor3 = C.row
hideBtn.Text = "_"
hideBtn.Font = Enum.Font.GothamBold
hideBtn.TextSize = 14
hideBtn.TextColor3 = C.text
hideBtn.AutoButtonColor = false
hideBtn.BorderSizePixel = 0
hideBtn.Parent = title
local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0, 6); hc.Parent = hideBtn
hideBtn.MouseButton1Click:Connect(function() setHidden(true) end)

local closeBtn = Instance.new("TextButton")
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
closeBtn.Size = UDim2.new(0, 26, 0, 26)
closeBtn.BackgroundColor3 = Color3.fromRGB(50, 30, 34)
closeBtn.Text = "X"
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.TextColor3 = C.danger
closeBtn.AutoButtonColor = false
closeBtn.BorderSizePixel = 0
closeBtn.Parent = title
local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = closeBtn
closeBtn.MouseButton1Click:Connect(function() Hub.Stop() end)

local scroll = Instance.new("ScrollingFrame")
scroll.Position = UDim2.new(0, 0, 0, 34)
scroll.Size = UDim2.new(1, 0, 1, -34)
scroll.BackgroundTransparency = 1
scroll.BorderSizePixel = 0
scroll.ScrollBarThickness = 3
scroll.ScrollBarImageColor3 = C.accent
scroll.ScrollBarImageTransparency = 0.4
scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.Parent = main
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)
pad.PaddingTop = UDim.new(0, 8)
pad.PaddingBottom = UDim.new(0, 14)
pad.Parent = scroll
local list = Instance.new("UIListLayout")
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder
list.Parent = scroll

local order = 0

local function section(text)
    order += 1
    local lbl = Instance.new("TextLabel")
    lbl.LayoutOrder = order
    lbl.Size = UDim2.new(1, 0, 0, 20)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 11
    lbl.TextColor3 = C.accent
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = text
    lbl.Parent = scroll
    return lbl
end

local function makeToggle(text, default, cb)
    order += 1
    local row = Instance.new("TextButton")
    row.LayoutOrder = order
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = C.row
    row.BorderSizePixel = 0
    row.AutoButtonColor = false
    row.Text = ""
    row.Parent = scroll
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 8); rc.Parent = row
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.Size = UDim2.new(0.7, 0, 1, 0)
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 13
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = text
    lbl.Parent = row
    local state = Instance.new("TextLabel")
    state.BackgroundTransparency = 1
    state.AnchorPoint = Vector2.new(1, 0.5)
    state.Position = UDim2.new(1, -10, 0.5, 0)
    state.Size = UDim2.new(0, 44, 1, 0)
    state.Font = Enum.Font.GothamBold
    state.TextSize = 12
    state.TextXAlignment = Enum.TextXAlignment.Right
    state.Parent = row
    local value = default and true or false
    local function paint()
        state.Text = value and "ON" or "OFF"
        state.TextColor3 = value and C.on or C.off
        lbl.TextColor3 = value and C.text or C.dim
    end
    paint()
    addConn(row.MouseButton1Click:Connect(function()
        value = not value
        paint()
        if cb then pcall(cb, value) end
    end))
    return function(v)
        value = v
        paint()
    end
end

local function makeSlider(text, min, max, step, default, suffix, cb)
    order += 1
    local row = Instance.new("Frame")
    row.LayoutOrder = order
    row.Size = UDim2.new(1, 0, 0, 44)
    row.BackgroundColor3 = C.row
    row.BorderSizePixel = 0
    row.Parent = scroll
    local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0, 8); rc.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.new(0, 10, 0, 5)
    lbl.Size = UDim2.new(0.62, 0, 0, 16)
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 13
    lbl.TextColor3 = C.text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = text
    lbl.Parent = row

    local valLbl = Instance.new("TextLabel")
    valLbl.BackgroundTransparency = 1
    valLbl.AnchorPoint = Vector2.new(1, 0)
    valLbl.Position = UDim2.new(1, -10, 0, 5)
    valLbl.Size = UDim2.new(0.35, 0, 0, 16)
    valLbl.Font = Enum.Font.GothamBold
    valLbl.TextSize = 13
    valLbl.TextColor3 = C.accent
    valLbl.TextXAlignment = Enum.TextXAlignment.Right
    valLbl.Parent = row

    local bar = Instance.new("Frame")
    bar.Position = UDim2.new(0, 10, 0, 27)
    bar.Size = UDim2.new(1, -20, 0, 8)
    bar.BackgroundColor3 = C.bar
    bar.BorderSizePixel = 0
    bar.Parent = row
    local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 4); bc.Parent = bar

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = C.accent
    fill.BorderSizePixel = 0
    fill.Parent = bar
    local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 4); fc.Parent = fill

    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Size = UDim2.new(0, 14, 0, 14)
    knob.Position = UDim2.new(0, 0, 0.5, 0)
    knob.BackgroundColor3 = Color3.fromRGB(245, 248, 255)
    knob.BorderSizePixel = 0
    knob.Parent = bar
    local kc = Instance.new("UICorner"); kc.CornerRadius = UDim.new(1, 0); kc.Parent = knob

    local value = default
    local function paint()
        local alpha = (max > min) and ((value - min) / (max - min)) or 0
        fill.Size = UDim2.new(alpha, 0, 1, 0)
        knob.Position = UDim2.new(alpha, 0, 0.5, 0)
        valLbl.Text = tostring(math.floor(value + 0.5)) .. (suffix or "")
    end
    local function set(v, fire)
        v = math.clamp(v, min, max)
        if step and step > 0 then v = math.floor(v / step + 0.5) * step end
        value = v
        paint()
        if fire and cb then pcall(cb, value) end
    end

    local dragging = false
    local function fromX(px)
        local abs = bar.AbsolutePosition.X
        local width = bar.AbsoluteSize.X
        if width <= 0 then return end
        set(min + (max - min) * math.clamp((px - abs) / width, 0, 1), true)
    end
    bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            fromX(input.Position.X)
        end
    end)
    addConn(UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            fromX(input.Position.X)
        end
    end))
    addConn(UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))

    set(default, false)
    return set
end

local function makeButton(text, cb, bg)
    order += 1
    local btn = Instance.new("TextButton")
    btn.LayoutOrder = order
    btn.Size = UDim2.new(1, 0, 0, 36)
    btn.BackgroundColor3 = bg or C.row
    btn.BorderSizePixel = 0
    btn.AutoButtonColor = false
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 13
    btn.TextColor3 = C.text
    btn.Text = text
    btn.Parent = scroll
    local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 8); bc.Parent = btn
    addConn(btn.MouseButton1Click:Connect(function() pcall(cb) end))
    return btn
end

local function makeLabel(text)
    order += 1
    local lbl = Instance.new("TextLabel")
    lbl.LayoutOrder = order
    lbl.Size = UDim2.new(1, 0, 0, 32)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.Gotham
    lbl.TextSize = 11
    lbl.TextWrapped = true
    lbl.TextColor3 = C.dim
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.TextYAlignment = Enum.TextYAlignment.Top
    lbl.Text = text
    lbl.Parent = scroll
    return lbl
end

-- --- drag window (mouse + touch)
local dragStart, startPos
title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragStart = input.Position
        startPos = main.Position
        local moveConn
        moveConn = UIS.InputChanged:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch then
                local d = i.Position - dragStart
                main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end)
        local endConn
        endConn = UIS.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                if moveConn then moveConn:Disconnect() end
                if endConn then endConn:Disconnect() end
            end
        end)
    end
end)

-- --- widgets
section("การแสดงผล (ESP)")
makeToggle("เปิดใช้งาน ESP", true, function(v) Hub.Flags.ESP = v end)
makeToggle("ผู้เล่น", true, function(v) Hub.Flags.Players = v end)
makeToggle("ซอมบี้ / บอส", true, function(v) Hub.Flags.Zombies = v end)
makeToggle("ไอเทมบนพื้น", false, function(v) Hub.Flags.Items = v end)
makeToggle("กรอบเป้า", true, function(v) Hub.Flags.Box = v end)
makeToggle("หลอดเลือด", true, function(v) Hub.Flags.Health = v end)
makeToggle("ชื่อเป้า", true, function(v) Hub.Flags.Names = v end)
makeToggle("ระยะใต้เท้า", true, function(v) Hub.Flags.Dist = v end)
makeSlider("ระยะมองเห็น", 100, 3000, 50, 1000, "m", function(v) Hub.Flags.Range = v end)

section("กระสุน")
makeToggle("กระสุนตรง (No Spread)", true, function(v) Hub.Flags.NoSpread = v; applyCombat() end)
makeToggle("ลดแรงดีด (No Recoil)", true, function(v) Hub.Flags.NoRecoil = v; applyCombat() end)
statusLbl = makeLabel("hook: -")

section("อื่น ๆ")
makeToggle("กัน AFK (Anti-AFK)", true, function(v) Hub.Flags.AntiAFK = v end)
makeButton("ล้าง ESP ทั้งหมด", function() Hub.CleanESP() end)
makeButton("ซ่อนเมนู (แตะมุมจอ 2 ครั้งเพื่อเรียกคืน)", function() setHidden(true) end, Color3.fromRGB(40, 44, 58))
makeButton("ปิดสคริปต์", function() Hub.Stop() end, Color3.fromRGB(52, 30, 34))
makeLabel("แตะมุมซ้ายบน/ขวาบน/ซ้ายล่าง 2 ครั้งติดกัน = เปิดเมนูคืน (หรือ RightShift / RightCtrl)")

-- ================= restore gesture when hidden =================
local taps = {}
addConn(UIS.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.Keyboard then
        if input.KeyCode == Enum.KeyCode.RightShift or input.KeyCode == Enum.KeyCode.RightControl then
            setHidden(not hidden)
        end
        return
    end
    if not hidden then return end
    if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
        return
    end
    local vp = (cam and cam.ViewportSize) or Vector2.new(400, 800)
    local p = input.Position
    local inCorner = (p.X <= 110 and p.Y <= 110)
        or (p.X >= vp.X - 110 and p.Y <= 110)
        or (p.X <= 110 and p.Y >= vp.Y - 110)
    if not inCorner then return end
    local now = os.clock()
    taps[#taps + 1] = now
    local recent = 0
    for i = #taps, 1, -1 do
        if now - taps[i] <= 0.9 then
            recent += 1
        else
            table.remove(taps, i)
        end
    end
    if recent >= 2 then
        table.clear(taps)
        setHidden(false)
    end
end))

-- ================= misc connections =================
addConn(LP.Idled:Connect(function()
    if not Hub.Flags.AntiAFK then return end
    pcall(function()
        local vu = game:GetService("VirtualUser")
        vu:CaptureController()
        vu:ClickButton2(Vector2.new(0, 0))
    end)
    pcall(function()
        local vim = game:GetService("VirtualInputManager")
        vim:SendMouseButtonEvent(0, 0, 0, true, game, 0)
        vim:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    end)
end))

addConn(workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
    if workspace.CurrentCamera then cam = workspace.CurrentCamera end
end))

addConn(RunService.RenderStepped:Connect(function()
    if not Hub.Running then return end
    pcall(stepESP)
end))

addConn(LP.CharacterAdded:Connect(function()
    task.wait(1)
    if Hub.Running then pcall(applyCombat) end
end))

-- ================= start =================
applyCombat()
setHidden(false)

task.spawn(function()
    while Hub.Running do
        task.wait(3)
        if Hub.Running and (Hub.Flags.NoSpread or Hub.Flags.NoRecoil) then
            pcall(applyCombat)
        end
    end
end)

function Hub.Stop()
    Hub.Running = false
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    table.clear(Hub.Conns)
    Hub.CleanESP()
    restoreHooks(Hub.Hooks.spread)
    restoreHooks(Hub.Hooks.recoil)
    if #Hub.Patched > 0 then patchNumbers(false) end
    pcall(function() gui:Destroy() end)
    if getgenv().WZHub == Hub then getgenv().WZHub = nil end
end

print(string.format("[WZ] ready | spread hooks %d | recoil hooks %d | weapon vals patched %d | targets now %d",
    #Hub.Hooks.spread, #Hub.Hooks.recoil, #Hub.Patched, #gatherTargets()))
