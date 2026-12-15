--[[
luck.lua — Blox Fruits Luck Hunter (PC executor)

Kya karta hai:
  - Auto Gacha Roll : Zioles gacha ("Cousin","Buy") — cooldown/money/level check ke saath,
                      roll result detect karta hai, 2h cooldown track karke phir roll karta hai
  - Auto Store      : Backpack/Character ke fruits ko StoreFruit se store karta hai
  - Mythical Sniper : workspace me spawned Mythical/Dragon fruits pe teleport + toast alert
  - Server Hop      : naya public server dhoondh ke hop (sniper ke saath use karo)

Note: fruit ka result server decide karta hai (RNG client-side change nahi ho sakta).
Ye script real chances maximise karta hai: har cooldown pe roll + mythical spawns grab.

Stop: getgenv().BFLuck.stop()
]]

print("[BF-Luck] start")

-- Purana instance chal raha ho to pehle band karo
if getgenv().BFLuckLoaded and getgenv().BFLuck and type(getgenv().BFLuck.stop) == "function" then
    pcall(getgenv().BFLuck.stop)
    task.wait(0.1)
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")

local LocalPlayer = Players.LocalPlayer

local GACHA_COOLDOWN = 7200 -- 2 hours (server-side, shared across seas)

local state = {
    running = true,
    ready = false,
    status = "Booting...",
    autoRoll = false,
    autoStore = false,
    sniper = false,
    busyRoll = false,
    cooldownEnd = 0,
    rolls = 0,
    mythicals = 0,
    dragons = 0,
    lastResult = "-",
}

local MYTHICAL_WORDS = {
    "dragon", "control", "kitsune", "leopard", "tiger", "dough", "shadow",
    "venom", "gas", "spirit", "trex", "t-rex", "mammoth", "gravity", "magnet",
    "yeti", "soul", "hellfire",
}

local SpecialStoreKeys = {
    ["falcon fruit"] = "Bird-Bird: Falcon",
    ["phoenix fruit"] = "Bird-Bird: Phoenix",
    ["buddha fruit"] = "Human-Human: Buddha",
}

-- Forward declarations
local CommF = nil
local stop
local showToast
local serverHop

-- ============================================================
-- GUI — sabse pehle, PlayerGui me
-- ============================================================

local parentGui = LocalPlayer:FindFirstChild("PlayerGui")
if not parentGui then
    local ok, pg = pcall(function() return LocalPlayer:WaitForChild("PlayerGui", 10) end)
    if ok then parentGui = pg end
end
if not parentGui then
    local ok, hidden = pcall(gethui)
    if ok and hidden then parentGui = hidden end
end
if not parentGui then
    return warn("[BF-Luck] GUI parent nahi mila")
end

local gui = Instance.new("ScreenGui")
gui.Name = "BFLuckHunter"
gui.ResetOnSpawn = false
gui.DisplayOrder = 9999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

local win = Instance.new("Frame")
win.Name = "Main"
win.Size = UDim2.new(0, 260, 0, 400)
win.Position = UDim2.new(0, 300, 0, 120)
win.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
win.BorderSizePixel = 0
win.Active = true
win.Draggable = true
win.Parent = gui

local winCorner = Instance.new("UICorner")
winCorner.CornerRadius = UDim.new(0, 10)
winCorner.Parent = win

local header = Instance.new("TextLabel")
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Color3.fromRGB(26, 26, 36)
header.BorderSizePixel = 0
header.Text = "  Blox Fruits Luck Hunter"
header.Font = Enum.Font.GothamBold
header.TextSize = 14
header.TextColor3 = Color3.fromRGB(240, 240, 248)
header.TextXAlignment = Enum.TextXAlignment.Left
header.Parent = win

local headerCorner = Instance.new("UICorner")
headerCorner.CornerRadius = UDim.new(0, 10)
headerCorner.Parent = header

local body = Instance.new("Frame")
body.Position = UDim2.new(0, 0, 0, 38)
body.Size = UDim2.new(1, 0, 1, -38)
body.BackgroundTransparency = 1
body.Parent = win

local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Parent = body

local order = 0
local function nextOrder()
    order = order + 1
    return order
end

local function makeButton(text)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -20, 0, 28)
    b.BackgroundColor3 = Color3.fromRGB(36, 36, 48)
    b.BorderSizePixel = 0
    b.AutoButtonColor = true
    b.Text = text
    b.Font = Enum.Font.GothamMedium
    b.TextSize = 13
    b.TextColor3 = Color3.fromRGB(232, 232, 240)
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.LayoutOrder = nextOrder()
    b.Parent = body

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = b

    local p = Instance.new("UIPadding")
    p.PaddingLeft = UDim.new(0, 10)
    p.Parent = b

    return b
end

local toggleButtons = {}

local function refreshToggles()
    for key, info in pairs(toggleButtons) do
        local on = state[key] and true or false
        info.button.Text = info.label .. (on and "  [ON]" or "  [OFF]")
        info.button.BackgroundColor3 = on
            and Color3.fromRGB(26, 105, 70)
            or Color3.fromRGB(36, 36, 48)
    end
end

local function bindToggle(key, label)
    local b = makeButton(label)
    toggleButtons[key] = { button = b, label = label }
    b.MouseButton1Click:Connect(function()
        state[key] = not state[key]
        refreshToggles()
    end)
    refreshToggles()
    return b
end

bindToggle("autoRoll", "Auto Gacha Roll (2h)")
bindToggle("autoStore", "Auto Store Fruits")
bindToggle("sniper", "Mythical / Dragon Sniper")

local hopButton = makeButton("Server Hop (sniper ke liye)")
hopButton.MouseButton1Click:Connect(function()
    if serverHop then serverHop() end
end)

local statsLabel = Instance.new("TextLabel")
statsLabel.LayoutOrder = nextOrder()
statsLabel.Size = UDim2.new(1, -20, 0, 44)
statsLabel.BackgroundTransparency = 1
statsLabel.Text = "Rolls: 0 | Mythical: 0 | Dragon: 0\nLast: -"
statsLabel.Font = Enum.Font.Gotham
statsLabel.TextSize = 12
statsLabel.TextColor3 = Color3.fromRGB(255, 214, 102)
statsLabel.TextWrapped = true
statsLabel.TextXAlignment = Enum.TextXAlignment.Left
statsLabel.TextYAlignment = Enum.TextYAlignment.Top
statsLabel.Parent = body

local statusLabel = Instance.new("TextLabel")
statusLabel.LayoutOrder = nextOrder()
statusLabel.Size = UDim2.new(1, -20, 0, 54)
statusLabel.BackgroundTransparency = 1
statusLabel.Text = "Status: Booting..."
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 12
statusLabel.TextColor3 = Color3.fromRGB(170, 175, 190)
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.Parent = body

local unloadButton = makeButton("Unload Script")
unloadButton.BackgroundColor3 = Color3.fromRGB(95, 32, 36)
unloadButton.MouseButton1Click:Connect(function()
    if stop then stop() end
end)

-- Toast (badi notification screen ke top pe)
local toast = Instance.new("TextLabel")
toast.Name = "Toast"
toast.Size = UDim2.new(0, 440, 0, 52)
toast.Position = UDim2.new(0.5, -220, 0, 30)
toast.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
toast.BackgroundTransparency = 0.08
toast.BorderSizePixel = 0
toast.Text = ""
toast.Font = Enum.Font.GothamBold
toast.TextSize = 18
toast.TextColor3 = Color3.fromRGB(255, 255, 255)
toast.Visible = false
toast.Parent = gui

local toastCorner = Instance.new("UICorner")
toastCorner.CornerRadius = UDim.new(0, 8)
toastCorner.Parent = toast

local toastToken = 0
showToast = function(text, color)
    toastToken = toastToken + 1
    local myToken = toastToken
    toast.Text = text
    toast.TextColor3 = color or Color3.fromRGB(255, 255, 255)
    toast.Visible = true
    task.delay(4, function()
        if toastToken == myToken and toast and toast.Parent then
            toast.Visible = false
        end
    end)
end

task.spawn(function()
    while state.running do
        if statusLabel and statusLabel.Parent then
            statusLabel.Text = "Status: " .. tostring(state.status)
            statsLabel.Text = "Rolls: " .. state.rolls
                .. " | Mythical: " .. state.mythicals
                .. " | Dragon: " .. state.dragons
                .. "\nLast: " .. tostring(state.lastResult)
        end
        task.wait(0.2)
    end
end)

print("[BF-Luck] GUI created")

-- ============================================================
-- HELPERS
-- ============================================================

local function getHRP()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHum()
    local char = LocalPlayer.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function alive()
    local hum = getHum()
    return hum ~= nil and hum.Health > 0
end

local function getLevel()
    local data = LocalPlayer:FindFirstChild("Data")
    local lvl = data and data:FindFirstChild("Level")
    return lvl and lvl.Value or 1
end

local function getBeli()
    local data = LocalPlayer:FindFirstChild("Data")
    local beli = data and data:FindFirstChild("Beli")
    if beli then return beli.Value end
    local ls = LocalPlayer:FindFirstChild("leaderstats")
    local money = ls and (ls:FindFirstChild("Money") or ls:FindFirstChild("Beli"))
    return money and money.Value or 0
end

local function fruitBaseName(name)
    local s = tostring(name):lower()
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    s = s:gsub("%s*fruit$", "")
    return s
end

local function isMythical(name)
    local base = fruitBaseName(name)
    for _, word in ipairs(MYTHICAL_WORDS) do
        if base:find(word, 1, true) then
            return true
        end
    end
    return false
end

local function isDragon(name)
    return fruitBaseName(name):find("dragon", 1, true) ~= nil
end

local function isFruitTool(inst)
    if not inst:IsA("Tool") then return false end
    if inst:FindFirstChild("Fruit") then return true end
    return inst.Name:lower():find("fruit", 1, true) ~= nil
end

-- Backpack + Character me fruits
local function getFruitTools()
    local list, seen = {}, {}
    local function collect(container)
        if not container then return end
        for _, item in ipairs(container:GetChildren()) do
            if isFruitTool(item) and not seen[item] then
                seen[item] = true
                table.insert(list, item)
            end
        end
    end
    collect(LocalPlayer:FindFirstChild("Backpack"))
    collect(LocalPlayer.Character)
    return list
end

-- ============================================================
-- STORE FRUIT
-- ============================================================

local storeBlockUntil = {}

local function storeKeysFor(tool)
    local keys = {}
    local attr = tool:GetAttribute("OriginalName")
    if type(attr) == "string" and attr ~= "" then
        table.insert(keys, attr)
    end
    local lower = tool.Name:lower()
    for k, v in pairs(SpecialStoreKeys) do
        if lower == k then table.insert(keys, v) end
    end
    local base = tool.Name:gsub("%s*Fruit$", "")
    local first = base:match("^(%S+)")
    if first then
        table.insert(keys, first .. "-" .. first)
        table.insert(keys, base .. "-" .. base)
    end
    return keys
end

local function storeFruit(tool)
    if not CommF or not tool or not tool.Parent then return false end
    local now = os.clock()
    if now < (storeBlockUntil[tool.Name] or 0) then return false end

    for _, key in ipairs(storeKeysFor(tool)) do
        local ok, res = pcall(function()
            return CommF:InvokeServer("StoreFruit", key, tool)
        end)
        if ok and (res == true or not tool.Parent) then
            return true, key
        end
        task.wait(0.15)
        if not tool.Parent then
            return true, key
        end
    end

    storeBlockUntil[tool.Name] = now + 20
    return false
end

-- ============================================================
-- AUTO GACHA ROLL (Zioles)
-- ============================================================

local function priceForLevel(level)
    return 25000 + 150 * (math.max(level, 1) - 1)
end

local function gachaTick()
    if not state.autoRoll or not CommF or state.busyRoll then return end

    local now = os.clock()
    if now < state.cooldownEnd then
        local left = math.floor(state.cooldownEnd - now)
        state.status = string.format(
            "Gacha cooldown: %02d:%02d:%02d",
            math.floor(left / 3600), math.floor((left % 3600) / 60), left % 60
        )
        return
    end

    local level = getLevel()
    if level < 50 then
        state.status = "Gacha needs level 50+ (current " .. tostring(level) .. ")"
        return
    end

    local price = priceForLevel(level)
    local beli = getBeli()
    if beli < price then
        state.status = "Beli low: need " .. price .. ", have " .. math.floor(beli)
        return
    end

    state.busyRoll = true
    local before = {}
    for _, tool in ipairs(getFruitTools()) do
        before[tool] = true
    end

    state.status = "Rolling gacha..."
    local ok, res = pcall(function()
        return CommF:InvokeServer("Cousin", "Buy")
    end)
    if not ok then
        state.busyRoll = false
        state.status = "Roll error: " .. tostring(res)
        task.wait(5)
        return
    end

    local rolled
    for _ = 1, 16 do
        task.wait(0.5)
        for _, tool in ipairs(getFruitTools()) do
            if not before[tool] then
                rolled = tool
                break
            end
        end
        if rolled then break end
    end

    state.busyRoll = false

    if rolled then
        state.rolls = state.rolls + 1
        state.lastResult = rolled.Name
        local mythical = isMythical(rolled.Name)
        local dragon = isDragon(rolled.Name)
        if mythical then state.mythicals = state.mythicals + 1 end
        if dragon then state.dragons = state.dragons + 1 end

        if dragon then
            state.status = "DRAGON ROLLED: " .. rolled.Name
            showToast("DRAGON ROLLED: " .. rolled.Name, Color3.fromRGB(255, 90, 70))
        elseif mythical then
            state.status = "MYTHICAL ROLLED: " .. rolled.Name
            showToast("MYTHICAL ROLLED: " .. rolled.Name, Color3.fromRGB(255, 205, 60))
        else
            state.status = "Rolled: " .. rolled.Name
            showToast("Rolled: " .. rolled.Name, Color3.fromRGB(130, 200, 255))
        end

        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = "Gacha Roll",
                Text = rolled.Name,
                Duration = 4,
            })
        end)

        state.cooldownEnd = os.clock() + GACHA_COOLDOWN
        print("[BF-Luck] rolled:", rolled.Name, "| response:", tostring(res))
    else
        state.status = "Roll blocked (cooldown?) retry 60s | " .. tostring(res)
        state.cooldownEnd = os.clock() + 60
        print("[BF-Luck] no fruit after Buy | response:", tostring(res))
    end
end

-- ============================================================
-- MYTHICAL / DRAGON WORLD SNIPER
-- ============================================================

local sniperCooldown = {}
local sniperToastSeen = {}

local function worldFruits()
    local found = {}
    local function check(inst)
        if (inst:IsA("Tool") or inst:IsA("Model"))
            and inst.Name:lower():find("fruit", 1, true)
        then
            local handle = inst:FindFirstChild("Handle")
            if not handle and inst:IsA("Model") then
                handle = inst.PrimaryPart
                if not handle then
                    local ok, cf = pcall(function() return inst:GetPivot() end)
                    if ok and cf then
                        return { inst = inst, pos = cf.Position }
                    end
                end
            end
            if handle and handle:IsA("BasePart") then
                return { inst = inst, handle = handle, pos = handle.Position }
            end
        end
        return nil
    end

    for _, inst in ipairs(workspace:GetChildren()) do
        local hit = check(inst)
        if hit then
            table.insert(found, hit)
        elseif inst:IsA("Folder") and inst.Name:lower():find("fruit", 1, true) then
            for _, sub in ipairs(inst:GetChildren()) do
                local subHit = check(sub)
                if subHit then table.insert(found, subHit) end
            end
        end
    end
    return found
end

local function sniperTick()
    if not state.sniper or not alive() then return end
    local hrp = getHRP()
    if not hrp then return end

    local now = os.clock()
    local target, targetDist

    for _, f in ipairs(worldFruits()) do
        if isMythical(f.inst.Name) and now >= (sniperCooldown[f.inst] or 0) then
            local d = (f.pos - hrp.Position).Magnitude
            if not target or d < targetDist then
                target, targetDist = f, d
            end
        end
    end

    if not target then return end

    sniperCooldown[target.inst] = now + 4
    state.status = "SNIPER: " .. target.inst.Name .. " (" .. math.floor(targetDist) .. " studs)"

    if not sniperToastSeen[target.inst] then
        sniperToastSeen[target.inst] = true
        showToast("MYTHICAL SPAWN: " .. target.inst.Name, Color3.fromRGB(255, 205, 60))
        pcall(function()
            StarterGui:SetCore("SendNotification", {
                Title = "Mythical Fruit Spawned!",
                Text = target.inst.Name,
                Duration = 5,
            })
        end)
    end

    local dest = target.handle and target.handle.CFrame or CFrame.new(target.pos)
    hrp.CFrame = dest + Vector3.new(0, 3, 0)

    if type(firetouchinterest) == "function" and target.handle then
        pcall(function()
            firetouchinterest(hrp, target.handle, 0)
            task.wait(0.05)
            firetouchinterest(hrp, target.handle, 1)
        end)
    end

    task.wait(0.35)
end

-- ============================================================
-- SERVER HOP
-- ============================================================

serverHop = function()
    if not state.running then return end
    state.status = "Finding server..."
    local ok, err = pcall(function()
        local url = "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId)
            .. "/servers/Public?sortOrder=Asc&limit=100"
        local raw = game:HttpGet(url)
        local data = HttpService:JSONDecode(raw)
        local jobs = {}
        for _, srv in ipairs(data.data or {}) do
            if srv.id and srv.id ~= game.JobId and (srv.playing or 0) < 12 then
                table.insert(jobs, srv.id)
            end
        end
        if #jobs == 0 then
            state.status = "No server found, try again"
            return
        end
        local jobId = jobs[math.random(1, #jobs)]
        state.status = "Hopping server..."
        task.wait(0.3)
        TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LocalPlayer)
    end)
    if not ok then
        state.status = "Hop failed: " .. tostring(err)
    end
end

-- ============================================================
-- BACKGROUND LOOPS
-- ============================================================

local function startLoops()
    -- Gacha
    task.spawn(function()
        while state.running do
            if state.ready and state.autoRoll then
                local ok, err = pcall(gachaTick)
                if not ok then state.status = "Gacha error: " .. tostring(err) end
            end
            task.wait(1)
        end
    end)

    -- Auto store
    task.spawn(function()
        while state.running do
            if state.ready and state.autoStore and not state.busyRoll then
                local ok, err = pcall(function()
                    for _, tool in ipairs(getFruitTools()) do
                        if tool and tool.Parent then
                            local stored, key = storeFruit(tool)
                            if stored then
                                state.status = "Stored: " .. tool.Name .. " (" .. tostring(key) .. ")"
                            end
                        end
                    end
                end)
                if not ok then state.status = "Store error: " .. tostring(err) end
            end
            task.wait(1)
        end
    end)

    -- Sniper
    task.spawn(function()
        while state.running do
            if state.ready and state.sniper then
                local ok, err = pcall(sniperTick)
                if not ok then state.status = "Sniper error: " .. tostring(err) end
            end
            task.wait(0.5)
        end
    end)
end

-- ============================================================
-- STOP / BOOT
-- ============================================================

stop = function()
    state.running = false
    state.ready = false
    pcall(function() gui:Destroy() end)
    getgenv().BFLuckLoaded = nil
    print("[BF-Luck] stopped")
end

task.spawn(function()
    local ok, err = pcall(function()
        state.status = "Loading remotes..."

        if not game:IsLoaded() then
            local loadedOk = pcall(function() game.Loaded:Wait() end)
            if not loadedOk then task.wait(1) end
        end

        local remotes
        for _ = 1, 20 do
            remotes = ReplicatedStorage:FindFirstChild("Remotes")
            if remotes then break end
            task.wait(0.5)
        end
        if remotes then
            for _ = 1, 20 do
                CommF = remotes:FindFirstChild("CommF_")
                if CommF then break end
                task.wait(0.5)
            end
        end

        state.ready = true
        if CommF then
            state.status = "Ready — toggle on karo"
        else
            state.status = "CommF_ missing (Blox Fruits me ho?)"
            warn("[BF-Luck] CommF_ nahi mila")
        end
        print("[BF-Luck] boot done | CommF=" .. tostring(CommF ~= nil) .. " | level=" .. tostring(getLevel()))
    end)

    if not ok then
        warn("[BF-Luck] boot error:", err)
        state.status = "Boot error: " .. tostring(err)
        state.ready = true
    end

    startLoops()
end)

getgenv().BFLuckLoaded = true
getgenv().BFLuck = { stop = stop, state = state }

print("[BF-Luck] Luck Hunter ready | stop: getgenv().BFLuck.stop()")
