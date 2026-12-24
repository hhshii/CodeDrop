"""Validate Shared/Localizable.xcstrings, project regions, plists, and Swift call sites."""
import json
import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import source_strings

EXPECTED_LANGS = [
    "zh-Hans", "zh-Hant", "en", "ja", "ko", "fr", "de", "es", "it", "pt", "ru", "ar"
]
PLURAL_CATEGORIES = {"zero", "one", "two", "few", "many", "other"}
SPEC_RE = re.compile(r'%(?:(\d+)\$)?(lld|@|d|f)|(\$\{[A-Za-z0-9_]+\})')
HAN = re.compile(r"[\u4e00-\u9fff]")

AUTOMATION_NOTIFICATION_KEYS = [
    "CodeDrop 剪贴板请求",
    "CodeDrop 收码测试",
    "CodeDrop 活动到期",
    "收到验证码",
]


def parse_specs(text: str):
    out = []
    for m in SPEC_RE.finditer(text):
        if m.group(3):
            out.append(("var", m.group(3)))
        else:
            pos = int(m.group(1)) if m.group(1) else None
            out.append(("fmt", pos, m.group(2)))
    return out


def validate_specifiers(key: str, lang: str, value: str, allow_omitted_count: bool = False):
    src_specs = parse_specs(key)
    src_fmt = [x[2] for x in src_specs if x[0] == "fmt"]
    src_vars = sorted(x[1] for x in src_specs if x[0] == "var")

    t_specs = parse_specs(value)
    t_vars = sorted(x[1] for x in t_specs if x[0] == "var")
    if t_vars != src_vars:
        return f"[{lang}] variable mismatch for {key!r}: {value!r}"

    t_fmt = [x for x in t_specs if x[0] == "fmt"]
    if allow_omitted_count and len(t_fmt) == 0 and src_fmt == ["lld"]:
        return None
    if len(t_fmt) != len(src_fmt):
        return f"[{lang}] specifier count mismatch for {key!r}: {value!r}"

    has_pos = any(x[1] is not None for x in t_fmt)
    all_pos = all(x[1] is not None for x in t_fmt)
    if has_pos and not all_pos:
        return f"[{lang}] mixed positional specifiers for {key!r}: {value!r}"
    if all_pos:
        for _, pos, typ in t_fmt:
            if pos < 1 or pos > len(src_fmt) or src_fmt[pos - 1] != typ:
                return f"[{lang}] invalid positional specifier for {key!r}: {value!r}"
        if sorted(x[1] for x in t_fmt) != list(range(1, len(src_fmt) + 1)):
            return f"[{lang}] duplicate/missing positional index for {key!r}: {value!r}"
    else:
        if [x[2] for x in t_fmt] != src_fmt:
            return f"[{lang}] specifier order mismatch for {key!r}: {value!r}"
    return None


def main():
    errors = []

    catalog_path = ROOT / "Shared/Localizable.xcstrings"
    if not catalog_path.exists():
        sys.exit(f"Missing {catalog_path}")
    catalog = json.loads(catalog_path.read_text(encoding="utf-8"))

    if catalog.get("sourceLanguage") != "zh-Hans":
        errors.append(f"sourceLanguage must be 'zh-Hans', got {catalog.get('sourceLanguage')!r}")
    if catalog.get("version") != "1.0":
        errors.append(f"xcstrings version must be '1.0', got {catalog.get('version')!r}")

    strings = catalog.get("strings", {})
    src_keys = source_strings.source_keys()

    missing = sorted(k for k in src_keys if k not in strings)
    extra = sorted(k for k in strings if k not in src_keys)
    for k in missing:
        errors.append(f"Missing catalog entry for {src_keys[k]}: {k!r}")
    for k in extra:
        errors.append(f"Unused catalog entry: {k!r}")

    for key, entry in strings.items():
        locs = entry.get("localizations", {})
        for lang in EXPECTED_LANGS:
            if lang not in locs:
                errors.append(f"Missing {lang} localization for {key!r}")
                continue
            loc = locs[lang]
            if "stringUnit" in loc:
                unit = loc["stringUnit"]
                val = unit.get("value", "")
                if unit.get("state") != "translated" or not val.strip():
                    errors.append(f"Incomplete [{lang}] translation for {key!r}")
                else:
                    err = validate_specifiers(key, lang, val)
                    if err:
                        errors.append(err)
            elif "variations" in loc and "plural" in loc["variations"]:
                plural = loc["variations"]["plural"]
                if "other" not in plural:
                    errors.append(f"Plural [{lang}] missing 'other' for {key!r}")
                for cat, item in plural.items():
                    if cat not in PLURAL_CATEGORIES:
                        errors.append(f"Invalid plural category {cat!r} in [{lang}] for {key!r}")
                        continue
                    unit = item.get("stringUnit", {})
                    val = unit.get("value", "")
                    if unit.get("state") != "translated" or not val.strip():
                        errors.append(f"Incomplete plural [{lang}:{cat}] for {key!r}")
                    else:
                        err = validate_specifiers(
                            key, f"{lang}:{cat}", val, allow_omitted_count=(cat in {"zero", "one", "two"})
                        )
                        if err:
                            errors.append(err)
            else:
                errors.append(f"Unsupported localization structure [{lang}] for {key!r}")

    # Verify AutomationNotification keys exist and are non-empty across all languages.
    for key in AUTOMATION_NOTIFICATION_KEYS:
        if key not in strings:
            errors.append(f"AutomationNotification key missing from catalog: {key!r}")

    # Check Swift call sites for common unlocalized traps.
    for path in source_strings.swift_files():
        for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            code = line.split(" // ")[0]
            if "AccessibilityNotification.Announcement(" in code and HAN.search(code) and "String(localized:" not in code:
                errors.append(f"{path.name}:{lineno} Announcement literal must use String(localized:)")
            if re.search(r'\?\?\s*"[^"]*[\u4e00-\u9fff]', code) and "String(localized:" not in code and "LocalizedStringResource" not in code:
                # Allow LocalizedStringResource fallback (e.g. error?.localizedStringResource ?? "...")
                if ".localizedStringResource" not in code:
                    errors.append(f"{path.name}:{lineno} nil-coalescing Chinese literal may bypass LocalizedStringKey")

    # Verify Info.plist CFBundleLocalizations across all three targets.
    for rel in ("CodeDrop/Info.plist", "CodeDropActivity/Info.plist", "CodeDropAutoFill/Info.plist"):
        plist = plistlib.loads((ROOT / rel).read_bytes())
        langs = plist.get("CFBundleLocalizations")
        if langs != EXPECTED_LANGS:
            errors.append(f"{rel} CFBundleLocalizations={langs}, expected {EXPECTED_LANGS}")

    # Verify ShortcutTemplates/Titles.json covers all 12 languages.
    titles = json.loads((ROOT / "CodeDrop/ShortcutTemplates/Titles.json").read_text(encoding="utf-8"))
    if sorted(titles.keys()) != sorted(EXPECTED_LANGS):
        errors.append(f"Titles.json languages mismatch: {sorted(titles.keys())}")

    # Verify Xcode project knownRegions and Localizable.xcstrings membership in all 3 targets.
    pbx = (ROOT / "CodeDrop.xcodeproj/project.pbxproj").read_text(encoding="utf-8")
    m = re.search(r"knownRegions = \((.*?)\);", pbx, re.S)
    if not m:
        errors.append("project.pbxproj missing knownRegions")
    else:
        regions = [r.strip().strip('"') for r in m.group(1).split(",") if r.strip()]
        for lang in EXPECTED_LANGS:
            if lang not in regions:
                errors.append(f"project.pbxproj knownRegions missing {lang}")
    xcstrings_in_resources = len(re.findall(r"/\* Localizable\.xcstrings in Resources \*/", pbx))
    # 3 PBXBuildFile declarations + 3 PBXResourcesBuildPhase references = 6 occurrences
    if xcstrings_in_resources < 6:
        errors.append(f"Expected Localizable.xcstrings in all 3 targets' Resources (found {xcstrings_in_resources} refs)")

    if errors:
        print(f"Localization check FAILED with {len(errors)} error(s):")
        for e in errors:
            print("  -", e)
        sys.exit(1)

    print(f"Localization check passed: {len(strings)} keys x {len(EXPECTED_LANGS)} languages verified.")


if __name__ == "__main__":
    main()
