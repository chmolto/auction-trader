# AuctionTrader

<p align="center">
  <img src="Media/logo.png" alt="AuctionTrader logo" width="420">
</p>

<p align="center">
  <img src="Media/mascot.png" alt="AuctionTrader mascot" width="320">
  <br>
  <em>The official AuctionTrader trader.</em>
</p>

An **arbitrage opportunity detector** for the Auction House in World of Warcraft 3.3.5a (WotLK). It is an extension on top of [Auctionator](https://www.curseforge.com/wow/addons/auctionator-classic-wrath): it reuses Auctionator's historical price database and, every time Auctionator finishes a scan, AuctionTrader compares the current listings against the **historical median** of each item and alerts you to listings that are clearly below the normal market price.

> **Version:** 0.1.0 · **Interface:** 30300 (WotLK 3.3.5a) · **Required dependency:** Auctionator

---

## Table of contents

1. [What it actually does](#what-it-actually-does)
2. [Installation](#installation)
3. [Quick start](#quick-start)
4. [Slash commands](#slash-commands)
5. [Configuration](#configuration)
6. [How it works under the hood](#how-it-works-under-the-hood)
7. [Tracked categories and items](#tracked-categories-and-items)
8. [Reading the panel and the tooltip](#reading-the-panel-and-the-tooltip)
9. [Project structure](#project-structure)
10. [Troubleshooting](#troubleshooting)
11. [Known limitations](#known-limitations)
12. [Roadmap](#roadmap)

---

## What it actually does

When you are at the Auction House:

- **Listens** to Auctionator scans (full scan, partial scan, shopping list and dbinited).
- **Computes** the "normal" price of each tracked item using the **median** of the daily prices saved by Auctionator over the last N days (default 14).
- **Filters** listings whose per-unit price is at least X% below that median (default 25%) and whose absolute savings exceed a configurable minimum (default 25s).
- **Displays** the opportunities in a panel sorted by discount, anchored to the right of the AH frame.
- **Notifies** by chat and sound **only once per opportunity** (anti-spam with a 1h TTL).
- Each row has a **Search** button that triggers the item lookup directly inside Auctionator (with a fallback to Blizzard's native search if Auctionator does not respond).

The addon **does not buy anything automatically**. It is purely informational: it warns you, you decide.

---

## Installation

1. Make sure **Auctionator** is installed and working (without it, AuctionTrader will not run).
2. Copy the `AuctionTrader/` folder into:
   ```
   <WoW>\Interface\AddOns\AuctionTrader\
   ```
   Expected structure inside `AddOns\AuctionTrader\`:
   ```
   AuctionTrader.toc
   AuctionTrader.lua
   Categories.lua
   Localization.lua
   Notifications.lua
   OpportunityEngine.lua
   UI\MainPanel.lua
   UI\Settings.lua
   ```
3. Launch WoW. After logging in you should see in the chat:
   ```
   [AuctionTrader] v0.1.0 loaded. /at to configure.
   ```
   If you instead see a red message saying **Auctionator was not detected**, check that Auctionator is enabled on the character selection screen (AddOns → checked).

---

## Quick start

1. Open the Auction House. The opportunity panel will be empty.
2. Run an **Auctionator scan** (for example "Scan All" or any shopping list you already have). AuctionTrader hooks in automatically when the scan ends.
3. As Auctionator finishes its scan, opportunities will appear in the panel sorted by largest discount. If any are new (not seen before), you will hear a sound and see a chat message like:
   ```
   [AuctionTrader] 3 opportunity(ies): [Frostweave Cloth] (-38%, 12g 4s), [Saronite Ore] (-29%, 8g 0s), [Eternal Fire] (-26%, 4g 50s)
   ```
4. Click **Search** on any row to make Auctionator filter the AH down to that item.

> ⚠️ If you just installed the addon and have no Auctionator history yet, opportunities **will not appear** until Auctionator has accumulated at least 5 different days of data for the item (configurable). This is normal — the addon needs a reliable median before alerting.

---

## Slash commands

| Command | Action |
|---|---|
| `/at` or `/auctiontrader` | Open/close the configuration panel |
| `/at rescan` | Re-evaluate Auctionator's DB **without** asking the server for a new scan. Clears the "seen" cache so real opportunities sound/notify again |
| `/at debug` | Print diagnostics to chat: realm/faction key, total items in DB, how many are tracked, how many have a valid median, how many are candidates, plus up to 5 sample items with their prices so you can see whether thresholds are sensible |

`/at debug` is your best friend when something is not working as expected. It will tell you whether the problem is:

- **AUCTIONATOR_PRICE_DATABASE = nil** → Auctionator has not saved anything yet.
- **No realm entry in the DB** → the `realm_faction` key AuctionTrader uses doesn't match what Auctionator has (it lists the available keys).
- **0 with valid market** → your historical window is too short or `minHistorySamples` is too high.
- **0 candidates** → simply nothing is being underpriced today, or your threshold is too strict.

---

## Configuration

Open the panel with `/at`. All values are stored in `AuctionTraderDB` (SavedVariables).

| Option | Default | Range | What it does |
|---|---|---|---|
| **Threshold % below market** (`thresholdPct`) | 25 | 5–80, step 5 | Minimum discount versus the median for a listing to count as an opportunity. With 25, a listing must be ≤75% of the median. |
| **Minimum savings** (`minAbsoluteSavingCu`) | 25 silver | 0–1000 s, step 25 | Minimum absolute savings of the whole opportunity (ppu × stack in detailed scans; ppu × 5 conservative in fullscan with no stack info). Prevents alerts about huge discounts on items worth 2 copper. |
| **Historical window (days)** (`historyWindowDays`) | 14 | 3–30 | Days back used to build the median. Longer = more stable, but less reactive to real market shifts. |
| **Min. days with data** (`minHistorySamples`) | 5 | 1–20 | If Auctionator does not have at least N distinct days with price for an item inside the window, it is ignored (no reliable median). |
| **Active categories** | all ON | – | Toggle per category (mining, herbalism, cloth, leather, enchanting, cooking, gems). |
| **Sound** (`notify.sound`) | ON | – | Play a sound when new opportunities are detected. |
| **Chat message** (`notify.chat`) | ON | – | Print new opportunities to chat. |

The default sound is `Sound\Doodad\BellTollHorde.wav`. To change it, edit `AuctionTraderDB.notify.soundFile` manually (no UI for it yet).

---

## How it works under the hood

### Hooking into Auctionator

On `PLAYER_LOGIN`, the addon calls `Atr_RegisterFor_DBupdated`. Auctionator invokes this callback every time a scan finishes, passing `(num, kind, binfo)` where `kind` is `partialscan`, `fullscan`, `dbinited` or similar.

If `Atr_RegisterFor_DBupdated` does not exist, the addon prints the red warning and does nothing else — Auctionator is not loaded or its version is incompatible.

### Computing the "normal" price (rolling median)

Auctionator stores, per realm/faction/item and for each day since 2010-11-15, two data points:

- `L<day>`: the day's low price
- `H<day>`: the day's high price

`OpportunityEngine:ComputeRollingMarket(itemName)` does the following:

1. Computes the current Auctionator "day" (`floor((time() - epoch) / 86400)`).
2. Iterates from `today - windowDays` to `today`, taking `L<d>` (preferred) or `H<d>` as fallback.
3. If there are at least `minHistorySamples` points, it returns the **median** (not the mean). The median is robust against outliers — a day with an inflated listing destroys the arithmetic mean but barely moves the median.

This means the reference price AuctionTrader uses is the price **people actually buy at**, not the price some sellers wish they could charge.

### Opportunity detection

Two paths depending on the scan type (`OpportunityEngine:OnAuctionatorScan`):

**Path 1 — `gAllScans` (individual scans / shopping list)**
- Auctionator leaves in `gAllScans` the detailed listings (`sortedData`) with `stackSize`, `itemPrice`, `buyoutPrice`.
- For each tracked item: compute the median, and for each listing check whether `ppu ≤ median × (1 - thresholdPct)`. If the total savings `(median - ppu) × stack` exceed `minAbsoluteSavingCu`, emit an opportunity with `source = "scan"`.

**Path 2 — fullscan/dbinited (no `sortedData`)**
- During a Scan All, `gAllScans` is empty. The addon iterates the realm's Auctionator DB directly.
- For each item: only `mr` (current lowest price) is available, no stack info.
- The same percentage threshold applies and, since the stack is unknown, a **conservative 5-unit multiplier** is used to decide if the savings are worth alerting on. `source = "db"`, `stackSize = 0` (shown as `?` in the panel; click Search to look it up in Auctionator and see the real stack).

Results are sorted by `discountPct` descending and sent to the panel + `Notifications:Emit`.

### Notification anti-spam (`Notifications.lua`)

Each opportunity has a `hash`:
- Scan mode: `itemID:stack:buyout` (a specific listing, identified by its total price).
- DB mode: `itemID:db:mr` (item's current lowest price).

`AuctionTraderDB.seenOpportunities[hash] = timestamp`. If it is still within the 1h TTL, it does not sound/print again. After an hour it is forgotten. `/at rescan` clears this table manually to force them to sound again.

### Safe search inside Auctionator (`MainPanel:SearchItem`)

Calling `Atr_SearchAH` directly crashes if Auctionator's Buy tab is not active (known bug: `Atr_FindTabIndex` returns 0). The addon performs the search in four steps, all wrapped in `pcall` in case Auctionator changes its internal API:

1. Find the tab with `auctionatorTab == 1` (Buy) by iterating `AuctionFrameTab4..20`.
2. Activate it with `:Click()` to guarantee the correct context.
3. Create/reuse a temporary shopping list `"AuctionTrader_Pick"` via `Atr_SList.create` and add the quoted item to it.
4. Call `Atr_SetSearchText("{ AuctionTrader_Pick }")` and trigger `Atr_Search_Onclick()`.

If the Auctionator Buy tab cannot be found, it falls back to Blizzard's native search (`BrowseName:SetText` + `AuctionFrameBrowse_Search`).

---

## Tracked categories and items

Defined in [`Categories.lua`](AuctionTrader/Categories.lua). If an item does not appear in any active category, AuctionTrader ignores it (no median computed, no opportunities emitted).

| Category | Examples |
|---|---|
| `mining` | Cobalt/Saronite/Titanium Ore + bars, TBC materials (Fel Iron, Adamantite, Khorium, Eternium), Thorium, Truesilver, Mithril |
| `herbalism` | Goldclover, Adder's Tongue, Tiger Lily, Lichbloom, Icethorn, Talandra's Rose, Frost Lotus, Deadnettle, TBC herbs (Felweed, Mana Thistle…) and vanilla ones (Dreamfoil, Icecap, Arthas' Tears…) |
| `cloth` | Frostweave + Bolt, Netherweave, Runecloth, Mageweave, Silk, Wool, Linen |
| `leather` | Borean + Heavy Borean, Arctic Fur, Knothide, Rugged, Thick, Heavy |
| `enchanting` | WotLK: Infinite Dust, Cosmic Essences, Dream Shards, Abyss Crystal. TBC: Arcane Dust, Planar Essences, Prismatic Shards, Void Crystal. Vanilla: Illusion Dust, Eternal Essences, Brilliant Shards, Nexus Crystal |
| `cooking` | Northrend fish (Sculpin, Cuttlefish, Borean Man O' War, Glacial Salmon, Nettlefish, Imperial Manta Ray…), Northern Spices, meats (Worg Haunch, Rhino Meat, Mammoth, Shoveltusk, Chilled Meat) |
| `gems` | Epic raw WotLK (Cardinal Ruby, Majestic Zircon, Eye of Zul, King's Amber, Dreadstone, Ametrine), rare raw (Bloodstone, Sun Crystal, Huge Citrine, Chalcedony, Shadow Crystal), Eternals (Air/Earth/Shadow/Life/Fire/Water) |

To add an item: edit `Categories.lua`, add the `itemID` to your preferred category, and reload (`/console reloadui`).

---

## Reading the panel and the tooltip

A row in the panel looks like this:

```
[Frostweave Cloth] × 20   3g50s   -38%   28g
```

- **Item × stack** (clickable link when the scan is detailed; `?` as stack when coming from fullscan).
- **Price per unit** of the listing.
- **-%** discount versus the median.
- **Total savings** of the listing (or savings/unit in DB mode).

Hovering over the row shows a tooltip with:

- **Market (median over N days):** the reference price and how many days of data exist.
- **Confidence:**
  - 🟢 **high** — ≥7 days of data in the window
  - 🟡 **medium** — 4–6 days
  - 🔴 **LOW — verify manually** — <4 days: median is unreliable, treat as a hint, not gospel
- **Listing:** `price/u × stack = total`
- **Discount and savings**

The **Search** button on the right switches to the Auctionator Buy tab and looks up the item.

---

## Project structure

```
AuctionTrader/
├── AuctionTrader.toc            # Addon metadata, load order, SavedVars
├── AuctionTrader.lua            # Entry point: defaults, events, slash commands, Auctionator hook
├── Localization.lua             # i18n stub (currently passthrough)
├── Categories.lua               # Item IDs grouped + AT:IsItemTracked
├── OpportunityEngine.lua        # Median computation and opportunity detection
├── Notifications.lua            # Anti-spam, sound, chat message
└── UI/
    ├── MainPanel.lua            # Panel anchored to the AH with list + tooltip + Search
    └── Settings.lua             # Configuration panel (/at)
```

Load order (important due to cross-file dependencies): the `.toc` loads `Localization → Categories → OpportunityEngine → Notifications → UI/MainPanel → UI/Settings → AuctionTrader` so that by the time the entry point registers events, all namespaces exist.

Every file exposes its API under the global `AuctionTrader` table:
- `AuctionTrader.OpportunityEngine` — detection engine
- `AuctionTrader.MainPanel` — main panel
- `AuctionTrader.Settings` — configuration UI
- `AuctionTrader.Notifications` — notification emitter
- `AuctionTrader.Categories` / `AuctionTrader.ItemToCategory` / `AuctionTrader:IsItemTracked(id)`
- `AuctionTrader.db` — alias for `AuctionTraderDB` (SavedVariables)
- `AuctionTrader.MoneyText(c)` — `Xg Ys Zc` formatting helper

---

## Troubleshooting

### "Auctionator not detected"
The red login message means `Atr_RegisterFor_DBupdated` does not exist. Usual causes:
- Auctionator not installed or not enabled for the current character.
- A too old/too new Auctionator version that renamed the callback.
- Auctionator's folder is misnamed inside `AddOns\` (must be `Auctionator`).

### "I never get any opportunities"
Run `/at debug`:
- If `BD total = 0` or `tracked = 0`: Auctionator hasn't scanned anything on your realm yet, or your categories are disabled.
- If `tracked > 0` but `withMarket = 0`: thin history. Lower `minHistorySamples` (e.g. to 3) or raise `historyWindowDays`.
- If `withMarket > 0` but `candidates = 0`: nothing is being sold below the threshold. Lower `thresholdPct` (e.g. from 25 to 15) and try again with `/at rescan`.

### "The alert plays but the panel is empty"
The panel is only made visible when the AH is open (`AUCTION_HOUSE_SHOW`). If the scan ran in the background with the AH closed, opportunities are processed but the panel stays hidden. Open the AH and they will show.

### "The Search button does nothing / the tab doesn't change"
Auctionator probably changed its internal API. Watch the native fallback's behaviour: if that also fails, open an issue mentioning your Auctionator version.

### "Lots of phantom opportunities for items that aren't there anymore"
DB mode (fullscan) works against `mr` (the DB's current lowest historical price), which Auctionator may not refresh instantly. Click **Search** to validate the real price before buying.

---

## Known limitations

- **Does not detect price dispersion**: if the median is 1g and there is a listing at 0.5g, it alerts — even if the second-cheapest listing is at 5g (which would hint the first one might be a real mistake or a bot). Still, the confidence shown in the tooltip is a hint (few samples = low confidence).
- **DB mode doesn't know stacks**. By design — it uses a conservative multiplier to decide on savings, but it might alert on a single-unit listing. Always verify with **Search**.
- **Only preloaded items**. Items outside the 7 categories in `Categories.lua` are not tracked. This is deliberate: filtering down to what you actually intend to trade avoids noise.
- **Doesn't account for deposit fees** or vendor sell prices — "savings" is savings against market price, not guaranteed profit if your plan is to resell.
- **Not backwards-compatible beyond 3.3.5a** (Interface 30300). For retail / TBC Classic the code may need small adaptations to that version's Auctionator API.

---

## Roadmap

Ideas for future versions (not committed to):

- Manual whitelist/blacklist of specific items without editing `Categories.lua`.
- Price histogram in the tooltip (show dispersion, not just median).
- Estimated ROI for items with predictable disenchant / milling / prospecting.
- Configurable sound via dropdown, no SavedVars editing.
- Real i18n (Localization.lua is a passthrough today).
- Persistent opportunity logs for later analysis.

---

## License

No explicit license declared. If you redistribute, keep attribution (`## Author: Ch` in the TOC).
