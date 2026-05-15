AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.MainPanel = {}
local MP = AT.MainPanel

local ROW_HEIGHT   = 18
local NUM_ROWS     = 14
local PANEL_WIDTH  = 420

local frame, scrollFrame, rows
local currentOps = {}

local function MoneyShort(c)
    c = math.floor(c or 0)
    local g = math.floor(c / 10000)
    local s = math.floor((c % 10000) / 100)
    if g >= 100 then return string.format("%dg", g) end
    if g > 0 then return string.format("%dg%ds", g, s) end
    if s > 0 then return string.format("%ds", s) end
    return string.format("%dc", c % 100)
end

local function CreatePanel()
    if frame then return end

    frame = CreateFrame("Frame", "AuctionTraderMainPanel", UIParent)
    frame:SetWidth(PANEL_WIDTH)
    frame:SetHeight(NUM_ROWS * ROW_HEIGHT + 78)
    frame:SetFrameStrata("HIGH")
    frame:Hide()

    frame:SetBackdrop({
        bgFile   = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile     = true, tileSize = 32, edgeSize = 32,
        insets   = { left = 11, right = 12, top = 12, bottom = 11 },
    })

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOP", frame, "TOP", 0, -16)
    title:SetText("AuctionTrader · Oportunidades")

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -4, -4)

    local header = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -42)
    header:SetText("Item × Stk    P/u     -%      Ahorro")
    header:SetTextColor(0.8, 0.8, 0.4)

    scrollFrame = CreateFrame("ScrollFrame", "AuctionTraderScrollFrame", frame, "FauxScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -60)
    scrollFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -38, 18)
    scrollFrame:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, MP.Update)
    end)

    rows = {}
    for i = 1, NUM_ROWS do
        local row = CreateFrame("Button", nil, frame)
        row:SetHeight(ROW_HEIGHT)
        row:SetWidth(PANEL_WIDTH - 60)
        if i == 1 then
            row:SetPoint("TOPLEFT", scrollFrame, "TOPLEFT", 0, 0)
        else
            row:SetPoint("TOPLEFT", rows[i - 1], "BOTTOMLEFT", 0, 0)
        end

        row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.label:SetWidth(PANEL_WIDTH - 130)
        row.label:SetJustifyH("LEFT")

        row.searchBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.searchBtn:SetWidth(60)
        row.searchBtn:SetHeight(ROW_HEIGHT - 2)
        row.searchBtn:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.searchBtn:SetText("Buscar")
        row.searchBtn:SetScript("OnClick", function()
            if row.opportunity then
                MP:SearchItem(row.opportunity.itemName, row.opportunity)
            end
        end)

        row:SetScript("OnEnter", function(self)
            if not row.opportunity then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if row.opportunity.itemLink then
                GameTooltip:SetHyperlink(row.opportunity.itemLink)
            else
                GameTooltip:SetText(row.opportunity.itemName)
            end
            local samples = row.opportunity.samples or 0
            local conf
            if     samples >= 7 then conf, color = "alta", {0.4, 1, 0.4}
            elseif samples >= 4 then conf, color = "media", {1, 0.9, 0.4}
            else                     conf, color = "BAJA — verifica manualmente", {1, 0.4, 0.4}
            end
            GameTooltip:AddLine(string.format("Mercado (mediana de %d días): %s", samples, MoneyShort(row.opportunity.market)), 1, 1, 1)
            GameTooltip:AddLine(string.format("Confianza: %s", conf), color[1], color[2], color[3])
            local stackText = (row.opportunity.stackSize and row.opportunity.stackSize > 0)
                and tostring(row.opportunity.stackSize) or "?"
            GameTooltip:AddLine(string.format("Listing: %s/u × %s  =  %s",
                MoneyShort(row.opportunity.pricePerUnit),
                stackText,
                MoneyShort(row.opportunity.buyout)), 1, 1, 1)
            GameTooltip:AddLine(string.format("Descuento: -%d%% · Ahorro %s",
                math.floor(row.opportunity.discountPct),
                MoneyShort(row.opportunity.saving)), 0.6, 1, 0.6)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        rows[i] = row
    end

    -- Anclaje al frame de la AH si existe; si no, centro de pantalla.
    if AuctionFrame then
        frame:SetPoint("TOPLEFT", "AuctionFrame", "TOPRIGHT", 4, -10)
    else
        frame:SetPoint("CENTER")
    end
end

function MP.Update()
    if not scrollFrame then return end
    FauxScrollFrame_Update(scrollFrame, #currentOps, NUM_ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(scrollFrame)
    for i = 1, NUM_ROWS do
        local idx = i + offset
        local row = rows[i]
        local op = currentOps[idx]
        if op then
            row.opportunity = op
            local namePart = op.itemLink or op.itemName or "?"
            local stackStr = (op.stackSize and op.stackSize > 0) and tostring(op.stackSize) or "?"
            row.label:SetText(string.format("%s × %s  %s  -%d%%  %s",
                namePart, stackStr, MoneyShort(op.pricePerUnit),
                math.floor(op.discountPct), MoneyShort(op.saving)))
            row:Show()
        else
            row.opportunity = nil
            row:Hide()
        end
    end
end

function MP:Refresh(opportunities)
    CreatePanel()
    currentOps = opportunities or {}
    MP.Update()
    if AuctionFrame and AuctionFrame:IsShown() and not frame:IsShown() then
        frame:Show()
    end
end

function MP:Show()
    CreatePanel()
    if AuctionFrame and AuctionFrame:IsShown() then
        frame:Show()
        MP.Update()
    end
end

function MP:Hide()
    if frame then frame:Hide() end
end

-- Lanza una búsqueda de un item en Auctionator sin disparar el bug de
-- Atr_SearchAH (que crashea si Atr_FindTabIndex devuelve 0).
-- Estrategia:
--   1. Asegurarse de estar en la pestaña Buy de Auctionator (tab.auctionatorTab == 1)
--      llamando tab:Click() (garantiza self correcto en el OnClick).
--   2. Crear/poblar la shopping list temporal manualmente.
--   3. Set search text y disparar Atr_Search_Onclick.
--   4. Si Auctionator no está disponible, fallback a búsqueda nativa.
function MP:SearchItem(itemName, opportunity)
    if not itemName then return end

    -- Opens (or re-renders) the price-history chart. Before the Auctionator
    -- dispatch so the chart appears even if the AH-search path errors.
    if AT.PriceChart and AT.PriceChart.Show then
        AT.PriceChart:Show(itemName, opportunity)
    end

    -- Buscar la pestaña Buy de Auctionator
    local AT_SELL_TAB = 1 -- constante interna de Auctionator (== "Buy" pane)
    local buyTab
    for i = 4, 20 do
        local t = _G["AuctionFrameTab" .. i]
        if t and t.auctionatorTab == AT_SELL_TAB then
            buyTab = t
            break
        end
    end

    if buyTab then
        -- Cambia a la pestaña Buy de Auctionator de forma segura
        pcall(function() buyTab:Click() end)

        -- Crea/reutiliza la shopping list temporal
        pcall(function()
            if type(Atr_SList) == "table" and Atr_SList.create then
                local listName = "AuctionTrader_Pick"
                local slist = Atr_SList.create(listName, false, true)
                if slist and slist.AddItem then
                    slist:AddItem('"' .. itemName .. '"')
                end
                if type(Atr_SetSearchText) == "function" then
                    Atr_SetSearchText("{ " .. listName .. " }")
                end
            elseif type(Atr_SetSearchText) == "function" then
                Atr_SetSearchText(itemName)
            end
        end)

        -- Dispara la búsqueda
        pcall(function()
            if type(Atr_Search_Onclick) == "function" then
                Atr_Search_Onclick()
            end
        end)
        return
    end

    -- Fallback: búsqueda nativa de Blizzard
    pcall(function()
        local browseTab = _G["AuctionFrameTab1"]
        if browseTab and browseTab.Click then browseTab:Click() end
        if BrowseName and BrowseName.SetText then
            BrowseName:SetText(itemName)
        end
        if type(AuctionFrameBrowse_Search) == "function" then
            AuctionFrameBrowse_Search()
        end
    end)
end
