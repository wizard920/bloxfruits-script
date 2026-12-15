--[[
remote_spy.lua — game ke remotes ko "sunne" ke liye.

Execute karke game me normal khelo (koi action karo: collect, attack, buy...).
Console me dikhega ki kaun sa remote kis argument ke saath FireServer/InvokeServer
hua. Wahi remote + args apne game-specific script me use karo.

Band karna ho to: getgenv().RemoteSpyStop()
]]

local function fmt(v)
    local t = typeof(v)
    if t == "string" then
        return string.format("%q", v)
    elseif t == "Instance" then
        return v:GetFullName()
    elseif t == "table" then
        local parts = {}
        for k, val in pairs(v) do
            table.insert(parts, tostring(k) .. "=" .. tostring(val))
            if #parts >= 16 then
                table.insert(parts, "...")
                break
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(v)
end

local function fmtArgs(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do
        parts[i] = fmt(select(i, ...))
    end
    return n, table.concat(parts, ", ")
end

local oldNamecall
oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
    local method = getnamecallmethod()
    if method == "FireServer" or method == "InvokeServer" then
        local n, args = fmtArgs(...)
        print(string.format("[SPY] %s:%s(%d) %s", self:GetFullName(), method, n, args))
    end
    return oldNamecall(self, ...)
end)

local env = getgenv()
env.RemoteSpyStop = function()
    hookmetamethod(game, "__namecall", oldNamecall)
    print("[SPY] stopped")
end

print("[SPY] active — ab game me actions karo. stop: getgenv().RemoteSpyStop()")
