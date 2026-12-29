"""Host-independent tests of CI result parsing and fixture rejection."""

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import check_ios_client as ios
import check_macro_fixtures as macros


class IOSClientChecks(unittest.TestCase):
    def setUp(self):
        self.inventory = {"devices": {
            "com.apple.CoreSimulator.SimRuntime.iOS-16-4": [
                {"name": "iPhone 14", "udid": "D", "isAvailable": True},
            ],
            "com.apple.CoreSimulator.SimRuntime.iOS-26-0": [
                {"name": "iPhone 16", "udid": "A", "isAvailable": True, "state": "Booted"},
                {"name": "iPad Air", "udid": "I", "isAvailable": True},
            ],
            "com.apple.CoreSimulator.SimRuntime.iOS-26-1": [
                {"name": "iPhone 17", "udid": "B", "isAvailable": True},
                {"name": "iPhone 17 Pro", "udid": "C", "isAvailable": False},
            ],
        }}
        self.summary = {"result": "Passed", "passedTests": 3, "skippedTests": 0, "failedTests": 0}
        self.cases = [{"name": name + "()", "nodeType": "Test Case", "result": "Passed"}
                      for name in sorted(ios.SCENARIOS)]
        self.tree = {"testNodes": [{"children": [{"children": self.cases}]}]}

    def test_selects_latest_compatible_phone_or_explicit_udid(self):
        self.assertEqual(ios.choose_phone(self.inventory), "B")
        self.assertEqual(ios.choose_phone(self.inventory, "A"), "A")
        for invalid in ("C", "D", "I", "unavailable"):
            with self.assertRaises(ValueError):
                ios.choose_phone(self.inventory, invalid)

    def test_requires_all_named_scenarios(self):
        ios.validate_results(self.summary, self.tree)
        self.cases[0]["name"] = "unrelatedTest()"
        with self.assertRaises(ValueError):
            ios.validate_results(self.summary, self.tree)

    def test_fails_on_empty_or_partial_success(self):
        for key, value in (("result", "Failed"), ("passedTests", 0), ("failedTests", 1), ("skippedTests", 1)):
            with self.assertRaises(ValueError):
                ios.validate_results(dict(self.summary, **{key: value}), self.tree)

    def test_rejects_a_skipped_scenario_even_if_another_test_passes(self):
        self.cases[0]["result"] = "Skipped"
        with self.assertRaises(ValueError):
            ios.validate_results(self.summary, self.tree)


class DiagnosticChecks(unittest.TestCase):
    def test_finds_matching_swiftpm_and_xcode_products(self):
        for directory, executable in (("Modules", "DufapMacros-tool"), (".", "DufapMacros")):
            with self.subTest(layout=directory), tempfile.TemporaryDirectory() as temp:
                products = Path(temp)
                modules = products / directory
                modules.mkdir(exist_ok=True)
                (modules / "Dufap.swiftmodule").mkdir()
                with self.assertRaises(RuntimeError):
                    macros.locate_products(products)
                plugin = products / executable
                plugin.touch(mode=0o700)
                self.assertEqual(macros.locate_products(products), (modules, plugin))

    def test_a_compiler_crash_or_wrong_diagnostic_cannot_satisfy_a_fixture(self):
        with tempfile.TemporaryDirectory() as temp:
            fixture = Path(temp) / "Invalid.swift"
            fixture.write_text("// expected-error: missing state\nlet value = 1\n")
            def matches(status=1, line=2, message="missing state"):
                result = subprocess.CompletedProcess([], status, stdout=f"{fixture}:{line}:4: error: {message}")
                return macros.matches_failure(fixture, result)
            self.assertTrue(matches())
            self.assertFalse(matches(status=0))
            self.assertFalse(matches(status=-6))
            self.assertFalse(matches(message="wrong error"))
            self.assertFalse(matches(line=1))

    def test_driver_error_after_expected_diagnostic_still_fails(self):
        fixture = macros.FIXTURES / "Fail" / "ImmutableState.swift"
        line, _ = macros.expectation(fixture)
        diagnostic = f"{fixture}:{line}:5: error: requires a stored state property"
        self.assertTrue(macros.matches_failure(fixture, subprocess.CompletedProcess([], 1, stdout=diagnostic)))
        for crash in ("compile command failed due to signal 6", "Stack dump:", "plugin crashed"):
            with self.subTest(crash=crash):
                result = subprocess.CompletedProcess([], 1, stdout=diagnostic + "\n" + crash)
                self.assertFalse(macros.matches_failure(fixture, result))

    def test_every_negative_fixture_has_one_diagnostic_target(self):
        cases = list((macros.FIXTURES / "Fail").glob("*.swift"))
        self.assertTrue(cases)
        for source in cases:
            with self.subTest(source=source.name):
                macros.expectation(source)


if __name__ == "__main__":
    unittest.main()
