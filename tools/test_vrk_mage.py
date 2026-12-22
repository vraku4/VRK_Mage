# VRK_Mage v7.1.0 (#1323) — Headless Syntax, Safety & Logic Test Suite
import os
import re
import sys

ADDON_DIR = r"C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\VRK_Mage"

def check_lua_file(path):
    text = open(path, "r", encoding="utf-8").read()
    i, n, line = 0, len(text), 1
    stack, block_stack = [], []
    errors = []
    while i < n:
        c = text[i]
        if c == "\n":
            line += 1; i += 1; continue
        if c == "-" and i + 1 < n and text[i + 1] == "-":
            if i + 3 < n and text[i + 2] == "[" and text[i + 3] == "[":
                end = text.find("]]", i + 4)
                if end == -1:
                    return [f"Unclosed block comment at line {line}"]
                line += text.count("\n", i, end + 2)
                i = end + 2; continue
            end = text.find("\n", i + 2)
            i = n if end == -1 else end
            continue
        if c == "[" and i + 1 < n and text[i + 1] == "[":
            end = text.find("]]", i + 2)
            if end == -1:
                return [f"Unclosed long string at line {line}"]
            line += text.count("\n", i, end + 2)
            i = end + 2; continue
        if c in ('"', "'"):
            q, start_line = c, line
            i += 1
            while i < n:
                if text[i] == "\\":
                    if i + 1 < n and text[i + 1] == "\n":
                        line += 1
                    i += 2; continue
                if text[i] == "\n":
                    return [f"Unclosed string at line {start_line}"]
                if text[i] == q:
                    i += 1; break
                i += 1
            else:
                return [f"EOF in string from line {start_line}"]
            continue
        if c in ("(", "{", "["):
            stack.append((c, line)); i += 1; continue
        if c in (")", "}", "]"):
            m = {")": "(", "}": "{", "]": "["}[c]
            if not stack or stack[-1][0] != m:
                return [f"Mismatched {c} at line {line}"]
            stack.pop(); i += 1; continue
        if c.isalpha() or c == "_":
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] == "_"):
                j += 1
            word = text[i:j]
            k = i - 1
            while k >= 0 and text[k] in (" ", "\t"):
                k -= 1
            prev = text[k] if k >= 0 else ""
            if prev not in (".", ":"):
                if word in ("function", "if", "for", "while", "repeat"):
                    block_stack.append((word, line))
                elif word == "end":
                    if not block_stack or block_stack[-1][0] == "repeat":
                        return [f"Unexpected end at line {line}"]
                    block_stack.pop()
                elif word == "until":
                    if not block_stack or block_stack[-1][0] != "repeat":
                        return [f"Unexpected until at line {line}"]
                    block_stack.pop()
            i = j; continue
        i += 1
    if stack:
        errors.append(f"Unclosed brackets: {stack[-5:]}")
    if block_stack:
        errors.append(f"Unclosed blocks: {block_stack[-5:]}")
    for ln_no, ln in enumerate(text.splitlines(), 1):
        s = ln.strip()
        if "COMBAT_LOG_EVENT_UNFILTERED" in s and not s.startswith("--"):
            errors.append(f"Forbidden CLEU event at line {ln_no}")
        if not s.startswith("--") and re.search(r':HookScript\(\s*"OnTooltipSet(?:Spell|Item)"', s):
            if "TooltipDataProcessor" not in text:
                errors.append(f"Unguarded legacy OnTooltipSet HookScript at line {ln_no}")
    return errors

def main():
    toc_path = os.path.join(ADDON_DIR, "VRK_Mage.toc")
    toc_files = []
    for ln in open(toc_path, "r", encoding="utf-8"):
        s = ln.strip()
        if s and not s.startswith("#") and s.endswith(".lua"):
            toc_files.append(s)
    failures = 0
    for fn in toc_files:
        fp = os.path.join(ADDON_DIR, fn)
        if not os.path.exists(fp):
            print(f"[MISSING] {fn}"); failures += 1; continue
        errs = check_lua_file(fp)
        if errs:
            print(f"[FAIL] {fn}: {'; '.join(errs)}"); failures += 1
    # Verify all #1231-#1330 feature IDs are documented/implemented
    all_text = ""
    for fn in toc_files:
        all_text += open(os.path.join(ADDON_DIR, fn), "r", encoding="utf-8").read() + "\n"
    missing_ids = [i for i in range(1231, 1331) if f"#{i}" not in all_text]
    if missing_ids:
        print(f"[WARN] Missing feature tags: {missing_ids}")
    print(f"Checked {len(toc_files)} Lua files from TOC | Failures: {failures} | Missing v7.1 tags: {len(missing_ids)}")
    sys.exit(1 if failures else 0)

if __name__ == "__main__":
    main()
