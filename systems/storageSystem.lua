local StorageSystem = {}
StorageSystem.__index = StorageSystem

local function clamp(v, minV, maxV)
    if v < minV then
        return minV
    end
    if v > maxV then
        return maxV
    end
    return v
end

local function round(v)
    return math.floor(v + 0.5)
end

function StorageSystem.new(progression)
    return setmetatable({
        progression = progression
    }, StorageSystem)
end

function StorageSystem:getCount(inventory)
    return #inventory
end

function StorageSystem:getFreeSlots(capacity, inventory)
    return math.max(0, capacity - #inventory)
end

function StorageSystem:canStore(capacity, inventory, itemCount)
    return self:getFreeSlots(capacity, inventory) >= itemCount
end

function StorageSystem:addItems(capacity, inventory, items)
    if not self:canStore(capacity, inventory, #items) then
        return false
    end
    for _, item in ipairs(items) do
        inventory[#inventory + 1] = item
    end
    return true
end

function StorageSystem:clearAllMarks(inventory)
    for _, item in ipairs(inventory) do
        item.markedForSale = false
        item.markedForBlackMarket = false
    end
end

function StorageSystem:toggleNormalSale(item)
    item.markedForSale = not item.markedForSale
    if item.markedForSale then
        item.markedForBlackMarket = false
    end
end

function StorageSystem:toggleBlackMarketSale(item)
    item.markedForBlackMarket = not item.markedForBlackMarket
    if item.markedForBlackMarket then
        item.markedForSale = false
    end
end

function StorageSystem:getAppraisalFee(item)
    return math.max(50, round(item.baseValue * 0.05))
end

function StorageSystem:getRestorationCost(item)
    local missing = math.max(0, 100 - (item.condition or 100))
    return math.max(60, round(item.baseValue * 0.04 + missing * 4.0))
end

function StorageSystem:appraiseItem(item)
    local risk = clamp(item.riskLevel or 1, 1, 5)
    local baseHalfRange = 0.20
    local riskExtra = (risk - 1) * 0.03

    if (item.restoredCount or 0) > 0 then
        -- Restoration acts as stability investment:
        -- base variance -30%, risk variance -20%.
        baseHalfRange = baseHalfRange * 0.70
        riskExtra = riskExtra * 0.80
    end

    local halfRange = baseHalfRange + riskExtra
    local low = 1.0 - halfRange
    local high = 1.0 + halfRange
    local randFactor = low + love.math.random() * (high - low)
    local conditionMod = self.progression:conditionModifier(item.condition or 100)
    local value = round(item.baseValue * randFactor * conditionMod)

    item.isAppraised = true
    item.appraisedValue = math.max(1, value)

    return item.appraisedValue, randFactor
end

function StorageSystem:restoreItem(item)
    local gain = love.math.random(10, 30)
    item.condition = clamp((item.condition or 100) + gain, 0, 100)
    item.restorationNeeded = item.condition < 70
    item.restoredCount = (item.restoredCount or 0) + 1
    return gain
end

function StorageSystem:getNormalSellPrice(item, categoryMultiplier)
    local base = item.isAppraised and item.appraisedValue or (item.baseValue * 0.9)
    local cond = self.progression:conditionModifier(item.condition or 100)
    return round(base * (categoryMultiplier or 1.0) * cond)
end

function StorageSystem:getBlackSellPrice(item, blackMultiplier)
    local base = item.isAppraised and item.appraisedValue or (item.baseValue * 0.9)
    local cond = self.progression:conditionModifier(item.condition or 100)
    return round(base * (blackMultiplier or 1.0) * cond * 1.2)
end

function StorageSystem:getEstimatedValue(item)
    local base = item.isAppraised and item.appraisedValue or (item.baseValue * 0.9)
    local cond = self.progression:conditionModifier(item.condition or 100)
    return round(base * cond)
end

return StorageSystem
