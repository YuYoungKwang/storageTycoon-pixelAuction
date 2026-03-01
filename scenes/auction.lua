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

local function containsHint(hintList, keywords)
    for _, hint in ipairs(hintList or {}) do
        local lower = string.lower(hint)
        for _, keyword in ipairs(keywords) do
            if lower:find(keyword, 1, true) then
                return true
            end
        end
    end
    return false
end

local function fitTextToWidth(text, maxWidth)
    local font = love.graphics.getFont()

    local function safeWidth(s)
        local ok, w = pcall(font.getWidth, font, s)
        if not ok then
            return math.huge
        end
        return w
    end

    if safeWidth(text) <= maxWidth then
        return text
    end

    local ellipsis = "..."
    local ellipsisW = safeWidth(ellipsis)
    if ellipsisW > maxWidth then
        return ""
    end

    -- UTF-8 safe split by codepoint bytes.
    local chars = {}
    for ch in string.gmatch(text, "[%z\1-\127\194-\244][\128-\191]*") do
        chars[#chars + 1] = ch
    end
    if #chars == 0 then
        return ellipsis
    end

    -- Binary search longest prefix that fits.
    local lo, hi = 1, #chars
    local best = ""
    while lo <= hi do
        local mid = math.floor((lo + hi) * 0.5)
        local candidate = table.concat(chars, "", 1, mid)
        if safeWidth(candidate) + ellipsisW <= maxWidth then
            best = candidate
            lo = mid + 1
        else
            hi = mid - 1
        end
    end

    if best == "" then
        return ellipsis
    end
    return best .. ellipsis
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

        lotTimeMax = 7.0,
        lotTimeLeft = 7.0,
        lotEnded = false,
        lotActive = false,
        lastBidderName = "",
        npcThink = 0.0,
        transitioning = false,
        transitionTimer = 0,
        soldOverlayText = "",

        logs = {},
        logScroll = 0,
        logRect = nil,
        buttons = {
            bid = { x = 0, y = 0, w = 180, h = 46 },
            pass = { x = 0, y = 0, w = 180, h = 46 },
            storage = { x = 0, y = 0, w = 220, h = 46 }
        },
        tierButtons = {
            beginner = { x = 0, y = 0, w = 0, h = 0, id = "beginner" },
            intermediate = { x = 0, y = 0, w = 0, h = 0, id = "intermediate" },
            advanced = { x = 0, y = 0, w = 0, h = 0, id = "advanced" }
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

function AuctionScene:canChangeTier()
    if self.transitioning or self.lotEnded or not self.current then
        return false
    end
    if self.currentIndex ~= 1 then
        return false
    end
    return self.highestBidder == nil
end

function AuctionScene:selectTier(tierId)
    if not self:canChangeTier() then
        self:addLog(self:t("auction.log.tier_locked"))
        return
    end
    if self.game.player.auctionTier == tierId then
        return
    end

    self.warehouses = self.game:regenerateTodayWarehouses(tierId)
    self.currentIndex = 1
    self:addLog(self:t("auction.log.tier_set", self.game:getAuctionTierName(tierId)))
    self:setupCurrent()
end

function AuctionScene:rollNpcThinkCooldown()
    return 0.35 + love.math.random() * 0.55
end

function AuctionScene:buildRealtimeNpcProfiles()
    local profiles = {}
    local estimate = self.current.baseValueEstimate
    local risk = self.current.riskLevel or 1
    local collectorHint = containsHint(self.current.hintList, {
        "collector", "ceremonial", "antique", "vase", "gallery", "archive", "relic"
    })
    local techHint = containsHint(self.current.hintList, {
        "electronics", "circuit", "console", "machine", "terminal", "chip", "engine"
    })

    for _, npc in ipairs(self.rivals) do
        local style = npc.style or "random"
        local joinChance
        local maxMult
        local minIncMult
        local maxIncMult

        if style == "conservative" then
            joinChance = 0.28 + risk * 0.03 + love.math.random() * 0.06
            maxMult = 0.82 + love.math.random() * 0.16
            minIncMult = 0.008
            maxIncMult = 0.020
        elseif style == "aggressive" then
            joinChance = 0.42 + risk * 0.04 + love.math.random() * 0.08
            maxMult = 1.05 + love.math.random() * 0.20
            minIncMult = 0.015
            maxIncMult = 0.042
        elseif style == "collector" then
            local bonus = collectorHint and 0.16 or (techHint and 0.08 or 0.00)
            joinChance = 0.34 + risk * 0.03 + bonus + love.math.random() * 0.08
            maxMult = 0.92 + bonus + love.math.random() * 0.20
            minIncMult = 0.011
            maxIncMult = 0.032
        else
            joinChance = 0.24 + risk * 0.02 + love.math.random() * 0.20
            maxMult = 0.88 + love.math.random() * 0.25
            if love.math.random() < 0.10 then
                maxMult = maxMult + 0.25
            end
            minIncMult = 0.010
            maxIncMult = 0.034
        end

        joinChance = clamp(joinChance, 0.10, 0.82)
        maxMult = clamp(maxMult, 0.75, 1.45)

        profiles[npc.id] = {
            npc = npc,
            joinChance = joinChance,
            maxBid = math.floor(estimate * maxMult),
            minIncMult = minIncMult,
            maxIncMult = maxIncMult
        }
    end

    return profiles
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
    self.npcProfiles = self:buildRealtimeNpcProfiles()

    self.lotTimeLeft = self.lotTimeMax
    self.lotEnded = false
    self.lotActive = true
    self.lastBidderName = self:t("auction.none")
    self.npcThink = self:rollNpcThinkCooldown()
    self.transitioning = false
    self.transitionTimer = 0
    self.soldOverlayText = ""

    self:addLog(self:t("auction.log.new_lot", self.current.name, formatMoney(self.currentBid)))
    self:addLog(self:t("auction.log.hints", table.concat(self.current.hintList, " / ")))
end

function AuctionScene:applyBid(bidderId, bidValue)
    if not self.current or self.lotEnded then
        return false
    end
    if bidValue <= self.currentBid then
        return false
    end

    self.currentBid = bidValue
    self.highestBidder = bidderId
    self.lastBidderName = self:getBidderName(bidderId)
    self.lotTimeLeft = self.lotTimeMax
    return true
end

function AuctionScene:evaluateNpcBid()
    if not self.current or self.lotEnded or self.transitioning then
        return
    end

    local estimate = self.current.baseValueEstimate
    local candidates = {}
    for _, npc in ipairs(self.rivals) do
        local profile = self.npcProfiles and self.npcProfiles[npc.id]
        if profile and self.currentBid < profile.maxBid and self.highestBidder ~= npc.id then
            local chance = profile.joinChance
            if love.math.random() < chance then
                candidates[#candidates + 1] = profile
            end
        end
    end

    if #candidates == 0 then
        return
    end

    local picked = candidates[love.math.random(1, #candidates)]
    local minInc = math.max(12, math.floor(estimate * picked.minIncMult))
    local maxInc = math.max(minInc, math.floor(estimate * picked.maxIncMult))
    local allowed = picked.maxBid - self.currentBid
    if allowed < 10 then
        return
    end

    local inc = math.min(allowed, love.math.random(minInc, maxInc))
    local newBid = self.currentBid + inc
    if self:applyBid(picked.npc.id, newBid) then
        self:addLog(self:t("auction.log.raise", self.lastBidderName, formatMoney(newBid)))
    end
end

function AuctionScene:advanceToNextLot()
    self.currentIndex = self.currentIndex + 1
    self:setupCurrent()
end

function AuctionScene:finalizeLot()
    if not self.current or self.lotEnded then
        return
    end

    self.lotEnded = true
    self.lotActive = false
    self.lotTimeLeft = 0

    if self.highestBidder == "player" then
        local freeSlots = self.game:getFreeStorageSlots()
        if freeSlots < #self.current.items then
            self:addLog(self:t("auction.log.no_space_win_block"))
            self:addLog(self:t("auction.log.unsold", self.current.name))
            self.soldOverlayText = self:t("auction.log.unsold", self.current.name)
        elseif self.game.player.money < self.currentBid then
            self:addLog(self:t("auction.log.not_enough_money"))
            self:addLog(self:t("auction.log.unsold", self.current.name))
            self.soldOverlayText = self:t("auction.log.unsold", self.current.name)
        else
            self.game.player.money = self.game.player.money - self.currentBid
            self.game:addItemsToStorage(self.current.items)
            self:addLog(self:t("auction.log.player_win", self.current.name, formatMoney(self.currentBid)))
            self.soldOverlayText = self:t("auction.sold_overlay", self:t("auction.player"), formatMoney(self.currentBid))
            if self.current.skillTokenDrop then
                self.game.player.skillTokens = self.game.player.skillTokens + 1
                self:addLog(self:t("auction.log.token_drop"))
            end
        end
    elseif self.highestBidder then
        local winnerName = self:getBidderName(self.highestBidder)
        self:addLog(self:t("auction.log.timeup_sold", winnerName, formatMoney(self.currentBid)))
        self:addLog(self:t("auction.log.other_win", winnerName, self.current.name))
        self.soldOverlayText = self:t("auction.sold_overlay", winnerName, formatMoney(self.currentBid))
    else
        self:addLog(self:t("auction.log.timeup"))
        self:addLog(self:t("auction.log.unsold", self.current.name))
        self.soldOverlayText = self:t("auction.log.unsold", self.current.name)
    end

    self.transitioning = true
    self.transitionTimer = 0.6
end

function AuctionScene:bid()
    if not self.current or self.lotEnded or self.transitioning then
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
        return
    end

    if self:applyBid("player", newBid) then
        self:addLog(self:t("auction.log.player_bid", formatMoney(self.currentBid)))
    end
end

function AuctionScene:pass()
    if not self.current or self.lotEnded or self.transitioning then
        return
    end
    self:addLog(self:t("auction.log.player_pass"))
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

function AuctionScene:update(dt)
    if self.transitioning then
        self.transitionTimer = self.transitionTimer - dt
        if self.transitionTimer <= 0 then
            self.transitioning = false
            self:advanceToNextLot()
        end
        return
    end

    if not self.current or not self.lotActive or self.lotEnded then
        return
    end

    self.lotTimeLeft = self.lotTimeLeft - dt
    if self.lotTimeLeft <= 0 then
        self:finalizeLot()
        return
    end

    self.npcThink = self.npcThink - dt
    if self.npcThink <= 0 then
        self.npcThink = self:rollNpcThinkCooldown()
        self:evaluateNpcBid()
    end
end

function AuctionScene:keypressed(key)
    if key == "b" then
        self:bid()
    elseif key == "p" then
        self:pass()
    elseif key == "1" then
        self:selectTier("beginner")
    elseif key == "2" then
        self:selectTier("intermediate")
    elseif key == "3" then
        self:selectTier("advanced")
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
    local mx, my = self.game:getMouseVirtual()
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
    for _, btn in pairs(self.tierButtons) do
        if ui:pointInRect(x, y, btn) then
            self:selectTier(btn.id)
            return
        end
    end

    if ui:pointInRect(x, y, self.buttons.bid) then
        self:bid()
    elseif ui:pointInRect(x, y, self.buttons.pass) then
        self:pass()
    elseif ui:pointInRect(x, y, self.buttons.storage) then
        self.game:goToStorage()
    end
end

function AuctionScene:drawTimerBar(w)
    local ratio = clamp(self.lotTimeLeft / self.lotTimeMax, 0, 1)
    local barW = 420
    local barH = 18
    local x = math.floor((w - barW) * 0.5)
    local y = 48

    love.graphics.setColor(0.08, 0.12, 0.18, 0.95)
    love.graphics.rectangle("fill", x, y, barW, barH, 6, 6)
    love.graphics.setColor(0.36, 0.60, 0.94, 0.95)
    if ratio < 0.25 then
        local pulse = 0.65 + 0.35 * math.abs(math.sin(love.timer.getTime() * 11))
        love.graphics.setColor(0.96, 0.34, 0.34, pulse)
    end
    love.graphics.rectangle("fill", x + 2, y + 2, math.floor((barW - 4) * ratio), barH - 4, 5, 5)
    love.graphics.setColor(0.86, 0.93, 1.0, 1)
    love.graphics.rectangle("line", x, y, barW, barH, 6, 6)

    love.graphics.setColor(0.90, 0.96, 1.0, 1)
    love.graphics.printf(self:t("auction.timer", self.lotTimeLeft), x, y - 22, barW, "center")
end

function AuctionScene:draw()
    local w, h = self.game:getVirtualSize()
    local ui = self.game.ui
    ui:drawBackdrop(w, h)
    ui:drawRain()

    love.graphics.setColor(0.82, 0.92, 1.0, 1)
    love.graphics.print(self:t("auction.title"), 20, 18)
    love.graphics.print(self:t("hud.day", self.game.player.day, self.game.config.maxDays), 20, 44)
    love.graphics.print(self:t("hud.money", formatMoney(self.game.player.money)), 210, 44)
    love.graphics.print(self:t("hud.networth", formatMoney(self.game:calculateNetWorth())), 470, 44)

    self:drawTimerBar(w)

    local tierPanel = { x = math.floor((w - 700) * 0.5), y = 74, w = 700, h = 34 }
    ui:drawPanel(tierPanel, {
        fill = { 0.05, 0.10, 0.16, 0.92 },
        border = { 0.44, 0.72, 1.00, 0.90 },
        radius = 7
    })
    love.graphics.setColor(0.88, 0.95, 1.0, 1)
    love.graphics.print(self:t("auction.tier_title"), tierPanel.x + 10, tierPanel.y + 8)

    local tierButtonW = 162
    local tierButtonH = 24
    local tierBaseX = tierPanel.x + 170
    local tierY = tierPanel.y + 5
    self.tierButtons.beginner.x = tierBaseX
    self.tierButtons.beginner.y = tierY
    self.tierButtons.beginner.w = tierButtonW
    self.tierButtons.beginner.h = tierButtonH
    self.tierButtons.intermediate.x = tierBaseX + 172
    self.tierButtons.intermediate.y = tierY
    self.tierButtons.intermediate.w = tierButtonW
    self.tierButtons.intermediate.h = tierButtonH
    self.tierButtons.advanced.x = tierBaseX + 344
    self.tierButtons.advanced.y = tierY
    self.tierButtons.advanced.w = tierButtonW
    self.tierButtons.advanced.h = tierButtonH

    local mx, my = self.game:getMouseVirtual()
    local canChangeTier = self:canChangeTier()
    local currentTier = self.game.player.auctionTier
    local function drawTierButton(btn, labelKey)
        local selected = currentTier == btn.id
        local label = selected and ("[" .. self:t(labelKey) .. "]") or self:t(labelKey)
        local enabled = canChangeTier or selected
        ui:drawButton(btn, label, enabled, enabled and ui:pointInRect(mx, my, btn))
    end

    drawTierButton(self.tierButtons.beginner, "auction.tier_beginner")
    drawTierButton(self.tierButtons.intermediate, "auction.tier_intermediate")
    drawTierButton(self.tierButtons.advanced, "auction.tier_advanced")

    if not canChangeTier then
        love.graphics.setColor(0.95, 0.75, 0.75, 1)
        love.graphics.printf(self:t("auction.tier_locked"), tierPanel.x + 520, tierPanel.y + 8, 170, "right")
    end

    local left = { x = 20, y = 118, w = 540, h = h - 200 }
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
        love.graphics.print(self:t("auction.last_bidder", self.lastBidderName), left.x + 14, left.y + 162)
        love.graphics.print(self:t("auction.next_step", formatMoney(self.bidStepMin), formatMoney(self.bidStepMax)), left.x + 14, left.y + 186)
        love.graphics.print(self:t("auction.free_slots", self.game:getFreeStorageSlots(), #current.items), left.x + 14, left.y + 210)

        love.graphics.setColor(0.78, 0.88, 1.0, 1)
        love.graphics.print(self:t("auction.hints"), left.x + 14, left.y + 244)
        love.graphics.setColor(0.92, 0.95, 1.0, 1)
        local hintTextW = left.w - 40
        for i, hint in ipairs(current.hintList) do
            local line = fitTextToWidth("- " .. hint, hintTextW)
            love.graphics.print(line, left.x + 22, left.y + 268 + (i - 1) * 22)
        end
    end

    self.buttons.bid.x = left.x + 14
    self.buttons.bid.y = left.y + left.h - 56
    self.buttons.pass.x = left.x + 208
    self.buttons.pass.y = left.y + left.h - 56
    self.buttons.storage.x = left.x + 402
    self.buttons.storage.y = left.y + left.h - 56

    local canInput = not self.transitioning and not self.lotEnded
    ui:drawButton(self.buttons.bid, self:t("auction.bid_btn"), canInput, canInput and ui:pointInRect(mx, my, self.buttons.bid))
    ui:drawButton(self.buttons.pass, self:t("auction.pass_btn"), canInput, canInput and ui:pointInRect(mx, my, self.buttons.pass))
    ui:drawButton(self.buttons.storage, self:t("auction.storage_btn"), true, ui:pointInRect(mx, my, self.buttons.storage))

    local right = { x = 580, y = 118, w = w - 600, h = h - 200 }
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

    local rivalsBottom = right.y + 34 + (#self.rivals * 22)
    local logY = rivalsBottom + 16
    local logH = math.max(120, (right.y + right.h) - logY - 10)
    self.logRect = { x = right.x + 10, y = logY, w = right.w - 20, h = logH }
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
    local logTextW = self.logRect.w - 18
    for i = startIndex, endIndex do
        local y = self.logRect.y + 30 + (i - startIndex) * 20
        local line = fitTextToWidth(self.logs[i], logTextW)
        love.graphics.print(line, self.logRect.x + 10, y)
    end

    love.graphics.setColor(0.72, 0.82, 0.96, 1)
    love.graphics.printf(
        self:t("auction.log_range", startIndex, endIndex, #self.logs),
        self.logRect.x + 10,
        self.logRect.y + self.logRect.h - 22,
        self.logRect.w - 16,
        "right"
    )

    if self.transitioning and self.soldOverlayText ~= "" then
        local boxW = 560
        local boxH = 64
        local bx = math.floor((w - boxW) * 0.5)
        local by = math.floor((h - boxH) * 0.5)
        ui:drawPanel({ x = bx, y = by, w = boxW, h = boxH }, {
            fill = { 0.06, 0.11, 0.18, 0.94 },
            border = { 0.82, 0.92, 1.00, 0.95 },
            radius = 8
        })
        love.graphics.setColor(0.94, 0.98, 1.0, 1)
        love.graphics.printf(self.soldOverlayText, bx + 12, by + 22, boxW - 24, "center")
    end
end

return AuctionScene
