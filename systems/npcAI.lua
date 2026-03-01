local NpcAI = {}
NpcAI.__index = NpcAI

local function clamp(v, minV, maxV)
    if v < minV then
        return minV
    end
    if v > maxV then
        return maxV
    end
    return v
end

local function copyRow(row)
    return {
        id = row.id,
        style = row.style,
        names = row.names
    }
end

local function shuffled(arr)
    local out = {}
    for i = 1, #arr do
        out[i] = arr[i]
    end
    for i = #out, 2, -1 do
        local j = love.math.random(1, i)
        out[i], out[j] = out[j], out[i]
    end
    return out
end

function NpcAI.new(npcData)
    return setmetatable({
        npcData = npcData or {}
    }, NpcAI)
end

function NpcAI:rollRivals()
    local picks = shuffled(self.npcData)
    local count = love.math.random(3, math.min(4, #picks))
    local out = {}
    for i = 1, count do
        out[i] = copyRow(picks[i])
    end
    return out
end

function NpcAI:getDisplayName(npc, lang)
    if npc.names and npc.names[lang] then
        return npc.names[lang]
    end
    return npc.id
end

function NpcAI:buildProfiles(rivals, warehouse)
    local profiles = {}
    local risk = warehouse.riskLevel or 1
    local collectibleHint = false
    for _, hint in ipairs(warehouse.hintList or {}) do
        local lower = string.lower(hint)
        if lower:find("collector") or lower:find("ceremonial") or lower:find("legendary") then
            collectibleHint = true
            break
        end
    end

    for _, npc in ipairs(rivals or {}) do
        local style = npc.style or "random"
        local joinChance = 0.20 + risk * 0.05
        local maxMult = 0.85 + risk * 0.08
        local minIncMult = 0.010
        local maxIncMult = 0.030

        if style == "conservative" then
            joinChance = joinChance - 0.06
            maxMult = maxMult - 0.10
            minIncMult = 0.008
            maxIncMult = 0.020
        elseif style == "aggressive" then
            joinChance = joinChance + 0.08
            maxMult = maxMult + 0.18
            minIncMult = 0.014
            maxIncMult = 0.040
        elseif style == "collector" then
            joinChance = joinChance + (collectibleHint and 0.10 or -0.02)
            maxMult = maxMult + (collectibleHint and 0.20 or 0.02)
            minIncMult = 0.012
            maxIncMult = 0.034
        else
            joinChance = joinChance + (love.math.random() * 0.16 - 0.08)
            maxMult = maxMult + (love.math.random() * 0.30 - 0.15)
        end

        joinChance = clamp(joinChance + love.math.random() * 0.08, 0.08, 0.72)
        maxMult = clamp(maxMult + love.math.random() * 0.10, 0.72, 1.55)

        profiles[npc.id] = {
            npc = npc,
            joinChance = joinChance,
            maxBid = math.floor(warehouse.baseValueEstimate * maxMult),
            minIncMult = minIncMult,
            maxIncMult = maxIncMult
        }
    end

    return profiles
end

function NpcAI:runRound(rivals, profiles, warehouse, currentBid)
    local bid = currentBid
    local leader = nil
    local events = {}

    for _, npc in ipairs(rivals or {}) do
        local profile = profiles[npc.id]
        if profile and bid < profile.maxBid and love.math.random() < profile.joinChance then
            local minInc = math.max(14, math.floor(warehouse.baseValueEstimate * profile.minIncMult))
            local maxInc = math.max(minInc, math.floor(warehouse.baseValueEstimate * profile.maxIncMult))
            local allowed = profile.maxBid - bid
            local inc = math.min(allowed, love.math.random(minInc, maxInc))
            if inc >= 10 then
                bid = bid + inc
                leader = npc.id
                events[#events + 1] = {
                    npc = npc,
                    bid = bid
                }
            end
        end
    end

    return bid, leader, events
end

return NpcAI
