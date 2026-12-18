# BrewDeck

A native macOS app for seeing the state of [Homebrew](https://brew.sh) and using its features without the command line.

日本語の説明は [README.ja.md](README.ja.md) にあります。

BrewDeck is an independent project. It is not affiliated with or endorsed by the Homebrew project.

## Features

- **Overview**: counts of formulae, casks, pending updates, and services, and the size of the cache.
- **Packages**: a searchable list of everything installed, with dependencies and dependents. Uninstall, pin a version, or remove a cask together with its data.
- **Discover**: search for formulae and casks and install them.
- **Updates**: upgrade selected packages or all of them.
- **Services**: start, stop, and restart `brew services`.
- **Taps**: list, add, and remove taps.
- **Cleanup**: remove unused dependencies, old versions, and the cache.
- **Backup and diagnosis**: export and install from a Brewfile, and run `brew doctor`.
- **Scheduled update checks**: daily, weekly, or monthly, with an optional automatic upgrade of formulae. Updates are announced by a banner and a dot on the menu bar icon.
- **Homebrew installation**: if Homebrew is not installed, BrewDeck downloads the official installer package, verifies its signature, and opens it.
- **Languages**: English, Japanese, Simplified Chinese, and Spanish.

## Requirements

- A Mac with Apple silicon. Intel Macs are not supported, because BrewDeck looks for Homebrew only in `/opt/homebrew`.
- macOS 14 (Sonoma) or later.
- Xcode or the Xcode Command Line Tools, with Swift 5.10 or later, to build the app.
- An administrator account, for installing Homebrew itself and for casks that ask for a password.

No prebuilt app is provided. You build it yourself.

## Build and install

```bash
./build.sh
```

The script builds `dist/BrewDeck.app`, signs it, and copies it to `/Applications/BrewDeck.app`, replacing any copy already there. If BrewDeck is running, the script quits it and opens the new build.

## Code signing

You need to set up signing yourself. No certificate is included in this repository.

Without any setup, `build.sh` signs the app ad hoc. The app runs on the Mac that built it, but macOS may treat every build as a different app, and a copy moved to another Mac may be blocked by Gatekeeper.

To sign with your own certificate:

1. List your signing identities.

   ```bash
   security find-identity -v -p codesigning
   ```

2. Give the identity (the 40-character hash or the full name) to the build in one of two ways.
   - Set the environment variable `BREWDECK_SIGN_IDENTITY`.
   - Put it on the first line of a file named `.signing.local` in this folder. The file is ignored by git.

A free Apple account can create an "Apple Development" certificate in Xcode. Distributing the app to other people so that it opens without warnings requires a Developer ID certificate and notarization, which need a paid Apple Developer Program membership. This repository does not set that up.

## Notes on behavior

- **Administrator password**: when Homebrew needs `sudo`, BrewDeck shows its own password dialog and passes the password to `sudo` through `SUDO_ASKPASS`. The password is checked with `sudo` before use. It is kept in memory only while the app runs, and only if you turn that option on. It is never written to disk.
- **Notifications**: BrewDeck shows its own banner at the top right of the screen instead of a macOS notification, because macOS can refuse notifications from apps without a distribution signature. The banner does not appear in Notification Center and does not follow Focus modes.
- **Scheduled checks** run only while BrewDeck is running. Turn on "Keep running after the window is closed" to keep it in the menu bar.
- **Automatic upgrades** cover formulae only. Casks are left for you to upgrade, because they can ask for a password.
- **Brewfile**: a Brewfile is a program that Homebrew runs. Install only from a file you created or trust.
- The Chinese and Spanish translations have not been reviewed by native speakers.

## Changing the app icon

Edit `Support/make_icon.swift`, then run:

```bash
Support/make_icon.sh
```

## License

BrewDeck is licensed under the [PolyForm Noncommercial License 1.0.0](https://polyformproject.org/licenses/noncommercial/1.0.0) with one additional condition. See [LICENSE](LICENSE) for the full terms.

In short:

- You may use, change, and share BrewDeck for noncommercial purposes only.
- When you share it, you must include the license terms and the copyright notice.
- If you share a changed version, its user interface must display "Based on BrewDeck by hiro32itou" and state that it has been changed from the original.

This is a source-available license, not an open source license. The summary above is for convenience; the LICENSE file is what applies.

Copyright 2026 hiro32itou
