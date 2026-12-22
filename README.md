# VRK_Mage v7.4.0 (WoW Forever)

Complete 3-spec Mage addon suite (**Arcane**, **Fire**, **Frost**) built specifically for **World of Warcraft: Forever** (`1.60.x`, modern `12.0+` engine base).

---

## What's New in v7.3.0
- **Unified Modern Flat Dark-Arcane UI (`UITheme.lua`):** Crisp `1px` borders, `2px` live spec accent bars (**Arcane** violet / **Fire** orange / **Frost** cyan), flat hover buttons across every window (zero clunky default Blizzard buttons).
- **Resizable Auto-Reflow Control Center (`Options.lua`):** Left-sidebar navigation, segmented 4-pill spec switcher, live search with hit badge, pinned Quick-Launch dock, opacity slider, RAM readout, and drag-to-resize corner (`2/3/4` auto columns, persisted across reloads).
- **Multi-Page AH Upgrade Scanner & `AHSuitePro.lua`:** Auto-pagination (`6` / `Deep 20` pages), server-side `UsableOnly` + `maxLevel`, Cloth + Jewelry + Weapons, random-suffix cache retry, real `17%` Dynamic Hit Cap (with `Precision` talent!), `FREE$` Vendor Shuffle detector, `★BiS` Wishlist alerts, `Low / Avg / Now` price stats, `Bloodvine 3pc` awareness, `NPC CHEAPER!` reagent guard, optional `Auctionator`/`TSM` market prices, **Budget Cart** (`Alt+Click`), **Pins** (`Ctrl+Click`), **Ignored Manager**, **My Auctions**, **CSV Export**, and **Guild Share**.
- **Zygor-Style `Quick Sell` Tab (`AHQuickSell.lua`):** Docked next to `VRK Upgrades` in the Auction House — scans your backpack (skips Soulbound/Conjured/Quest/Wishlist), runs throttled live AH price lookups, shows net profit vs vendor (`-5% AH cut`), **`Post Next`** rapid-fire queue, **Skip / Restore (`×`, `Skips: N`)**, `NoGrey` filter, duration (`12h/24h/48h`), undercut (`Match/-1c/-1s/-5%`), search filter & mouse-wheel scrolling!
- **AH Market Tools (`AHMarketTools.lua`):** 5-tab analytics window (`Deals/Spikes`, `Pot/Oil ROI`, `DE & Craft`, `Bulk Shop`, `DB Health`) using your real scanned AH price memory + `Prune 1-Sample` & `CSV Export`.
- **3D Character Gear Planner (`CharGearPlanner.lua`):** Character-sheet style window (`VRK Gear` button on `C`) with rotating 3D model, rarity borders, `Src` filter (`ALL/DUNG/QUEST/CRAFT/AH`), `BiS Coverage %`, `Snapshot` button, recipes, enchants, and live AH prices.
- **Lv 1–60 Gear Roadmap & Zygor-Style Step Tracker (`GearRoadmap.lua`):** Auto-detects current bracket, progress bar, `★HERE!` dungeon zone match, undo (`↺`), and 1-click AH search.
- **Spec-Specific Macro Generator (`QoL.lua`):** Creates shared essentials + ONLY your active spec's macros (`Arcane` / `Fire` / `Frost`), plus `VRK_WaterFood` & `VRK_SlowFall`.
- **Auto-Updater Backup (`Install_VRK_Mage.ps1`):** Automatically backs up `SavedVariables\VRK_Mage.lua` into `Documents\VRK_Mage_Backups\<timestamp>` before updating!

---

## Quick Install / Auto-Update

### Option 1 — Auto-Updater (Recommended)
1. Download [`Install_VRK_Mage.bat`](Install_VRK_Mage.bat) and [`Install_VRK_Mage.ps1`](Install_VRK_Mage.ps1) into the same folder.
2. Double-click **`Install_VRK_Mage.bat`**.
3. Confirm your auto-detected `_forever_` folder (or paste your custom path) and press **ENTER**.
4. Start the game (or type **`/reload`** if already logged in).

> Your `WTF\Account\...\SavedVariables` settings are **never** touched or deleted.

### Option 2 — Manual ZIP
1. Download the latest ZIP: https://github.com/vraku4/VRK_Mage/archive/refs/heads/main.zip
2. Extract the folder and rename it to **`VRK_Mage`**.
3. Place it inside:
   ```
   <WoW Forever Install Folder>\Interface\AddOns\VRK_Mage
   ```
4. Launch WoW Forever or run **`/reload`**.

---

## Key Features (1-Click UI — No Commands to Memorize!)

### Character Gear Planner (`VRK Gear` on Character Sheet `C`)
- Interactive **Character-Sheet style window** with your **3D Player Model** (`<` `>` rotate) and all **17 equippable slots**.
- Real **item rarity borders** (`white` / `green` / `blue` / `purple`).
- Click any slot to view **4–8 ranked upgrades** (including **8 Rings**, **8 Trinkets**, **8 Weapons**):
  - Drop source (Dungeon / Boss / Quest) or **Crafting + Recipe source**.
  - Recommended **Enchants** (leveling + Lv 60).
  - Live **AH scanned price** & **1-click `AH` search button**.
  - **`All Levels` / `Near My Lv`** filter, **`[EQ]`** / **`[OWN]`** badges, and real **GameTooltip** on hover.

### Auction House Upgrade Advisor (`VRK Upgrades`)
- Docked directly on the Auction House frame with **configurable max budget** (default `50s`; presets: `Solo 30s`, `Dung 1g`, `Raid 5g`).
- Clickable **PaperDoll slot grid**, plus quick categories: **`All`**, **`Weak`** (weakest slot), **`EnchGap`** (missing enchants), **`Pots`**, **`Enchants`**, **`Ports`**.
- **Color-coded AH row arrows:** green = in budget & equippable now; gold = over budget / higher req level.
- Value-for-gold sort (`+%/s`), quality filter, `STEAL!` highlight (`>=10%` under `25s`), Duplicate Unique warning (`UNIQ!`), Historical Low price, Exact Stat Delta tooltip, Right-Click Ignore, Share/Export window, Compact mode, and live Bag Gold display.

### WoW Forever Codex & Zygor-Style Step Tracker
- **7-Tab Codex (`Ctrl + Left-Click` minimap button):**
  - Interactive **`BiS`** tab (real icons, live tooltips, `[EQ]/[OWN]`, `AH` button)
  - Styled cards for **`Specs`**, **`Enchants`**, **`Bosses`**, **`Macros`**, **`PvP`**, and **`Leveling`**.
- **Zygor-Style Step Tracker:** Floating mini-tracker showing 1 goal at a time with **progress bar**, `<` / `>` navigation, `AH` button, auto-detected `[EQ]/[OWN]`, and `Mark Done`.
- **Compact Status Pill (`Ctrl + Right-Click` minimap button):** Active spec, `Weapon Oil` status (`OK`/`LOW`/`NO`), and weakest slot.

### WoW Forever 3-Spec Support
- Updated for the **clean 17% Raid Boss Hit Cap** (no 1% baseline spell miss in Forever).
- Spec-aware scoring, AH priorities, consumables audit, enchant recommendations (`Arcanum of Focus`, `Mystic Rugged Armor Kit`, `Greater Spellpower`, `Spellblasting`, `Revelation`), and raid boss protection potion reminders.
- **100% Secret-Value Safe** (`issecretvalue` guards) and zero `COMBAT_LOG_EVENT_UNFILTERED`.

---

## Controls & Quick Access
- **Minimap Button:**
  - `Left-Click` — Open Options GUI
  - `Right-Click` — Lock / Unlock HUD Frames
  - `Ctrl + Left-Click` — Open **WoW Forever Codex**
  - `Ctrl + Right-Click` — Toggle **Status Pill**
  - `Shift + Left-Click` — Test Proc Flash
- **Character Sheet (`C`)** → **`VRK Gear`** button (Character Gear Planner)
- **Auction House** → **`VRK Upgrades`** button
- **Optional Slash Commands:** `/vrkmage`, `/vrkmage planner`, `/vrkmage roadmap`, `/vrkmage codex`, `/vrkmage ahmax 50s`, `/vrkmage prepbuffs`, `/vrkmage pill`

---

## Notes
- Public **read-only** repository. Only the maintainer (`vraku4`) can push changes directly.
