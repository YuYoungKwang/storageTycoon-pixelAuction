local BlackMarketScene = {}
BlackMarketScene.__index = BlackMarketScene

local function formatMoney(v)
    return string.format("$%d", math.floor(v + 0.5))
end

function BlackMarketScene.new(game)
    return setmetatable({
        game = game,
        message = "",
        messageTimer = 0,
        buttons = {}
    }, BlackMarketScene)
end

function BlackMarketScene:t(key, ...)
    return self.game:t(key, ...)
end

function BlackMarketScene:setMessage(text)
    self.message = text
    self.messageTimer = 2.8
end

function BlackMarketScene:enter()
    self.message = ""
    self.messageTimer = 0
end

function BlackMarketScene:update(dt)
    if self.messageTimer > 0 then
        self.messageTimer = math.max(0, self.messageTimer - dt)
    end
end

function BlackMarketScene:sellMarked()
    local soldCount = 0
    local total = 0

    for i = #self.game.inventory, 1, -1 do
        local item = self.game.inventory[i]
        if item.markedForBlackMarket and item.rarity == "legendary" then
            local multiplier = self.game.economy.blackMarketMultiplier[item.category] or 1.0
            local price = self.game.storageSystem:getBlackSellPrice(item, multiplier)
            self.game.player.money = self.game.player.money + price
            self.game:recordBlackSale(item, price)
            if item.isFake then
                self.game:addChargeback(item, price * 1.5)
            end
            table.remove(self.game.inventory, i)
            soldCount = soldCount + 1
            total = total + price
        end
    end

    if soldCount == 0 then
        self:setMessage(self:t("black.msg.no_items"))
        return
    end

    self:setMessage(self:t("black.msg.sold", soldCount, formatMoney(total)))
end

function BlackMarketScene:keypressed(key)
    if key == "s" then
        self:sellMarked()
    elseif key == "b" then
        self.game:goToMarket()
    elseif key == "return" or key == "space" then
        self.game:goToEndday()
    end
end

function BlackMarketScene:mousepressed(x, y, button)
    if button ~= 1 then
        return
    end
    local ui = self.game.ui
    for _, btn in ipairs(self.buttons) do
        if ui:pointInRect(x, y, btn.rect) then
            if btn.id == "sell" then
                self:sellMarked()
            elseif btn.id == "back" then
                self.game:goToMarket()
            elseif btn.id == "next" then
                self.game:goToEndday()
            end
            return
        end
    end
end

function BlackMarketScene:draw()
    local w, h = love.graphics.getWidth(), love.graphics.getHeight()
    local ui = self.game.ui
    ui:drawBackdrop(w, h)
    ui:drawRain()

    love.graphics.setColor(1.0, 0.72, 0.86, 1)
    love.graphics.print(self:t("black.title"), 20, 20)
    love.graphics.setColor(0.92, 0.95, 1.0, 1)
    love.graphics.print(self:t("hud.day", self.game.player.day, self.game.config.maxDays), 20, 46)
    love.graphics.print(self:t("hud.money", formatMoney(self.game.player.money)), 210, 46)
    love.graphics.print(self:t("black.notice"), 20, 70)

    local panel = { x = 20, y = 102, w = w - 40, h = h - 128 }
    ui:drawPanel(panel, {
        fill = { 0.07, 0.04, 0.10, 0.95 },
        border = { 0.88, 0.42, 0.74, 0.90 }
    })

    love.graphics.setColor(0.95, 0.92, 1.0, 1)
    love.graphics.print(self:t("black.marked"), panel.x + 12, panel.y + 10)

    local y = panel.y + 36
    local count = 0
    for _, item in ipairs(self.game.inventory) do
        if item.markedForBlackMarket and item.rarity == "legendary" then
            count = count + 1
            local multi = self.game.economy.blackMarketMultiplier[item.category] or 1.0
            local expected = self.game.storageSystem:getBlackSellPrice(item, multi)
            local line = string.format("%s | %s | x%.2f | %s", item.name, self:t("category." .. item.category), multi, formatMoney(expected))
            love.graphics.setColor(1.0, 0.88, 0.96, 1)
            love.graphics.print(line, panel.x + 14, y)
            y = y + 22
            if y > panel.y + panel.h - 90 then
                break
            end
        end
    end

    if count == 0 then
        love.graphics.setColor(0.88, 0.80, 0.92, 1)
        love.graphics.print(self:t("black.none_marked"), panel.x + 14, panel.y + 38)
    end

    self.buttons = {
        { id = "sell", rect = { x = panel.x + 12, y = panel.y + panel.h - 120, w = panel.w - 24, h = 34 }, label = self:t("black.btn.sell") },
        { id = "back", rect = { x = panel.x + 12, y = panel.y + panel.h - 80, w = panel.w - 24, h = 34 }, label = self:t("black.btn.back") },
        { id = "next", rect = { x = panel.x + 12, y = panel.y + panel.h - 40, w = panel.w - 24, h = 34 }, label = self:t("black.btn.endday") }
    }

    local mx, my = love.mouse.getPosition()
    for _, btn in ipairs(self.buttons) do
        ui:drawButton(btn.rect, btn.label, true, ui:pointInRect(mx, my, btn.rect))
    end

    if self.messageTimer > 0 then
        love.graphics.setColor(1.0, 0.86, 0.94, 1)
        love.graphics.printf(self.message, panel.x + 12, panel.y + panel.h - 154, panel.w - 24, "left")
    end
end

return BlackMarketScene
