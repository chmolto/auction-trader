# Daily Price Chart — Design

**Date:** 2026-05-13
**Status:** Approved for implementation
**Scope:** AuctionTrader addon (WoW 3.3.5 / Wrath classic, Auctionator-dependent)

## Goal

When the user clicks **Buscar** on an opportunity row in the AuctionTrader panel, also open a small chart panel showing the daily price evolution of that item over the rolling-market window, so the user can see whether the current listing is genuinely cheap relative to recent history.

## Non-goals (v1)

- Intra-day analysis (morning vs afternoon). Auctionator only stores one low and one high per day; no timestamps. Would require a parallel data store.
- Weekly pattern view (which day of the week is most expensive). With a 14-day window each weekday has ~2 samples — statistically too weak. Defer until either the engine window is extended or AuctionTrader captures its own snapshots.
- Window selector (7/14/30 days). Parameter is plumbed through but no UI control yet.
- Per-day hover tooltips.

## User flow

```
Open Auction House
  → Auctionator scans
  → OpportunityEngine emits opportunities
  → MainPanel shows rows
  → User clicks "Buscar" on a row
      ├→ Auctionator search runs (existing behavior)
      └→ PriceChart panel opens / re-renders with that item
  → User clicks "Buscar" on another row → chart re-renders
  → User clicks [X] on chart → chart hides, MainPanel unaffected
```

## Architecture

One new file plus one new helper in the existing engine. No changes to the opportunity-detection logic.

### Data layer

New function `OE:GetDailySeries(itemName, windowDays)` in `AuctionTrader/OpportunityEngine.lua`.

**Signature:**
```lua
-- Returns nil if no entry exists for the item.
-- windowDays is optional, defaults to AuctionTraderDB.historyWindowDays (14).
function OE:GetDailySeries(itemName, windowDays) end
```

**Return shape:**
```lua
{
    windowDays    = N,             -- echo of the window used, for X-axis layout
    today         = N,             -- CurrentScanDay() at call time, anchors X-axis
    days = {                       -- ordered oldest → newest, includes only days with data
        { day = N, low = ppu, high = ppu },
        ...
    },
    rollingMedian = N or nil,      -- same as ComputeRollingMarket; nil if samples < min
    samples       = N,             -- count of days with data in window
    currentBest   = N or nil,      -- entry.mr from realm DB, or nil if missing
    minVal        = N,             -- min of all lows in window (for Y-axis)
    maxVal        = N,             -- max of all highs in window (for Y-axis)
}
```

**Implementation notes:**
- Read `AUCTIONATOR_PRICE_DATABASE[realmFactionKey][itemName]`, same key derivation as `ComputeRollingMarket` (`OpportunityEngine.lua:36`).
- Loop `today - windowDays .. today`, collect `L<day>` and `H<day>`. Skip days where neither exists.
- Reuse the median computation from `ComputeRollingMarket`. Extract the median into a local helper `function median(sortedList)` and call it from both — DRY without over-engineering.
- `minVal` / `maxVal` are over the raw L/H values in the kept days. If `currentBest` falls outside that range, the chart's Y-axis will need to extend to include it (handled in the render layer, not here).

### UI layer

New file `AuctionTrader/UI/PriceChart.lua` exposing `AT.PriceChart` with two public methods:

```lua
function AT.PriceChart:Show(itemName, opportunity)  -- opportunity may be nil
function AT.PriceChart:Hide()
```

**Frame:**
- Name: `AuctionTraderPriceChart`
- Parent: `UIParent`
- Anchor: `TOPLEFT` to `AuctionTraderMainPanel` `BOTTOMLEFT`, offset `(0, -4)`
- Width: 420 (matches MainPanel `PANEL_WIDTH`)
- Height: 200
- Backdrop: same dialog-box backdrop as MainPanel (`MainPanel.lua:32`)
- Frame strata: `HIGH` (same as MainPanel)

**Layout, top to bottom:**
1. Title row (y -16): `"<ItemName> · <samples>d"`, close button top-right.
2. Banner area (y -36, height 16): hidden by default. Shown for "Sin histórico" (red) or "Histórico fino · N muestras" (yellow).
3. Plot area: insets 40px left (Y-axis labels), 12px right, 36px bottom (X-axis labels), top below banner.
4. Footer (bottom): "AHORA: 2g73s99c" label, color-coded green if `currentBest < rollingMedian`, red otherwise. Hidden if `currentBest == nil`.

**Plot rendering — primitives only (no LibGraph dependency).** WoW 3.3.5 has no canvas API. We compose rectangles and dots from textures.

For each entry in `days`:
- Compute the column slot from the day offset, not the entry index, so gaps in history render as gaps:
  `offset = today - entry.day` (0 = today, `windowDays` = oldest column).
  `column_width = plot_width / (windowDays + 1)`.
  `x = plot_left + (windowDays - offset) * column_width`. So 14 days → ~26px columns, with HOY on the right.
- Translucent band texture (color `(1.0, 0.8, 0.2, 0.25)`): rectangle from `y(low)` to `y(high)`, width = column_width - 4 (2px gap between columns).
- Median dot (4x4px texture, color `(1.0, 0.9, 0.4, 1.0)`): at `y((low+high)/2)`.

Connecting line between consecutive medians: draw a thin rectangle from one median dot to the next, rotated appropriately. **Simpler alternative for v1: skip the line, dots only.** Implementation should start with dots-only; a connector can be added later without restructuring.

Reference lines (horizontal, full plot width):
- **Rolling-median line**: 1px dotted (use a 1px texture repeated with gaps, or a single 1px solid line for v1). Color `(0.8, 0.8, 0.4, 0.8)`. Label "Mediana" at right edge.
- **AHORA line** (only if `currentBest != nil`): 1px solid, color green `(0.4, 1.0, 0.4, 0.9)` if `currentBest < rollingMedian`, red `(1.0, 0.4, 0.4, 0.9)` otherwise. Label "AHORA" at right edge.

Axes:
- Y-axis: 3 `FontStringSmall` labels anchored to the LEFT of the plot area at its top / vertical-mid / bottom. Values are `MoneyShort(yMax)`, `MoneyShort((yMax + yMin) / 2)`, `MoneyShort(yMin)`. `yMin` / `yMax` start at `minVal` / `maxVal` and are extended to include `currentBest` if it falls outside.
- X-axis: labels INSIDE the plot frame, anchored to the BOTTOM at the first column (`x` of `windowDays`-offset), middle column, and last column. Format: `"-Nd"` for past columns, `"HOY"` for the today column. The right-edge labels for the "Mediana" and "AHORA" reference lines sit immediately outside the right edge of the plot area, vertically aligned to their line.

**Y-coordinate transform:**
```lua
local function yOf(value)
    local range = yMax - yMin
    if range <= 0 then return plot_bottom + plot_height / 2 end
    return plot_bottom + ((value - yMin) / range) * plot_height
end
```

### Integration

Modify `MP:SearchItem(itemName)` in `AuctionTrader/UI/MainPanel.lua:177` to accept the opportunity object as a second optional parameter and, after the existing search dispatch, call:

```lua
if AT.PriceChart and AT.PriceChart.Show then
    AT.PriceChart:Show(itemName, opportunity)
end
```

Update the row's `searchBtn` OnClick (`MainPanel.lua:79`) to pass `row.opportunity` along.

Modify `AuctionTrader/AuctionTrader.toc` to load `UI/PriceChart.lua` after `UI/MainPanel.lua`.

## Edge cases

| Scenario | Behavior |
|---|---|
| `AUCTIONATOR_PRICE_DATABASE == nil` | Panel shows red banner "Sin histórico". Plot area empty. |
| Realm/faction key has no entry in DB | Same as above. |
| `entry` exists but no `L<day>`/`H<day>` keys in window | Same as above. |
| `samples < minHistorySamples` (default 5) | Yellow banner "Histórico fino · N muestras". Plot rendered with whatever days exist. `rollingMedian` line hidden (since `ComputeRollingMarket` returns nil here). |
| `currentBest == nil` (opportunity `source == "db"` without stack info, or entry has no `mr`) | AHORA line and footer hidden. Band + dots + median line still shown. |
| `currentBest` outside `[minVal, maxVal]` | Y-axis range extended to include it so the AHORA line is visible inside the plot. |
| User clicks "Buscar" on a different row while chart is open | Chart re-renders for the new item. No flicker (reuse frame, replace textures). |
| `itemName == nil` passed to `Show` | No-op, log nothing. |

## Testing plan

Manual smoke tests (no automated harness for WoW addons):

1. **Happy path**: open AH on a realm with ≥14 days of Auctionator history. Trigger a scan. Click "Buscar" on an opportunity row. Verify:
   - Chart panel appears below MainPanel.
   - Band visible, mediana line and AHORA line visible.
   - AHORA label shows correct color (green if discount, otherwise red).
   - Y-axis labels are sane money values, X-axis labels span the window.
2. **Item without history**: edit `AuctionTraderDB.thresholdPct` temporarily so a fresh item appears (or manually call `MP:SearchItem("nonexistent item")`). Verify red banner "Sin histórico", no crash.
3. **Histórico fino**: pick an item the user has only scanned 2-3 times. Verify yellow banner, plot still drawn with available days, mediana line hidden.
4. **Re-render**: with chart open on item A, click "Buscar" on item B. Verify chart updates with no leftover textures from A.
5. **Close**: click [X] on chart. Verify it hides and MainPanel keeps working (`/at`, scans, refresh).
6. **No regression**: `/at debug` still works. `/at rescan` still works. Closing AH still hides both panels (MainPanel's `AUCTION_HOUSE_CLOSED` path).

## Files touched

- `AuctionTrader/AuctionTrader.toc` — add `UI/PriceChart.lua`
- `AuctionTrader/OpportunityEngine.lua` — extract median helper, add `OE:GetDailySeries`
- `AuctionTrader/UI/MainPanel.lua` — pass opportunity to `SearchItem`, call `AT.PriceChart:Show` after search dispatch
- `AuctionTrader/UI/PriceChart.lua` — new file, full UI implementation

## Out-of-scope follow-ups (logged here, not built now)

- Window selector control (7/14/30) — `GetDailySeries` already takes `windowDays` parameter.
- Median connector line between dots.
- Per-day hover tooltips with exact L/H/date values.
- Weekly-pattern sub-view (requires longer history or self-captured snapshots).
- Intra-day analysis (requires AuctionTrader to capture its own timestamped snapshots in `AuctionTraderDB`).
