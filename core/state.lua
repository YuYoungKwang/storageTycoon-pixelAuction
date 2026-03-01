local StateManager = {}
StateManager.__index = StateManager

function StateManager.new()
    return setmetatable({
        states = {},
        current = nil,
        currentName = nil
    }, StateManager)
end

function StateManager:register(name, scene)
    self.states[name] = scene
end

function StateManager:switch(name, payload)
    local nextState = self.states[name]
    assert(nextState, "Unknown state: " .. tostring(name))

    if self.current and self.current.leave then
        self.current:leave()
    end

    self.current = nextState
    self.currentName = name

    if self.current.enter then
        self.current:enter(payload or {})
    end
end

function StateManager:getName()
    return self.currentName
end

function StateManager:update(dt)
    if self.current and self.current.update then
        self.current:update(dt)
    end
end

function StateManager:draw()
    if self.current and self.current.draw then
        self.current:draw()
    end
end

function StateManager:keypressed(key)
    if self.current and self.current.keypressed then
        self.current:keypressed(key)
    end
end

function StateManager:mousepressed(x, y, button)
    if self.current and self.current.mousepressed then
        self.current:mousepressed(x, y, button)
    end
end

function StateManager:wheelmoved(x, y)
    if self.current and self.current.wheelmoved then
        self.current:wheelmoved(x, y)
    end
end

return StateManager
