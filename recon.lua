--[[
recon.lua — game-specific script banane ke liye pehla step.

Kisi bhi Roblox game me executor se Execute karo. Console me milega:
  - PlaceId / GameId / JobId / game ka naam
  - saare RemoteEvent / RemoteFunction / UnreliableRemoteEvent
  - Workspace ka top-level tree
  - tere character ka structure
  - players list

Iske output ko dekh kar template.lua me values bharo.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local LocalPlayer = Players.LocalPlayer

local MAX_TREE_DEPTH = 2
local MAX_TREE_CHILDREN = 40
local MAX_REMOTES = 250

local function header(title)
    print(string.rep("=", 10) .. " " .. title .. " " .. string.rep("=", 10))
end

local function describe(inst)
    local parts = { "[" .. inst.ClassName .. "]", inst.Name }
    local attrs = inst:GetAttributes()
    for k, v in pairs(attrs) do
        table.insert(parts, string.format("%s=%s", tostring(k), tostring(v)))
    end
    return table.concat(parts, " ")
end

local function dumpTree(root, depth, maxDepth)
    if depth > maxDepth then return end

    local children = root:GetChildren()
    table.sort(children, function(a, b) return a.Name < b.Name end)

    local shown = math.min(#children, MAX_TREE_CHILDREN)
    for i = 1, shown do
        local child = children[i]
        print(string.rep("  ", depth) .. describe(child))
        dumpTree(child, depth + 1, maxDepth)
    end

    if #children > shown then
        print(string.rep("  ", depth) .. string.format("... aur %d children", #children - shown))
    end
end

-- 1. Game identity
header("GAME INFO")
print("PlaceId :", game.PlaceId)
print("GameId  :", game.GameId)
print("JobId   :", game.JobId)
print("Creator :", game.CreatorId, game.CreatorType)

local ok, info = pcall(function()
    return MarketplaceService:GetProductInfo(game.PlaceId)
end)
if ok and info then
    print("Name    :", info.Name)
    print("Updated :", info.Updated)
end

-- 2. Remotes
header("REMOTES")
local remotes = {}
pcall(function()
    for _, inst in ipairs(game:GetDescendants()) do
        if inst:IsA("RemoteEvent")
            or inst:IsA("RemoteFunction")
            or inst:IsA("UnreliableRemoteEvent")
        then
            table.insert(remotes, inst)
        end
    end
end)

table.sort(remotes, function(a, b)
    return a:GetFullName() < b:GetFullName()
end)

print(string.format("Total: %d", #remotes))
for i, remote in ipairs(remotes) do
    if i > MAX_REMOTES then
        print(string.format("... aur %d remotes (cap %d)", #remotes - MAX_REMOTES, MAX_REMOTES))
        break
    end
    print(string.format("  [%s] %s", remote.ClassName, remote:GetFullName()))
end

-- 3. Workspace tree
header("WORKSPACE")
dumpTree(Workspace, 0, MAX_TREE_DEPTH)

-- 4. LocalPlayer + character
header("LOCAL PLAYER")
if LocalPlayer then
    print("Name  :", LocalPlayer.Name)
    print("UserId:", LocalPlayer.UserId)
    if LocalPlayer.Character then
        print("Character:", LocalPlayer.Character.Name)
        dumpTree(LocalPlayer.Character, 0, MAX_TREE_DEPTH)
    else
        print("Character: nil — game me spawn hone ke baad chalao")
    end
else
    print("LocalPlayer nil — pehle kisi game me load hona zaroori hai")
end

-- 5. Players
header("PLAYERS")
for _, p in ipairs(Players:GetPlayers()) do
    print(string.format("  %s (%d)", p.Name, p.UserId))
end
