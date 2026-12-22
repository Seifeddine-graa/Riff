# Riff for iPhone

Riff is a SwiftUI music player for iOS 17 or later. It saves your own audio in the app’s private storage. It uses Apple’s playback audio session and background audio mode so songs can continue while the screen is locked or another app is open. A powered-off phone cannot play audio.

This folder contains source code and setup scripts. You need Apple’s SDK, a local sign-in and your connected iPhone to make a signed installation. No Apple credentials or signing identities are in the project.

## Using Riff

- Choose **+ → Download from link**. Paste a direct HTTPS link for audio you have permission to save. Choose a destination and optionally set a title. Keep Riff open until the download completes. Files must be smaller than 300 MB each. MP3, M4A, AAC, WAV, AIFF, CAF and FLAC are accepted when the device can decode them. Web pages, video, protected streams and streaming-service links are unsupported.
- Choose **+ → Import from Files** to copy one or more local audio files. The originals remain in Files.
- Use **Playlists** or **Folders** to create collections. Inside a collection, **+** imports straight into it. For existing songs, use **••• → Playlists** or **••• → Folders** on a song. Tap a collection to toggle membership. A checkmark means the song is already there.
- Folders are virtual and one level deep. A song can appear in many folders and playlists. Removing a collection keeps the song. **Delete from library** removes the local copy from all collections. Keep originals elsewhere before deleting Riff from your phone.
- Tap a song to play the displayed list, or shuffle it. Tap the bottom player to seek, repeat the queue or choose a track. Reorder a playlist before starting playback to use the new order.

## Ubuntu laptop

Use this section for the **Riff_app** project on native Ubuntu. Skip the Windows section, WSL and usbipd. If you are continuing in Codex, open the extracted project directory and ask Codex to read [HANDOFF.md](HANDOFF.md).

Run the following from the directory containing Package.swift. Start with the first command to check the machine. If Swift 6.4, xtool 1.26.0 and their dependencies are already installed, skip the tools command.

```bash
bash scripts/riff.sh doctor
bash scripts/riff.sh tools
bash scripts/riff.sh test
```

The tools command installs Linux dependencies using sudo, selects Swift 6.4 with Swiftly when needed and installs a checksum-verified xtool AppImage in ~/.local/bin. The test command exercises the library without an iOS SDK. The scripts target Ubuntu 24.04 on x86_64 or aarch64. Check compatibility on other Ubuntu releases.

Follow the [xtool 1.26.0 Linux guide](https://github.com/xtool-org/xtool/blob/1.26.0/Documentation/xtool.docc/Installation-Linux.md). Download **Xcode 27.1** from [Apple Developer Downloads](https://developer.apple.com/download/all/?q=Xcode) onto the laptop if the SDK is missing. Leave the .xip file outside this folder. Run the next commands in a local terminal.

```bash
bash scripts/riff.sh configure
bash scripts/riff.sh build
```

Enter your Apple credentials only at the interactive xtool prompt. Password login uses private Apple APIs. With a paid developer membership, xtool also supports a team API key. When asked, supply the full Linux path to the Xcode archive. The build command runs tests and creates an unsigned `xtool/Riff.ipa`.

Connect one unlocked iPhone directly to Ubuntu with a USB data cable. Accept the trust prompt on the phone. Use these commands to check the connection and build, sign and install the app.

```bash
bash scripts/riff.sh devices
bash scripts/riff.sh install
```

If pairing needs your confirmation, accept it on the iPhone and repeat the install command. Review any certificate replacement request carefully. Enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) if required. Verify the developer is your own account before trusting it in Settings. [Free Personal Team profiles](https://developer.apple.com/support/compare-memberships/) expire after seven days. To renew, rerun install with the same account and bundle ID without deleting the app.

## Windows setup

The project follows [xtool 1.26.0’s Linux and Windows guide](https://github.com/xtool-org/xtool/blob/1.26.0/Documentation/xtool.docc/Installation-Linux.md). The scripts target Ubuntu 24.04 on WSL 2, Swift 6.4 and Xcode 27.1. xtool uses the SDK from Apple’s Xcode archive and compiles the Swift package directly. Running Xcode on Windows is unnecessary.

### 1. Prepare Ubuntu and the Apple SDK archive

To install [WSL 2](https://learn.microsoft.com/en-us/windows/wsl/install) when you are ready, use an administrator PowerShell window.

```powershell
wsl.exe --install -d Ubuntu-24.04
```

Restart if prompted, launch Ubuntu and create its Linux user and password. If you already have Ubuntu 24.04 under another name, pass `-Distribution <name>` to Riff.ps1. Check disk space for the Xcode archive, Swift and SDK extraction.

Sign in directly at [Apple Developer Downloads](https://developer.apple.com/download/all/?q=Xcode) and download **Xcode 27.1** as a .xip. Keep it outside the project. The script expects you to supply the actual archive path when xtool asks. For example, a Windows file at `C:\Users\YourName\Downloads\Xcode_27.1.xip` is `/mnt/c/Users/YourName/Downloads/Xcode_27.1.xip` inside Ubuntu.

### 2. Configure xtool and build

Run the following in a normal PowerShell window in the extracted project folder.

```powershell
.\Riff.ps1 Status
.\Riff.ps1 Setup
.\Riff.ps1 Build
```

**Setup** installs Ubuntu prerequisites and usbmuxd, uses [Swiftly](https://www.swift.org/install/linux/) to install and select Swift 6.4 when needed, verifies the xtool AppImage against the pinned GitHub release checksum and installs it at `~/.local/bin/xtool` in Ubuntu. It runs `xtool setup` interactively. Enter the Linux password at sudo prompts. If Swiftly lists additional dependencies, install those in Ubuntu and rerun Setup.

- With a free Apple account, xtool offers password login using private Apple APIs. Enter credentials and any verification code only in the local xtool prompt. A separate development account is an option. Paid developer members can use a team API key as described by xtool.
- At the SDK prompt, supply the Linux path to the .xip file. Check that `swift sdk list` reports the Darwin SDK.
- **Build** runs the library tests and `xtool dev build --ipa`. The resulting `xtool/Riff.ipa` is unsigned. Use **Install** below for device signing.
- **Test** runs the library tests alone. **Xcode** optionally runs `xtool dev generate-xcode-project` to generate `xtool/Riff.xcworkspace` for use with Xcode on macOS. Generate it again after a build if needed because xtool reuses the temporary project directory.
- If your PowerShell policy blocks local scripts, use Ubuntu instead. From the same project folder under `/mnt/c/`, run `bash scripts/riff.sh setup` and `bash scripts/riff.sh build`. The actions also include `test`, `xcode`, `devices` and `install`.

### 3. Connect the iPhone by cable

Follow [Microsoft’s WSL USB guide](https://learn.microsoft.com/en-us/windows/wsl/connect-usb) if it needs to be installed. Leave an Ubuntu window open. Unlock the iPhone, use a data cable and approve the computer trust prompt. In administrator PowerShell, identify the iPhone’s BUSID and share only that device. Replace `2-3` here and below with its actual BUSID.

```powershell
usbipd.exe list
usbipd.exe bind --busid 2-3
```

If ordinary binding fails because of a USBPcap filter warning, review `usbipd.exe bind --help` before using `--force` for the iPhone. Forced binding can displace the Windows device driver until unbound. The scripts never force a bind.

Return to the normal PowerShell window in the project folder.

```powershell
usbipd.exe attach --wsl --busid 2-3
.\Riff.ps1 Devices
.\Riff.ps1 Install
```

**Install** checks for exactly one USB iPhone, validates pairing or starts it, runs the library tests and calls `xtool dev run --usb --udid` with its device ID. Keep the phone unlocked and accept any pairing prompts. If pairing pauses until you tap Trust, run Install again. If xtool asks about replacing existing signing certificates, review the impact on your other apps before accepting.

Enable [Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) under **Settings → Privacy & Security** when prompted. Restart the phone and confirm if required. If iOS asks to trust the developer, check **Settings → General → VPN & Device Management** and verify that the displayed developer is your own account. Open Riff on the phone.

After installation, return the phone to Windows with `usbipd.exe detach --busid 2-3`. To stop sharing it, run `usbipd.exe unbind --busid 2-3` in administrator PowerShell. Repeat attachment after unplugging or restarting.

[Apple’s free Personal Team provisioning profiles](https://developer.apple.com/support/compare-memberships/) expire after seven days. Reattach the phone and run Install again using the same account and bundle ID. Avoid uninstalling the app to renew it. The project’s bundle ID is `com.seifo.riff.a29e10` in xtool.yml.

## Verification

The host-side test harness in Tests/main.swift checks playlist order, shared membership, duplicate names, deleting references, JSON persistence and URL filtering. It does not require an Apple SDK. With Swift installed you can run `bash scripts/riff.sh test`.

On the phone, check these behaviors after the first build.

1. Import two short songs. Download a third track and try a web page link. Verify that only playable audio appears.
2. Add one song to a playlist and two folders. Reorder the playlist. Close and reopen the app to confirm persistence.
3. Switch on Airplane Mode. Start the playlist and lock the screen. Verify the next song starts automatically, then try lock-screen pause, resume and seek.
4. Disconnect headphones during playback and check that Riff pauses.
5. Remove a folder and verify its songs still play. Delete a disposable track from Songs and verify that all references disappear.
