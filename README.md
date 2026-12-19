# floresta-gui

<p align="center"><img src=".github/screenshots/cover.jpg" alt="Floresta: your own Bitcoin node, no terminal, on your desktop or your Umbrel. The app's Sync screen in the light theme and Overview in the dark theme." width="100%"></p>

A desktop app for running and managing a [Floresta](https://github.com/getfloresta/Floresta) Bitcoin node without the terminal. It installs `florestad` from signed builds, guides setup, starts and stops the node, shows sync, peers and logs, and follows watch-only wallets.

> **Status: release candidate (v0.0.1-rc.1).** Downloads are on the [Releases](https://github.com/cristiansolutchak/floresta-gui/releases) page, and [INSTALL.md](INSTALL.md) shows how to install them on macOS, Linux, Windows and Umbrel; see [CHANGELOG.md](CHANGELOG.md) for what is in it and the known issues.

## Screenshots

| | |
|---|---|
| <picture><source media="(prefers-color-scheme: dark)" srcset=".github/screenshots/overview-dark.png"><img src=".github/screenshots/overview-light.png" alt="Overview of a synced mainnet node"></picture><br>**Overview:** node status, sync, backfill, peers and services. | <picture><source media="(prefers-color-scheme: dark)" srcset=".github/screenshots/sync-dark.png"><img src=".github/screenshots/sync-light.png" alt="Sync screen during Swift Sync"></picture><br>**Sync:** each step of the sync, here Swift Sync processing blocks in parallel. |
| <picture><source media="(prefers-color-scheme: dark)" srcset=".github/screenshots/peers-dark.png"><img src=".github/screenshots/peers-light.png" alt="Peers screen"></picture><br>**Peers:** connected nodes, with Add Peer. | <picture><source media="(prefers-color-scheme: dark)" srcset=".github/screenshots/wallet-dark.png"><img src=".github/screenshots/wallet-light.png" alt="Watch-only wallet with a sample regtest wallet"></picture><br>**Wallet:** watch-only balances and addresses from public descriptors. |
| <picture><source media="(prefers-color-scheme: dark)" srcset=".github/screenshots/logs-dark.png"><img src=".github/screenshots/logs-light.png" alt="Logs screen with the node output"></picture><br>**Logs:** the node's output, filtered by Sync, Network, Wallet, RPC and Electrum. | <picture><source media="(prefers-color-scheme: dark)" srcset=".github/screenshots/welcome-dark.png"><img src=".github/screenshots/welcome-light.png" alt="Welcome screen of the setup wizard"></picture><br>**Setup:** a wizard installs Floresta and sets up the node. |

**Light and dark themes:** the app follows your system's appearance.

| Light | Dark |
|---|---|
| <img src=".github/screenshots/overview-light.png" alt="Overview in the light theme"> | <img src=".github/screenshots/overview-dark.png" alt="Overview in the dark theme"> |

The screens are rendered from the app with sample data ([`test/readme_screenshots_test.dart`](test/readme_screenshots_test.dart)). The first table matches GitHub's light or dark theme to yours.

## Features

- **Installs florestad** from signed builds of the official source. Before installing, the app checks:
  - the release manifest's Ed25519 signature, expiry and serial;
  - each download's size and SHA-256;
  - the binary's `--version`.

  You can also point the app at a `florestad` you built, or connect it to a node you already run (Docker, a Nix service, a terminal).
- **Setup wizard:** network (mainnet by default; signet, testnet4 and regtest under Advanced), data folder, sync method and services.
- **Sync methods:**
  - **Swift Sync** (default for new mainnet and signet nodes): downloads a hints file, then processes blocks from the first one in parallel, without Utreexo proofs.
  - **Fast Start:** starts from the Utreexo state built into Floresta.
  - **Full validation.**
- **Runs the node as a child process.** JSON-RPC is bound to `127.0.0.1` only, the app logs in with the node's cookie file, and the data folder is private to your user. The app stops the node cleanly and reconnects to one it left running.
- **Dashboard:**
  - Overview and Sync, with progress that keeps blocks the node verified apart from what it accepted;
  - Peers, with Add Peer;
  - RPC and Electrum consoles;
  - Logs, with Export Diagnostics;
  - Settings and Help.
- **Watch-only wallet:** balances, addresses and activity from public descriptors. It never asks for, stores or sends private keys or seed phrases, and it cannot sign or send. For that, connect Sparrow or Electrum to the node's Electrum server (`tcp://127.0.0.1:50001` on mainnet).
- **Updates:** checks for new versions of the app and of `florestad` at start, verifies them against the signed release, and installs them now, later or automatically. Settings, wallets and chain data are kept.

## Supported platforms

| Platform | Status |
|---|---|
| macOS 11+ (Apple Silicon and Intel) | Tested on Apple Silicon; Intel builds tested under Rosetta only. |
| Linux arm64 and x64 (glibc 2.34+) | Tested in Debian 12 containers. Other distributions are untested. |
| Windows 10+ x64 | Built, packaged and opened on a Windows Server 2022 CI runner, where the integration tests install and run `florestad` v0.10.0. Tried on a Windows PC with the rc.2 fixes: the app installs `florestad`, and opening it again brings the open window forward. No in-app updates. |
| Docker (linux/amd64, linux/arm64) | Image run with Docker on both; not yet tried on an Umbrel device. |

The `florestad` builds the app installs are Floresta `v0.10.0` (tag `cff054c`), which includes Swift Sync. They are published, with their build records, in [floresta-gui-release](https://github.com/cristiansolutchak/floresta-gui-release).

## Prerequisites

- [Flutter](https://docs.flutter.dev/get-started/install) **3.35.5** (Dart 3.9.2), the version CI uses.
- macOS: Xcode and CocoaPods.
- Linux: `clang cmake ninja-build pkg-config libgtk-3-dev`. At runtime, GTK 3 and EGL/GLES (`libegl1`, `libgles2`).
- Windows: Visual Studio 2022 with "Desktop development with C++".

## Build and run

```bash
flutter pub get
flutter run -d macos     # or: -d linux, -d windows
```

Plain `flutter run` has no release source, so it cannot install `florestad` or check for updates: choose an existing `florestad` in Installation. To use the published releases instead:

```bash
flutter run -d macos --dart-define-from-file=config/release/production.json
```

Release builds and packages:

```bash
tool/build_app.sh production
tool/package_macos.sh            # macOS: .dmg and the .zip used by updates
FLORESTA_LINUX_ARCH=arm64 tool/build_linux_in_container.sh production   # Linux (Docker): .deb and .tar.gz; arm64 or x64
```

On Windows: `tool\windows\build_app.ps1 production`, then `tool\windows\package_windows.ps1`.

**Development release server.** `tool/release/dev_release.sh` serves a locally built `florestad`, signed with a development key, on `127.0.0.1:8787`. A build made with `config/release/development.json` installs from it. Create that file from `development.example.json`.

## Installing a packaged build

Step by step for every platform, with checksums, the first start, updates and removal: [INSTALL.md](INSTALL.md). In short:

- **macOS:** open the `.dmg` and drag Floresta to Applications. The app is not yet signed with an Apple Developer ID, so the first launch needs System Settings → Privacy & Security → **Open Anyway**.
- **Linux:** run `sudo apt install ./floresta-gui_<version>_<arch>.deb`. Alternatively, unpack the `.tar.gz` into a folder you own and run `floresta-gui/floresta_gui`; that copy updates itself.
- **Windows:** unpack the `.zip` and run `floresta_gui.exe`. The app is not code-signed, so Windows may warn about an unknown publisher. It does not update itself yet: download new versions from the Releases page.

Node data lives in `~/.floresta/` (one folder per network) unless you choose another folder. Removing the app never deletes it.

## Running on a home server (Docker)

The same app also runs in a browser. A small server (`bin/floresta_server.dart`, no Flutter) runs `florestad` and serves the web build; the `Dockerfile` puts both, with the published `florestad` (pinned by sha256), in one image for linux/amd64 and linux/arm64:

```bash
docker buildx build --platform linux/arm64 --load -t floresta-gui .
docker run -d --name floresta -p 127.0.0.1:8080:8080 -v floresta-data:/data floresta-gui
```

Then open `http://127.0.0.1:8080`. All data lives in the `/data` volume. The server has no login of its own, so publish the port only to a network you trust, or behind a proxy that authenticates (as a home-server platform does). florestad's RPC and Electrum ports stay inside the container. In the browser the app cannot install or update `florestad`, choose folders or ports, or save files: the image decides those.

The image is also published for linux/amd64 and linux/arm64 as `ghcr.io/cristiansolutchak/floresta-gui:<version>`.

### Umbrel

This repository is also an Umbrel community app store. In umbrelOS, open the App Store, go to Community App Stores, add `https://github.com/cristiansolutchak/floresta-gui` and install **Floresta**. It runs the published image behind Umbrel's app proxy, which adds Umbrel's login, and keeps the node's data in the app's data folder.

umbrelOS reads the store from the default branch: `umbrel-app-store.yml` and the app in [`floresta/`](floresta). The store was checked with umbrelOS's own manifest code and the app run the way umbrelOS runs apps (its network, container name, data folder and gateway settings), but it has not been tried on an Umbrel device yet.

## Tests

```bash
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test test
```

Opt-in suites against real nodes, skipped unless their environment is set:

- `test/integration/`:
  - `tool/regtest/bootstrap.sh` builds the tools (utreexod, florestad) into `~/.cache/floresta-gui-tools`;
  - then `source "$(tool/regtest/bootstrap.sh --print-env)"`;
  - then `flutter test test/integration`.

  Each file's header says what it needs.
- `integration_test/`: full-app runs on a desktop, for example `flutter test integration_test/ux_tour_test.dart -d macos`.
- Linux in a container: `tool/test_linux_in_container.sh arm64|x64`.

## Troubleshooting

- **"Port … is in use":** another Floresta or Bitcoin Core node is running. Stop it, or change the RPC port in Settings.
- **"Waiting for Utreexo peers" or "Stalled":** the node has no peer that serves Utreexo proofs. The app keeps looking and adds the ones it can verify.
- **The node stopped:** Logs shows its last output. With "Write a log file" on, the full log is `debug.log` in the data folder.
- **Reporting a problem:** use Help → Copy Diagnostics. Diagnostics contain no wallet data, and extended public keys are redacted.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues as described in [SECURITY.md](SECURITY.md).

## License

Dual-licensed under [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE), at your option, like Floresta itself.
- The `florestad` binaries the app installs are Floresta's (MIT OR Apache-2.0, `assets/licenses/floresta-LICENSE-MIT`).
- The bundled Space Grotesk font is under the SIL Open Font License 1.1 (`assets/fonts/Space_Grotesk/OFL.txt`).
- Help → Licences lists every licence, including the app's dependencies.
