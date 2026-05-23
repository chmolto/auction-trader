AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.NAME    = "AuctionTrader"
AT.VERSION = "0.1.0"

local DEFAULTS = {
    thresholdPct        = 25,
    minAbsoluteSavingCu = 2500,
    minHistorySamples   = 5,
    historyWindowDays   = 14,
    enabledCategories   = {
        mining = true, herbalism = true, cloth = true,
        leather = true, enchanting = true, cooking = true, gems = true,
    },
    notify = {
        sound     = true,
        chat      = true,
        soundFile = "Sound\\Doodad\\BellTollHorde.wav",
    },
    seenOpportunities = {},
}

local function MergeDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = {} end
            MergeDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

local function RegisterAuctionatorCallback()
    if type(Atr_RegisterFor_DBupdated) ~= "function" then
        DEFAULT_CHAT_FRAME:AddMessage(
            "|cffff5555[AuctionTrader]|r Auctionator no detectado. " ..
            "Verifica que esté instalado y habilitado.")
        return false
    end
    Atr_RegisterFor_DBupdated(function(num, kind, binfo)
        if AT.OpportunityEngine and AT.OpportunityEngine.OnAuctionatorScan then
            AT.OpportunityEngine:OnAuctionatorScan(num, kind, binfo)
        end
    end)
    if AT.OpportunityEngine and AT.OpportunityEngine.HookAuctionatorSearch then
        AT.OpportunityEngine:HookAuctionatorSearch()
    end
    return true
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("AUCTION_HOUSE_SHOW")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")

frame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == "AuctionTrader" then
        AuctionTraderDB = AuctionTraderDB or {}
        MergeDefaults(AuctionTraderDB, DEFAULTS)
        AT.db = AuctionTraderDB

    elseif event == "PLAYER_LOGIN" then
        if RegisterAuctionatorCallback() then
            DEFAULT_CHAT_FRAME:AddMessage(
                "|cff00ff88[AuctionTrader]|r v" .. AT.VERSION ..
                " cargado. /at para configurar.")
        end

    elseif event == "AUCTION_HOUSE_SHOW" then
        if AT.MainPanel and AT.MainPanel.Show then AT.MainPanel:Show() end

    elseif event == "AUCTION_HOUSE_CLOSED" then
        if AT.MainPanel  and AT.MainPanel.Hide  then AT.MainPanel:Hide()  end
        if AT.PriceChart and AT.PriceChart.Hide then AT.PriceChart:Hide() end
    end
end)

SLASH_AUCTIONTRADER1 = "/at"
SLASH_AUCTIONTRADER2 = "/auctiontrader"
SlashCmdList["AUCTIONTRADER"] = function(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local lower = msg:lower()
    -- "/at chart <item name>" abre la gráfica de histórico para ese item.
    -- Capitalización del item: aceptamos lo que escriba el usuario tal cual.
    local chartArg = msg:match("^[Cc][Hh][Aa][Rr][Tt]%s+(.+)$")
    if chartArg then
        if AT.PriceChart and AT.PriceChart.Show then
            AT.PriceChart:Show(chartArg, nil)
        end
        return
    end
    msg = lower
    if msg == "chartdebug" then
        AT.db.debugChart = not AT.db.debugChart
        DEFAULT_CHAT_FRAME:AddMessage(string.format(
            "|cff00ff88[AuctionTrader]|r chart debug = %s",
            tostring(AT.db.debugChart)))
        return
    end
    if msg == "probe" then
        -- Lists every global starting with "Atr_" that looks like an EditBox,
        -- so we can find the search box widget name on whichever Auctionator
        -- version the user has.
        DEFAULT_CHAT_FRAME:AddMessage("|cff88aaff[AT probe]|r Buscando EditBoxes de Auctionator...")
        local count = 0
        for k, v in pairs(_G) do
            if type(k) == "string" and k:find("Atr") and type(v) == "table" and v.GetObjectType then
                local ok, t = pcall(v.GetObjectType, v)
                if ok and t == "EditBox" then
                    local text = (v.GetText and v:GetText()) or ""
                    DEFAULT_CHAT_FRAME:AddMessage(string.format("  %s = %q", k, text))
                    count = count + 1
                end
            end
        end
        DEFAULT_CHAT_FRAME:AddMessage(string.format("|cff88aaff[AT probe]|r total: %d EditBoxes", count))
        return
    end
    if msg == "debug" then
        if AT.OpportunityEngine and AT.OpportunityEngine.Debug then
            AT.OpportunityEngine:Debug()
        end
    elseif msg == "rescan" then
        -- Re-evalúa la BD de Auctionator sin pedir un nuevo escaneo.
        if AT.OpportunityEngine and AT.OpportunityEngine.OnAuctionatorScan then
            DEFAULT_CHAT_FRAME:AddMessage("|cff00ff88[AuctionTrader]|r Re-evaluando base de datos...")
            -- Limpia el cache de "vistas" para que las oportunidades reales
            -- vuelvan a sonar/notificar tras el rescan manual.
            if AuctionTraderDB then AuctionTraderDB.seenOpportunities = {} end
            local n = AT.OpportunityEngine:OnAuctionatorScan(0, "fullscan", nil) or 0
            if n == 0 then
                DEFAULT_CHAT_FRAME:AddMessage(
                    "|cff00ff88[AuctionTrader]|r 0 oportunidades. " ..
                    "Razones probables: histórico fino (sube días en /at debug), " ..
                    "umbral muy alto, o el mercado simplemente está estable hoy.")
            else
                DEFAULT_CHAT_FRAME:AddMessage(string.format(
                    "|cff00ff88[AuctionTrader]|r %d oportunidad(es) en el panel.", n))
            end
        end
    else
        if AT.Settings and AT.Settings.Toggle then
            AT.Settings:Toggle()
        end
    end
end
