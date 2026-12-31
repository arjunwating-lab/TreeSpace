# SpaceMap

Shows what takes up space on an iPhone or iPad. SwiftUI, iOS 17 or later, no third-party code, nothing leaves the device.

## Run it

You need a Mac with Xcode 16 or later.

1. Open `SpaceMap.xcodeproj`.
2. Select the SpaceMap target, then Signing & Capabilities. Pick your team and change the bundle identifier from `com.example.spacemap` to your own.
3. Choose your iPhone and press Run. The simulator works too, but has few files in it.

## Build without a Mac

Upload everything in this folder, including `.github`, to the top level of a GitHub repository. The "Build iPhone app" action makes an unsigned `SpaceMap.ipa`, under Artifacts on the run's page. Sign and install it from Windows with a tool such as Sideloadly.

## What it can scan

- Folders you pick from Files, including iCloud Drive and other file apps. Each folder is remembered.
- The photo library, grouped by kind and year.
- Total and free storage for the device.

iOS blocks apps from reading other apps' private data and system files. Per-app sizes are only in Settings > General > iPhone Storage.

## Good to know

- "On device" counts space used here, so a file that is only in iCloud shows as zero. "File size" counts its full size.
- Deleting from a folder is permanent. Deleted photos go to Recently Deleted and free up space once that is emptied.
- Apple has no public way to read a photo's size. `PhotoScanner.swift` reads PhotoKit's `fileSize` value by key, which App Review could question.

## Code

- `Core`: scanning, treemap layout, totals and CSV. No UI.
- `Services`: photo library, saved folders and the scan session.
- `Views`: the screens.
