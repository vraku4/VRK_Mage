# VRK_Mage v7.2.0 (#1522, #1523, #1524, #1528) — Deep Static Audit
import os
import re
import sys

ADDON_DIR = r"C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\VRK_Mage"

def main():
    toc = [ln.strip() for ln in open(os.path.join(ADDON_DIR, "VRK_Mage.toc"), "r", encoding="utf-8")
           if ln.strip() and not ln.strip().startswith("#") and ln.strip().endswith(".lua")]
    texts = {fn: open(os.path.join(ADDON_DIR, fn), "r", encoding="utf-8").read() for fn in toc}
    all_text = "\n".join(texts.values())

    # #1522 Unused DEFAULTS keys check
    core = texts["Core.lua"]
    m_def = re.search(r"local DEFAULTS\s*=\s*\{(.*?)\n\}\s*\n\s*NS\.DEFAULTS", core, re.S)
    unused_defaults = []
    if m_def:
        keys = re.findall(r"^\s*([A-Za-z0-9_]+)\s*=", m_def.group(1), re.M)
        for k in keys:
            hits = len(re.findall(r"\b" + re.escape(k) + r"\b", all_text))
            if hits <= 1:
                unused_defaults.append(k)

    # #1523 Unregistered event handlers in Core.lua
    m_ev = re.search(r"local EVENTS\s*=\s*\{(.*?)\}", core, re.S)
    registered = set(re.findall(r'"([A-Z0-9_]+)"', m_ev.group(1))) if m_ev else set()
    handled = set(re.findall(r'event\s*==\s*"([A-Z0-9_]+)"', core))
    unregistered = sorted(handled - registered)

    # #1524 Localization missing-key check
    ux = texts.get("UXLocaleAndEcoSuite.lua", "")
    en_blk = re.search(r"\ben\s*=\s*\{(.*?)\}", ux, re.S)
    ro_blk = re.search(r"\bro\s*=\s*\{(.*?)\}", ux, re.S)
    en_keys = set(re.findall(r"([a-z0-9_]+)\s*=", en_blk.group(1))) if en_blk else set()
    ro_keys = set(re.findall(r"([a-z0-9_]+)\s*=", ro_blk.group(1))) if ro_blk else set()
    used_t = set(re.findall(r'NS\.T\(\s*"([a-z0-9_]+)"', all_text))
    missing_en = sorted((used_t - en_keys) | (ro_keys - en_keys))
    missing_ro = sorted((used_t - ro_keys) | (en_keys - ro_keys))

    # #1528 Hot-path table literal scan inside OnSlowTick / OnUpdate
    hot_allocs = 0
    for fn, txt in texts.items():
        for m in re.finditer(r"function\s+\w+:(?:OnSlowTick|OnUpdate)\b.*?\n(.*?)\nend", txt, re.S):
            hot_allocs += len(re.findall(r"\{\s*\}", m.group(1)))

    # Verify all #1331-#1530 tags exist
    missing_v72 = [i for i in range(1331, 1531) if f"#{i}" not in all_text]

    print(f"[#1522] Unused DEFAULTS keys: {len(unused_defaults)}" + (f" -> {unused_defaults}" if unused_defaults else ""))
    print(f"[#1523] Unregistered event handlers: {len(unregistered)}" + (f" -> {unregistered}" if unregistered else ""))
    print(f"[#1524] Missing locale keys EN:{len(missing_en)} RO:{len(missing_ro)}")
    print(f"[#1528] Empty table literals in hot-path ticks: {hot_allocs}")
    print(f"[v7.2 ] Missing #1331-#1530 tags: {len(missing_v72)}" + (f" -> {missing_v72[:10]}" if missing_v72 else ""))
    sys.exit(1 if (unregistered or missing_en or missing_ro or missing_v72) else 0)

if __name__ == "__main__":
    main()
