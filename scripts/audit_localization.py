#!/usr/bin/env python3
"""Verify source localization, generated Swift, and optional compiled iOS resources."""
import argparse
import json
from pathlib import Path
import plistlib
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "localization"
APP = ROOT / "App"
RUNTIME = APP / "Localization"
GENERATED = ROOT / "Core/Localization/Localization.generated.swift"
PREVIEWS = RUNTIME / "LocalizationPreviews.generated.swift"
COVERAGE = ROOT / "TRANSLATION_COVERAGE.md"
SHELL = ["ja", "ko", "en", "zh-Hans", "zh-Hant"]
SYSTEM_KEYS = {"CFBundleDisplayName", "NSCameraUsageDescription",
               "NSLocationWhenInUseUsageDescription", "NSMotionUsageDescription"}
STATES = {"MISSING", "DRAFT", "AUTOMATED_VALIDATED", "REVIEW_PENDING", "REVIEWED"}
FORMS = {"other": {"other"}, "one": {"one", "other"},
         "arabic": {"zero", "one", "two", "few", "many", "other"},
         "russian": {"one", "few", "many", "other"}}

def require(condition, message):
    if not condition:
        raise ValueError(message)

def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate key {key}")
        result[key] = value
    return result

def read_text(path):
    text = path.read_text(encoding="utf-8")
    require(not text.startswith("\ufeff"), f"{path}: unexpected UTF-8 BOM")
    return text

def load(path):
    return json.loads(read_text(path), object_pairs_hook=unique_pairs)

def strings(path):
    # Source strings use a documented subset of the Apple grammar: quoted UTF-8 pairs/comments.
    quoted = r'"(?:[^"\\\n]|\\.)*"'
    pair = re.compile(rf'({quoted})\s*=\s*({quoted})\s*;', re.S)
    trivia = re.compile(r'(?:\s+|/\*.*?\*/|//[^\n]*)*', re.S)
    data = read_text(path)
    offset = 0
    pairs = []
    while offset < len(data):
        offset = trivia.match(data, offset).end()
        if offset == len(data):
            break
        match = pair.match(data, offset)
        require(match is not None, f"{path}: malformed strings entry near character {offset}")
        key, value = (json.loads(item) for item in match.groups())
        pairs.append((key, value))
        offset = match.end()
    return unique_pairs(pairs)

def placeholders(text, argument_count):
    used = set()
    parts = re.compile(r'%%|%([1-9][0-9]*)\$@')
    offset = text.find('%')
    while offset >= 0:
        match = parts.match(text, offset)
        require(match is not None, f"invalid format specifier in {text!r}")
        if match.group(1):
            used.add(int(match.group(1)))
        offset = text.find('%', match.end())
    require(used == set(range(1, argument_count+1)), f"wrong placeholder signature in {text!r}")

def validate_manifest(manifest):
    require(manifest["schemaVersion"] == 1 and manifest["default"] == "ja", "invalid manifest version/default")
    entries = manifest["locales"]
    by_id = unique_pairs((entry["id"], entry) for entry in entries)
    require(len(entries) >= 33, "locale candidate floor below 33")
    require(entries[0]["id"] == "ja" and not by_id["ja"]["fallback"], "Japanese must terminate fallback")
    aliases = manifest["aliases"]
    for alias, target in aliases.items():
        require(re.fullmatch(r"[a-z]{2,3}", alias) and alias not in by_id and target in by_id, f"invalid alias {alias}")
    seen = set()
    def visit(name, path):
        require(name in by_id, f"unknown fallback {name}")
        require(name not in path, f"fallback cycle at {name}")
        if name not in seen:
            for parent in by_id[name]["fallback"]:
                visit(parent, path | {name})
            seen.add(name)
    installed = []
    for entry in entries:
        name = entry["id"]
        visit(name, set())
        require(re.fullmatch(r"[a-z]{2,3}(?:-[A-Z][a-z]{3})?(?:-[A-Z]{2}|-[0-9]{3})?", name), f"invalid locale {name}")
        require(entry["autonym"].strip() and re.fullmatch(r"[A-Z][a-z]{3}", entry["script"]), f"{name}: invalid descriptor")
        require(entry["direction"] in {"ltr", "rtl"}, f"{name}: invalid direction")
        require(entry["review"] in STATES and entry["science"] in STATES, f"{name}: unknown review state")
        require(entry["selection"] in {"existingShell", "candidate", "approved"}, f"{name}: invalid selection")
        require(entry["resource"] in {"installed", "debugDraft", "none"}, f"{name}: invalid resource status")
        require(type(entry["releaseReady"]) is bool, f"{name}: invalid release status")
        require(entry["cardinal"] is None or entry["cardinal"] in FORMS, f"{name}: invalid plural rule")
        require(entry["selection"] != "existingShell" or name in SHELL, f"{name}: ineligible legacy override")
        is_installed = entry["resource"] == "installed"
        if entry["selection"] == "existingShell":
            require(is_installed and entry["review"] in {"REVIEW_PENDING", "REVIEWED"}, f"{name}: invalid existing release status")
        if entry["selection"] == "approved":
            require(is_installed and entry["review"] == "REVIEWED" and entry.get("reviewEvidence", "").strip(),
                    f"{name}: unreviewed locale may not be enabled")
        if entry["science"] == "REVIEWED":
            require(entry.get("scienceEvidence", "").strip(), f"{name}: scientific review evidence is missing")
        require(is_installed == (entry["selection"] != "candidate"), f"{name}: published resource/selection mismatch")
        require(not entry["releaseReady"] or (is_installed and entry["review"] == entry["science"] == "REVIEWED"),
                f"{name}: release readiness lacks linguistic/scientific review")
        if is_installed:
            require(entry["cardinal"] in FORMS, f"{name}: installed locale has no plural rule")
            installed.append(name)
    require(set(SHELL) <= set(installed), "existing shell locales are required")
    return installed

def message_schema():
    schema = load(DATA / "MESSAGES.json")
    plain, plurals = schema["plain"], schema["plurals"]
    names = list(plain) + list(plurals)
    require(len(names) == len(set(names)), "message names overlap")
    require(all(re.fullmatch(r"[a-z][A-Za-z0-9]*", k) for k in names), "invalid Swift message names")
    raw = list(plain.values()) + [item["key"] for item in plurals.values()]
    require(len(raw) == len(set(raw)), "duplicate base resource keys")
    for item in plurals.values():
        require(item["arguments"] == ["count"], "count API expects a number argument")
    return plain, plurals

def expected_keys(plain, plurals, rule):
    return set(plain.values()) | {item["key"]+"."+form for item in plurals.values() for form in FORMS.get(rule, set())}

def check_values(values, plain, plurals):
    counts = {item["key"]: len(item["arguments"]) for item in plurals.values()}
    for key, value in values.items():
        require(isinstance(value, str) and value.strip(), f"{key}: empty or invalid value")
        require(all(ord(c) >= 32 or c in "\n\t" for c in value), f"{key}: control character")
        prefix = key.rsplit(".", 1)[0]
        if prefix in counts:
            placeholders(value, counts[prefix])
        elif key in plain.values():
            require(not re.search(r'%(?:\d+\$)?[@diufsc]', value), f"{key}: unexpected format argument")

def sw(value):
    return json.dumps(value, ensure_ascii=False)

def array(values):
    return "[" + ", ".join(sw(value) for value in values) + "]"

def build_swift(manifest, plain, plurals):
    lines = ["// Generated by scripts/audit_localization.py --write.", ""]
    for name, entries in (("MessageKey", plain), ("CountMessage", {k:v["key"] for k,v in plurals.items()})):
        lines.append(f"public enum {name}: String, CaseIterable, Sendable {{")
        for symbol, key in entries.items():
            lines.append(f"    case {symbol}" + (f" = {sw(key)}" if symbol != key else ""))
        lines += ["}", ""]
    lines += ["enum GeneratedLocales {", "    static let entries: [LocaleEntry] = ["]
    status = dict(MISSING="missing", DRAFT="draft", AUTOMATED_VALIDATED="automatedValidated",
                  REVIEW_PENDING="reviewPending", REVIEWED="reviewed")
    for e in manifest["locales"]:
        cardinal = "." + e['cardinal'] if e['cardinal'] else "nil"
        lines += [
            f"        LocaleEntry(id: {sw(e['id'])}, autonym: {sw(e['autonym'])}, script: {sw(e['script'])}, direction: .{e['direction']},",
            f"                    regions: {array(e['regions'])}, selection: .{e['selection']}, resource: .{e['resource']}, review: .{status[e['review']]},",
            f"                    aliases: {array(e['aliases'])}, cardinal: {cardinal}, fallback: {array(e['fallback'])},",
            f"                    science: .{status[e['science']]}, releaseReady: {str(e['releaseReady']).lower()}),"
        ]
    alias_text = ", ".join(f"{sw(k)}: {sw(v)}" for k,v in manifest["aliases"].items())
    lines += ["    ]", f"    static let aliases: [String: String] = [{alias_text}]", "}", ""]
    return "\n".join(lines)

def build_previews(drafts):
    lines = ["// Generated by scripts/audit_localization.py --write.", "#if DEBUG", "enum LocalizationPreviews {",
             "    static let tables: [String: [String: String]] = ["]
    for tag, values in drafts.items():
        lines += [f"        {sw(tag)}: ["]
        lines.extend(f"            {sw(key)}: {sw(value)}," for key,value in values.items())
        lines += ["        ],"]
    lines += ["    ]", "}", "#endif", ""]
    return "\n".join(lines)

def build_coverage(manifest, plain, plurals, actual, drafts):
    lines = ["# Translation coverage", "", "Generated by `python3 scripts/audit_localization.py --write`.",
             "",
             "Coverage counts a message only when its own locale supplies all required forms. Japanese fallback is excluded.",
             "The five existing shell languages remain selectable with mechanical checks and external linguistic review pending.",
             "Drafts are AI-assisted and available only to explicit Debug preview launches. Scientific text is tracked separately.",
             "",
             "| Locale | Autonym | Shell keys | Resource | Mechanical | Editorial | Science | Product release |",
             "|---|---|---:|---|---|---|---|---|"]
    total=len(plain)+len(plurals)+len(SYSTEM_KEYS)
    for e in manifest["locales"]:
        tag=e["id"]
        table = actual.get(tag, drafts.get(tag, {}))
        complete=len(set(table) & set(plain.values()))
        for item in plurals.values():
            forms=FORMS.get(e["cardinal"], set())
            if forms and all(item["key"]+"."+form in table for form in forms):
                complete+=1
        if tag in actual:
            complete+=len(SYSTEM_KEYS)
        coverage=f"{complete}/{total} ({complete * 100 / total:.1f}%)"
        mechanical="AUTOMATED_VALIDATED" if e["resource"]!="none" else "MISSING"
        lines.append(f"| {tag} | {e['autonym']} | {coverage} | {e['resource']} | {mechanical} | {e['review']} | {e['science']} | {'READY' if e['releaseReady'] else 'PENDING'} |")
    return "\n".join(lines)+"\n"

def built_strings(path):
    raw = subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(path)])
    return plistlib.loads(raw)

def validate_bundle(bundle, installed, actual, info):
    release = {p.stem for p in bundle.glob("*.lproj") if (p/"Localizable.strings").is_file()}
    require(release == set(installed), "Release lproj list differs from manifest")
    for tag in installed:
        folder = bundle / (tag+".lproj")
        require(built_strings(folder/"Localizable.strings") == actual[tag], f"{tag}: compiled translations differ")
        require(built_strings(folder/"InfoPlist.strings") == info[tag], f"{tag}: compiled system strings differ")
    require(not (bundle/"SHELL_DRAFTS.json").exists(), "Release includes draft source")

def audit(args):
    manifest = load(DATA/"LOCALE_MANIFEST.json")
    installed = validate_manifest(manifest)
    plain, plurals = message_schema()
    actual, info = {}, {}
    drafts = load(DATA/"SHELL_DRAFTS.json")
    require(set(installed) == {p.stem for p in RUNTIME.glob("*.lproj")}, "installed locales and source .lproj folders differ")
    require(set(drafts) == {e["id"] for e in manifest["locales"] if e["resource"]=="debugDraft"}, "draft registry differs from files")
    if not args.write:
        app_source = "\n".join(read_text(p) for p in APP.rglob("*.swift") if p != PREVIEWS)
        referenced = set(re.findall(
            r"\b(?:text|count|shortcut|input|directionValue|labeledValue|adjustment)\(\s*(?:key:\s*)?\.(\w+)",
            app_source))
        for typed_mapping in (RUNTIME / "AppLanguage.swift", APP / "DesignSystem/DesignTheme.swift",
                              APP / "Sensors/DirectionControls.swift", APP / "Sky/SkyMapScreen.swift",
                              APP / "Search/CelestialSearchScreen.swift"):
            referenced.update(re.findall(r"case\s+\.\w+:\s*\.(\w+)", read_text(typed_mapping)))
        referenced.update(re.findall(r"\.(search[A-Z]\w*)", app_source))
        for key in [*plain, *plurals]:
            require(key in referenced, f"{key}: unused message key")
    for e in manifest["locales"]:
        tag=e["id"]
        expected=expected_keys(plain, plurals, e["cardinal"])
        if tag in installed:
            actual[tag]=strings(RUNTIME/(tag+".lproj")/"Localizable.strings")
            info[tag]=strings(RUNTIME/(tag+".lproj")/"InfoPlist.strings")
            require(set(info[tag]) == SYSTEM_KEYS, f"{tag}: incomplete InfoPlist strings")
            check_values(info[tag], plain, plurals)
            require(set(actual[tag]) == expected, f"{tag}: missing {expected-set(actual[tag])}; extra {set(actual[tag])-expected}")
            check_values(actual[tag], plain, plurals)
        if tag in drafts:
            require(drafts[tag] and set(drafts[tag]) <= expected, f"{tag}: unknown or empty draft keys")
            check_values(drafts[tag], plain, plurals)
    project=read_text(ROOT/"StarryObservation.xcodeproj/project.pbxproj")
    known=re.search(r'knownRegions = \(([^)]*)\);',project)
    require(known and {s.strip().strip('"') for s in known.group(1).split(',')}-{ "Base" } == set(installed),
            "Xcode knownRegions differ from installed locales")
    for path, content in ((GENERATED, build_swift(manifest, plain, plurals)), (PREVIEWS, build_previews(drafts)),
                          (COVERAGE, build_coverage(manifest, plain, plurals, actual, drafts))):
        if args.write:
            path.write_text(content, encoding="utf-8")
        else:
            require(read_text(path) == content, f"{path.name}: run scripts/audit_localization.py --write")
    if args.bundle:
        validate_bundle(args.bundle, installed, actual, info)
    print(f"PASS: {len(manifest['locales'])} registry locales, {len(installed)} installed, {len(drafts)} Debug drafts and translation audit")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--bundle", type=Path)
    try:
        audit(parser.parse_args())
    except (OSError, ValueError, KeyError, TypeError, plistlib.InvalidFileException, subprocess.CalledProcessError) as error:
        sys.exit(f"Localization audit failed: {error}")
