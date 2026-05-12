AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.Settings = {}
local S = AT.Settings

local CATEGORY_LIST = { "mining", "herbalism", "cloth", "leather", "enchanting", "cooking", "gems" }
local CATEGORY_LABELS = {
    mining     = "Minería",
    herbalism  = "Herboristería",
    cloth      = "Tejido",
    leather    = "Cuero",
    enchanting = "Encantamiento",
    cooking    = "Cocina",
    gems       = "Gemas",
}

local frame

local function MakeSlider(parent, name, label, minV, maxV, step, getter, setter, fmt)
    local slider = CreateFrame("Slider", "AuctionTrader" .. name .. "Slider", parent, "OptionsSliderTemplate")
    slider:SetWidth(260)
    slider:SetHeight(16)
    slider:SetMinMaxValues(minV, maxV)
    slider:SetValueStep(step)
    slider:SetValue(getter())
    _G[slider:GetName() .. "Low"]:SetText(tostring(minV))
    _G[slider:GetName() .. "High"]:SetText(tostring(maxV))
    local function setText(v)
        _G[slider:GetName() .. "Text"]:SetText(label .. ": " .. (fmt and fmt(v) or tostring(v)))
    end
    setText(getter())
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        setter(value)
        setText(value)
    end)
    return slider
end

local function MakeCheckbox(parent, name, label, getter, setter)
    local cb = CreateFrame("CheckButton", "AuctionTrader" .. name .. "CB", parent, "InterfaceOptionsCheckButtonTemplate")
    _G[cb:GetName() .. "Text"]:SetText(label)
    cb:SetChecked(getter())
    cb:SetScript("OnClick", function(self)
        setter(self:GetChecked() and true or false)
    end)
    return cb
end

local function BuildFrame()
    if frame then return end

    frame = CreateFrame("Frame", "AuctionTraderSettings", UIParent)
    frame:SetWidth(380)
    frame:SetHeight(480)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:Hide()

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOP", frame, "TOP", 0, -16)
    title:SetText("AuctionTrader · Configuración")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)

    local y = -54

    local s1 = MakeSlider(frame, "Threshold", "Umbral % bajo mercado", 5, 80, 5,
        function() return AuctionTraderDB.thresholdPct end,
        function(v) AuctionTraderDB.thresholdPct = v end,
        function(v) return v .. "%" end)
    s1:SetPoint("TOP", frame, "TOP", 0, y); y = y - 38

    local s2 = MakeSlider(frame, "MinSaving", "Ahorro mínimo (silver)", 0, 1000, 25,
        function() return math.floor((AuctionTraderDB.minAbsoluteSavingCu or 2500) / 100) end,
        function(v) AuctionTraderDB.minAbsoluteSavingCu = v * 100 end,
        function(v) return v .. "s" end)
    s2:SetPoint("TOP", frame, "TOP", 0, y); y = y - 38

    local s3 = MakeSlider(frame, "WindowDays", "Ventana histórica (días)", 3, 30, 1,
        function() return AuctionTraderDB.historyWindowDays end,
        function(v) AuctionTraderDB.historyWindowDays = v end)
    s3:SetPoint("TOP", frame, "TOP", 0, y); y = y - 38

    local s4 = MakeSlider(frame, "MinSamples", "Mín. días con datos", 1, 20, 1,
        function() return AuctionTraderDB.minHistorySamples end,
        function(v) AuctionTraderDB.minHistorySamples = v end)
    s4:SetPoint("TOP", frame, "TOP", 0, y); y = y - 30

    local catLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    catLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, y); y = y - 18
    catLabel:SetText("Categorías activas:")

    for i, cat in ipairs(CATEGORY_LIST) do
        local cb = MakeCheckbox(frame, "Cat" .. cat, CATEGORY_LABELS[cat],
            function() return AuctionTraderDB.enabledCategories[cat] end,
            function(v) AuctionTraderDB.enabledCategories[cat] = v end)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        cb:SetPoint("TOPLEFT", frame, "TOPLEFT", 28 + col * 170, y - row * 22)
    end
    y = y - math.ceil(#CATEGORY_LIST / 2) * 22 - 10

    local notifyLabel = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    notifyLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, y); y = y - 18
    notifyLabel:SetText("Notificaciones:")

    local cbSound = MakeCheckbox(frame, "Sound", "Sonido",
        function() return AuctionTraderDB.notify.sound end,
        function(v) AuctionTraderDB.notify.sound = v end)
    cbSound:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, y)

    local cbChat = MakeCheckbox(frame, "Chat", "Mensaje de chat",
        function() return AuctionTraderDB.notify.chat end,
        function(v) AuctionTraderDB.notify.chat = v end)
    cbChat:SetPoint("TOPLEFT", frame, "TOPLEFT", 198, y)
end

function S:Toggle()
    BuildFrame()
    if frame:IsShown() then frame:Hide() else frame:Show() end
end
