# Mac VPN for SSTP

Mac VPN for SSTP is a small macOS SwiftUI app for connecting to SSTP VPN servers with `sstp-client`.

The app provides:

- SSTP server presets and custom server input
- Username/password login
- Optional password saving in macOS Keychain
- Dependency detection for Homebrew and `sstp-client`
- One-click dependency installation from inside the app
- Connection logs
- Optional user-defined IPv4 CIDR split routes
- One-time local helper setup for password-free daily connections
- Automatic VPN and split-route cleanup when the app closes or terminates unexpectedly
- Local scripts for development run and universal macOS packaging

## Requirements

- macOS 13.0 or later
- Xcode installed at `/Applications/Xcode.app`
- Homebrew
- `sstp-client`
- Administrator permission for dependency installation and the one-time local helper setup

The app itself can be built as a universal binary for both Apple Silicon and Intel Macs.

## Dependency Behavior

When the app starts, it checks whether Homebrew and `sstp-client` are installed.

If either dependency is missing:

- the app shows a dependency card
- the Connect button is disabled
- the user can click **一键安装依赖** to install missing dependencies

If Homebrew is installed but `sstp-client` is missing, the app attempts to run:

```bash
brew install sstp-client
```

If Homebrew is missing, the app attempts to run the official Homebrew install script first, then installs `sstp-client`.

Note: Homebrew installation may require user interaction and may fail depending on local macOS security settings. For the most reliable setup, install dependencies manually:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
brew install sstp-client
```

## Password-Free Connections

After the dependencies are ready, the app shows **启用免密码连接**.

Enabling it asks for the local Mac administrator password once. The app then installs:

- a root-owned helper at `/Library/PrivilegedHelperTools/io.github.evencj11.macvpn-sstp-helper`
- a protected copy of the local `sstpc` runtime at `/Library/MacVPN-SSTP`
- a narrowly scoped sudoers rule at `/etc/sudoers.d/macvpn-sstp`
- an empty `/etc/ppp/options` file when macOS does not already provide one, as required by Homebrew's `sstp-client`

The helper accepts only version checks, SSTP connection startup, validated user-defined IPv4 CIDR routes, and disconnection. It does not accept arbitrary shell commands. The Mac login password is never read or stored by the app.

After setup, connecting, configuring routes, disconnecting, and quitting the app do not request the Mac password again. A future helper update may require one additional administrator confirmation.

The repository and distributed app contain no organization-specific VPN server or private-network presets. Enter the SSTP server manually. Optional split routes are stored only in the current macOS user's local settings; enter them as IPv4 CIDRs separated by commas, spaces, or new lines.

Closing the last app window now quits the app and disconnects its managed VPN. The helper also watches the app process and cleans up the VPN and split routes if the app crashes or is force-quit.

To remove the local helper manually:

```bash
sudo rm -f /etc/sudoers.d/macvpn-sstp
sudo rm -f /Library/PrivilegedHelperTools/io.github.evencj11.macvpn-sstp-helper
sudo rm -rf /Library/MacVPN-SSTP
```

## Build And Run

Use the local run script:

```bash
./script/build_and_run.sh
```

The script:

- selects `/Applications/Xcode.app/Contents/Developer` automatically when available
- stops any existing `MacVPN-SSTP` process
- builds the Debug app
- launches the built app

Useful modes:

```bash
./script/build_and_run.sh --verify
./script/build_and_run.sh --logs
./script/build_and_run.sh --debug
```

## Build A Universal App

To build a universal app for Apple Silicon and Intel:

```bash
./script/package_universal.sh
```

The output is written to:

```text
dist/MacVPN-SSTP-universal.app
dist/MacVPN-SSTP-universal.zip
```

Verify architectures:

```bash
lipo -archs dist/MacVPN-SSTP-universal.app/Contents/MacOS/MacVPN-SSTP
```

Expected output:

```text
x86_64 arm64
```

## Tests

Run unit tests:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild test \
  -project MacVPN-SSTP.xcodeproj \
  -scheme MacVPN-SSTP \
  -configuration Debug \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:MacVPN-SSTPTests
```

## Signing And Distribution

The development scripts use `CODE_SIGNING_ALLOWED=NO` so the app can be built locally even when the local Apple Development certificate is expired or unavailable.

For sharing the app with other users, configure a valid Apple Developer signing certificate in Xcode, then sign and notarize the app before publishing it.

Recommended distribution flow:

1. Build the universal app.
2. Sign the `.app` with a valid Developer ID certificate.
3. Notarize it with Apple.
4. Upload the final `.zip` or `.dmg` to GitHub Releases.

## Project Structure

```text
MacVPN-SSTP/
  MacVPN-SSTP/                  App source
    LocalPrivilegedHelper.swift Local-only privileged helper installer
  MacVPN-SSTP.xcodeproj/        Xcode project
  MacVPN-SSTPTests/             Unit tests
  MacVPN-SSTPUITests/           UI tests
  script/build_and_run.sh       Local build and run helper
  script/package_universal.sh   Universal package helper
```

## Security Notes

This unsigned build uses a local, root-owned helper for the operations that require network or route privileges. The helper is intended for personal machines and is installed only after explicit administrator approval. VPN passwords can be stored in Keychain when the user enables the remember-password option; the Mac login password is never stored.
