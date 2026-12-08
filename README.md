# Clean Mac

A native macOS utility built with Swift and SwiftUI for managing startup items, background services, and application leftovers.

## Requirements

* **macOS:** 13.0 (Ventura) or later
* **Architecture:** Universal (`arm64` and `x86_64`)

## Installation & Opening on macOS

1. Download the `CleanMac-v*-universal.zip` archive from the [Releases](../../releases) page and extract **Clean Mac.app**.
2. Move **Clean Mac.app** to `/Applications`.

### Opening an Unsigned App (No Apple Developer Signature)

Because this build is not signed with an Apple Developer certificate, macOS Gatekeeper may block it on first launch:

* **Right-click / Control-click:** Right-click (or Control-click) **Clean Mac.app** in Finder, choose **Open**, and click **Open** in the confirmation dialog.
* **System Settings:** If macOS blocks the app, open **System Settings -> Privacy & Security**, scroll down to the security notice for **Clean Mac**, and click **Open Anyway**.
* **Terminal:** Remove the quarantine attribute before launching if needed:

```bash
xattr -dr com.apple.quarantine "/Applications/Clean Mac.app"
```

## Features

### Cleaner:

- Scan and clean temporary, cache, and junk files to free up disk space.

- Review scan results and remove selected items safely.

### Startup Manager:

- View and manage Login Items, LaunchAgents, and LaunchDaemons.

- Scan embedded background helpers inside app bundles (Contents/Library/LoginItems and Contents/Library/LaunchAgents).

- Group related background services and helpers by parent application or vendor with parent app icons and missing-path warnings.

- Prompt for administrator privileges (with administrator privileges) when modifying or removing protected plist files, disable direct deletion for embedded bundle helpers, and ask for confirmation before removing services.

### Uninstaller:

- Inspect installed applications and leftover files across ~/Library without auto-selecting an app on screen open.

- Review and move selected items to the Trash.

### Localization: Supports English, Russian, and Ukrainian.

## Building from Source
Open Clean Mac.xcodeproj in Xcode on macOS 13+ and build the Clean Mac scheme.
