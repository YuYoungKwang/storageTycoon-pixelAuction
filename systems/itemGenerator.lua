local ItemGenerator = {}
ItemGenerator.__index = ItemGenerator

local function clamp(v, minV, maxV)
    if v < minV then
        return minV
    end
    if v > maxV then
        return maxV
    end
    return v
end

local function rarityRoll()
    local roll = love.math.random()
    if roll < 0.60 then
        return "common"
    elseif roll < 0.90 then
        return "rare"
    end
    return "legendary"
end

local function rarityConditionRange(rarity)
    if rarity == "common" then
        return 60, 100
    elseif rarity == "rare" then
        return 40, 90
    end
    return 30, 80
end

function ItemGenerator.new(itemsData)
    local self = setmetatable({}, ItemGenerator)
    self.items = itemsData.list or {}
    self.byRarity = {
        common = {},
        rare = {},
        legendary = {}
    }
    self.serial = 0

    for _, item in ipairs(self.items) do
        if self.byRarity[item.rarity] then
            self.byRarity[item.rarity][#self.byRarity[item.rarity] + 1] = item
        end
    end

    return self
end

function ItemGenerator:newItemId(day)
    self.serial = self.serial + 1
    return string.format("D%02d-I%04d", day, self.serial)
end

function ItemGenerator:pickTemplate(rarity)
    local pool = self.byRarity[rarity] or self.byRarity.common
    return pool[love.math.random(1, #pool)]
end

function ItemGenerator:generateLot(warehouse, day)
    local itemMin = warehouse.itemCountRange[1] or 3
    local itemMax = warehouse.itemCountRange[2] or 5
    local count = love.math.random(itemMin, itemMax)
    local out = {}

    for i = 1, count do
        local rarity = rarityRoll()
        local template = self:pickTemplate(rarity)
        local condMin, condMax = rarityConditionRange(rarity)
        local condition = love.math.random(condMin, condMax)
        local riskLevel = warehouse.riskLevel or 1
        local restorationRiskChance = clamp(0.06 + riskLevel * 0.08, 0.06, 0.55)
        local needsRestore = condition < 70 or love.math.random() < restorationRiskChance
        local isFake = rarity == "legendary" and love.math.random() < 0.01

        out[i] = {
            id = self:newItemId(day),
            name = template.name,
            category = template.category,
            baseValue = template.baseValue,
            rarity = rarity,
            condition = condition,
            isAppraised = false,
            appraisedValue = nil,
            restorationNeeded = needsRestore,
            acquiredDay = day,
            isFake = isFake,
            riskLevel = riskLevel,
            markedForSale = false,
            markedForBlackMarket = false
        }
    end

    local skillTokenDrop = love.math.random() < 0.10
    return out, skillTokenDrop
end

return ItemGenerator
