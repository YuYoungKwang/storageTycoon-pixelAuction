local Game = require("core.game")

local game = nil

function love.load()
    love.graphics.setDefaultFilter("nearest", "nearest")
    game = Game.new()
    game:load()
end

function love.update(dt)
    if game then
        game:update(dt)
    end
end

function love.draw()
    if game then
        game:draw()
    end
end

function love.keypressed(key)
    if game then
        game:keypressed(key)
    end
end

function love.mousepressed(x, y, button)
    if game then
        game:mousepressed(x, y, button)
    end
end

function love.wheelmoved(x, y)
    if game then
        game:wheelmoved(x, y)
    end
end

function love.resize(w, h)
    if game and game.resize then
        game:resize(w, h)
    end
end
