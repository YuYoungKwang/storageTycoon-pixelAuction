local Economy = {}
Economy.__index = Economy

local function clamp(v, minV, maxV)
    if v < minV then
        return minV
    end
    if v > maxV then
        return maxV
    end
    return v
end

local function shallowCopy(src)
    local out = {}
    for k, v in pairs(src) do
        out[k] = v
    end
    return out
end

function Economy.new(itemsData)
    local self = setmetatable({}, Economy)
    self.categories = itemsData.categories or {}
    self.categoryMultiplier = {}
    self.yesterdayMultiplier = {}
    self.blackMarketMultiplier = {}
    self:reset()
    return self
end

function Economy:reset()
    for _, category in ipairs(self.categories) do
        local start = 0.92 + love.math.random() * 0.20
        self.categoryMultiplier[category] = start
        self.yesterdayMultiplier[category] = start
        self.blackMarketMultiplier[category] = 0.85 + love.math.random() * 0.45
    end
end

function Economy:updateForNextDay()
    self.yesterdayMultiplier = shallowCopy(self.categoryMultiplier)

    for _, category in ipairs(self.categories) do
        local prev = self.categoryMultiplier[category]
        local drift = (love.math.random() * 0.26) - 0.13
        local meanPull = (1.0 - prev) * 0.24
        self.categoryMultiplier[category] = clamp(prev + drift + meanPull, 0.7, 1.5)

        local prevBlack = self.blackMarketMultiplier[category]
        local blackDrift = (love.math.random() * 0.70) - 0.35
        local blackPull = (1.0 - prevBlack) * 0.18
        self.blackMarketMultiplier[category] = clamp(prevBlack + blackDrift + blackPull, 0.5, 2.0)
    end
end

function Economy:getTrendArrow(category)
    local today = self.categoryMultiplier[category] or 1.0
    local yesterday = self.yesterdayMultiplier[category] or 1.0
    local delta = today - yesterday
    if delta > 0.02 then
        return "up", "▲", delta
    end
    if delta < -0.02 then
        return "down", "▼", delta
    end
    return "flat", "-", delta
end

function Economy:getTopCategoryMoves(limit)
    local rows = {}
    for _, category in ipairs(self.categories) do
        local today = self.categoryMultiplier[category] or 1.0
        local yesterday = self.yesterdayMultiplier[category] or 1.0
        rows[#rows + 1] = {
            category = category,
            delta = today - yesterday,
            absDelta = math.abs(today - yesterday),
            today = today,
            yesterday = yesterday
        }
    end

    table.sort(rows, function(a, b)
        return a.absDelta > b.absDelta
    end)

    local out = {}
    local count = math.min(limit or 2, #rows)
    for i = 1, count do
        out[#out + 1] = rows[i]
    end
    return out
end

function Economy:getMaxCategorySwing()
    local maxSwing = 0
    for _, category in ipairs(self.categories) do
        local today = self.categoryMultiplier[category] or 1.0
        local yesterday = self.yesterdayMultiplier[category] or 1.0
        local swing = math.abs(today - yesterday)
        if swing > maxSwing then
            maxSwing = swing
        end
    end
    return maxSwing
end

return Economy
