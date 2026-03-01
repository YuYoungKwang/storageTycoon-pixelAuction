local RenderScale = {}
RenderScale.__index = RenderScale

function RenderScale.new(virtualW, virtualH)
    local self = setmetatable({}, RenderScale)
    self.virtualW = virtualW or 1280
    self.virtualH = virtualH or 720
    self.windowW = self.virtualW
    self.windowH = self.virtualH
    self.scale = 1
    self.offsetX = 0
    self.offsetY = 0
    return self
end

function RenderScale:resize(windowW, windowH)
    self.windowW = math.max(1, windowW or self.windowW)
    self.windowH = math.max(1, windowH or self.windowH)
    self.scale = math.min(self.windowW / self.virtualW, self.windowH / self.virtualH)
    if self.scale <= 0 then
        self.scale = 1
    end
    self.offsetX = math.floor((self.windowW - self.virtualW * self.scale) * 0.5)
    self.offsetY = math.floor((self.windowH - self.virtualH * self.scale) * 0.5)
end

function RenderScale:beginDraw()
    love.graphics.push()
    love.graphics.translate(self.offsetX, self.offsetY)
    love.graphics.scale(self.scale, self.scale)
end

function RenderScale:endDraw()
    love.graphics.pop()
end

function RenderScale:toVirtual(x, y)
    return (x - self.offsetX) / self.scale, (y - self.offsetY) / self.scale
end

function RenderScale:getMouseVirtual()
    local mx, my = love.mouse.getPosition()
    return self:toVirtual(mx, my)
end

function RenderScale:isVirtualPointInside(x, y)
    return x >= 0 and y >= 0 and x <= self.virtualW and y <= self.virtualH
end

function RenderScale:getVirtualSize()
    return self.virtualW, self.virtualH
end

return RenderScale
