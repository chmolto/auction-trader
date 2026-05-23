AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.OpportunityEngine = {}
local OE = AT.OpportunityEngine

local SCAN_HIST_DAY_ZERO = time({ year = 2010, month = 11, day = 15, hour = 0 })

local function CurrentScanDay()
    return math.floor((time() - SCAN_HIST_DAY_ZERO) / 86400)
end

local function GetRealmFactionKey()
    local realm = GetRealmName() or ""
    local faction = UnitFactionGroup("player") or ""
    return realm .. "_" .. faction
end

local function ToItemID(s)
    if type(s) == "number" then return s end
    if type(s) ~= "string" then return nil end
    local id = s:match("^(%d+)")
    return id and tonumber(id) or nil
end

local function MoneyText(c)
    c = math.floor(c or 0)
    local g = math.floor(c / 10000)
    local s = math.floor((c % 10000) / 100)
    local cc = c % 100
    if g > 0 then return string.format("%dg %ds %dc", g, s, cc) end
    if s > 0 then return string.format("%ds %dc", s, cc) end
    return string.format("%dc", cc)
end
AT.MoneyText = MoneyText

-- Median of a numeric list. Mutates the list (sorts in place). Returns nil on empty.
local function median(values)
    local n = #values
    if n == 0 then return nil end
    table.sort(values)
    if n % 2 == 1 then
        return values[(n + 1) / 2]
    end
    return (values[n / 2] + values[n / 2 + 1]) / 2
end

function OE:ComputeRollingMarket(itemName)
    if not itemName or not AUCTIONATOR_PRICE_DATABASE then return nil end
    local realmDb = AUCTIONATOR_PRICE_DATABASE[GetRealmFactionKey()]
    if not realmDb then return nil end
    local entry = realmDb[itemName]
    if not entry then return nil end

    local windowDays = (AuctionTraderDB and AuctionTraderDB.historyWindowDays) or 14
    local minSamples = (AuctionTraderDB and AuctionTraderDB.minHistorySamples) or 5
    local today = CurrentScanDay()

    -- Recolectamos un punto por día. Preferimos el "low" (precio al que de verdad
    -- compra la gente) y solo caemos al "high" si no hay low. Esto evita que un
    -- día con un listing inflado destroce la media.
    local prices = {}
    for d = today - windowDays, today do
        local l = entry["L" .. d]
        local h = entry["H" .. d]
        local p = l or h
        if p and p > 0 then
            table.insert(prices, p)
        end
    end

    if #prices < minSamples then return nil, #prices end

    -- Mediana en vez de media aritmética: robusta a outliers (un día con
    -- precios locos no mueve la mediana, sí la media).
    return median(prices), #prices
end

-- Returns a daily price series for `itemName` over `windowDays` (defaults to
-- AuctionTraderDB.historyWindowDays). Returns nil if the item has no entry in
-- the realm DB at all. If the entry exists but has no L/H samples in window,
-- returns a table with `days = {}` so the UI can show "Sin histórico en la ventana".
function OE:GetDailySeries(itemName, windowDays)
    if not itemName or not AUCTIONATOR_PRICE_DATABASE then return nil end
    local realmDb = AUCTIONATOR_PRICE_DATABASE[GetRealmFactionKey()]
    if not realmDb then return nil end

    -- Exact match first (fastest). Fallback: case-insensitive scan of the
    -- realm DB keys. Auctionator indexes by canonical item name ("Saronite Bar")
    -- but the user's search box may have lowercase ("saronite bar"). Substring
    -- match is intentionally NOT done — that would pick wrong items for queries
    -- like "iron" that match many. Only exact-modulo-case.
    local entry = realmDb[itemName]
    if not entry then
        local needle = itemName:lower()
        for name, data in pairs(realmDb) do
            if type(name) == "string" and name:lower() == needle then
                entry = data
                itemName = name    -- use canonical casing for downstream
                break
            end
        end
    end
    if not entry then return nil end

    windowDays = windowDays or (AuctionTraderDB and AuctionTraderDB.historyWindowDays) or 14
    local minSamples = (AuctionTraderDB and AuctionTraderDB.minHistorySamples) or 5
    local today = CurrentScanDay()

    local days = {}
    local allPrices = {}    -- for rolling median (matches ComputeRollingMarket)
    local minVal, maxVal

    for d = today - windowDays, today do
        local l = entry["L" .. d]
        local h = entry["H" .. d]
        if (l and l > 0) or (h and h > 0) then
            -- Mirror ComputeRollingMarket: prefer low, fall back to high.
            -- For the band we need both; if one is missing, use the other for both.
            local low  = (l and l > 0) and l or h
            local high = (h and h > 0) and h or l
            if low > high then low, high = high, low end
            table.insert(days, { day = d, low = low, high = high })
            table.insert(allPrices, low)        -- same input as ComputeRollingMarket
            if not minVal or low  < minVal then minVal = low  end
            if not maxVal or high > maxVal then maxVal = high end
        end
    end

    local rollingMedian = nil
    if #allPrices >= minSamples then
        rollingMedian = median(allPrices)
    end

    return {
        windowDays    = windowDays,
        today         = today,
        days          = days,
        rollingMedian = rollingMedian,
        samples       = #days,
        currentBest   = (entry.mr and entry.mr > 0) and entry.mr or nil,
        minVal        = minVal or 0,
        maxVal        = maxVal or 0,
    }
end

local function emitFromSortedData(scan, itemID, market, samples, thresholdMul, minSavingCu, opportunities)
    for _, listing in ipairs(scan.sortedData) do
        local ppu = listing.itemPrice
        local stack = listing.stackSize or 1
        local buyout = listing.buyoutPrice or (ppu and ppu * stack)
        if ppu and ppu > 0 and buyout and buyout > 0
            and ppu <= market * thresholdMul then
            local saving = (market - ppu) * stack
            if saving >= minSavingCu then
                table.insert(opportunities, {
                    itemID       = itemID,
                    itemName     = scan.itemName,
                    itemLink     = scan.itemLink,
                    stackSize    = stack,
                    pricePerUnit = ppu,
                    buyout       = buyout,
                    market       = market,
                    samples      = samples,
                    discountPct  = (1 - ppu / market) * 100,
                    saving       = saving,
                    hash         = itemID .. ":" .. stack .. ":" .. buyout,
                    source       = "scan",
                })
            end
        end
    end
end

local function emitFromDbEntry(itemName, entry, itemID, market, samples, thresholdMul, minSavingCu, opportunities)
    local mr = entry.mr
    if not mr or mr <= 0 then return end
    if mr > market * thresholdMul then return end
    -- En modo fullscan no conocemos el stack. Usamos saving por unidad y un
    -- multiplicador conservador (asume al menos 5 unidades disponibles) para
    -- decidir si la oportunidad merece alertar.
    local savingPerUnit = market - mr
    local conservativeSaving = savingPerUnit * 5
    if conservativeSaving < minSavingCu then return end
    table.insert(opportunities, {
        itemID       = itemID,
        itemName     = itemName,
        itemLink     = nil,
        stackSize    = 0, -- desconocido (lo verás al pulsar Buscar)
        pricePerUnit = mr,
        buyout       = mr,
        market       = market,
        samples      = samples,
        discountPct  = (1 - mr / market) * 100,
        saving       = savingPerUnit,
        hash         = itemID .. ":db:" .. mr,
        source       = "db",
    })
end

-- Hook into Auctionator's Search button so the chart opens even when the user
-- types directly into Auctionator's search box (not just via our "Buscar" row).
-- Atr_Search_Onclick fires on every Auctionator search; we read whatever text
-- is in the search box and pass it through. Tries multiple widget names because
-- Auctionator versions differ on which global holds the editbox.
local _atrSearchHooked = false
function OE:HookAuctionatorSearch()
    if _atrSearchHooked then return end
    if type(Atr_Search_Onclick) ~= "function" then return end
    hooksecurefunc("Atr_Search_Onclick", function()
        local widget = _G["Atr_Search_Box"]
                    or _G["Atr_FullBuyName"]
                    or _G["Atr_Buy_Name"]
                    or _G["AtrSearchEntry"]
                    or _G["Atr_Search_NameBox"]
                    or _G["Atr_Buy_SearchBox"]
        local text = widget and widget.GetText and widget:GetText() or nil
        if AT.db and AT.db.debugChart then
            DEFAULT_CHAT_FRAME:AddMessage(string.format(
                "|cff88aaff[AT chart]|r hook fired · widget=%s · text=%q",
                tostring(widget and widget:GetName() or "nil"),
                tostring(text or "")))
        end
        if not text or text == "" then return end
        -- Shopping-list reference "{ name }" — skip; explicit Buscar already
        -- opened the chart for those.
        if text:match("^%s*{") then return end
        if AT.PriceChart and AT.PriceChart.Show then
            AT.PriceChart:Show(text, nil)
        end
    end)
    _atrSearchHooked = true
end

function OE:OnAuctionatorScan(num, kind, binfo)
    if not AuctionTraderDB then return end

    local thresholdMul = 1 - ((AuctionTraderDB.thresholdPct or 25) / 100)
    local minSavingCu = AuctionTraderDB.minAbsoluteSavingCu or 2500
    local realmDb = AUCTIONATOR_PRICE_DATABASE and AUCTIONATOR_PRICE_DATABASE[GetRealmFactionKey()]
    local opportunities = {}

    -- Vía 1: para escaneos individuales o "shopping list", iteramos gAllScans
    -- (tiene sortedData con todos los listings — info detallada por stack).
    if type(gAllScans) == "table" then
        local relevantNames
        if kind == "partialscan" and type(binfo) == "table" then
            relevantNames = {}
            for _, info in ipairs(binfo) do
                local itemID = ToItemID(info.i)
                if itemID then
                    local name = GetItemInfo(itemID)
                    if name then relevantNames[name] = itemID end
                end
            end

            -- Si el usuario buscó un solo item directamente en Auctionator
            -- (drill-down desde la lista o búsqueda exacta), abrimos la gráfica
            -- automáticamente. No filtramos por categoría tracked: si el usuario
            -- explícitamente buscó este item, quiere verlo.
            local singleName, count = nil, 0
            for n in pairs(relevantNames) do
                count = count + 1
                singleName = n
                if count > 1 then break end
            end
            if count == 1 and AT.PriceChart and AT.PriceChart.Show then
                AT.PriceChart:Show(singleName, nil)
            end
        end

        for _, scan in pairs(gAllScans) do
            if type(scan) == "table" and scan.itemName and type(scan.sortedData) == "table" then
                local itemID
                if relevantNames then
                    itemID = relevantNames[scan.itemName]
                elseif realmDb then
                    local e = realmDb[scan.itemName]
                    if e and e.id then itemID = ToItemID(e.id) end
                end
                if itemID and AT:IsItemTracked(itemID) then
                    local market, samples = OE:ComputeRollingMarket(scan.itemName)
                    if market and market > 0 then
                        emitFromSortedData(scan, itemID, market, samples, thresholdMul, minSavingCu, opportunities)
                    end
                end
            end
        end
    end

    -- Vía 2: para fullscan / dbinited, gAllScans está vacío. Iteramos el DB
    -- directamente; obtenemos solo el "current lowest price" (mr) por item,
    -- sin info de stack — pero suficiente para alertar.
    if (kind == "fullscan" or kind == "dbinited") and realmDb then
        for itemName, entry in pairs(realmDb) do
            if type(entry) == "table" then
                local itemID = entry.id and ToItemID(entry.id)
                if itemID and AT:IsItemTracked(itemID) then
                    local market, samples = OE:ComputeRollingMarket(itemName)
                    if market and market > 0 then
                        emitFromDbEntry(itemName, entry, itemID, market, samples, thresholdMul, minSavingCu, opportunities)
                    end
                end
            end
        end
    end

    table.sort(opportunities, function(a, b) return a.discountPct > b.discountPct end)

    if AT.MainPanel and AT.MainPanel.Refresh then
        AT.MainPanel:Refresh(opportunities)
    end
    if AT.Notifications and AT.Notifications.Emit then
        AT.Notifications:Emit(opportunities)
    end

    return #opportunities
end

-- Diagnóstico: imprime estado interno para depurar por qué no salen oportunidades.
function OE:Debug()
    local out = function(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff88aaff[AT debug]|r " .. msg) end
    out("realm/faction key: " .. GetRealmFactionKey())
    out("today (Auctionator day): " .. CurrentScanDay())

    if not AUCTIONATOR_PRICE_DATABASE then
        out("AUCTIONATOR_PRICE_DATABASE = nil — Auctionator no ha guardado nada todavía.")
        return
    end
    local realmDb = AUCTIONATOR_PRICE_DATABASE[GetRealmFactionKey()]
    if not realmDb then
        out("Sin entrada de realm en la BD. Claves disponibles:")
        for k in pairs(AUCTIONATOR_PRICE_DATABASE) do out("  - " .. tostring(k)) end
        return
    end

    local total, tracked, withMarket, candidates = 0, 0, 0, 0
    local samples = {}
    local thresholdMul = 1 - ((AuctionTraderDB.thresholdPct or 25) / 100)
    for itemName, entry in pairs(realmDb) do
        if type(entry) == "table" then
            total = total + 1
            local itemID = entry.id and ToItemID(entry.id)
            if itemID and AT:IsItemTracked(itemID) then
                tracked = tracked + 1
                local market, smp = OE:ComputeRollingMarket(itemName)
                if market then
                    withMarket = withMarket + 1
                    if entry.mr and entry.mr > 0 and entry.mr <= market * thresholdMul then
                        candidates = candidates + 1
                    end
                    if #samples < 5 then
                        table.insert(samples, string.format("%s · mr=%s · market=%s · samples=%s",
                            itemName, MoneyText(entry.mr or 0), MoneyText(market), tostring(smp)))
                    end
                elseif #samples < 5 and itemID then
                    table.insert(samples, string.format("%s · mr=%s · MARKET=nil (samples=%s, mín=%d)",
                        itemName, MoneyText(entry.mr or 0), tostring(smp or 0),
                        AuctionTraderDB.minHistorySamples or 5))
                end
            end
        end
    end
    out(string.format("BD total: %d items · tracked: %d · con market válido: %d · candidatos: %d",
        total, tracked, withMarket, candidates))
    out("Muestras de items tracked:")
    for _, s in ipairs(samples) do out("  " .. s) end
end
