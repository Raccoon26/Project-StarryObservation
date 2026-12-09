"""Failure cases for the portable source localization audit."""
import copy
import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location(
    "audit_localization", Path(__file__).resolve().parents[2] / "scripts/audit_localization.py"
)
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)


class LocalizationAuditTests(unittest.TestCase):
    def read_strings(self, raw):
        with tempfile.TemporaryDirectory() as folder:
            source = Path(folder) / "Localizable.strings"
            source.write_bytes(raw)
            return audit.strings(source)

    def test_duplicate_apple_pairs_and_json_keys_are_rejected(self):
        with self.assertRaisesRegex(ValueError, "duplicate key home"):
            self.read_strings(b'"home" = "Home";\n/* duplicate */ "home" = "Other";')
        with self.assertRaisesRegex(ValueError, "duplicate key ja"):
            audit.unique_pairs([("ja", 1), ("ja", 2)])

    def test_invalid_encoding_and_trailing_garbage_fail(self):
        with self.assertRaises(UnicodeError):
            self.read_strings(b'"test" = "\xff";')
        with self.assertRaisesRegex(ValueError, "malformed strings"):
            self.read_strings(b'"test" = "A"; missing')

    def test_blank_values_fail(self):
        with self.assertRaisesRegex(ValueError, "empty"):
            audit.check_values({"home": " \n "}, {"home": "home"}, {})

    def test_wrong_placeholder_type_position_and_count_fail(self):
        audit.placeholders("%2$@ %1$@ %%", 2)
        for invalid in ("%1$d", "%1$@", "%1$@ %3$@", "%n", "%0$@ %1$@"):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                audit.placeholders(invalid, 2)

    def test_fallback_cycles_fail(self):
        manifest = copy.deepcopy(audit.load(audit.DATA / "LOCALE_MANIFEST.json"))
        english = next(item for item in manifest["locales"] if item["id"] == "en")
        korean = next(item for item in manifest["locales"] if item["id"] == "ko")
        english["fallback"] = ["ko"]
        korean["fallback"] = ["en"]
        with self.assertRaisesRegex(ValueError, "fallback cycle"):
            audit.validate_manifest(manifest)

    def test_draft_cannot_become_enabled_without_review(self):
        manifest = audit.load(audit.DATA / "LOCALE_MANIFEST.json")
        target = next(item for item in manifest["locales"] if item["id"] == "ar")
        target.update(selection="approved", resource="installed")
        with self.assertRaisesRegex(ValueError, "unreviewed"):
            audit.validate_manifest(manifest)

    def test_plural_forms_are_locale_specific(self):
        _, plurals = audit.message_schema()
        expected = audit.expected_keys({}, plurals, "arabic")
        self.assertEqual(expected, {"language.matches." + form for form in ("zero", "one", "two", "few", "many", "other")})
        self.assertEqual(audit.expected_keys({}, plurals, "other"), {"language.matches.other"})
