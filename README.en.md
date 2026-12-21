# macOS UpdateBlocker

[简体中文](README.md) | English

Native macOS 26+ SwiftUI utility for disabling automatic system updates and blocking update hosts without a background daemon.

## Features

- **On-Demand & Offline**: No background daemon, no built-in updater, and no outbound network requests. Closing the window quits the app. Changes are staged locally and applied together under one administrator prompt.
- **Update Preferences**: Manages `/Library/Preferences/com.apple.SoftwareUpdate.plist` (`AutomaticCheckEnabled`, `AutomaticDownload`, `AutomaticallyInstallMacOSUpdates`, `ConfigDataInstall`, `CriticalUpdateInstall`) and `/Library/Preferences/com.apple.commerce.plist` (`AutoUpdate`), synced via `cfprefsd` with MDM-forced key indicators. Keeps XProtect and security responses enabled by default.
- **`/etc/hosts` Blocking**: Preset domain groups (Update Catalog/CDN, Pallas/GDMF discovery, opt-in MobileAsset) plus validated custom domains. Writes entries into an isolated marker block (`0.0.0.0` and `::0`) without touching existing entries, saves an initial backup before first edit, and flushes DNS cache (`dscacheutil` / `mDNSResponder`).
- **Badge & Cache**:
  - Clears the System Settings Dock badge (`AttentionPrefBundleIDs`) and restarts Dock (tries native `CFPreferences` first; falls back to one-time admin authorization if protected by App Data TCC).
  - Clears cached `RecommendedUpdates` records and restarts `softwareupdated`.
  - Read-only inspection of SIP-protected (`restricted`) system caches (`/System/Library/AssetsV2/com_apple_MobileAsset_MacSoftwareUpdate` and `/Library/Updates`).
  - Scans `/Applications` for downloaded macOS installers (`Install macOS*.app` / `com.apple.InstallAssistant.*`), reveals in Finder, or moves to Trash with confirmation.
- **Deferral Profiles (`.mobileconfig`)**: Checks MDM enrollment status and exports `com.apple.applicationaccess` (0–90 day major/minor deferral) and optional `com.apple.SoftwareUpdate` restriction payloads.
- **Localization**: Simplified Chinese (`zh-Hans`) and English (`en`).

## Requirements

- macOS 26.0+
- Xcode 26+ (Swift 6)

## Build & Test

```bash
# Debug build & unit tests
xcodebuild -project macOSUpdateBlocker.xcodeproj -scheme macOSUpdateBlocker -configuration Debug build-for-testing
xcodebuild -project macOSUpdateBlocker.xcodeproj -scheme macOSUpdateBlocker -configuration Debug test-without-building

# Universal Release build (Apple Silicon + Intel)
xcodebuild -project macOSUpdateBlocker.xcodeproj -scheme macOSUpdateBlocker -configuration Release -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
```

## Signing

The project uses manual ad-hoc signing (`-`) with App Sandbox disabled (`com.apple.security.app-sandbox = false`) for direct local builds. Set your Apple Developer Team in Xcode **Signing & Capabilities** before notarizing or distributing releases.

## License

[MIT License](LICENSE)
