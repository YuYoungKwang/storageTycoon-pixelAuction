local MarketScene = {}
MarketScene.__index = MarketScene

local function formatMoney(v)
    return string.format("$%d", math.floor(v + 0.5))
end

function MarketScene.new(game)
    return setmetatable({
        game = game,
        message = "",
        messageTimer = 0,
        buttons = {}
    }, MarketScene)
end

function MarketScene:t(key, ...)
    return self.game:t(key, ...)
end

function MarketScene:setMessage(text)
    self.message = text
    self.messageTimer = 2.5
end

function MarketScene:enter()
    self.message = ""
    self.messageTimer = 0
end

function MarketScene:update(dt)
    if self.messageTimer > 0 then
        self.messageTimer = math.max(0, self.messageTimer - dt)
    end
end

function MarketScene:sellMarked()
    local soldCount = 0
    local total = 0

    for i = #self.game.inventory, 1, -1 do
        local item = self.game.inventory[i]
        if item.markedForSale then
            local multi = self.game.economy.categoryMultiplier[item.category] or 1.0
            local price = self.game.storageSystem:getNormalSellPrice(item, multi)
            self.game.player.money = self.game.player.money + price
            self.game:recordNormalSale(item, price)
            table.remove(self.game.inventory, i)
            soldCount = soldCount + 1
            total = total + price
        end
    end

    if soldCount == 0 then
        self:setMessage(self:t("market.msg.no_items"))
        return
    end

    self:setMessage(self:t("market.msg.sold", soldCount, formatMoney(total)))
end

function MarketScene:keypressed(key)
    if key == "s" then
        self:sellMarked()
    elseif key == "b" then
        self.game:goToStorage()
    elseif key == "return" or key == "space" then
        self.game:goToBlackOrEndday()
    end
end

function MarketScene:mousepressed(x, y, button)
    if button ~= 1 then
        return
    end
    local ui = self.game.ui
    for _, btn in ipairs(self.buttons) do
        if ui:pointInRect(x, y, btn.rect) then
            if btn.id == "sell" then
                self:sellMarked()
            elseif btn.id == "back" then
                self.game:goToStorage()
            elseif btn.id == "next" then
                self.game:goToBlackOrEndday()
            end
            return
        end
    end
end

function MarketScene:drawFeesHud(x, y, w, fee)
    local ui = self.game.ui
    ui:drawPanel({ x = x, y = y, w = w, h = 92 }, {
        fill = { 0.06, 0.10, 0.16, 0.94 },
        border = { 0.52, 0.74, 1.00, 0.92 },
        radius = 7
    })

    love.graphics.setColor(0.88, 0.95, 1.0, 1)
    love.graphics.print(self:t("hud.fees_rent", formatMoney(fee.rentFee)), x + 10, y + 10)
    love.graphics.print(self:t("hud.fees_storage", formatMoney(fee.storageFee), fee.feePerItem), x + 10, y + 32)
    love.graphics.print(self:t("hud.fees_total", formatMoney(fee.totalDue)), x + 10, y + 54)

    if not fee.canPay then
        love.graphics.setColor(1.0, 0.50, 0.50, 1)
        love.graphics.printf(self:t("hud.fees_danger"), x + 10, y + 72, w - 16, "left")
    end
end

function MarketScene:draw()
    local w, h = self.game:getVirtualSize()
    local ui = self.game.ui
    ui:drawBackdrop(w, h)
    ui:drawRain()

    local fee = self.game:getTodayFeeEstimate()

    love.graphics.setColor(0.88, 0.95, 1.0, 1)
    love.graphics.print(self:t("market.title"), 20, 20)
    love.graphics.print(self:t("hud.day", self.game.player.day, self.game.config.maxDays), 20, 46)
    love.graphics.print(self:t("hud.money", formatMoney(self.game.player.money)), 210, 46)
    love.graphics.print(self:t("hud.networth", formatMoney(self.game:calculateNetWorth())), 460, 46)

    self:drawFeesHud(w - 360, 12, 344, fee)

    local left = { x = 20, y = 88, w = 730, h = h - 120 }
    ui:drawPanel(left)
    love.graphics.setColor(0.94, 0.97, 1.0, 1)
    love.graphics.print(self:t("market.marked_items"), left.x + 12, left.y + 10)

    local y = left.y + 36
    local markedCount = 0
    for _, item in ipairs(self.game.inventory) do
        if item.markedForSale then
            markedCount = markedCount + 1
            local multi = self.game.economy.categoryMultiplier[item.category] or 1.0
            local expected = self.game.storageSystem:getNormalSellPrice(item, multi)
            local line = string.format(
                "%s | %s | x%.2f | %s",
                item.name,
                self:t("category." .. item.category),
                multi,
                formatMoney(expected)
            )
            love.graphics.setColor(0.92, 0.95, 1.0, 1)
            love.graphics.print(line, left.x + 14, y)
            y = y + 22
            if y > left.y + left.h - 24 then
                break
            end
        end
    end

    if markedCount == 0 then
        love.graphics.setColor(0.80, 0.88, 0.98, 1)
        love.graphics.print(self:t("market.none_marked"), left.x + 14, left.y + 42)
    end

    local right = { x = 770, y = 88, w = w - 790, h = h - 120 }
    ui:drawPanel(right, {
        fill = { 0.05, 0.06, 0.10, 0.95 },
        border = { 0.48, 0.40, 0.90, 0.88 }
    })

    love.graphics.setColor(0.92, 0.96, 1.0, 1)
    love.graphics.print(self:t("market.news"), right.x + 12, right.y + 12)

    local moves = self.game.economy:getTopCategoryMoves(3)
    local newsY = right.y + 40
    for _, row in ipairs(moves) do
        local trendKey, arrow = self.game.economy:getTrendArrow(row.category)
        local line = self:t(
            "market.news_line",
            self:t("category." .. row.category),
            arrow,
            row.yesterday,
            row.today
        )
        if trendKey == "up" then
            love.graphics.setColor(0.66, 0.94, 0.74, 1)
        elseif trendKey == "down" then
            love.graphics.setColor(1.00, 0.62, 0.62, 1)
        else
            love.graphics.setColor(0.86, 0.90, 0.98, 1)
        end
        love.graphics.printf(line, right.x + 12, newsY, right.w - 20, "left")
        newsY = newsY + 24
    end

    local nextLabel = self.game.player.blackMarketOpenToday and self:t("market.btn.to_black") or self:t("market.btn.to_endday")
    self.buttons = {
        { id = "sell", rect = { x = right.x + 12, y = right.y + right.h - 136, w = right.w - 24, h = 36 }, label = self:t("market.btn.sell") },
        { id = "back", rect = { x = right.x + 12, y = right.y + right.h - 92, w = right.w - 24, h = 36 }, label = self:t("market.btn.back") },
        { id = "next", rect = { x = right.x + 12, y = right.y + right.h - 48, w = right.w - 24, h = 36 }, label = nextLabel }
    }

    local mx, my = self.game:getMouseVirtual()
    for _, btn in ipairs(self.buttons) do
        ui:drawButton(btn.rect, btn.label, true, ui:pointInRect(mx, my, btn.rect))
    end

    if self.messageTimer > 0 then
        love.graphics.setColor(0.85, 0.93, 1.0, 1)
        love.graphics.printf(self.message, left.x + 10, left.y + left.h - 24, left.w - 16, "left")
    end
end

return MarketScene
