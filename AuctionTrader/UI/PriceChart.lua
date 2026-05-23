AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.PriceChart = {}
local PC = AT.PriceChart

DEFAULT_CHAT_FRAME:AddMessage("|cff00ff88[AT]|r PriceChart.lua v3 cargado")

local PANEL_WIDTH  = 420
local PANEL_HEIGHT = 200

local frame, titleFS, bannerFS, bannerBg, plotFrame, currentItem

local function MoneyShort(c)
    c = math.floor(c or 0)
    local g = math.floor(c / 10000)
    local s = math.floor((c % 10000) / 100)
    if g >= 100 then return string.format("%dg", g) end
    if g > 0   then return string.format("%dg%ds", g, s) end
    if s > 0   then return string.format("%ds", s) end
    return string.format("%dc", c % 100)
end

local function SetBanner(text, r, g, b)
    if not text then
        bannerFS:Hide()
        bannerBg:Hide()
        return
    end
    bannerFS:SetText(text)
    bannerFS:SetTextColor(r, g, b)
    bannerFS:Show()
    bannerBg:Show()
end

local function CreatePanel()
    if frame then return end

    frame = CreateFrame("Frame", "AuctionTraderPriceChart", UIParent)
    frame:SetWidth(PANEL_WIDTH)
    frame:SetHeight(PANEL_HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:Hide()

    frame:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 11, right = 12, top = 12, bottom = 11 },
    })

    titleFS = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    titleFS:SetPoint("TOP", frame, "TOP", 0, -14)
    titleFS:SetText("Precio histórico")

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() PC:Hide() end)

    bannerBg = frame:CreateTexture(nil, "BACKGROUND")
    bannerBg:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -34)
    bannerBg:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, -34)
    bannerBg:SetHeight(16)
    bannerBg:SetTexture(0, 0, 0, 0.4)
    bannerBg:Hide()

    bannerFS = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    bannerFS:SetPoint("LEFT", bannerBg, "LEFT", 6, 0)
    bannerFS:Hide()

    -- Plot frame: container for textures created later (Task 4).
    plotFrame = CreateFrame("Frame", nil, frame)
    plotFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 40, -56)
    plotFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -52, 36)
    PC._plotFrame = plotFrame

    -- Anchor under MainPanel if it exists, otherwise center.
    if _G["AuctionTraderMainPanel"] then
        frame:SetPoint("TOPLEFT", "AuctionTraderMainPanel", "BOTTOMLEFT", 0, -4)
    else
        frame:SetPoint("CENTER")
    end
end

local plotTextures = {}      -- pool of textures to reuse/hide across renders
local plotFontStrings = {}   -- pool of font strings for axis labels
local activeTextures = {}
local activeFontStrings = {}

local function AcquireTexture(layer)
    local t = table.remove(plotTextures)
    if not t then
        t = plotFrame:CreateTexture(nil, layer or "ARTWORK")
    else
        t:SetDrawLayer(layer or "ARTWORK")
        t:ClearAllPoints()
        t:Show()
    end
    return t
end

local function AcquireFontString()
    local fs = table.remove(plotFontStrings)
    if not fs then
        fs = plotFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    else
        fs:ClearAllPoints()
        fs:Show()
    end
    return fs
end

local function ClearPlot()
    for _, t in ipairs(activeTextures) do
        t:Hide()
        table.insert(plotTextures, t)
    end
    for _, fs in ipairs(activeFontStrings) do
        fs:Hide()
        table.insert(plotFontStrings, fs)
    end
    activeTextures = {}
    activeFontStrings = {}
end

local function DrawTexture(layer, x1, y1, x2, y2, r, g, b, a)
    local t = AcquireTexture(layer)
    t:SetTexture(r, g, b, a)
    t:ClearAllPoints()
    local left   = math.min(x1, x2)
    local right  = math.max(x1, x2)
    local bottom = math.min(y1, y2)
    local top    = math.max(y1, y2)
    t:SetPoint("BOTTOMLEFT", plotFrame, "BOTTOMLEFT", left, bottom)
    t:SetWidth(math.max(1, right - left))
    t:SetHeight(math.max(1, top - bottom))
    table.insert(activeTextures, t)
    return t
end

local function DrawLabel(text, anchor, relTo, relAnchor, xOff, yOff, justify)
    local fs = AcquireFontString()
    fs:SetText(text)
    fs:ClearAllPoints()
    fs:SetPoint(anchor, relTo, relAnchor, xOff, yOff)
    if justify then fs:SetJustifyH(justify) end
    table.insert(activeFontStrings, fs)
    return fs
end

local function RenderPlot(series, opportunity)
    local plotW = plotFrame:GetWidth()
    local plotH = plotFrame:GetHeight()
    if plotW <= 0 or plotH <= 0 then return end

    -- Y range. Extend to include currentBest and rollingMedian.
    local yMin = series.minVal
    local yMax = series.maxVal
    if series.currentBest then
        if series.currentBest < yMin then yMin = series.currentBest end
        if series.currentBest > yMax then yMax = series.currentBest end
    end
    if series.rollingMedian then
        if series.rollingMedian < yMin then yMin = series.rollingMedian end
        if series.rollingMedian > yMax then yMax = series.rollingMedian end
    end
    if yMax <= yMin then yMax = yMin + 1 end

    -- 5% padding so points aren't glued to edges.
    local pad = (yMax - yMin) * 0.05
    yMin = yMin - pad
    yMax = yMax + pad

    local function yOf(v)
        return ((v - yMin) / (yMax - yMin)) * plotH
    end

    local windowDays = series.windowDays
    local columnW = plotW / (windowDays + 1)

    local function xOf(dayOffset)
        -- 0 = today (right), windowDays = oldest (left)
        return (windowDays - dayOffset) * columnW + columnW * 0.5
    end

    -- Band + mid-dot per day.
    for _, d in ipairs(series.days) do
        local offset = series.today - d.day
        if offset >= 0 and offset <= windowDays then
            local cx = xOf(offset)
            local bandLeft  = cx - (columnW * 0.5 - 2)
            local bandRight = cx + (columnW * 0.5 - 2)
            local yL = yOf(d.low)
            local yH = yOf(d.high)
            DrawTexture("ARTWORK", bandLeft, yL, bandRight, yH, 1.0, 0.8, 0.2, 0.25)
            local mid = (d.low + d.high) * 0.5
            local yM  = yOf(mid)
            DrawTexture("OVERLAY", cx - 2, yM - 2, cx + 2, yM + 2, 1.0, 0.9, 0.4, 1.0)
        end
    end

    -- Rolling median reference line.
    if series.rollingMedian then
        local y = yOf(series.rollingMedian)
        DrawTexture("ARTWORK", 0, y, plotW, y + 1, 0.8, 0.8, 0.4, 0.8)
        DrawLabel("Mediana", "LEFT", plotFrame, "BOTTOMLEFT", plotW + 4, y, "LEFT")
    end

    -- AHORA reference line.
    if series.currentBest then
        local y = yOf(series.currentBest)
        local r, g, b
        if series.rollingMedian and series.currentBest < series.rollingMedian then
            r, g, b = 0.4, 1.0, 0.4
        else
            r, g, b = 1.0, 0.4, 0.4
        end
        DrawTexture("OVERLAY", 0, y, plotW, y + 1, r, g, b, 0.9)
        DrawLabel(string.format("AHORA %s", MoneyShort(series.currentBest)),
            "LEFT", plotFrame, "BOTTOMLEFT", plotW + 4, y, "LEFT")
    end

    -- Y-axis labels left of plot.
    DrawLabel(MoneyShort(yMax), "RIGHT", plotFrame, "TOPLEFT", -4, 0, "RIGHT")
    DrawLabel(MoneyShort((yMax + yMin) * 0.5), "RIGHT", plotFrame, "LEFT", -4, 0, "RIGHT")
    DrawLabel(MoneyShort(yMin), "RIGHT", plotFrame, "BOTTOMLEFT", -4, 0, "RIGHT")

    -- X-axis labels at oldest, middle, HOY columns.
    local function xLabel(offset)
        local txt
        if offset == 0 then
            txt = "HOY"
        else
            txt = string.format("-%dd", offset)
        end
        DrawLabel(txt, "TOP", plotFrame, "BOTTOMLEFT", xOf(offset), -2, "CENTER")
    end
    xLabel(windowDays)
    xLabel(math.floor(windowDays / 2))
    xLabel(0)
end

local function dbg(fmt, ...)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff8800[AT show]|r " .. string.format(fmt, ...))
end

function PC:Show(itemName, opportunity)
    dbg("entrada itemName=%q", tostring(itemName))
    if not itemName then dbg("salida: itemName nil"); return end
    local okCreate, errCreate = pcall(CreatePanel)
    if not okCreate then dbg("CreatePanel ERROR: %s", tostring(errCreate)); return end
    dbg("CreatePanel ok · frame=%s", tostring(frame and frame:GetName() or "nil"))
    currentItem = itemName
    titleFS:SetText(itemName)
    ClearPlot()

    local series
    if AT.OpportunityEngine and AT.OpportunityEngine.GetDailySeries then
        series = AT.OpportunityEngine:GetDailySeries(itemName)
    end
    dbg("series=%s", series and string.format("samples=%d rm=%s cb=%s",
        series.samples, tostring(series.rollingMedian), tostring(series.currentBest)) or "nil")

    if not series then
        SetBanner("Sin histórico para este item.", 1.0, 0.4, 0.4)
        frame:Show()
        dbg("frame:Show() llamado (sin serie) · IsShown=%s", tostring(frame:IsShown()))
        return
    end

    if series.samples == 0 then
        SetBanner("Sin histórico en la ventana.", 1.0, 0.4, 0.4)
        frame:Show()
        dbg("frame:Show() llamado (samples=0) · IsShown=%s", tostring(frame:IsShown()))
        return
    end

    if not series.rollingMedian then
        SetBanner(string.format("Histórico fino · %d muestras", series.samples), 1.0, 0.85, 0.3)
    else
        SetBanner(nil)
    end

    PC._lastSeries = series
    local okRender, errRender = pcall(RenderPlot, series, opportunity)
    if not okRender then dbg("RenderPlot ERROR: %s", tostring(errRender)) end

    frame:Show()
    dbg("frame:Show() llamado · IsShown=%s · point=%s",
        tostring(frame:IsShown()),
        tostring(select(2, frame:GetPoint(1)) and select(2, frame:GetPoint(1)):GetName() or "nil"))
end

function PC:Hide()
    if frame then frame:Hide() end
end
