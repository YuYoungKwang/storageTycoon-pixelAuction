local StorageScene = {}
StorageScene.__index = StorageScene

local function formatMoney(v)
    return string.format("$%d", math.floor(v + 0.5))
end

local function clamp(v, minV, maxV)
    if v < minV then
        return minV
    end
    if v > maxV then
        return maxV
    end
    return v
end

function StorageScene.new(game)
    return setmetatable({
        game = game,
        selectedIndex = nil,
        hoverIndex = nil,
        scroll = 0,
        listRect = nil,
        rowsVisible = 16,
        buttons = {},
        appraisalTask = nil,
        message = "",
        messageTimer = 0
    }, StorageScene)
end

function StorageScene:t(key, ...)
    return self.game:t(key, ...)
end

function StorageScene:setMessage(text)
    self.message = text
    self.messageTimer = 2.4
end

function StorageScene:getSelectedItem()
    if not self.selectedIndex then
        return nil
    end
    return self.game.inventory[self.selectedIndex]
end

function StorageScene:getRequiredLevelText(prefix, rarity)
    local req = self.game.progression:getRequiredLevelForRarity(rarity)
    return self:t(prefix, req)
end

function StorageScene:startAppraisal(item)
    if item.isAppraised then
        self:setMessage(self:t("storage.msg.already_appraised"))
        return
    end
    if not self.game.progression:canHandleRarity(self.game.player.appraisalLevel, item.rarity) then
        self:setMessage(self:getRequiredLevelText("storage.msg.need_appraisal", item.rarity))
        return
    end

    local fee = self.game.storageSystem:getAppraisalFee(item)
    if self.game.player.money < fee then
        self:setMessage(self:t("storage.msg.not_enough_money"))
        return
    end

    self.game.player.money = self.game.player.money - fee
    self.appraisalTask = {
        item = item,
        timer = 0.8 + love.math.random() * 0.4
    }
    self:setMessage(self:t("storage.msg.appraising"))
end

function StorageScene:restoreItem(item)
    if not self.game.progression:canHandleRarity(self.game.player.restorationLevel, item.rarity) then
        self:setMessage(self:getRequiredLevelText("storage.msg.need_restoration", item.rarity))
        return
    end

    local cost = self.game.storageSystem:getRestorationCost(item)
    if self.game.player.money < cost then
        self:setMessage(self:t("storage.msg.not_enough_money"))
        return
    end

    self.game.player.money = self.game.player.money - cost
    local gain = self.game.storageSystem:restoreItem(item)
    self:setMessage(self:t("storage.msg.restored", gain, item.condition))
end

function StorageScene:toggleNormalSale(item)
    self.game.storageSystem:toggleNormalSale(item)
    if item.markedForSale then
        self:setMessage(self:t("storage.msg.marked_sale"))
    else
        self:setMessage(self:t("storage.msg.unmarked_sale"))
    end
end

function StorageScene:toggleBlackSale(item)
    if not self.game.player.blackMarketOpenToday then
        self:setMessage(self:t("storage.msg.black_closed"))
        return
    end
    if item.rarity ~= "legendary" then
        self:setMessage(self:t("storage.msg.black_legend_only"))
        return
    end

    self.game.storageSystem:toggleBlackMarketSale(item)
    if item.markedForBlackMarket then
        self:setMessage(self:t("storage.msg.marked_black"))
    else
        self:setMessage(self:t("storage.msg.unmarked_black"))
    end
end

function StorageScene:upgradeAppraisal()
    if self.game.player.appraisalLevel >= 3 then
        self:setMessage(self:t("storage.msg.max_level"))
        return
    end
    local cost = self.game.progression:getAppraisalUpgradeCost(self.game.player.appraisalLevel)
    if self.game.player.money < cost then
        self:setMessage(self:t("storage.msg.not_enough_money"))
        return
    end
    self.game.player.money = self.game.player.money - cost
    self.game.player.appraisalLevel = self.game.player.appraisalLevel + 1
    self:setMessage(self:t("storage.msg.appraisal_up", self.game.player.appraisalLevel))
end

function StorageScene:upgradeRestoration()
    if self.game.player.restorationLevel >= 3 then
        self:setMessage(self:t("storage.msg.max_level"))
        return
    end
    local cost = self.game.progression:getRestorationUpgradeCost(self.game.player.restorationLevel)
    if self.game.player.money < cost then
        self:setMessage(self:t("storage.msg.not_enough_money"))
        return
    end
    self.game.player.money = self.game.player.money - cost
    self.game.player.restorationLevel = self.game.player.restorationLevel + 1
    self:setMessage(self:t("storage.msg.restoration_up", self.game.player.restorationLevel))
end

function StorageScene:useTokenForAppraisal()
    if self.game.player.skillTokens <= 0 then
        self:setMessage(self:t("storage.msg.no_token"))
        return
    end
    if self.game.player.appraisalLevel >= 3 then
        self:setMessage(self:t("storage.msg.max_level"))
        return
    end
    self.game.player.skillTokens = self.game.player.skillTokens - 1
    self.game.player.appraisalLevel = self.game.player.appraisalLevel + 1
    self:setMessage(self:t("storage.msg.token_appraisal", self.game.player.appraisalLevel))
end

function StorageScene:useTokenForRestoration()
    if self.game.player.skillTokens <= 0 then
        self:setMessage(self:t("storage.msg.no_token"))
        return
    end
    if self.game.player.restorationLevel >= 3 then
        self:setMessage(self:t("storage.msg.max_level"))
        return
    end
    self.game.player.skillTokens = self.game.player.skillTokens - 1
    self.game.player.restorationLevel = self.game.player.restorationLevel + 1
    self:setMessage(self:t("storage.msg.token_restoration", self.game.player.restorationLevel))
end

function StorageScene:expandStorage()
    local cost = self.game.progression:getStorageExpansionCost(self.game.player.expansionsPurchased)
    if self.game.player.money < cost then
        self:setMessage(self:t("storage.msg.not_enough_money"))
        return
    end
    self.game.player.money = self.game.player.money - cost
    self.game.player.expansionsPurchased = self.game.player.expansionsPurchased + 1
    self:setMessage(self:t("storage.msg.expanded", self.game:getStorageCapacity()))
end

function StorageScene:clickAction(id)
    local item = self:getSelectedItem()
    if id == "toMarket" then
        self.game:goToMarket()
        return
    end
    if id == "upgradeA" then
        self:upgradeAppraisal()
        return
    end
    if id == "upgradeR" then
        self:upgradeRestoration()
        return
    end
    if id == "tokenA" then
        self:useTokenForAppraisal()
        return
    end
    if id == "tokenR" then
        self:useTokenForRestoration()
        return
    end
    if id == "expand" then
        self:expandStorage()
        return
    end

    if not item then
        self:setMessage(self:t("storage.msg.select_item"))
        return
    end

    if id == "appraise" then
        self:startAppraisal(item)
    elseif id == "restore" then
        self:restoreItem(item)
    elseif id == "markSale" then
        self:toggleNormalSale(item)
    elseif id == "markBlack" then
        self:toggleBlackSale(item)
    end
end

function StorageScene:buildActionButtons(right, costA, costR, costE)
    local defs = {
        { id = "appraise", label = self:t("storage.btn.appraise") },
        { id = "restore", label = self:t("storage.btn.restore") },
        { id = "markSale", label = self:t("storage.btn.mark_sale") },
        { id = "markBlack", label = self:t("storage.btn.mark_black") },
        { id = "upgradeA", label = self:t("storage.btn.up_a", formatMoney(costA)) },
        { id = "upgradeR", label = self:t("storage.btn.up_r", formatMoney(costR)) },
        { id = "tokenA", label = self:t("storage.btn.token_a") },
        { id = "tokenR", label = self:t("storage.btn.token_r") },
        { id = "expand", label = self:t("storage.btn.expand", formatMoney(costE)) }
    }

    local buttons = {}
    local startX = right.x + 12
    local startY = right.y + 42
    local bottomReserve = 58
    local availableH = right.h - (startY - right.y) - bottomReserve

    local rowH = 34
    local gap = 8
    local cols = 1
    local colGap = 10
    local oneColNeeded = #defs * rowH + (#defs - 1) * gap

    if oneColNeeded > availableH then
        cols = 2
        rowH = 32
    end

    local rows = math.ceil(#defs / cols)
    local needed = rows * rowH + (rows - 1) * gap
    if needed > availableH then
        rowH = 28
        gap = 4
    end

    local fullW = right.w - 24
    local buttonW = cols == 1 and fullW or math.floor((fullW - colGap) / 2)

    for i, def in ipairs(defs) do
        local row = math.floor((i - 1) / cols)
        local col = (i - 1) % cols
        local rect = {
            x = startX + col * (buttonW + colGap),
            y = startY + row * (rowH + gap),
            w = buttonW,
            h = rowH
        }
        buttons[#buttons + 1] = {
            id = def.id,
            rect = rect,
            label = def.label
        }
    end

    buttons[#buttons + 1] = {
        id = "toMarket",
        rect = {
            x = right.x + 12,
            y = right.y + right.h - 46,
            w = right.w - 24,
            h = 34
        },
        label = self:t("storage.btn.market")
    }

    return buttons
end

function StorageScene:drawFeesHud(x, y, w, fee)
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

function StorageScene:enter()
    self.selectedIndex = nil
    self.hoverIndex = nil
    self.scroll = 0
    self.appraisalTask = nil
    self.message = ""
    self.messageTimer = 0
end

function StorageScene:update(dt)
    if self.messageTimer > 0 then
        self.messageTimer = math.max(0, self.messageTimer - dt)
    end

    if self.appraisalTask then
        self.appraisalTask.timer = self.appraisalTask.timer - dt
        if self.appraisalTask.timer <= 0 then
            local value = self.game.storageSystem:appraiseItem(self.appraisalTask.item)
            self:setMessage(self:t("storage.msg.appraised_value", formatMoney(value)))
            self.appraisalTask = nil
        end
    end
end

function StorageScene:keypressed(key)
    if key == "m" then
        self.game:goToMarket()
        return
    end
    if key == "up" then
        self.scroll = self.scroll + 1
    elseif key == "down" then
        self.scroll = self.scroll - 1
    end
end

function StorageScene:wheelmoved(_, y)
    if y > 0 then
        self.scroll = self.scroll + 2
    elseif y < 0 then
        self.scroll = self.scroll - 2
    end
end

function StorageScene:mousepressed(x, y, button)
    if button ~= 1 then
        return
    end

    local ui = self.game.ui
    for _, btn in ipairs(self.buttons) do
        if ui:pointInRect(x, y, btn.rect) then
            self:clickAction(btn.id)
            return
        end
    end

    if self.listRect and ui:pointInRect(x, y, self.listRect) then
        local relative = y - self.listRect.y - 34
        local row = math.floor(relative / 24) + 1
        if row >= 1 and row <= self.rowsVisible then
            local startIndex = math.max(1, #self.game.inventory - self.rowsVisible - self.scroll + 1)
            local index = startIndex + row - 1
            if self.game.inventory[index] then
                self.selectedIndex = index
            end
        end
    end
end

function StorageScene:draw()
    local w, h = self.game:getVirtualSize()
    local ui = self.game.ui
    ui:drawBackdrop(w, h)
    ui:drawRain()

    local capacity = self.game:getStorageCapacity()
    local itemCount = #self.game.inventory
    local freeSlots = self.game:getFreeStorageSlots()
    local player = self.game.player
    local fee = self.game:getTodayFeeEstimate()
    local totalEstimatedValue = 0
    for _, invItem in ipairs(self.game.inventory) do
        totalEstimatedValue = totalEstimatedValue + self.game.storageSystem:getEstimatedValue(invItem)
    end

    love.graphics.setColor(0.86, 0.94, 1.0, 1)
    love.graphics.print(self:t("storage.title"), 20, 18)
    love.graphics.print(self:t("hud.day", player.day, self.game.config.maxDays), 20, 44)
    love.graphics.print(self:t("hud.money", formatMoney(player.money)), 210, 44)
    love.graphics.print(self:t("storage.capacity", itemCount, capacity, freeSlots), 460, 44)
    love.graphics.print(self:t("storage.levels", player.appraisalLevel, player.restorationLevel, player.skillTokens), 20, 68)
    love.graphics.print(self:t("storage.estimated_total", formatMoney(totalEstimatedValue)), 460, 68)
    if player.blackMarketOpenToday then
        love.graphics.setColor(1.0, 0.74, 0.88, 1)
        love.graphics.print(self:t("storage.black_open"), 20, 92)
    end

    self:drawFeesHud(w - 360, 12, 344, fee)

    local left = { x = 20, y = 98, w = 730, h = h - 126 }
    ui:drawPanel(left)
    self.listRect = left
    self.rowsVisible = math.max(6, math.floor((left.h - 48) / 24))

    love.graphics.setColor(0.92, 0.96, 1.0, 1)
    love.graphics.print(self:t("storage.inventory"), left.x + 12, left.y + 10)

    local maxScroll = math.max(0, #self.game.inventory - self.rowsVisible)
    self.scroll = clamp(self.scroll, 0, maxScroll)
    local startIndex = math.max(1, #self.game.inventory - self.rowsVisible - self.scroll + 1)
    local endIndex = math.min(#self.game.inventory, startIndex + self.rowsVisible - 1)

    self.hoverIndex = nil
    local mx, my = self.game:getMouseVirtual()
    for i = startIndex, endIndex do
        local row = i - startIndex
        local itemY = left.y + 34 + row * 24
        local rect = { x = left.x + 10, y = itemY, w = left.w - 20, h = 22 }
        local item = self.game.inventory[i]
        local selected = (i == self.selectedIndex)
        local hovered = ui:pointInRect(mx, my, rect)
        if hovered then
            self.hoverIndex = i
        end

        if selected then
            love.graphics.setColor(0.22, 0.48, 0.84, 0.45)
            love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h, 4, 4)
        elseif hovered then
            love.graphics.setColor(0.16, 0.22, 0.34, 0.55)
            love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h, 4, 4)
        end

        love.graphics.setColor(0.94, 0.96, 1.0, 1)
        local flags = ""
        if item.markedForSale then
            flags = flags .. "[M] "
        end
        if item.markedForBlackMarket then
            flags = flags .. "[B] "
        end
        local estimated = self.game.storageSystem:getEstimatedValue(item)
        local text = string.format(
            "%s%s | %s | %s | %d%% | %s",
            flags,
            item.name,
            self:t("category." .. item.category),
            self:t("rarity." .. item.rarity),
            item.condition,
            formatMoney(estimated)
        )
        love.graphics.printf(text, rect.x + 6, rect.y + 3, rect.w - 8, "left")
    end

    local right = { x = 770, y = 98, w = w - 790, h = h - 126 }
    ui:drawPanel(right, {
        fill = { 0.05, 0.06, 0.10, 0.95 },
        border = { 0.46, 0.40, 0.88, 0.9 }
    })

    love.graphics.setColor(0.90, 0.92, 1.0, 1)
    love.graphics.print(self:t("storage.actions"), right.x + 12, right.y + 10)

    local costA = self.game.progression:getAppraisalUpgradeCost(player.appraisalLevel)
    local costR = self.game.progression:getRestorationUpgradeCost(player.restorationLevel)
    local costE = self.game.progression:getStorageExpansionCost(player.expansionsPurchased)

    self.buttons = self:buildActionButtons(right, costA, costR, costE)

    for _, btn in ipairs(self.buttons) do
        ui:drawButton(btn.rect, btn.label, true, ui:pointInRect(mx, my, btn.rect))
    end

    if self.messageTimer > 0 then
        love.graphics.setColor(0.84, 0.92, 1.0, 1)
        love.graphics.printf(self.message, left.x + 10, left.y + left.h - 26, left.w - 20, "left")
    end

    if self.appraisalTask then
        love.graphics.setColor(0.94, 0.88, 0.52, 1)
        love.graphics.printf(
            self:t("storage.appraising_time", math.max(0, self.appraisalTask.timer)),
            right.x + 12,
            right.y + right.h - 78,
            right.w - 24,
            "left"
        )
    end

    local hoverItem = self.game.inventory[self.hoverIndex or -1]
    if hoverItem then
        local trendKey, arrow = self.game.economy:getTrendArrow(hoverItem.category)
        local today = self.game.economy.categoryMultiplier[hoverItem.category] or 1.0
        local yesterday = self.game.economy.yesterdayMultiplier[hoverItem.category] or 1.0
        local appReq = self.game.progression:getRequiredLevelForRarity(hoverItem.rarity)
        local restoreReq = self.game.progression:getRequiredLevelForRarity(hoverItem.rarity)
        local appLine = self.game.progression:canHandleRarity(player.appraisalLevel, hoverItem.rarity) and
            self:t("storage.tip.appraise_ok") or self:t("storage.tip.appraise_need", appReq)
        local restoreLine = self.game.progression:canHandleRarity(player.restorationLevel, hoverItem.rarity) and
            self:t("storage.tip.restore_ok") or self:t("storage.tip.restore_need", restoreReq)

        local lines = {
            hoverItem.name,
            self:t("storage.tip.category", self:t("category." .. hoverItem.category), self:t("rarity." .. hoverItem.rarity)),
            self:t("storage.tip.condition", hoverItem.condition),
            self:t("storage.tip.estimated", formatMoney(self.game.storageSystem:getEstimatedValue(hoverItem))),
            self:t("storage.tip.market", today, yesterday, arrow),
            self:t("storage.tip.trend_state." .. trendKey),
            appLine,
            restoreLine,
            self:t("storage.tip.restored_count", hoverItem.restoredCount or 0)
        }
        if hoverItem.isAppraised then
            lines[#lines + 1] = self:t("storage.tip.appraised", formatMoney(hoverItem.appraisedValue))
        end
        ui:drawTooltip(lines, mx, my, w, h)
    end
end

return StorageScene
