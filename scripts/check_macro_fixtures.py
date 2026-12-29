#!/usr/bin/env python3
"""Type-check clients against a prebuilt SwiftPM library and macro executable."""

import argparse
import os
from pathlib import Path
import platform
import re
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "Fixtures" / "Macros"
LEGACY_CHECKS = {"ModelAlias", "ScreenState", "ScreenAction"}
MARKER = "// expected-error: "


def expectation(source):
    lines = source.read_text(encoding="utf-8").splitlines()
    markers = [(i + 2, line.strip()[len(MARKER):]) for i, line in enumerate(lines)
               if line.strip().startswith(MARKER)]
    if len(markers) != 1:
        raise ValueError(f"Expected one diagnostic marker in {source}")
    number, expression = markers[0]
    if number > len(lines) or not lines[number - 1].strip() or not expression:
        raise ValueError(f"Missing diagnostic or target in {source}")
    return number, re.compile(expression)


def matches_failure(source, result):
    line, pattern = expectation(source)
    if result.returncode != 1:
        return False
    # The driver can return 1 after a frontend crash that followed an expected diagnostic.
    if re.search(r"failed due to signal|^Stack dump:|plugin crashed|^Please submit a bug report",
                 result.stdout, re.IGNORECASE | re.MULTILINE):
        return False
    # Match an actual compiler diagnostic. A quoted source line or a crash is insufficient.
    diagnostic = re.compile(rf"^{re.escape(str(source))}:{line}:\d+: error: (.*)$", re.MULTILINE)
    return any(pattern.search(message) for message in diagnostic.findall(result.stdout))


def locate_products(products):
    # SwiftPM and the Xcode build system use different module and plugin paths.
    for modules, plugin in ((products / "Modules", products / "DufapMacros-tool"),
                            (products, products / "DufapMacros")):
        if (modules / "Dufap.swiftmodule").exists() and plugin.is_file() and os.access(plugin, os.X_OK):
            return modules, plugin
    raise RuntimeError(f"Missing Dufap module or macro executable in {products}. "
                       "Run swift test with the same configuration first.")


def compile_clients(configuration, products, positive_only):
    modules, plugin = locate_products(products)

    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    command = [
        "xcrun", "swiftc", "-parse-as-library",
        "-sdk", sdk, "-target", f"{platform.machine()}-apple-macosx13.0",
        "-package-name", "MacroFixturePackage", "-diagnostic-style", "llvm",
        "-no-color-diagnostics", "-I", str(modules),
        "-Xfrontend", "-load-plugin-executable", "-Xfrontend", f"{plugin}#DufapMacros",
    ]
    command.extend(["-D", "DEBUG", "-Onone"] if configuration == "debug" else ["-O"])

    with tempfile.TemporaryDirectory(prefix="dufap-macros-") as temp:
        if not positive_only:
            # Conformance isolation diagnostics can appear after type checking.
            for version in ("5", "6"):
                subprocess.run(command + [
                    "-swift-version", version, "-default-isolation", "MainActor", "-warnings-as-errors",
                    "-c", str(ROOT / "Fixtures/iOS/App/ClientModel.swift"), "-o", str(Path(temp) / "ClientModel.o"),
                ], check=True)
                print(f"PASS ClientModel.swift with Swift {version} and default MainActor isolation", flush=True)

        command.extend(["-swift-version", "6"])
        feature = Path(temp) / "MacroFeature.swiftmodule"
        subprocess.run(command + [
            "-warnings-as-errors", "-emit-module", "-module-name", "MacroFeature",
            "-emit-module-path", str(feature), str(FIXTURES / "Feature.swift"),
        ], check=True)
        command.extend(["-I", temp, "-typecheck", "-module-name", "FixtureConsumer"])
        positive = sorted((FIXTURES / "Pass").glob("*.swift"))
        negative = sorted((FIXTURES / "Fail").glob("*.swift"))
        if not positive or not negative:
            raise RuntimeError("Missing fixture files.")

        for source in positive:
            subprocess.run(command + ["-warnings-as-errors", str(source)], check=True)
            print(f"PASS {source.name}", flush=True)

        # Check the spelling of the applied Fix-It independently of the expansion snapshot.
        immutable = (FIXTURES / "Fail" / "ImmutableState.swift").read_text(encoding="utf-8")
        if immutable.count("let state =") != 1:
            raise RuntimeError("ImmutableState.swift no longer has one immutable state declaration.")
        fixed = Path(temp) / "MutableState.swift"
        fixed.write_text(immutable.replace("let state =", "var state ="), encoding="utf-8")
        subprocess.run(command + ["-warnings-as-errors", str(fixed)], check=True)
        print("PASS MutableState.swift", flush=True)
        if positive_only:
            return

        failures = []
        for source in negative:
            files = [str(source)]
            if source.stem in LEGACY_CHECKS:
                files.append(str(FIXTURES / "Pass" / "LegacyAliases.swift"))
            result = subprocess.run(
                command + files, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT
            )
            if matches_failure(source, result):
                print(f"PASS {source.name} produced its expected diagnostic", flush=True)
            else:
                failures.append(source.name)
                print(f"FAIL {source.name} (exit {result.returncode})\n{result.stdout}", file=sys.stderr)
        if failures:
            raise RuntimeError(f"Unexpected diagnostics or success in {', '.join(failures)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--configuration", choices=["debug", "release"], default="debug")
    parser.add_argument("--bin-path", type=Path, help="Prebuilt SwiftPM products, e.g. from a 4.0.0 checkout")
    parser.add_argument("--positive-only", action="store_true", help="Check source compatibility only")
    args = parser.parse_args()

    if sys.platform != "darwin":
        raise RuntimeError("The macro fixtures require macOS with Xcode 26 or later.")
    products = args.bin_path
    if products is None:
        output = subprocess.check_output(
            ["swift", "build", "-c", args.configuration, "--show-bin-path"], cwd=ROOT, text=True
        )
        products = Path(output.strip())
    compile_clients(args.configuration, products.resolve(), args.positive_only)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, re.error, subprocess.CalledProcessError) as error:
        sys.exit(f"Macro fixture check failed. {error}")
