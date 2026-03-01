local StateManager = require("core.state")

local Economy = require("systems.economy")
local ItemGenerator = require("systems.itemGenerator")
local NpcAI = require("systems.npcAI")
local Progression = require("systems.progression")
local StorageSystem = require("systems.storageSystem")
local Ui = require("systems.ui")

local AuctionScene = require("scenes.auction")
local StorageScene = require("scenes.storage")
local MarketScene = require("scenes.market")
local BlackMarketScene = require("scenes.blackmarket")
local EndDayScene = require("scenes.endday")

local ItemsData = require("data.items")
local NpcData = require("data.npcs")
local WarehouseData = require("data.warehouses")
local Locales = require("data.localization")

local Game = {}
Game.__index = Game

local function round(v)
    return math.floor(v + 0.5)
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

local function safeFontFromPath(path, size)
    local ok, font = pcall(love.graphics.newFont, path, size)
    if ok and font then
        return font
    end

    local file = io.open(path, "rb")
    if not file then
        return nil
    end
    local bytes = file:read("*a")
    file:close()
    if not bytes or #bytes == 0 then
        return nil
    end
    local dataOk, fileData = pcall(love.filesystem.newFileData, bytes, path)
    if not dataOk or not fileData then
        return nil
    end
    local fontOk, fileFont = pcall(love.graphics.newFont, fileData, size)
    if fontOk then
        return fileFont
    end
    return nil
end

function Game.new()
    local self = setmetatable({}, Game)

    self.config = {
        maxDays = 30,
        startMoney = 5000,
        targetNetWorth = 100000,
        baseStorageCapacity = 12,
        storageExpansionSize = 6,
        rentFee = 200
    }

    self.lang = "ko"
    self.locales = Locales
    self.noticeText = ""
    self.noticeTimer = 0

    self.progression = Progression.new()
    self.storageSystem = StorageSystem.new(self.progression)
    self.itemGenerator = ItemGenerator.new(ItemsData)
    self.economy = Economy.new(ItemsData)
    self.npcAI = NpcAI.new(NpcData)
    self.ui = Ui.new()

    self.warehouseTemplates = WarehouseData
    self.inventory = {}
    self.pendingChargebacks = {}
    self.daySales = {}
    self.todayWarehouses = {}
    self.todayRivals = {}

    self.player = {}
    self.state = StateManager.new()
    self:registerScenes()

    return self
end

function Game:registerScenes()
    self.state:register("auction", AuctionScene.new(self))
    self.state:register("storage", StorageScene.new(self))
    self.state:register("market", MarketScene.new(self))
    self.state:register("blackmarket", BlackMarketScene.new(self))
    self.state:register("endday", EndDayScene.new(self))
end

function Game:setupUIFont()
    local candidates = {
        "assets/fonts/malgun.ttf",
        "C:/Windows/Fonts/malgun.ttf",
        "C:/Windows/Fonts/malgunbd.ttf",
        "C:/Windows/Fonts/gulim.ttc",
        "C:/Windows/Fonts/arial.ttf"
    }

    for _, path in ipairs(candidates) do
        local font = safeFontFromPath(path, 18)
        if font then
            self.uiFont = font
            self.uiFontPath = path
            break
        end
    end

    if not self.uiFont then
        self.uiFont = love.graphics.newFont(18)
        self.uiFontPath = "(default)"
    end
    love.graphics.setFont(self.uiFont)
    print("[FONT] " .. tostring(self.uiFontPath))
end

function Game:load()
    love.window.setTitle("Neon Auction 30-Day Prototype")
    love.math.setRandomSeed(os.time())
    self:setupUIFont()
    self:resetRun()
end

function Game:t(key, ...)
    local langTable = self.locales[self.lang] or self.locales.en
    local fallback = self.locales.en or {}
    local v = langTable[key] or fallback[key] or key
    if select("#", ...) > 0 then
        return string.format(v, ...)
    end
    return v
end

function Game:getLanguageName()
    return self:t("lang." .. self.lang)
end

function Game:toggleLanguage()
    if self.lang == "ko" then
        self.lang = "en"
    else
        self.lang = "ko"
    end
    self.noticeText = self:t("hud.lang", self:getLanguageName())
    self.noticeTimer = 1.8
end

function Game:resetRun()
    self.player = {
        money = self.config.startMoney,
        day = 1,
        storageCapacity = self.config.baseStorageCapacity,
        appraisalLevel = 1,
        restorationLevel = 1,
        expansionsPurchased = 0,
        skillTokens = 0,
        blackMarketOpenToday = false
    }
    self.inventory = {}
    self.pendingChargebacks = {}
    self.daySales = { normal = 0, black = 0 }
    self.economy:reset()
    self:startDay()
end

function Game:getStorageCapacity()
    self.player.storageCapacity = self.config.baseStorageCapacity + self.player.expansionsPurchased * self.config.storageExpansionSize
    return self.player.storageCapacity
end

function Game:getFreeStorageSlots()
    return self.storageSystem:getFreeSlots(self:getStorageCapacity(), self.inventory)
end

function Game:addItemsToStorage(items)
    self.storageSystem:addItems(self:getStorageCapacity(), self.inventory, items)
end

function Game:calculateNetWorth()
    local total = self.player.money
    for _, item in ipairs(self.inventory) do
        total = total + self.storageSystem:getEstimatedValue(item)
    end
    return round(total)
end

function Game:recordNormalSale(item, price)
    self.daySales.normal = self.daySales.normal + price
end

function Game:recordBlackSale(item, price)
    self.daySales.black = self.daySales.black + price
end

function Game:rollRandomEvent(summary)
    local roll = love.math.random()
    if roll > 0.28 then
        summary.randomEventText = self:t("event.none")
        return
    end

    local eventType = love.math.random(1, 4)
    if eventType == 1 then
        local amount = love.math.random(120, 260)
        self.player.money = self.player.money + amount
        summary.randomEventText = self:t("event.cash", amount)
    elseif eventType == 2 then
        local fine = love.math.random(80, 190)
        self.player.money = self.player.money - fine
        summary.randomEventText = self:t("event.fine", fine)
    elseif eventType == 3 and #self.inventory > 0 then
        local idx = love.math.random(1, #self.inventory)
        local item = self.inventory[idx]
        local loss = love.math.random(6, 14)
        item.condition = clamp(item.condition - loss, 0, 100)
        item.restorationNeeded = item.condition < 70
        summary.randomEventText = self:t("event.damage", item.name, loss)
    else
        local categories = ItemsData.categories
        local category = categories[love.math.random(1, #categories)]
        self.economy.categoryMultiplier[category] = clamp((self.economy.categoryMultiplier[category] or 1.0) + 0.12, 0.7, 1.5)
        summary.randomEventText = self:t("event.boost", self:t("category." .. category))
    end
end

function Game:addChargeback(item, amount)
    self.pendingChargebacks[#self.pendingChargebacks + 1] = {
        itemName = item.name,
        amount = round(amount)
    }
end

function Game:generateWarehousesForDay()
    local count = love.math.random(3, 5)
    local out = {}
    for i = 1, count do
        local template = self.warehouseTemplates[love.math.random(1, #self.warehouseTemplates)]
        local risk = clamp(template.riskLevel + love.math.random(-1, 1), 1, 5)
        local baseScale = 1 + (self.player.day - 1) * 0.035
        local estimated = round(template.baseValueEstimate * baseScale * (0.90 + love.math.random() * 0.22))

        local warehouse = {
            id = string.format("D%02d-W%02d", self.player.day, i),
            name = template.name,
            baseValueEstimate = estimated,
            riskLevel = risk,
            hintList = template.hintList,
            itemCountRange = template.itemCountRange
        }
        -- Pre-generate lot contents so auction UI can enforce storage-slot blocking before bids.
        local items, tokenDrop = self.itemGenerator:generateLot(warehouse, self.player.day)
        warehouse.items = items
        warehouse.skillTokenDrop = tokenDrop
        out[#out + 1] = warehouse
    end
    return out
end

function Game:startDay()
    self.daySales = { normal = 0, black = 0 }
    self.todayWarehouses = self:generateWarehousesForDay()
    self.todayRivals = self.npcAI:rollRivals()
    self.state:switch("auction", {
        warehouses = self.todayWarehouses,
        rivals = self.todayRivals
    })
end

function Game:goToStorage()
    self.state:switch("storage", {})
end

function Game:goToMarket()
    self.state:switch("market", {})
end

function Game:goToBlackMarket()
    self.state:switch("blackmarket", {})
end

function Game:goToBlackOrEndday()
    if self.player.blackMarketOpenToday then
        self:goToBlackMarket()
    else
        self:goToEndday()
    end
end

function Game:resolveEndDay()
    local summary = {
        day = self.player.day,
        moneyBefore = self.player.money,
        normalSales = self.daySales.normal or 0,
        blackSales = self.daySales.black or 0,
        chargebackTotal = 0,
        chargebackMessages = {},
        storageFee = 0,
        rentFee = self.config.rentFee,
        totalFees = 0,
        moneyAfter = self.player.money,
        netWorth = 0,
        randomEventText = self:t("event.none"),
        terminal = false,
        win = false,
        reason = ""
    }

    -- Black market fake penalties are applied before fee checks.
    if #self.pendingChargebacks > 0 then
        for _, cb in ipairs(self.pendingChargebacks) do
            summary.chargebackTotal = summary.chargebackTotal + cb.amount
            summary.chargebackMessages[#summary.chargebackMessages + 1] =
                self:t("endday.fraud_line", cb.itemName, cb.amount)
        end
        self.player.money = self.player.money - summary.chargebackTotal
        self.pendingChargebacks = {}
    end

    local feePerItem = self.progression:getFeePerItem(self.player.day)
    summary.storageFee = #self.inventory * feePerItem
    summary.totalFees = summary.storageFee + summary.rentFee

    -- Critical rule: if fees cannot be paid today, run ends immediately (no grace, no debt).
    if self.player.money < summary.totalFees then
        summary.terminal = true
        summary.win = false
        summary.reason = self:t("reason.fee_fail")
        summary.moneyAfter = self.player.money
        summary.netWorth = self:calculateNetWorth()
        return summary
    end

    self.player.money = self.player.money - summary.totalFees

    if self.player.money <= 0 and #self.inventory == 0 then
        summary.terminal = true
        summary.win = false
        summary.reason = self:t("reason.bankrupt")
        summary.moneyAfter = self.player.money
        summary.netWorth = self:calculateNetWorth()
        return summary
    end

    self:rollRandomEvent(summary)

    if self.player.money <= 0 and #self.inventory == 0 then
        summary.terminal = true
        summary.win = false
        summary.reason = self:t("reason.bankrupt")
        summary.moneyAfter = self.player.money
        summary.netWorth = self:calculateNetWorth()
        return summary
    end

    local netWorth = self:calculateNetWorth()
    if netWorth >= self.config.targetNetWorth then
        summary.terminal = true
        summary.win = true
        summary.reason = ""
        summary.moneyAfter = self.player.money
        summary.netWorth = netWorth
        return summary
    end

    self.player.day = self.player.day + 1
    if self.player.day > self.config.maxDays then
        summary.terminal = true
        summary.win = false
        summary.reason = self:t("reason.day30_fail")
        summary.moneyAfter = self.player.money
        summary.netWorth = netWorth
        return summary
    end

    self.economy:updateForNextDay()
    self.storageSystem:clearAllMarks(self.inventory)
    self.player.blackMarketOpenToday = self.player.day > 5 and love.math.random() < 0.20

    summary.terminal = false
    summary.win = false
    summary.moneyAfter = self.player.money
    summary.netWorth = netWorth
    return summary
end

function Game:goToEndday()
    local summary = self:resolveEndDay()
    self.state:switch("endday", summary)
end

function Game:startNextDay()
    self:startDay()
end

function Game:update(dt)
    if self.noticeTimer > 0 then
        self.noticeTimer = math.max(0, self.noticeTimer - dt)
    end
    self.ui:update(dt, love.graphics.getWidth(), love.graphics.getHeight())
    self.state:update(dt)
end

function Game:draw()
    love.graphics.setFont(self.uiFont)
    self.state:draw()
    love.graphics.setColor(0.76, 0.86, 1.0, 0.95)
    love.graphics.print(self:t("hud.lang", self:getLanguageName()), 14, 8)
    if self.noticeTimer > 0 then
        love.graphics.setColor(0.08, 0.12, 0.20, 0.94)
        love.graphics.rectangle("fill", love.graphics.getWidth() - 360, 8, 346, 28, 6, 6)
        love.graphics.setColor(0.88, 0.93, 1.0, 1)
        love.graphics.printf(self.noticeText, love.graphics.getWidth() - 352, 14, 332, "center")
    end
end

function Game:keypressed(key)
    if key == "f9" then
        self:toggleLanguage()
        return
    end
    self.state:keypressed(key)
end

function Game:mousepressed(x, y, button)
    self.state:mousepressed(x, y, button)
end

function Game:wheelmoved(x, y)
    self.state:wheelmoved(x, y)
end

return Game
