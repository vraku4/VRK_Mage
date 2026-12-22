# VRK_Mage v7.1.0 (#1327) — Duplicate Function & Dead-Feature Audit Script
import os
import re
from collections import defaultdict

ADDON_DIR = r"C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\VRK_Mage"

def main():
    defs = defaultdict(list)
    pat = re.compile(r"^\s*function\s+([A-Za-z0-9_.:]+)\s*\(")
    for fn in sorted(os.listdir(ADDON_DIR)):
        if not fn.endswith(".lua"):
            continue
        for idx, line in enumerate(open(os.path.join(ADDON_DIR, fn), "r", encoding="utf-8"), 1):
            m = pat.match(line)
            if m:
                name = m.group(1)
                if not name.endswith(":Init") and not name.endswith(":OnSlowTick") and not name.endswith(":ApplySettings"):
                    defs[name].append(f"{fn}:{idx}")
    dups = {k: v for k, v in defs.items() if len(v) > 1}
    print(f"Scanned functions across VRK_Mage | Potential duplicate names: {len(dups)}")
    for k, locs in sorted(dups.items()):
        print(f"  {k}: {', '.join(locs)}")

if __name__ == "__main__":
    main()
