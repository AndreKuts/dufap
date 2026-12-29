#!/usr/bin/env python3
"""Run the public iOS client and require all three UI scenarios in a fresh result bundle."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "Fixtures/iOS/DufapClient.xcodeproj"
SCENARIOS = {
    "testEditingAndReplacingRoutePreservesParentState",
    "testLateRefreshCannotOverwriteNewerResult",
    "testLeavingDetailCancelsPendingRefresh",
}


def choose_phone(inventory, requested=None):
    choices = []
    for runtime, devices in inventory.get("devices", {}).items():
        match = re.search(r"\.iOS-(\d+(?:-\d+)*)$", runtime)
        if not match:
            continue
        version = tuple(map(int, match[1].split("-")))
        for device in devices:
            if version[0] < 17 or not device.get("isAvailable") or not device.get("udid"):
                continue
            name = device.get("name", "")
            if not name.startswith("iPhone") or (requested and device["udid"] != requested):
                continue
            choices.append((version, device.get("state") == "Booted", name, device["udid"]))
    if not choices:
        raise ValueError("Select an available iPhone simulator with iOS 17 or later.")
    return max(choices)[-1]


def validate_results(summary, tests):
    if (summary.get("result") != "Passed" or summary.get("failedTests") != 0
            or summary.get("passedTests", 0) < len(SCENARIOS) or summary.get("skippedTests", 0)):
        raise ValueError("The iOS suite failed, was skipped, or ran too few tests.")
    passed = set()
    pending = list(tests.get("testNodes", []))
    while pending:
        node = pending.pop()
        pending.extend(node.get("children", []))
        if node.get("nodeType") == "Test Case" and node.get("result") == "Passed":
            passed.add(node["name"].split("(")[0].split("/")[-1])
    missing = SCENARIOS - passed
    if missing:
        raise ValueError("Missing successful scenarios: " + ", ".join(sorted(missing)))


def output(*command):
    return subprocess.check_output(command, cwd=ROOT, text=True)


def run(directory, requested):
    directory.mkdir(exist_ok=True, parents=True)
    bundle = directory / "Client.xcresult"
    if bundle.exists():
        raise ValueError(f"Choose a new results directory. {bundle} already exists.")
    inventory = json.loads(output("xcrun", "simctl", "list", "devices", "available", "-j"))
    device = choose_phone(inventory, requested)
    metadata = {
        "xcode": output("xcodebuild", "-version").strip(),
        "swift": output("xcrun", "swift", "--version").strip(),
        "sdk": output("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version").strip(),
        "simulator": device,
        "revision": os.environ.get("GITHUB_SHA"),
    }
    print(metadata, flush=True)
    (directory / "toolchain.json").write_text(json.dumps(metadata, indent=2) + "\n")
    with tempfile.TemporaryDirectory(prefix="dufap-ios-") as derived:
        command = [
            "xcodebuild", "-project", str(PROJECT), "-scheme", "DufapClient",
            "-configuration", "Debug", "-destination", f"platform=iOS Simulator,id={device}",
            "-derivedDataPath", derived,
        ]
        status = subprocess.run(command + [
            "test", "-parallel-testing-enabled", "NO", "-resultBundlePath", str(bundle),
            "-only-testing:DufapClientUITests/DufapClientUITests",
        ], cwd=ROOT)
        if bundle.exists():
            reports = {}
            for kind in ("summary", "tests"):
                raw = output("xcrun", "xcresulttool", "get", "test-results", kind, "--path", str(bundle))
                (directory / f"{kind}.json").write_text(raw)
                reports[kind] = json.loads(raw)
        status.check_returncode()
        if not bundle.exists():
            raise ValueError("Xcode completed without producing the test result bundle.")
        validate_results(reports["summary"], reports["tests"])
        print("All three UI tests passed. Building the Swift 5 client with MainActor isolation.", flush=True)
        subprocess.run(command + [
            "build", "DUFAP_CLIENT_SWIFT_VERSION=5.0", "DUFAP_CLIENT_ISOLATION=MainActor",
        ], cwd=ROOT, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", type=Path, help="Fresh directory for the xcresult bundle and JSON")
    parser.add_argument("--device", help="Optional iPhone simulator UDID")
    args = parser.parse_args()
    if sys.platform != "darwin":
        raise RuntimeError("This check requires macOS and Xcode.")
    directory = args.results or Path(tempfile.mkdtemp(prefix="dufap-results-"))
    print(f"Results will be in {directory.resolve()}", flush=True)
    run(directory.resolve(), args.device)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(f"iOS client check failed. {error}")
