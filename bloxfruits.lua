--[[
bloxfruits.lua — Blox Fruits starter hub (PC executor)

Features:
  - Auto Farm Level : level ke hisaab se quest leta hai (Quests + GuideModule)
  - Auto Haki       : HasBuso na ho to "Buso" remote
  - Auto Chests     : ChestModels / Chest1-3 pe teleport
  - Auto Grab Fruit : workspace me gire fruits pe teleport
  - Auto Stats      : Points ko selected stat me daalta hai
  - Player ESP      : Drawing API se box + name
  - Anti AFK        : Idled par click

Stop: getgenv().BFStarter.stop()
]]

print("[BF] start")

-- Purana instance chal raha ho to pehle band karo
if getgenv().BFStarterLoaded and getgenv().BFStarter and type(getgenv().BFStarter.stop) == "function" then
    pcall(getgenv().BFStarter.stop)
    task.wait(0.1)
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")

local LocalPlayer = Players.LocalPlayer

local SEA_PLACES = {
    [2753915549] = 1, -- First Sea
    [4442272183] = 2, -- Second Sea
    [7449423635] = 3, -- Third Sea
}

local SEA = SEA_PLACES[game.PlaceId]

-- ============================================================
-- STATE
-- ============================================================

local state = {
    running = true,
    ready = false,
    status = "Booting...",
    autoFarm = false,
    autoHaki = false,
    autoChest = false,
    autoFruit = false,
    autoStats = false,
    esp = false,
    antiAfk = false,
    stat = "Melee",
}

local STAT_LIST = { "Melee", "Defense", "Sword", "Gun", "Demon Fruit" }

local SEA_RANGES = {
    [1] = { 0, 700 },
    [2] = { 700, 1500 },
    [3] = { 1500, math.huge },
}

local farm = {
    lastStartAttempt = 0,
    lastAbandon = 0,
    chestCooldown = {},
}

-- Forward declarations (GUI inke baad banta hai, functions baad me assign hote hain)
local CommF = nil
local QuestsModule = nil
local NPC_MAP = {}
local setESP, setAntiAfk, stop, renderConn

-- ============================================================
-- GUI — sabse pehle banta hai, PlayerGui me (turant visible)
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
    return warn("[BF] GUI parent nahi mila (PlayerGui/gethui)")
end

local gui = Instance.new("ScreenGui")
gui.Name = "BFStarter"
gui.ResetOnSpawn = false
gui.DisplayOrder = 9999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = parentGui

local win = Instance.new("Frame")
win.Name = "Main"
win.Size = UDim2.new(0, 260, 0, 440)
win.Position = UDim2.new(0, 24, 0, 120)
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
header.Text = "  Blox Fruits Starter"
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

local function bindToggle(key, label, onChange)
    local b = makeButton(label)
    toggleButtons[key] = { button = b, label = label }
    b.MouseButton1Click:Connect(function()
        state[key] = not state[key]
        if onChange then onChange(state[key]) end
        refreshToggles()
    end)
    refreshToggles()
    return b
end

bindToggle("autoFarm", "Auto Farm Level", function()
    farm.lastStartAttempt = 0
end)
bindToggle("autoHaki", "Auto Haki")
bindToggle("autoChest", "Auto Chests")
bindToggle("autoFruit", "Auto Grab Fruit")
bindToggle("autoStats", "Auto Stats")

local statButton = makeButton("Stat: " .. state.stat)
statButton.MouseButton1Click:Connect(function()
    local i = table.find(STAT_LIST, state.stat) or 1
    state.stat = STAT_LIST[(i % #STAT_LIST) + 1]
    statButton.Text = "Stat: " .. state.stat
end)

bindToggle("esp", "Player ESP", function(on)
    local ok = setESP and setESP(on)
    if not ok then state.esp = false end
end)
bindToggle("antiAfk", "Anti AFK", function(on)
    if setAntiAfk then setAntiAfk(on) end
end)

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

task.spawn(function()
    while state.running do
        if statusLabel and statusLabel.Parent then
            statusLabel.Text = "Status: " .. tostring(state.status)
        end
        task.wait(0.2)
    end
end)

print("[BF] GUI created")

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

local function tpToCF(cf)
    local hrp = getHRP()
    if hrp then
        hrp.CFrame = cf
    end
end

-- "Bandit [Lv. 5]" -> "bandit", "The Gorilla King [Lv. 20]" -> "gorilla king"
local function normalize(name)
    local s = tostring(name):lower()
    s = s:gsub("%[lv%.%s*%d+%]", " ")
    s = s:gsub("lv%.%s*%d+", " ")
    s = s:gsub("^the%s+", "")
    s = s:gsub("[^%w%s]", " ")
    s = s:gsub("%s+", " ")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    return s
end

local function titleHasName(title, name)
    if not title or not name then return false end
    local t = title:lower()
    local n = normalize(name)
    if n == "" then return false end
    if t:find(n, 1, true) then return true end
    local first = n:match("^(%S+)")
    if first and #first >= 5 and t:find(first, 1, true) then return true end
    return false
end

-- ============================================================
-- QUEST RESOLVER
-- ============================================================

local function resolveQuest()
    if not QuestsModule then return nil end
    local data = LocalPlayer:FindFirstChild("Data")
    local lvlObj = data and data:FindFirstChild("Level")
    if not lvlObj then return nil end

    local level = lvlObj.Value
    local range = SEA and SEA_RANGES[SEA]
    if not range then
        if level < 700 then
            range = SEA_RANGES[1]
        elseif level < 1500 then
            range = SEA_RANGES[2]
        else
            range = SEA_RANGES[3]
        end
    end

    local best
    for questName, steps in pairs(QuestsModule) do
        if type(steps) == "table" and questName ~= "CitizenQuest" then
            for index, step in ipairs(steps) do
                local req = step.LevelReq
                if req and req >= range[1] and req < range[2] and req <= level then
                    if not best or req > best.levelReq then
                        local taskName, need = next(step.Task or {})
                        if taskName then
                            best = {
                                questName = questName,
                                index = index,
                                levelReq = req,
                                taskName = taskName,
                                need = need,
                                stepName = step.Name,
                            }
                        end
                    end
                end
            end
        end
    end

    if best then
        best.npcName = NPC_MAP[best.questName]
    end
    return best
end

local function getQuestUI()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("Main")
    return main and main:FindFirstChild("Quest")
end

local function getQuestTitle(questUI)
    if not questUI then return "" end
    local container = questUI:FindFirstChild("Container")
    local qt = container and container:FindFirstChild("QuestTitle")
    local title = qt and qt:FindFirstChild("Title")
    return title and title.Text or ""
end

local function enemyNameFromTitle(title)
    if not title or title == "" then return nil end
    local patterns = {
        "Defeat%s+%d+%s+(.-)%s+%(%d+/%d+%)",
        "Defeat%s+%d+%s+(.-)%s+%d+/%d+",
        "Defeat%s+%d+%s+(.+)$",
    }
    for _, pattern in ipairs(patterns) do
        local parsed = title:match(pattern)
        if parsed and parsed ~= "" then
            return (parsed:gsub("%s+$", ""))
        end
    end
    return nil
end

-- ============================================================
-- WORLD FINDERS
-- ============================================================

local function findEnemy(name)
    local enemies = workspace:FindFirstChild("Enemies")
    if not enemies or not name then return nil end

    local target = normalize(name)
    local exact, loose = {}, {}

    for _, model in ipairs(enemies:GetChildren()) do
        if model:IsA("Model") then
            local hum = model:FindFirstChildOfClass("Humanoid")
            local mhrp = model:FindFirstChild("HumanoidRootPart")
            if hum and mhrp and hum.Health > 0 then
                local n = normalize(model.Name)
                if n == target or n .. "s" == target or target .. "s" == n then
                    table.insert(exact, model)
                elseif #target >= 4 and #n >= 4
                    and ((" " .. n .. " "):find(" " .. target .. " ", 1, true)
                        or (" " .. target .. " "):find(" " .. n .. " ", 1, true))
                then
                    table.insert(loose, model)
                end
            end
        end
    end

    local list = #exact > 0 and exact or loose
    local hrp = getHRP()
    local best, bestDist
    for _, model in ipairs(list) do
        local d = hrp and (hrp.Position - model.HumanoidRootPart.Position).Magnitude or 0
        if not best or d < bestDist then
            best, bestDist = model, d
        end
    end
    return best
end

local function findEnemySpawn(name)
    if not name then return nil end
    local origin = workspace:FindFirstChild("_WorldOrigin")
    local spawns = origin and origin:FindFirstChild("EnemySpawns")
    if not spawns then return nil end

    local target = normalize(name)
    local loose
    for _, part in ipairs(spawns:GetChildren()) do
        if part:IsA("BasePart") then
            local n = normalize(part.Name)
            if n == target or n .. "s" == target or target .. "s" == n then
                return part
            end
            if not loose and #target >= 4 and #n >= 4
                and ((" " .. n .. " "):find(" " .. target .. " ", 1, true)
                    or (" " .. target .. " "):find(" " .. n .. " ", 1, true)
                    or n:find(target, 1, true)
                    or target:find(n, 1, true))
            then
                loose = part
            end
        end
    end
    return loose
end

local function findNpc(npcName)
    if not npcName then return nil end
    local wanted = npcName:lower()

    local function search(folder)
        if not folder then return nil end
        local loose
        for _, npc in ipairs(folder:GetChildren()) do
            local n = npc.Name:lower()
            if n == wanted then return npc end
            if not loose and n:find(wanted, 1, true) then loose = npc end
        end
        return loose
    end

    local fromFolder = search(workspace:FindFirstChild("NPCs"))
    if fromFolder then return fromFolder end
    return search(workspace)
end

local function npcPos(npc)
    if not npc then return nil end
    local part = npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChild("Head")
    if part and part:IsA("BasePart") then return part.Position end
    if npc:IsA("Model") then
        if npc.PrimaryPart then return npc.PrimaryPart.Position end
        local ok, cf = pcall(function() return npc:GetPivot() end)
        if ok and cf then return cf.Position end
    end
    return nil
end

-- ============================================================
-- COMBAT
-- ============================================================

local WEAPON_TYPES = { Melee = true, Sword = true }

local function getTool()
    local char = LocalPlayer.Character
    if not char then return nil end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return nil end

    local current = char:FindFirstChildOfClass("Tool")
    if current and current.ToolTip and WEAPON_TYPES[current.ToolTip] then
        return current
    end

    local backpack = LocalPlayer:FindFirstChild("Backpack")
    if backpack then
        for _, tool in ipairs(backpack:GetChildren()) do
            if tool:IsA("Tool") and tool.ToolTip and WEAPON_TYPES[tool.ToolTip] then
                pcall(function() hum:EquipTool(tool) end)
                return tool
            end
        end
    end

    return current
end

local function doAttack()
    local tool = getTool()
    if tool then
        pcall(function() tool:Activate() end)
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton1(Vector2.new(0, 0))
    end)
end

-- ============================================================
-- AUTO FARM (QUEST LOOP)
-- ============================================================

local function teleportToNpc(quest)
    local npc = findNpc(quest.npcName)
    local pos = npcPos(npc)
    if pos then
        tpToCF(CFrame.new(pos + Vector3.new(0, 4, 0)))
        task.wait(0.3)
    end
end

local function acceptQuest(quest)
    local now = os.clock()
    if now - farm.lastStartAttempt < 1.5 then return end
    farm.lastStartAttempt = now

    teleportToNpc(quest)
    if not alive() then return end

    state.status = "Take quest: " .. quest.questName .. " #" .. quest.index
    pcall(function()
        if CommF then
            CommF:InvokeServer("StartQuest", quest.questName, quest.index)
        end
    end)
    task.wait(0.3)
end

local function finishAndNext(quest)
    local now = os.clock()
    if now - farm.lastStartAttempt < 1.5 then return end
    farm.lastStartAttempt = now

    teleportToNpc(quest)
    if not alive() then return end

    state.status = "Turn in + next: " .. quest.questName
    pcall(function()
        if CommF then CommF:InvokeServer("EndQuest") end
    end)
    task.wait(0.2)
    pcall(function()
        if CommF then
            CommF:InvokeServer("StartQuest", quest.questName, quest.index)
        end
    end)
    task.wait(0.3)
end

local function farmTick()
    if not alive() then return end
    if not QuestsModule then
        state.status = "Quests module load nahi hua"
        return
    end
    if not CommF then
        state.status = "CommF_ remote nahi mila"
        return
    end

    local quest = resolveQuest()
    if not quest then
        state.status = "Is level ke liye quest nahi mila"
        return
    end

    local questUI = getQuestUI()
    local visible = questUI and questUI.Visible
    local title = getQuestTitle(questUI)

    -- Koi quest active nahi -> NPC ke paas jaake lo
    if not visible or title == "" then
        acceptQuest(quest)
        return
    end

    -- Quest complete dikh raha hai -> NPC ke paas jaake turn-in + next
    local cur, total = title:match("(%d+)%s*/%s*(%d+)")
    if cur and total and tonumber(cur) >= tonumber(total) then
        finishAndNext(quest)
        return
    end

    -- Active quest ka mob naam title se nikalo
    local enemyName = enemyNameFromTitle(title)
    if not enemyName or enemyName == "" then
        if titleHasName(title, quest.taskName) then
            enemyName = quest.taskName
        else
            -- UI samajh nahi aa raha -> purana quest abandon karo
            if os.clock() - farm.lastAbandon > 2 then
                farm.lastAbandon = os.clock()
                state.status = "Unknown quest -> abandon"
                pcall(function() CommF:InvokeServer("AbandonQuest") end)
            end
            return
        end
    end

    -- Target dhoondo
    local target = findEnemy(enemyName)
    if not target then
        local spawn = findEnemySpawn(enemyName) or findEnemySpawn(quest.taskName)
        if spawn then
            state.status = "Go spawn: " .. normalize(enemyName)
            tpToCF(CFrame.new(spawn.Position + Vector3.new(0, 12, 0)))
            task.wait(0.35)
        else
            state.status = "Mob wait: " .. normalize(enemyName)
            task.wait(0.3)
        end
        return
    end

    local mhrp = target:FindFirstChild("HumanoidRootPart")
    if mhrp then
        state.status = "Farm: " .. target.Name
        tpToCF(mhrp.CFrame * CFrame.new(0, 3, 3))
    end
    doAttack()
    task.wait(0.12)
end

-- ============================================================
-- CHESTS + FRUITS
-- ============================================================

local function chestTick()
    if not alive() then return end
    local now = os.clock()

    local chestModels = workspace:FindFirstChild("ChestModels")
    if chestModels then
        for _, chest in ipairs(chestModels:GetChildren()) do
            if now - (farm.chestCooldown[chest] or 0) > 4 then
                local ok, cf = pcall(function()
                    if chest:IsA("Model") or chest:IsA("BasePart") then
                        return chest:GetPivot()
                    end
                end)
                if ok and cf then
                    farm.chestCooldown[chest] = now
                    state.status = "Chest"
                    tpToCF(cf + Vector3.new(0, 3, 0))
                    task.wait(0.2)
                    return
                end
            end
        end
    end

    -- Legacy chests (Chest1 / Chest2 / Chest3 parts)
    for _, inst in ipairs(workspace:GetChildren()) do
        if inst:IsA("BasePart")
            and (inst.Name == "Chest1" or inst.Name == "Chest2" or inst.Name == "Chest3")
            and inst.Transparency < 1
        then
            if now - (farm.chestCooldown[inst] or 0) > 4 then
                farm.chestCooldown[inst] = now
                state.status = "Chest"
                tpToCF(inst.CFrame + Vector3.new(0, 3, 0))
                task.wait(0.2)
                return
            end
        end
    end
end

local function fruitTick()
    if not alive() then return end
    for _, inst in ipairs(workspace:GetChildren()) do
        local handle
        if (inst:IsA("Tool") or inst:IsA("Model"))
            and inst.Name:lower():find("fruit", 1, true)
        then
            handle = inst:FindFirstChild("Handle")
            if not handle and inst:IsA("Model") then
                handle = inst.PrimaryPart
            end
            if handle and handle:IsA("BasePart") then
                state.status = "Fruit: " .. inst.Name
                tpToCF(handle.CFrame + Vector3.new(0, 3, 0))
                task.wait(0.3)
                return
            end
        end
    end
end

-- ============================================================
-- ESP (DRAWING API)
-- ============================================================

local hasDrawing = type(Drawing) == "table"
local espObjs = {}
local espConns = {}

local function espAdd(player)
    if not hasDrawing or player == LocalPlayer or espObjs[player] then return end

    local box = Drawing.new("Square")
    box.Thickness = 1
    box.Filled = false
    box.Color = Color3.fromRGB(0, 255, 140)
    box.Visible = false

    local nameTag = Drawing.new("Text")
    nameTag.Size = 13
    nameTag.Center = true
    nameTag.Outline = true
    nameTag.Color = Color3.fromRGB(255, 255, 255)
    nameTag.Visible = false

    espObjs[player] = { box = box, name = nameTag }
end

local function espRemove(player)
    local o = espObjs[player]
    if not o then return end
    pcall(function() o.box:Remove() end)
    pcall(function() o.name:Remove() end)
    espObjs[player] = nil
end

setESP = function(on)
    if on and not hasDrawing then
        state.status = "Drawing API nahi hai"
        return false
    end
    state.esp = on
    if on then
        for _, p in ipairs(Players:GetPlayers()) do
            espAdd(p)
        end
        table.insert(espConns, Players.PlayerAdded:Connect(espAdd))
        table.insert(espConns, Players.PlayerRemoving:Connect(espRemove))
    else
        for _, conn in ipairs(espConns) do
            pcall(function() conn:Disconnect() end)
        end
        table.clear(espConns)
        for _, o in pairs(espObjs) do
            pcall(function() o.box:Remove() end)
            pcall(function() o.name:Remove() end)
        end
        table.clear(espObjs)
    end
    return true
end

local function project(cam, pos)
    local sp, onScreen = cam:WorldToViewportPoint(pos)
    if type(onScreen) ~= "boolean" then
        onScreen = sp.Z > 0
    end
    return sp, onScreen
end

local function updateESP()
    local cam = workspace.CurrentCamera
    if not cam then return end
    local vp = cam.ViewportSize

    for player, o in pairs(espObjs) do
        local char = player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")

        if not char or not hum or hum.Health <= 0 then
            o.box.Visible = false
            o.name.Visible = false
            continue
        end

        local ok, cf, size = pcall(char.GetBoundingBox, char)
        if not ok or not cf then
            o.box.Visible = false
            o.name.Visible = false
            continue
        end

        local minX, minY = math.huge, math.huge
        local maxX, maxY = -math.huge, -math.huge
        local visible = false

        for xi = -1, 1, 2 do
            for yi = -1, 1, 2 do
                for zi = -1, 1, 2 do
                    local world = cf:PointToWorldSpace(Vector3.new(
                        size.X / 2 * xi, size.Y / 2 * yi, size.Z / 2 * zi
                    ))
                    local sp, onScreen = project(cam, world)
                    if onScreen and sp.Z > 0 then
                        visible = true
                        minX = math.min(minX, sp.X)
                        minY = math.min(minY, sp.Y)
                        maxX = math.max(maxX, sp.X)
                        maxY = math.max(maxY, sp.Y)
                    end
                end
            end
        end

        if not visible or maxX < 0 or maxY < 0 or minX > vp.X or minY > vp.Y then
            o.box.Visible = false
            o.name.Visible = false
            continue
        end

        local w = maxX - minX
        local h = maxY - minY
        if w < 1 or h < 1 then
            o.box.Visible = false
            o.name.Visible = false
            continue
        end

        o.box.Position = Vector2.new(minX, minY)
        o.box.Size = Vector2.new(w, h)
        o.box.Visible = true
        o.name.Text = player.Name
        o.name.Position = Vector2.new(minX + w / 2, minY - 16)
        o.name.Visible = true
    end
end

renderConn = RunService.RenderStepped:Connect(function()
    if state.esp then
        local ok, err = pcall(updateESP)
        if not ok then
            state.status = "ESP error: " .. tostring(err)
        end
    end
end)

-- ============================================================
-- ANTI AFK
-- ============================================================

local afkConn
setAntiAfk = function(on)
    if afkConn then
        pcall(function() afkConn:Disconnect() end)
        afkConn = nil
    end
    if on then
        afkConn = LocalPlayer.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new(0, 0))
            end)
        end)
    end
end

-- ============================================================
-- BACKGROUND LOOPS
-- ============================================================

local function startLoops()
    task.spawn(function()
        while state.running do
            local ok, err = pcall(function()
                if state.autoFarm then
                    farmTick()
                elseif state.autoChest then
                    chestTick()
                elseif state.autoFruit then
                    fruitTick()
                end
            end)
            if not ok then
                state.status = "Error: " .. tostring(err)
            end
            task.wait(0.15)
        end
    end)

    task.spawn(function()
        while state.running do
            if state.autoHaki and alive() then
                local char = LocalPlayer.Character
                if char and not char:FindFirstChild("HasBuso") and CommF then
                    pcall(function() CommF:InvokeServer("Buso") end)
                end
            end
            task.wait(0.5)
        end
    end)

    task.spawn(function()
        while state.running do
            if state.autoStats then
                local data = LocalPlayer:FindFirstChild("Data")
                local points = data and data:FindFirstChild("Points")
                if points and points.Value > 0 and CommF then
                    pcall(function()
                        CommF:InvokeServer("AddPoint", state.stat, 1)
                    end)
                end
                task.wait(0.25)
            else
                task.wait(0.4)
            end
        end
    end)
end

-- ============================================================
-- STOP / UNLOAD
-- ============================================================

stop = function()
    state.running = false
    state.ready = false
    pcall(function() if setESP then setESP(false) end end)
    pcall(function() if setAntiAfk then setAntiAfk(false) end end)
    pcall(function() if renderConn then renderConn:Disconnect() end end)
    pcall(function() gui:Destroy() end)
    getgenv().BFStarterLoaded = nil
    print("[BF] stopped")
end

-- ============================================================
-- BOOT — remotes/modules background me load hote hain
-- ============================================================

task.spawn(function()
    local ok, err = pcall(function()
        state.status = "Loading game..."

        if not game:IsLoaded() then
            local loadedOk = pcall(function() game.Loaded:Wait() end)
            if not loadedOk then task.wait(1) end
        end

        state.status = "Loading remotes..."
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

        state.status = "Loading modules..."
        local questsObj = ReplicatedStorage:WaitForChild("Quests", 8)
        if questsObj then
            local qok, qmod = pcall(require, questsObj)
            if qok and type(qmod) == "table" then
                QuestsModule = qmod
            else
                warn("[BF] Quests module load fail:", qmod)
            end
        end

        local guideObj = ReplicatedStorage:WaitForChild("GuideModule", 8)
        if guideObj then
            local gok, gmod = pcall(require, guideObj)
            if gok and type(gmod) == "table" then
                local data = gmod.Data or {}
                NPC_MAP = data.NPCs or data.NPCList or {}
            end
        end

        local issues = {}
        if not SEA then
            table.insert(issues, "PlaceId " .. tostring(game.PlaceId) .. " unknown")
        end
        if not CommF then
            table.insert(issues, "CommF_ missing")
        end
        if not QuestsModule then
            table.insert(issues, "Quests missing")
        end

        state.ready = true
        if #issues > 0 then
            warn("[BF] boot issues: " .. table.concat(issues, ", "))
            state.status = "Boot issue: " .. table.concat(issues, ", ")
        else
            state.status = "Ready (Sea " .. tostring(SEA) .. ")"
        end
        print("[BF] boot done | Sea=" .. tostring(SEA) .. " | CommF=" .. tostring(CommF ~= nil)
            .. " | Quests=" .. tostring(QuestsModule ~= nil) .. " | NPCs=" .. tostring(next(NPC_MAP) ~= nil))
    end)

    if not ok then
        warn("[BF] boot error:", err)
        state.status = "Boot error: " .. tostring(err)
        state.ready = true
    end

    startLoops()
end)

getgenv().BFStarterLoaded = true
getgenv().BFStarter = { stop = stop, state = state }

print("[BF] Blox Fruits Starter ready | PlaceId=" .. tostring(game.PlaceId) .. " | stop: getgenv().BFStarter.stop()")
