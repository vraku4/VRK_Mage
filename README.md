# VRK_Mage (WoW Forever)

Complete 3-spec Mage addon suite (**Arcane**, **Fire**, **Frost**) built specifically for **World of Warcraft: Forever** (`1.60.x`, modern `12.0+` engine base).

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
