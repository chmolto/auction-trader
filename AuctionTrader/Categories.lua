AuctionTrader = AuctionTrader or {}
local AT = AuctionTrader

AT.Categories = {
    mining = {
        36909, 36916,        -- Cobalt Ore / Bar
        36912, 36913,        -- Saronite Ore / Bar
        36910, 41163,        -- Titanium Ore / Bar
        23424, 23445,        -- Fel Iron Ore / Bar
        23425, 23446,        -- Adamantite Ore / Bar
        23426, 23427,        -- Khorium Ore, Eternium Ore
        10620, 12359,        -- Thorium Ore / Bar
        7911, 6037,          -- Truesilver Ore / Bar
        3858, 3860,          -- Mithril Ore / Bar
    },
    herbalism = {
        36901, 36903, 36904, 36905, 36906, 36907, 36908, 37921,
        -- Goldclover, Adder's Tongue, Tiger Lily, Lichbloom, Icethorn, Talandra's Rose, Frost Lotus, Deadnettle
        22785, 22786, 22787, 22789, 22790, 22791, 22792, 22793,
        -- Felweed, Dreaming Glory, Ragveil, Terocone, Ancient Lichen, Netherbloom, Nightmare Vine, Mana Thistle
        13463, 13464, 13465, 13466, 13467,
        -- Dreamfoil, Golden Sansam, Mountain Silversage, Sorrowmoss, Icecap
        8836, 8838,          -- Arthas' Tears, Sungrass
    },
    cloth = {
        33470, 41510,        -- Frostweave Cloth, Bolt of Frostweave
        21877,               -- Netherweave Cloth
        14047,               -- Runecloth
        4338,                -- Mageweave Cloth
        4306,                -- Silk Cloth
        2592,                -- Wool Cloth
        2589,                -- Linen Cloth
    },
    leather = {
        33568, 38425,        -- Borean Leather, Heavy Borean Leather
        44128,               -- Arctic Fur
        21887,               -- Knothide Leather
        8170,                -- Rugged Leather
        4304,                -- Thick Leather
        4234,                -- Heavy Leather
    },
    enchanting = {
        34054, 34055, 34056, -- Infinite Dust, Greater/Lesser Cosmic Essence
        34052, 34053,        -- Dream Shard, Small Dream Shard
        34057,               -- Abyss Crystal
        22445, 22446, 22447, -- Arcane Dust, Greater/Lesser Planar Essence
        22448, 22449,        -- Small/Large Prismatic Shard
        22450,               -- Void Crystal
        16204,               -- Illusion Dust
        16202, 16203,        -- Lesser/Greater Eternal Essence
        14343, 14344,        -- Small/Large Brilliant Shard
        20725,               -- Nexus Crystal
    },
    cooking = {
        41800, 41801, 41802, -- Musselback Sculpin, Moonglow Cuttlefish, Borean Man O' War
        41806, 41807,        -- Glassfin Minnow, Rockfin Grouper
        41809, 41810,        -- Dragonfin Angelfish, Fangtooth Herring
        41812, 41813, 41814, -- Glacial Salmon, Nettlefish, Imperial Manta Ray
        43007,               -- Northern Spices
        43009, 43010,        -- Worg Haunch, Rhino Meat
        43012, 43013, 43015, -- Chunk o' Mammoth, Shoveltusk Flank, Chilled Meat
    },
    gems = {
        -- Raw uncut epic WotLK
        36919, 36925, 36926, 36930, 36932, 36933,
        -- Cardinal Ruby, Majestic Zircon, Eye of Zul, King's Amber, Dreadstone, Ametrine
        -- Raw uncut rare WotLK
        36917, 36920, 36921, 36923, 36929,
        -- Bloodstone, Sun Crystal, Huge Citrine, Chalcedony, Shadow Crystal
        -- Eternals (componente común para crafting/transmute)
        35623, 35624, 35625, 35626, 35627, 36860,
        -- Eternal Air / Earth / Shadow / Life / Fire / Water
    },
}

AT.ItemToCategory = {}
for cat, ids in pairs(AT.Categories) do
    for _, id in ipairs(ids) do
        AT.ItemToCategory[id] = cat
    end
end

function AT:IsItemTracked(itemID)
    if not itemID then return false end
    local cat = self.ItemToCategory[itemID]
    if not cat then return false end
    return AuctionTraderDB
        and AuctionTraderDB.enabledCategories
        and AuctionTraderDB.enabledCategories[cat] == true
end
