# VRK_Mage v7.0.1 — Module & Public API Reference

## Client Requirements
- **Game:** World of Warcraft: Forever (`## Interface: 16001, 16002, 16003, 16100`)
- **Secret Values:** All external strings/numbers guarded via `NS.Readable(v)` / `NS.IsSecret(v)` / `NS.GetUnitCastSafe(unit)`
- **Forbidden Events:** `COMBAT_LOG_EVENT_UNFILTERED` is never registered

## Public API (`NS.API`)
- `NS.API.GetVersion()` -> `string` (reads TOC metadata)
- `NS.API.GetActiveSpec()` -> `"ARCANE" | "FIRE" | "FROST"`
- `NS.API.GetManaSafe()` -> `cur, max, pct, isEstimated`
- `NS.API.IsSecret(v)` -> `boolean`
- `NS.API.Readable(v)` -> `v | nil`

## AddOn Comms Protocol (`VRKM`)
- `HELLO:<SPEC>:<MANA_PCT>:<VERSION>` — broadcast on entering an instance
- `BRK:<SECONDS>` — break timer sync
- `SHEEP:<TARGET>` — polymorph target sync
- `ASG:<TEXT>` — raid Mage assignment broadcast

## Profile Export Formats
- `VRKMAGE3:<Base64>` — current validated Base64 format (settings + frame positions)
- `VRKMAGE2:<k=v;...>` / `VRKMAGE1:<k=v;...>` — legacy import backwards compatible

## Key Slash Commands (`/vrkmage` or `/vmage`)
- **Core:** `config`, `selftest`, `debug`, `test`, `testgear`, `previewall`, `unlock`, `lock`, `layout <center|compact|high>`, `scale <0.6-2.0>`, `move <key> <x> <y>`, `nudge`, `resettab <procs|rot|hud|alerts|gear|v6>`, `export`, `backups`, `rollback <#>`
- **Combat & Spec:** `spec <auto|arcane|fire|frost>`, `aoe`, `mastery`, `mana`, `coach [share]`, `shoplist`, `trigger [add/remove name]`, `triggerui`
- **Gear & Economy:** `gear`, `bis [add/remove ID]`, `wishui`, `weightsui`, `weights <preset>`, `eqstats`, `bankgear`, `vault`, `buildres <FR|FrR|NR|SR>`, `lootlog`, `undoswap`, `cons`, `junk`, `wands`, `trainer`, `saveset [name]`, `loadset [name]`, `sets`, `comparesets <A> <B>`
- **Group, PvP & Travel:** `pull [s]`, `break [m]`, `assign <msg>`, `raidlog`, `raidcheck`, `innervate`, `decurses`, `runs`, `keys`, `attune`, `grind`, `spots`, `tips`, `shop`, `pvp`, `duels [reset]`, `matchup <class>`, `kos [add/remove name]`, `checkranks`, `scroll`, `macros [force]`
- **Diagnostics:** `diag`, `auras`, `errors [clear]`, `testalert <key>`, `testfault`, `gc`, `version`, `vrkcheck`, `perf`, `secrets`, `dump`, `diff`, `bug`, `help [gear|pvp|raid]`
- **Scroll Codex:** `scroll`, `scroll codex`
- **Leveling & Telemetry (v6.5):** `level`, `travel`, `batch [w] [f]`, `zone`, `telemetry [reset]`, `timeline`, `simrot [spec] [mp%] [ttk]`
- **Economy & UX (v6.5-v6.6):** `eco`, `cloth`, `portalprofit [copper]`, `gearsum`, `cmp <A> <B>`, `tools`, `preset <minimal|leveling|dungeon|pvp>`, `res <1080p|1440p|ultrawide|laptop>`, `clean`, `snooze <key> [m]`, `undoopt`, `wizard`, `share`, `reagents`
- **Group & PvP Plus (v6.6):** `grouppulse`, `aicheck`, `waterlog`, `polydr`, `escapekit`, `magefriends`, `mark <icon>`, `bench`, `compact`, `fixpos`, `diagbundle`
- **Combat Intel & Analytics (v6.7 #951-#990):** `intel`, `steal`, `stats`, `weekly`, `topcasts`, `resetsession`
- **Prep, Macros & Alt Mail (v6.7 #991-#1010):** `prep`, `enchants`, `hitcap`, `rescheck`, `macrocheck`, `macv2`, `altmail`, `buffsync`, `profstock`
- **Social, Travel & PvP (v6.7 #1011-#1030):** `net`, `lockouts`, `comp`, `route [city]`, `portlog`, `readyline`, `enemycds`
- **Profiles, UX & Dev (v6.7 #1031-#1050):** `profile <save|load|del|list>`, `pdiff [name]`, `auditpos`, `binds`, `changelog`, `cmds`, `modules`, `secretprobe`, `events`, `mute [m]`, `quiet`, `resetframe <key>`, `report`, `v67`
- **Arcane Mastery Suite (v6.8 #1051-#1110):** `arcane`, `arcanecheck`, `arcanetrainer`, `arcaneopener`, `arcanebias <0-100>`
- **Fire Mastery Suite (v6.9 #1111-#1170):** `fire`, `firecheck`, `firetrainer`, `fireopener`, `firebias <0-100>`, `scorchlead [name]`, `firepvp`
- **Frost Mastery Suite (v7.0 #1171-#1230):** `frost`, `frostcheck`, `frosttrainer`, `frostopener`, `frostbias <0-100>`, `wclead [name]`, `frostpvp`, `trilogy`

## Module Load Order (`VRK_Mage.toc`)
`Utils.lua` -> `Procs.lua` -> `ArcaneHUD.lua` -> `ChannelBar.lua` -> `Rotation.lua` -> `GearAdvisor.lua` -> `QoL.lua` -> `ScrollHelper.lua` -> `DungeonRaid.lua` -> `PvPAndSurvival.lua` -> `CombatExtras.lua` -> `SpecMastery.lua` -> `ManaEconomy.lua` -> `HUDPolish.lua` -> `Encounters.lua` -> `PvPPlaybooks.lua` -> `EconomyAndTravel.lua` -> `EngineAndTools.lua` -> `ScrollAndDiag.lua` -> `LevelingSuite.lua` -> `CombatTelemetry.lua` -> `GearAndEcoSuite.lua` -> `UXAndGroupSuite.lua` -> `GroupPulseAndPvP.lua` -> `ConfigAndEnginePlus.lua` -> `CombatIntelPlus.lua` -> `SessionAnalytics.lua` -> `MacroAndPrepSuite.lua` -> `SocialAndWorldSuite.lua` -> `UXPolishAndDevSuite.lua` -> `ArcaneMasteryPlus.lua` -> `ArcaneEconomyAndSpells.lua` -> `ArcaneUtilityAndUI.lua` -> `FireMasteryPlus.lua` -> `FireAoEAndEconomy.lua` -> `FireUtilityAndUI.lua` -> `FrostMasteryPlus.lua` -> `FrostAoEAndEconomy.lua` -> `FrostUtilityAndUI.lua` -> `ExtrasUI.lua` -> `Alerts.lua` -> `PortalBar.lua` -> `MinimapButton.lua` -> `Options.lua` -> `Core.lua`
