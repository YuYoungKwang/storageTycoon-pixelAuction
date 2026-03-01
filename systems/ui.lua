local Ui = {}
Ui.__index = Ui

local function clamp(v, minV, maxV)
    if v < minV then
        return minV
    end
    if v > maxV then
        return maxV
    end
    return v
end

function Ui.new()
    local self = setmetatable({}, Ui)
    self.rain = {}
    for i = 1, 130 do
        self.rain[i] = {
            x = love.math.random() * 1280,
            y = love.math.random() * 800,
            len = 8 + love.math.random() * 10,
            speed = 220 + love.math.random() * 240
        }
    end
    return self
end

function Ui:update(dt, w, h)
    for _, drop in ipairs(self.rain) do
        drop.y = drop.y + drop.speed * dt
        drop.x = drop.x - 32 * dt
        if drop.y > h + 20 then
            drop.y = -20
            drop.x = love.math.random() * w
        end
        if drop.x < -20 then
            drop.x = w + 20
        end
    end
end

function Ui:drawBackdrop(w, h)
    love.graphics.clear(0.03, 0.04, 0.08, 1)
    love.graphics.setColor(0.04, 0.06, 0.12, 1)
    love.graphics.rectangle("fill", 0, 0, w, h)
    love.graphics.setColor(0.06, 0.10, 0.20, 0.75)
    love.graphics.rectangle("fill", 0, h * 0.52, w, h * 0.48)
    love.graphics.setColor(0.10, 0.18, 0.30, 0.35)
    love.graphics.rectangle("fill", 0, h * 0.18, w, 80)
end

function Ui:drawRain()
    love.graphics.setColor(0.65, 0.78, 0.95, 0.25)
    for _, drop in ipairs(self.rain) do
        love.graphics.line(drop.x, drop.y, drop.x - 3, drop.y + drop.len)
    end
end

function Ui:pointInRect(px, py, rect)
    if not rect then
        return false
    end
    return px >= rect.x and py >= rect.y and px <= rect.x + rect.w and py <= rect.y + rect.h
end

function Ui:drawPanel(rect, style)
    style = style or {}
    local fill = style.fill or { 0.05, 0.07, 0.12, 0.92 }
    local border = style.border or { 0.30, 0.60, 0.95, 0.9 }
    local radius = style.radius or 8
    love.graphics.setColor(fill)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h, radius, radius)
    love.graphics.setColor(border)
    love.graphics.rectangle("line", rect.x, rect.y, rect.w, rect.h, radius, radius)
end

function Ui:drawButton(rect, label, enabled, hovered)
    enabled = enabled ~= false
    local fill = enabled and { 0.12, 0.36, 0.62, hovered and 1.0 or 0.92 } or { 0.20, 0.20, 0.22, 0.85 }
    local border = enabled and { 0.62, 0.82, 1.00, 0.95 } or { 0.55, 0.55, 0.60, 0.9 }
    love.graphics.setColor(fill)
    love.graphics.rectangle("fill", rect.x, rect.y, rect.w, rect.h, 7, 7)
    love.graphics.setColor(border)
    love.graphics.rectangle("line", rect.x, rect.y, rect.w, rect.h, 7, 7)
    love.graphics.setColor(1, 1, 1, enabled and 1 or 0.7)
    love.graphics.printf(label, rect.x, rect.y + math.floor(rect.h * 0.28), rect.w, "center")
end

function Ui:drawTooltip(lines, mx, my, screenW, screenH)
    if not lines or #lines == 0 then
        return
    end

    local maxW = 0
    for _, line in ipairs(lines) do
        local w = love.graphics.getFont():getWidth(line)
        if w > maxW then
            maxW = w
        end
    end

    local pad = 10
    local lineH = 18
    local boxW = maxW + pad * 2
    local boxH = #lines * lineH + pad * 2

    local sw = screenW or love.graphics.getWidth()
    local sh = screenH or love.graphics.getHeight()
    local x = clamp(mx + 14, 8, sw - boxW - 8)
    local y = clamp(my + 14, 8, sh - boxH - 8)

    love.graphics.setColor(0.02, 0.03, 0.06, 0.96)
    love.graphics.rectangle("fill", x, y, boxW, boxH, 6, 6)
    love.graphics.setColor(0.44, 0.76, 1.00, 0.92)
    love.graphics.rectangle("line", x, y, boxW, boxH, 6, 6)
    love.graphics.setColor(0.93, 0.96, 1.00, 1)
    for i, line in ipairs(lines) do
        love.graphics.print(line, x + pad, y + pad + (i - 1) * lineH)
    end
end

return Ui
