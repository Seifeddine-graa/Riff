# Continue Riff on Ubuntu

The user wants to finish this Swift music app in their Ubuntu Codex project, Riff_app, and install it on their own iPhone over USB using xtool and their own Apple account. Work from this source tree and preserve any existing changes on the laptop. The original Windows workspace is still intact.

## Current state

- The SwiftUI app targets iOS 17 and later. It supports direct HTTPS audio downloads, Files imports, offline playback while the screen is locked, playlists and virtual folders. The current download limit is 300 MB per file. Downloads run in the foreground.
- Package.swift defines the Riff library product used by xtool. xtool.yml specifies com.seifo.riff.a29e10, Info.plist enables background audio and Riff.png is the app icon. Keep the bundle ID stable for renewals.
- Sources/Riff contains the app. Library.swift holds the portable model, Import.swift handles persistence and downloads, Player.swift controls AVAudioPlayer and lock-screen commands, and RiffApp.swift and PlaybackViews.swift contain the UI.
- The Windows checks covered Swift syntax, plist and xtool configuration, archive integrity, and simulated script dispatch. No Swift compiler, iOS SDK or attached iPhone was available. The library tests, iOS build, Apple signing and physical playback checks are outstanding.

## Finish the installation

1. Check the Ubuntu version, architecture, disk space and installed tools with `bash scripts/riff.sh doctor`. See the Ubuntu section in README.md. Avoid repeating tools or authentication setup if already configured.
2. Use `bash scripts/riff.sh tools` if needed. Run `bash scripts/riff.sh test`. Resolve real compiler or test failures. The test harness compiles the portable model directly with swiftc. The app itself needs Apple's SDK.
3. For initial setup, have the user download the matching Xcode .xip from Apple and run `bash scripts/riff.sh configure` in their local interactive terminal. Keep Apple credentials, authentication codes and signing keys out of chat, commits and logs.
4. Run `bash scripts/riff.sh build` and fix any Swift, SDK, linking or packaging issues. Check the generated IPA for the Riff executable, icon and UIBackgroundModes audio entry. An unsigned build alone cannot be installed as a trusted app.
5. With the user's unlocked phone connected directly, run `bash scripts/riff.sh devices` and `bash scripts/riff.sh install` for USB deployment. Let the user confirm trust, Developer Mode and any certificate replacement prompts. Keep their other development certificates intact.
6. Use the verification checklist at the bottom of README.md. Confirm offline queue advancement while locked, lock-screen controls, saved collections after relaunch, and safe deletion. Report which steps were actually verified on the phone.
