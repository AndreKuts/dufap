# Dufap iOS client

Open `DufapClient.xcodeproj` and select the shared `DufapClient` scheme in Xcode 26 or later. The app targets iOS 16 and imports the public product from the package two directories above this fixture. Run the UI tests on an iPhone simulator with iOS 17 or later.

Run all three UI tests and the second client build from the repository root.

```sh
python3 scripts/check_ios_client.py
```

The app uses Swift 6 by default. Set `DUFAP_CLIENT_ISOLATION=MainActor` or `DUFAP_CLIENT_SWIFT_VERSION=5.0` to vary the app build without changing the Swift package or the UI test target.

## Manual checks

Start each scenario with a fresh launch.

1. Type a draft. Open item 1, replace it with item 2 and close it. The parent retains the draft.
2. Open an item and start A. Once Reply A appears, start B. Reply to B first, then A. The app shows Result B and Discarded A.
3. Start A in an item. Wait for Reply A and close the item. The parent shows Result none and Discarded A. Reopen the item to confirm that A is available again.

A reply button appears only after its handler has suspended. The simulated service deliberately waits for a reply even after task cancellation. Changing or removing the route cancels the active request and releases all pending replies.
