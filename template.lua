--[[
template.lua — game-specific script ka dhaancha.

Steps:
  1. recon.lua chala kar GameId, remote names aur object paths note karo.
  2. Neeche TARGET_GAME_ID aur REMOTES bharo.
  3. Features section me apna logic likho.
  4. Execute karo — galat game me khud hi ruk jayega.
]]

local TARGET_GAME_ID = 0 -- 0 = koi bhi game (testing), warna game.GameId daalo

if TARGET_GAME_ID ~= 0 and game.GameId ~= TARGET_GAME_ID then
    return warn(string.format(
        "[template] galat game. expected GameId=%d, current=%d",
        TARGET_GAME_ID, game.GameId
    ))
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- ============================================================
-- 1. GAME-SPECIFIC REFERENCES (recon.lua se bharo)
-- ============================================================

local function findRemote(name)
    for _, inst in ipairs(game:GetDescendants()) do
        if inst.Name == name
            and (inst:IsA("RemoteEvent") or inst:IsA("RemoteFunction"))
        then
            return inst
        end
    end
    return nil
end

local REMOTES = {
    -- [action name] = findRemote("ActualRemoteName"),
}

-- ============================================================
-- 2. SHARED STATE
-- ============================================================

local env = getgenv()
env.Template = {
    running = true,
    connections = {},
}

local function track(conn)
    table.insert(env.Template.connections, conn)
    return conn
end

-- ============================================================
-- 3. FEATURES
-- ============================================================

local features = {}

-- Example: har second remote fire karna (auto-collect / auto-claim)
function features.autoFire(remoteName, ...)
    local remote = REMOTES[remoteName] or findRemote(remoteName)
    if not remote then
        return warn("[template] remote nahi mila: " .. tostring(remoteName))
    end

    local args = table.pack(...)

    task.spawn(function()
        while env.Template.running do
            task.wait(1)
            local ok, err = pcall(function()
                if remote:IsA("RemoteFunction") then
                    remote:InvokeServer(table.unpack(args, 1, args.n))
                else
                    remote:FireServer(table.unpack(args, 1, args.n))
                end
            end)
            if not ok then
                warn("[template] remote error:", err)
            end
        end
    end)
end

-- feature use karne ke liye:
-- features.autoFire("collect")

-- ============================================================
-- 4. UNLOAD / CLEANUP
-- ============================================================

env.Template.stop = function()
    env.Template.running = false
    for _, conn in ipairs(env.Template.connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(env.Template.connections)
    print("[template] stopped")
end

print("[template] loaded in", game.PlaceId, "| stop: getgenv().Template.stop()")
