AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader
AT.Notifications = {}
local N = AT.Notifications

local SEEN_TTL = 3600 -- olvidar oportunidades vistas tras 1h

function N:Emit(opportunities)
    if not AuctionTraderDB or not AuctionTraderDB.notify then return end
    if type(opportunities) ~= "table" then return end

    AuctionTraderDB.seenOpportunities = AuctionTraderDB.seenOpportunities or {}
    local seen = AuctionTraderDB.seenOpportunities

    local now = time()
    for hash, ts in pairs(seen) do
        if (now - ts) > SEEN_TTL then seen[hash] = nil end
    end

    local fresh = {}
    for _, op in ipairs(opportunities) do
        if not seen[op.hash] then
            table.insert(fresh, op)
            seen[op.hash] = now
        end
    end

    if #fresh == 0 then return end

    if AuctionTraderDB.notify.sound then
        local sf = AuctionTraderDB.notify.soundFile or "Sound\\Doodad\\BellTollHorde.wav"
        PlaySoundFile(sf)
    end

    if AuctionTraderDB.notify.chat then
        local maxShow = 5
        local parts = {}
        for i = 1, math.min(maxShow, #fresh) do
            local op = fresh[i]
            local name = op.itemLink or op.itemName or "?"
            table.insert(parts, string.format("%s (-%d%%, %s)",
                name, math.floor(op.discountPct), AT.MoneyText(op.saving)))
        end
        local msg = string.format("|cff00ff88[AuctionTrader]|r %d oportunidad(es): %s",
            #fresh, table.concat(parts, ", "))
        if #fresh > maxShow then
            msg = msg .. string.format(" (+%d más)", #fresh - maxShow)
        end
        DEFAULT_CHAT_FRAME:AddMessage(msg)
    end
end
