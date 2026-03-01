local Progression = {}
Progression.__index = Progression

local rarityRank = {
    common = 1,
    rare = 2,
    legendary = 3
}

function Progression.new()
    return setmetatable({}, Progression)
end

function Progression:getAppraisalUpgradeCost(currentLevel)
    return 2000 * currentLevel
end

function Progression:getRestorationUpgradeCost(currentLevel)
    return 2000 * currentLevel
end

function Progression:getStorageExpansionCost(expansionsPurchased)
    return 1500 * (1 + expansionsPurchased)
end

function Progression:canHandleRarity(level, rarity)
    return (level or 1) >= (rarityRank[rarity] or 1)
end

function Progression:getRequiredLevelForRarity(rarity)
    return rarityRank[rarity] or 1
end

function Progression:conditionModifier(condition)
    return 0.5 + (condition / 200)
end

function Progression:getFeePerItem(day)
    return 10 + math.floor((math.max(1, day) - 1) / 5)
end

return Progression
