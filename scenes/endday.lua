local EndDayScene = {}
EndDayScene.__index = EndDayScene

local function formatMoney(v)
    return string.format("$%d", math.floor(v + 0.5))
end

function EndDayScene.new(game)
    return setmetatable({
        game = game,
        summary = nil,
        buttons = {},
        fraudFlashTimer = 0
    }, EndDayScene)
end

function EndDayScene:t(key, ...)
    return self.game:t(key, ...)
end

function EndDayScene:enter(payload)
    self.summary = payload or {}
    if (self.summary.chargebackTotal or 0) > 0 then
        self.fraudFlashTimer = 0.5
    else
        self.fraudFlashTimer = 0
    end
end

function EndDayScene:update(dt)
    if self.fraudFlashTimer > 0 then
        self.fraudFlashTimer = math.max(0, self.fraudFlashTimer - dt)
    end
end

function EndDayScene:keypressed(key)
    if self.summary and self.summary.terminal then
        if key == "r" or key == "return" or key == "space" then
            self.game:resetRun()
        end
    else
        if key == "return" or key == "space" then
            self.game:startNextDay()
        end
    end
end

function EndDayScene:mousepressed(x, y, button)
    if button ~= 1 then
        return
    end
    local ui = self.game.ui
    for _, btn in ipairs(self.buttons) do
        if ui:pointInRect(x, y, btn.rect) then
            if self.summary and self.summary.terminal then
                self.game:resetRun()
            else
                self.game:startNextDay()
            end
            return
        end
    end
end

function EndDayScene:drawFraudPanel(panel, y, amount)
    local ui = self.game.ui
    local pulse = 0
    if self.fraudFlashTimer > 0 then
        pulse = math.abs(math.sin((0.5 - self.fraudFlashTimer) * 30))
    end

    local fillAlpha = 0.75 + pulse * 0.20
    local borderAlpha = 0.85 + pulse * 0.15
    local fraudRect = { x = panel.x + 14, y = y, w = panel.w - 28, h = 52 }
    ui:drawPanel(fraudRect, {
        fill = { 0.36, 0.06, 0.10, fillAlpha },
        border = { 1.0, 0.46, 0.46, borderAlpha },
        radius = 7
    })

    love.graphics.setColor(1.0, 0.86, 0.86, 1)
    love.graphics.printf(
        self:t("endday.fraud_panel", formatMoney(amount)),
        fraudRect.x + 10,
        fraudRect.y + 16,
        fraudRect.w - 20,
        "center"
    )

    return fraudRect.y + fraudRect.h + 12
end

function EndDayScene:draw()
    local s = self.summary or {}
    local w, h = self.game:getVirtualSize()
    local ui = self.game.ui
    ui:drawBackdrop(w, h)
    ui:drawRain()

    love.graphics.setColor(0.90, 0.96, 1.0, 1)
    love.graphics.print(self:t("endday.title"), 20, 20)

    local panel = { x = 20, y = 70, w = w - 40, h = h - 96 }
    ui:drawPanel(panel, {
        fill = { 0.04, 0.05, 0.09, 0.95 },
        border = { 0.40, 0.72, 0.98, 0.90 }
    })

    local y = panel.y + 16
    if (s.chargebackTotal or 0) > 0 then
        y = self:drawFraudPanel(panel, y, s.chargebackTotal)
    end

    local function line(text, color)
        if color then
            love.graphics.setColor(color)
        else
            love.graphics.setColor(0.94, 0.97, 1.0, 1)
        end
        love.graphics.print(text, panel.x + 14, y)
        y = y + 24
    end

    line(self:t("endday.day", s.day or self.game.player.day))
    line(self:t("endday.money_before", formatMoney(s.moneyBefore or 0)))
    line(self:t("endday.market_sales", formatMoney(s.normalSales or 0)))
    line(self:t("endday.black_sales", formatMoney(s.blackSales or 0)))
    line(self:t("endday.chargeback", formatMoney(s.chargebackTotal or 0)), { 1.0, 0.68, 0.68, 1 })
    line(self:t("endday.storage_fee", formatMoney(s.storageFee or 0)))
    line(self:t("endday.rent_fee", formatMoney(s.rentFee or 0)))
    line(self:t("endday.total_fee", formatMoney(s.totalFees or 0)))
    line(self:t("endday.money_after", formatMoney(s.moneyAfter or self.game.player.money)))
    line(self:t("endday.networth", formatMoney(s.netWorth or self.game:calculateNetWorth())))
    line(self:t("endday.random_event", s.randomEventText or self:t("event.none")))

    if not s.terminal and (s.day or 0) < self.game.config.maxDays then
        line(self:t(
            "endday.black_tomorrow",
            (s.blackMarketChance or 0) * 100,
            s.blackMarketOpenTomorrow and self:t("endday.black_open") or self:t("endday.black_closed")
        ))
    end

    y = y + 12
    if s.terminal then
        if s.win then
            line(self:t("endday.win"), { 0.72, 1.0, 0.78, 1 })
        else
            line(self:t("endday.lose"), { 1.0, 0.66, 0.66, 1 })
        end
        line(s.reason or "", { 1.0, 0.86, 0.78, 1 })
    else
        line(self:t("endday.next_day", self.game.player.day), { 0.78, 0.90, 1.0, 1 })
    end

    if s.chargebackMessages and #s.chargebackMessages > 0 then
        y = y + 8
        line(self:t("endday.chargeback_log"), { 1.0, 0.80, 0.86, 1 })
        for _, msg in ipairs(s.chargebackMessages) do
            line("- " .. msg, { 0.98, 0.88, 0.92, 1 })
            if y > panel.y + panel.h - 90 then
                break
            end
        end
    end

    local label = s.terminal and self:t("endday.btn.restart") or self:t("endday.btn.next")
    self.buttons = {
        { rect = { x = panel.x + 14, y = panel.y + panel.h - 46, w = panel.w - 28, h = 34 }, label = label }
    }

    local mx, my = self.game:getMouseVirtual()
    ui:drawButton(self.buttons[1].rect, label, true, ui:pointInRect(mx, my, self.buttons[1].rect))
end

return EndDayScene
