# SwiftUI screen benchmark

The [benchmark](Sources/ScreenBench/ScreenBench.swift) measures updates and rendering for the same SwiftUI screen. Both variants use a main-actor `ObservableObject`, one published state and one Combine subscriber. The plain MVVM variant imports neither Dufap nor SwiftSyntax. The Dufap variant uses `@Action`, `@ViewModel` and `AnyViewModel` without plugins.

## Dispatch and build comparison

This comparison uses the same Xcode 27.3 toolchain (Apple Swift 6.4.4), Apple silicon, SwiftSyntax 602.0.0 and Release screen on both sides. The baseline is a copy of the working tree immediately before the optimization. Do not compare absolute times to the development toolchain in the older table below.

| Metric                                        |    Before |     After |
| --------------------------------------------- | --------: | --------: |
| State update and notification, median         |  2,811 ns |    522 ns |
| Update and bitmap render, p50                 |    933 us |    925 us |
| Update and bitmap render, p95                 |    994 us |  1,063 us |
| Peak RSS, median                              | 47.08 MiB | 47.08 MiB |
| Fresh client Release build                    |  135.70 s |  132.13 s |
| Fresh Debug build and tests, library and demo |   29.04 s |   17.74 s |

The wrapper now resolves its Combine publisher once on subscription instead of looking it up on every change. The state-update path was 5.4 times faster in this workload. This is not a 5.4x improvement in SwiftUI rendering. The render median changed little and p95 was higher. The five p95 samples were 994, 1045, 959, 988, 1022 us before and 1063, 982, 1029, 1337, 1064 us after.

Build figures are single wall-clock samples, with dependencies cached. The change in client build time is too small to establish a speedup. Both builds compile SwiftSyntax from source. The test workflow previously ran two SwiftPM commands (16.47 and 12.57 s) and rebuilt the macro dependencies even with the same scratch path. One root command now builds the demo screens and tests alongside the library. This does not build the standalone app entry point. Use `swift build --package-path Demo` to verify the executable separately.

Run from each checkout using a new scratch path per checkout. The original measurements used the deprecated `--skip-update` switch and a warm dependency cache.

```sh
/usr/bin/time -p xcrun --toolchain com.apple.dt.toolchain.Xcode swift test --scratch-path .build/check
BENCH_DUFAP=1 /usr/bin/time -l xcrun --toolchain com.apple.dt.toolchain.Xcode swift build --package-path Benchmarks --scratch-path .build/screen -c release
/usr/bin/time -l .build/screen/out/Products/Release/ScreenBench
```

## SwiftSyntax compatibility and build cache

These are single local Debug measurements on Apple silicon, Xcode 27.3 (Apple Swift 6.4.4), before the minimum macOS version changed from 12 to 13. The baseline is the working tree immediately before widening the SwiftSyntax range. Each run used a new scratch directory, a cached dependency repository and a verified lockfile, followed by an unchanged run in the same directory. Build times come from SwiftPM; total times include checkout and tests but exclude version selection.

| SwiftSyntax    | Fresh build | Fresh total | Repeat build | Repeat total | Tests passed |
| -------------- | ----------: | ----------: | -----------: | -----------: | -----------: |
| 602.0.0 before |     13.10 s |     16.56 s |       0.51 s |       3.09 s |        59/59 |
| 602.0.0        |     13.07 s |     16.65 s |       0.50 s |       3.03 s |        59/59 |
| 603.0.2        |     13.54 s |     17.36 s |       0.51 s |       3.11 s |        59/59 |
| 604.0.0        |     13.64 s |     17.18 s |       0.54 s |       3.19 s |        59/59 |

SwiftPM compiled SwiftSyntax from source in all four fresh builds. Requesting prebuilts explicitly did not measurably improve the 602 build. The wider range lets clients share a compatible SwiftSyntax version with other packages.

With the previous macOS 12 deployment target, Swift 6.3.1 and the macOS 26.5 SDK produced three linker warnings while building `DufapMacros-tool`. The Swift runtime libraries required macOS 13. The warnings concerned the build-time macro executable, not a client app.

After raising the deployment target to macOS 13, clean Debug builds passed all 59 tests without linker warnings for each SwiftSyntax version in the table on both Swift 6.3.1 (macOS 26.5 SDK) and Apple Swift 6.4.4 (Xcode 27.3). Swift 6.2 is configured in CI but was not tested locally.

The local Swift 6.4-dev snapshot also passed all 59 tests with SwiftSyntax 602.0.0. It reported a separate build setting warning about SwiftSyntax's macOS 10.15 deployment target. Neither release toolchain reported that warning.

To simulate a CI cache hit on 603.0.2, we restored an archive of `.build` (including the selected lockfile) at the same path with freshly copied project sources. SwiftPM rebuilt project targets but did not recompile SwiftSyntax. Build time was 3.98 s and the test command took 6.80 s. Local archive extraction took another 3.17 s. This is not a GitHub Actions timing and excludes network transfer.

To reproduce in a disposable checkout, choose a matrix version and run the last command twice. For the baseline use the old manifest and omit the explicit prebuilt flag.

```sh
SYNTAX=603.0.2
swift package --enable-experimental-prebuilts resolve
swift package --enable-experimental-prebuilts resolve swift-syntax --version "$SYNTAX"
/usr/bin/time -p swift test --disable-automatic-resolution --enable-experimental-prebuilts --scratch-path ".build/check-$SYNTAX"
```

## Earlier MVVM comparison (before optimization)

Both variants used Release builds on Apple silicon with Swift 6.4-dev and Xcode 27.3.

| Metric                                       | Plain MVVM |     Dufap |
| -------------------------------------------- | ---------: | --------: |
| State update including notification (median) |     306 ns |  2,797 ns |
| Update and bitmap render (p50)               |     933 us |    944 us |
| Update and bitmap render (p95)               |   1,042 us |  1,073 us |
| Peak resident memory for the process         |  47.19 MiB | 47.03 MiB |
| Fresh Release build (wall clock)             |    16.64 s |  292.83 s |
| No-change Release build (wall clock)         |     0.70 s |    1.72 s |

For runtime metrics the table takes the median of five processes per variant, alternating the order. State updates use one warm-up round and seven rounds of 50,000 changes, with a notification count assertion. Rendering uses `NSHostingView`, a borderless window and a 340 x 320 point view with eight rows. After 20 warm-ups, the benchmark verifies that changing the text changes bitmap pixels and restoring it restores the original pixels. Each of 300 samples includes a state change, layout and synchronous bitmap drawing. This is not GPU frame time, visible FPS or a device measurement. RSS includes AppKit and the Swift runtime, not just model allocations.

Before optimization, dispatch cost about 2.5 extra microseconds per edit. No meaningful memory advantage is evident. The dominant cold-build cost is compiling SwiftSyntax. Each build measurement is one sample using separate fresh build directories and cached dependency checkouts, not a network download. The Dufap build overlapped part of a demo build. These times are indicative, not a controlled estimate of incremental editing or of an app already using SwiftSyntax.

## Reproduce

Run from the repository root in a logged-in macOS desktop session. Choose new scratch directories to measure fresh builds. Repeat each build unchanged for the no-op cost. Measure the launched binary, not `swift run`, for memory. The toolchain may print a different products directory; use `--show-bin-path` if necessary.

```sh
BENCH_DUFAP=0 /usr/bin/time -l swift build --package-path Benchmarks --scratch-path .build/mvvm -c release
BENCH_DUFAP=1 /usr/bin/time -l swift build --package-path Benchmarks --scratch-path .build/dufap -c release
/usr/bin/time -l .build/mvvm/out/Products/Release/ScreenBench
/usr/bin/time -l .build/dufap/out/Products/Release/ScreenBench
```

The original build commands also used `--skip-update` to avoid refreshing cached repositories. This flag is deprecated. Switch back to the Dufap variant after building the baseline to restore the dependency lockfile.
