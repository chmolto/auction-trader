AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.PriceChart = {}
local PC = AT.PriceChart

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

-- Clears any existing plot children/textures. Task 4 fills this in.
local function ClearPlot()
    -- Placeholder. Real implementation in Task 4 once we have textures to clear.
end

function PC:Show(itemName, opportunity)
    if not itemName then return end
    CreatePanel()
    currentItem = itemName
    titleFS:SetText(itemName)
    ClearPlot()

    local series
    if AT.OpportunityEngine and AT.OpportunityEngine.GetDailySeries then
        series = AT.OpportunityEngine:GetDailySeries(itemName)
    end

    if not series then
        SetBanner("Sin histórico para este item.", 1.0, 0.4, 0.4)
        frame:Show()
        return
    end

    if series.samples == 0 then
        SetBanner("Sin histórico en la ventana.", 1.0, 0.4, 0.4)
        frame:Show()
        return
    end

    if not series.rollingMedian then
        SetBanner(string.format("Histórico fino · %d muestras", series.samples), 1.0, 0.85, 0.3)
    else
        SetBanner(nil)
    end

    -- Plot rendering: Task 4.
    PC._lastSeries = series

    frame:Show()
end

function PC:Hide()
    if frame then frame:Hide() end
end
