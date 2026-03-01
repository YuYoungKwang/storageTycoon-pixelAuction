local AuctionScene = {}
AuctionScene.__index = AuctionScene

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

function AuctionScene.new(game)
    return setmetatable({
        game = game,
        warehouses = {},
        rivals = {},
        currentIndex = 1,
        current = nil,
        currentBid = 0,
        highestBidder = nil,
        npcProfiles = nil,
        bidStepMin = 0,
        bidStepMax = 0,
        logs = {},
        logScroll = 0,
        logRect = nil,
        buttons = {
            bid = { x = 0, y = 0, w = 180, h = 46 },
            pass = { x = 0, y = 0, w = 180, h = 46 },
            storage = { x = 0, y = 0, w = 220, h = 46 }
        }
    }, AuctionScene)
end

function AuctionScene:t(key, ...)
    return self.game:t(key, ...)
end

function AuctionScene:addLog(text)
    if self.logScroll > 0 then
        self.logScroll = self.logScroll + 1
    end
    self.logs[#self.logs + 1] = text
end

function AuctionScene:getVisibleRows()
    if not self.logRect then
        return 6
    end
    return math.max(4, math.floor((self.logRect.h - 52) / 20))
end

function AuctionScene:getMaxScroll()
    return math.max(0, #self.logs - self:getVisibleRows())
end

function AuctionScene:scrollLogs(delta)
    self.logScroll = clamp(self.logScroll + delta, 0, self:getMaxScroll())
end

function AuctionScene:getBidderName(id)
    if id == "player" then
        return self:t("auction.player")
    end
    if not id then
        return self:t("auction.none")
    end
    for _, npc in ipairs(self.rivals) do
        if npc.id == id then
            return self.game.npcAI:getDisplayName(npc, self.game.lang)
        end
    end
    return id
end

function AuctionScene:getPlayerBidStep()
    local base = self.current and self.current.baseValueEstimate or 1500
    local risk = self.current and self.current.riskLevel or 1
    local minStep = math.max(45, math.floor(base * 0.028) + risk * 9)
    local maxStep = math.max(minStep + 20, math.floor(base * 0.055) + risk * 14)
    return minStep, maxStep
end

function AuctionScene:setupCurrent()
    self.current = self.warehouses[self.currentIndex]
    if not self.current then
        self.game:goToStorage()
        return
    end

    self.bidStepMin, self.bidStepMax = self:getPlayerBidStep()
    self.currentBid = math.floor(self.current.baseValueEstimate * 0.52)
    self.highestBidder = nil
    self.npcProfiles = self.game.npcAI:buildProfiles(self.rivals, self.current)

    self:addLog(self:t("auction.log.new_lot", self.current.name, formatMoney(self.currentBid)))
    self:addLog(self:t("auction.log.hints", table.concat(self.current.hintList, " / ")))

    local bid, leader, events = self.game.npcAI:runRound(self.rivals, self.npcProfiles, self.current, self.currentBid)
    self.currentBid = bid
    if leader then
        self.highestBidder = leader
    end
    for _, event in ipairs(events) do
        self:addLog(self:t("auction.log.raise", self.game.npcAI:getDisplayName(event.npc, self.game.lang), formatMoney(event.bid)))
    end
end

function AuctionScene:resolveCurrent(playerPassed)
    if not self.current then
        return
    end

    if self.highestBidder == "player" then
        local freeSlots = self.game:getFreeStorageSlots()
        if freeSlots < #self.current.items then
            self:addLog(self:t("auction.log.no_space_win_block"))
        elseif self.game.player.money < self.currentBid then
            self:addLog(self:t("auction.log.not_enough_money"))
        else
            self.game.player.money = self.game.player.money - self.currentBid
            self.game:addItemsToStorage(self.current.items)
            self:addLog(self:t("auction.log.player_win", self.current.name, formatMoney(self.currentBid)))
            if self.current.skillTokenDrop then
                self.game.player.skillTokens = self.game.player.skillTokens + 1
                self:addLog(self:t("auction.log.token_drop"))
            end
        end
    else
        if playerPassed then
            self:addLog(self:t("auction.log.player_pass"))
        end
        if self.highestBidder then
            local winnerName = self:getBidderName(self.highestBidder)
            self:addLog(self:t("auction.log.other_win", winnerName, self.current.name))
        else
            self:addLog(self:t("auction.log.unsold", self.current.name))
        end
    end

    self.currentIndex = self.currentIndex + 1
    self:setupCurrent()
end

function AuctionScene:bid()
    if not self.current then
        return
    end

    local needed = #self.current.items
    local freeSlots = self.game:getFreeStorageSlots()
    if freeSlots < needed then
        self:addLog(self:t("auction.log.no_space", freeSlots, needed))
        return
    end

    local step = love.math.random(self.bidStepMin, self.bidStepMax)
    local newBid = self.currentBid + step
    if newBid > self.game.player.money then
        self:addLog(self:t("auction.log.player_cannot_bid"))
        self:resolveCurrent(true)
        return
    end

    self.currentBid = newBid
    self.highestBidder = "player"
    self:addLog(self:t("auction.log.player_bid", formatMoney(self.currentBid)))

    local bid, leader, events = self.game.npcAI:runRound(self.rivals, self.npcProfiles, self.current, self.currentBid)
    self.currentBid = bid
    if leader then
        self.highestBidder = leader
    end
    for _, event in ipairs(events) do
        self:addLog(self:t("auction.log.raise", self.game.npcAI:getDisplayName(event.npc, self.game.lang), formatMoney(event.bid)))
    end

    if self.currentBid > self.game.player.money and self.highestBidder ~= "player" then
        self:addLog(self:t("auction.log.over_budget_close"))
        self:resolveCurrent(true)
    end
end

function AuctionScene:pass()
    self:resolveCurrent(true)
end

function AuctionScene:enter(payload)
    self.warehouses = payload.warehouses or {}
    self.rivals = payload.rivals or {}
    self.currentIndex = 1
    self.logs = {}
    self.logScroll = 0
    self:addLog(self:t("auction.log.rule"))
    self:setupCurrent()
end

function AuctionScene:keypressed(key)
    if key == "b" then
        self:bid()
    elseif key == "p" then
        self:pass()
    elseif key == "s" then
        self.game:goToStorage()
    elseif key == "up" then
        self:scrollLogs(1)
    elseif key == "down" then
        self:scrollLogs(-1)
    elseif key == "pageup" then
        self:scrollLogs(self:getVisibleRows())
    elseif key == "pagedown" then
        self:scrollLogs(-self:getVisibleRows())
    end
end

function AuctionScene:wheelmoved(_, y)
    if not self.logRect then
        return
    end
    local mx, my = love.mouse.getPosition()
    if self.game.ui:pointInRect(mx, my, self.logRect) then
        if y > 0 then
            self:scrollLogs(2)
        elseif y < 0 then
            self:scrollLogs(-2)
        end
    end
end

function AuctionScene:mousepressed(x, y, button)
    if button ~= 1 then
        return
    end

    local ui = self.game.ui
    if ui:pointInRect(x, y, self.buttons.bid) then
        self:bid()
    elseif ui:pointInRect(x, y, self.buttons.pass) then
        self:pass()
    elseif ui:pointInRect(x, y, self.buttons.storage) then
        self.game:goToStorage()
    end
end

function AuctionScene:draw()
    local w, h = love.graphics.getWidth(), love.graphics.getHeight()
    local ui = self.game.ui
    ui:drawBackdrop(w, h)
    ui:drawRain()

    love.graphics.setColor(0.82, 0.92, 1.0, 1)
    love.graphics.print(self:t("auction.title"), 20, 18)
    love.graphics.print(self:t("hud.day", self.game.player.day, self.game.config.maxDays), 20, 44)
    love.graphics.print(self:t("hud.money", formatMoney(self.game.player.money)), 210, 44)
    love.graphics.print(self:t("hud.networth", formatMoney(self.game:calculateNetWorth())), 470, 44)

    local left = { x = 20, y = 78, w = 540, h = h - 160 }
    ui:drawPanel(left)

    local current = self.current
    if current then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.print(current.name, left.x + 14, left.y + 12)
        love.graphics.print(self:t("auction.estimate", formatMoney(current.baseValueEstimate)), left.x + 14, left.y + 42)
        love.graphics.print(self:t("auction.risk", current.riskLevel), left.x + 14, left.y + 66)
        love.graphics.print(self:t("auction.item_count", #current.items), left.x + 14, left.y + 90)
        love.graphics.print(self:t("auction.current_bid", formatMoney(self.currentBid)), left.x + 14, left.y + 114)
        love.graphics.print(self:t("auction.leader", self:getBidderName(self.highestBidder)), left.x + 14, left.y + 138)
        love.graphics.print(self:t("auction.next_step", formatMoney(self.bidStepMin), formatMoney(self.bidStepMax)), left.x + 14, left.y + 162)
        love.graphics.print(self:t("auction.free_slots", self.game:getFreeStorageSlots(), #current.items), left.x + 14, left.y + 186)

        love.graphics.setColor(0.78, 0.88, 1.0, 1)
        love.graphics.print(self:t("auction.hints"), left.x + 14, left.y + 224)
        love.graphics.setColor(0.92, 0.95, 1.0, 1)
        for i, hint in ipairs(current.hintList) do
            love.graphics.printf("- " .. hint, left.x + 22, left.y + 248 + (i - 1) * 22, left.w - 40, "left")
        end
    end

    self.buttons.bid.x = left.x + 14
    self.buttons.bid.y = left.y + left.h - 56
    self.buttons.pass.x = left.x + 208
    self.buttons.pass.y = left.y + left.h - 56
    self.buttons.storage.x = left.x + 402
    self.buttons.storage.y = left.y + left.h - 56

    local mx, my = love.mouse.getPosition()
    ui:drawButton(self.buttons.bid, self:t("auction.bid_btn"), true, ui:pointInRect(mx, my, self.buttons.bid))
    ui:drawButton(self.buttons.pass, self:t("auction.pass_btn"), true, ui:pointInRect(mx, my, self.buttons.pass))
    ui:drawButton(self.buttons.storage, self:t("auction.storage_btn"), true, ui:pointInRect(mx, my, self.buttons.storage))

    local right = { x = 580, y = 78, w = w - 600, h = h - 160 }
    ui:drawPanel(right, {
        fill = { 0.06, 0.06, 0.11, 0.94 },
        border = { 0.52, 0.42, 0.92, 0.88 }
    })

    love.graphics.setColor(0.86, 0.84, 1.0, 1)
    love.graphics.print(self:t("auction.rivals"), right.x + 12, right.y + 10)
    love.graphics.setColor(0.95, 0.96, 1.0, 1)
    for i, npc in ipairs(self.rivals) do
        local line = string.format(
            "%d) %s (%s)",
            i,
            self.game.npcAI:getDisplayName(npc, self.game.lang),
            self:t("npc.style." .. npc.style)
        )
        love.graphics.print(line, right.x + 16, right.y + 34 + (i - 1) * 22)
    end

    local logY = right.y + 130
    self.logRect = { x = right.x + 10, y = logY, w = right.w - 20, h = right.h - 140 }
    ui:drawPanel(self.logRect, {
        fill = { 0.04, 0.05, 0.09, 0.95 },
        border = { 0.28, 0.55, 0.88, 0.85 },
        radius = 6
    })
    love.graphics.setColor(0.80, 0.90, 1.0, 1)
    love.graphics.print(self:t("auction.logs"), self.logRect.x + 10, self.logRect.y + 8)

    local rows = self:getVisibleRows()
    local maxScroll = self:getMaxScroll()
    self.logScroll = clamp(self.logScroll, 0, maxScroll)
    local endIndex = #self.logs - self.logScroll
    local startIndex = math.max(1, endIndex - rows + 1)

    love.graphics.setColor(0.93, 0.95, 1.0, 1)
    for i = startIndex, endIndex do
        local y = self.logRect.y + 30 + (i - startIndex) * 20
        love.graphics.printf(self.logs[i], self.logRect.x + 10, y, self.logRect.w - 18, "left")
    end

    love.graphics.setColor(0.72, 0.82, 0.96, 1)
    love.graphics.printf(
        self:t("auction.log_range", startIndex, endIndex, #self.logs),
        self.logRect.x + 10,
        self.logRect.y + self.logRect.h - 22,
        self.logRect.w - 16,
        "right"
    )
end

return AuctionScene
