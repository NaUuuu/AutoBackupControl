# AutoBackupControl

An iOS LAN companion app for managing scheduled desktop backups on the local network.

## Features

- **Automatic LAN Discovery**: Discovers desktop backup hosts on the same Wi-Fi network automatically (UDP broadcast + concurrent LAN subnet probe), with manual fallback.
- **One-Tap Delay & Schedule Control**: Delay only the next upcoming backup (`+30m`, `+1h`, `+2h`, `+3h`, custom time), skip tonight, or restore the original schedule.
- **Remote Reboot with Confirmation**: Two-step confirmation to reboot the host PC and notify once the host comes back online.
- **Native iOS Notifications**: Local scheduled pre-backup reminders, action confirmations, and reboot completion notifications via `UserNotifications`.
- **Modern Liquid Glass UI**: Crafted with SwiftUI translucent glass cards, adaptive light/dark themes, and floating capsule navigation.

## Building via GitHub Actions

Push a version tag (e.g. `v1.0.0`) or trigger the **Build iOS IPA** workflow manually from the Actions tab. The unsigned `.ipa` with version metadata embedded in `Info.plist` will be published automatically to GitHub Releases.
