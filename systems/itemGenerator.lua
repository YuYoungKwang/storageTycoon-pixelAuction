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

local HINT_RULES = {
    { keywords = { "electronics", "circuit", "console", "electron", "전자", "회로", "콘솔" }, category = "tech", boost = 0.8 },
    { keywords = { "porcelain", "antique", "vase", "도자", "골동", "꽃병" }, category = "antique", boost = 0.8 },
    { keywords = { "fabric", "wardrobe", "dress", "패브릭", "의상", "드레스" }, category = "fashion", boost = 0.8 },
    { keywords = { "tools", "metal", "engine", "공구", "금속", "엔진" }, category = "industrial", boost = 0.8 }
}

local CATEGORY_ALIAS = {
    fashion = "jewelry",
    industrial = "tech"
}

function ItemGenerator.new(itemsData)
    local self = setmetatable({}, ItemGenerator)
    self.items = itemsData.list or {}
    self.categories = itemsData.categories or {}
    self.availableCategorySet = {}
    self.byRarity = {
        common = {},
        rare = {},
        legendary = {}
    }
    self.byRarityCategory = {
        common = {},
        rare = {},
        legendary = {}
    }
    self.serial = 0

    for _, category in ipairs(self.categories) do
        self.availableCategorySet[category] = true
        self.byRarityCategory.common[category] = {}
        self.byRarityCategory.rare[category] = {}
        self.byRarityCategory.legendary[category] = {}
    end

    for _, item in ipairs(self.items) do
        if self.byRarity[item.rarity] then
            self.byRarity[item.rarity][#self.byRarity[item.rarity] + 1] = item
        end
        if self.byRarityCategory[item.rarity] and self.byRarityCategory[item.rarity][item.category] then
            self.byRarityCategory[item.rarity][item.category][#self.byRarityCategory[item.rarity][item.category] + 1] = item
        end
    end

    return self
end

function ItemGenerator:newItemId(day)
    self.serial = self.serial + 1
    return string.format("D%02d-I%04d", day, self.serial)
end

function ItemGenerator:resolveHintCategory(category)
    if self.availableCategorySet[category] then
        return category
    end
    local alias = CATEGORY_ALIAS[category]
    if alias and self.availableCategorySet[alias] then
        return alias
    end
    return nil
end

function ItemGenerator:getHintCategoryBoosts(hintList)
    local boosts = {}
    for _, hint in ipairs(hintList or {}) do
        local lower = string.lower(hint)
        for _, rule in ipairs(HINT_RULES) do
            local resolvedCategory = self:resolveHintCategory(rule.category)
            if resolvedCategory then
                for _, keyword in ipairs(rule.keywords) do
                    if lower:find(keyword, 1, true) then
                        boosts[resolvedCategory] = (boosts[resolvedCategory] or 0) + rule.boost
                        break
                    end
                end
            end
        end
    end
    return boosts
end

function ItemGenerator:pickCategoryForRarity(rarity, boosts)
    local rarityTable = self.byRarityCategory[rarity] or {}
    local totalWeight = 0
    local weighted = {}

    for _, category in ipairs(self.categories) do
        local pool = rarityTable[category]
        if pool and #pool > 0 then
            local weight = 1.0 + (boosts[category] or 0)
            if weight > 0 then
                totalWeight = totalWeight + weight
                weighted[#weighted + 1] = {
                    category = category,
                    weight = weight
                }
            end
        end
    end

    if totalWeight <= 0 or #weighted == 0 then
        return nil
    end

    local roll = love.math.random() * totalWeight
    local sum = 0
    for _, row in ipairs(weighted) do
        sum = sum + row.weight
        if roll <= sum then
            return row.category
        end
    end

    return weighted[#weighted].category
end

function ItemGenerator:pickTemplate(rarity, category)
    if category and self.byRarityCategory[rarity] then
        local byCategory = self.byRarityCategory[rarity][category]
        if byCategory and #byCategory > 0 then
            return byCategory[love.math.random(1, #byCategory)]
        end
    end

    local pool = self.byRarity[rarity] or self.byRarity.common
    return pool[love.math.random(1, #pool)]
end

function ItemGenerator:generateLot(warehouse, day)
    local itemMin = warehouse.itemCountRange[1] or 3
    local itemMax = warehouse.itemCountRange[2] or 5
    local count = love.math.random(itemMin, itemMax)
    local out = {}
    local hintBoosts = self:getHintCategoryBoosts(warehouse.hintList)

    for i = 1, count do
        local rarity = rarityRoll()
        local category = self:pickCategoryForRarity(rarity, hintBoosts)
        local template = self:pickTemplate(rarity, category)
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
            restoredCount = 0,
            markedForSale = false,
            markedForBlackMarket = false
        }
    end

    local skillTokenDrop = love.math.random() < 0.10
    return out, skillTokenDrop
end

return ItemGenerator
